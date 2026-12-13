import Foundation

actor SQLiteEntryStore: EntryStore {
    /// 1: v0 bullets. 2: v0.2 fields and promise checks (v1 bullets migrated, table kept).
    /// 3: changed days instead of an outbox of copies; the copies and the v0 table are erased.
    /// 4: when each answer last changed, cleared answers, and iCloud bookkeeping, for sync.
    static let schemaVersion = 4
    /// Internal so the sync half of the store can live in its own file.
    let db: SQLiteDatabase
    private let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }()

    /// `path` is a file path, or ":memory:" for a throwaway database.
    init(path: String) throws {
        db = try SQLiteDatabase(path: path)
        try SQLiteEntryStore.migrate(db)
    }

    static func defaultURL(named name: String = "til.sqlite") throws -> URL {
        let folder = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appendingPathComponent("TIL", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appendingPathComponent(name)
    }

    // MARK: Schema

    static func migrate(_ db: SQLiteDatabase) throws {
        let version = try db.userVersion
        guard version < schemaVersion else { return }
        try db.transaction {
            if version < 1 { try createVersion1(db) }
            if version < 2 { try migrateToVersion2(db) }
            if version < 3 { try migrateToVersion3(db) }
            if version < 4 { try migrateToVersion4(db) }
            try db.setUserVersion(schemaVersion)
        }
        // Rebuilding the file drops the pages the erased tables used, so none of their text survives in free space.
        if version >= 1 && version < 3 {
            try db.execute("VACUUM")
            try db.checkpoint()
        }
    }

    /// The v0 schema, exactly as shipped, so every database walks the same path to the current version.
    static func createVersion1(_ db: SQLiteDatabase) throws {
        try db.execute("""
        CREATE TABLE IF NOT EXISTS bullets (
            id TEXT PRIMARY KEY NOT NULL,
            day_key TEXT NOT NULL,
            prompt TEXT NOT NULL CHECK (prompt IN ('learnt', 'accomplished', 'improvement')),
            position INTEGER NOT NULL,
            text TEXT NOT NULL,
            created_at REAL NOT NULL,
            updated_at REAL NOT NULL
        );
        CREATE INDEX IF NOT EXISTS bullets_by_day ON bullets(day_key, prompt, position);
        CREATE TABLE IF NOT EXISTS days (
            day_key TEXT PRIMARY KEY NOT NULL,
            completed_at REAL,
            updated_at REAL NOT NULL
        );
        CREATE TABLE IF NOT EXISTS outbox (
            seq INTEGER PRIMARY KEY AUTOINCREMENT,
            day_key TEXT NOT NULL,
            payload TEXT NOT NULL,
            created_at REAL NOT NULL
        );
        """)
    }

    /// v0 prompts map onto the v0.2 template without losing a word: accomplished bullets become the outcome,
    /// the improvement becomes "I will", and "Today I learnt" notes stay as a read-only Learnt answer under
    /// Fell short. A day complete in v0 therefore stays complete, and streaks carry over unchanged.
    static func migrateToVersion2(_ db: SQLiteDatabase) throws {
        try db.execute("""
        CREATE TABLE IF NOT EXISTS fields (
            day_key TEXT NOT NULL,
            field TEXT NOT NULL,
            value TEXT NOT NULL,
            created_at REAL NOT NULL,
            updated_at REAL NOT NULL,
            PRIMARY KEY (day_key, field)
        );
        ALTER TABLE days ADD COLUMN promise_check TEXT;
        """)
        let mapping: [String: EntryField] = ["accomplished": .outcome, "improvement": .action, "learnt": .learnt]
        struct Group { var texts: [String] = []; var createdAt = Double.greatestFiniteMagnitude; var updatedAt = 0.0 }
        var groups: [String: [EntryField: Group]] = [:]
        try db.query("SELECT day_key, prompt, text, created_at, updated_at FROM bullets ORDER BY day_key, prompt, position") { row in
            guard let field = mapping[row.text(1)] else { return }
            let text = DayEntry.trimmed(row.text(2))
            guard !text.isEmpty else { return }
            var group = groups[row.text(0), default: [:]][field, default: Group()]
            group.texts.append(text)
            group.createdAt = min(group.createdAt, row.real(3))
            group.updatedAt = max(group.updatedAt, row.real(4))
            groups[row.text(0), default: [:]][field] = group
        }
        for (day, fields) in groups {
            for (field, group) in fields {
                try db.run("INSERT OR REPLACE INTO fields (day_key, field, value, created_at, updated_at) VALUES (?, ?, ?, ?, ?)",
                           [.text(day), .text(field.rawValue), .text(group.texts.joined(separator: "; ")),
                            .real(group.createdAt), .real(group.updatedAt)])
            }
        }
    }

    /// The outbox kept a full copy of a day on every save, so text edited or deleted on screen lived on in it.
    /// v3 remembers only which days changed and builds each day from its current state when sync asks. The v0
    /// bullets were copied into fields by v2 and have been read from there since, so that copy goes too.
    static func migrateToVersion3(_ db: SQLiteDatabase) throws {
        try db.execute("""
        CREATE TABLE IF NOT EXISTS pending_days (
            day_key TEXT PRIMARY KEY NOT NULL,
            revision INTEGER NOT NULL,
            changed_at REAL NOT NULL
        );
        INSERT OR IGNORE INTO pending_days (day_key, revision, changed_at)
            SELECT day_key, 1, MAX(created_at) FROM outbox GROUP BY day_key;
        DROP TABLE outbox;
        DROP TABLE bullets;
        """)
    }

    /// Sync merges a day answer by answer, so each answer and the promise check need the time they last changed,
    /// and a removed answer needs the time it was removed (never its text). Answers written before keep the time of
    /// their day's last save.
    static func migrateToVersion4(_ db: SQLiteDatabase) throws {
        try db.execute("""
        ALTER TABLE days ADD COLUMN promise_check_at REAL;
        UPDATE days SET promise_check_at = updated_at WHERE promise_check IS NOT NULL;
        CREATE TABLE IF NOT EXISTS cleared_fields (
            day_key TEXT NOT NULL,
            field TEXT NOT NULL,
            cleared_at REAL NOT NULL,
            PRIMARY KEY (day_key, field)
        );
        CREATE TABLE IF NOT EXISTS cloud_records (
            day_key TEXT PRIMARY KEY NOT NULL,
            system_fields BLOB NOT NULL
        );
        CREATE TABLE IF NOT EXISTS sync_values (
            key TEXT PRIMARY KEY NOT NULL,
            value BLOB NOT NULL
        );
        """)
    }

    // MARK: Reading

    func entry(for day: DayKey) throws -> DayEntry {
        try entries(from: day, through: day)[day] ?? DayEntry(day: day)
    }

    func entries(from start: DayKey, through end: DayKey) throws -> [DayKey: DayEntry] {
        var values: [DayKey: [EntryField: String]] = [:]
        var checks: [DayKey: PromiseCheck] = [:]
        let range: [SQLiteValue] = [.text(start.description), .text(end.description)]
        try db.query("SELECT day_key, field, value FROM fields WHERE day_key BETWEEN ? AND ?", range) { row in
            guard let day = DayKey(string: row.text(0)), let field = EntryField(rawValue: row.text(1)) else { return }
            values[day, default: [:]][field] = row.text(2)
        }
        try db.query("SELECT day_key, promise_check FROM days WHERE day_key BETWEEN ? AND ? AND promise_check IS NOT NULL", range) { row in
            guard let day = DayKey(string: row.text(0)), let check = PromiseCheck(rawValue: row.text(1)) else { return }
            checks[day] = check
        }
        var result: [DayKey: DayEntry] = [:]
        for day in Set(values.keys).union(checks.keys) {
            result[day] = DayEntry(day: day, values: values[day] ?? [:], promiseCheck: checks[day])
        }
        return result
    }

    func completeDays() throws -> Set<DayKey> {
        var sections: [DayKey: Set<EntrySection>] = [:]
        try db.query("SELECT day_key, field FROM fields") { row in
            guard let day = DayKey(string: row.text(0)), let field = EntryField(rawValue: row.text(1)) else { return }
            sections[day, default: []].insert(field.section)
        }
        return Set(sections.filter { $0.value.count == EntrySection.allCases.count }.keys)
    }

    func earliestDay() throws -> DayKey? {
        var earliest: DayKey?
        try db.query("SELECT MIN(day_key) FROM fields") { row in earliest = DayKey(string: row.text(0)) }
        return earliest
    }

    // MARK: Writing

    func save(_ entry: DayEntry, at date: Date) throws -> SaveReceipt {
        let normalized = entry.normalized
        let key = normalized.day.description
        let now = date.timeIntervalSince1970
        let receipt = try db.transaction {
            var previous: [String: (value: String, createdAt: Double, changedAt: Double)] = [:]
            try db.query("SELECT field, value, created_at, updated_at FROM fields WHERE day_key = ?", [.text(key)]) { row in
                previous[row.text(0)] = (row.text(1), row.real(2), row.real(3))
            }
            try db.run("DELETE FROM fields WHERE day_key = ?", [.text(key)])
            for field in EntryField.allCases where normalized.has(field) {
                let old = previous[field.rawValue]
                let value = normalized.value(field)
                // Each answer keeps the time it last changed, so sync can merge a day answer by answer.
                let changedAt = old.flatMap { $0.value == value ? $0.changedAt : nil } ?? now
                try db.run("INSERT INTO fields (day_key, field, value, created_at, updated_at) VALUES (?, ?, ?, ?, ?)",
                           [.text(key), .text(field.rawValue), .text(value), .real(old?.createdAt ?? now), .real(changedAt)])
                try db.run("DELETE FROM cleared_fields WHERE day_key = ? AND field = ?", [.text(key), .text(field.rawValue)])
            }
            // A removed answer leaves the time it was removed, never its text, so the removal reaches other devices.
            for name in previous.keys where !(EntryField(rawValue: name).map(normalized.has) ?? false) {
                try db.run("INSERT OR REPLACE INTO cleared_fields (day_key, field, cleared_at) VALUES (?, ?, ?)",
                           [.text(key), .text(name), .real(now)])
            }
            var previousCompletion: Double?
            var previousCheck: String?
            var previousCheckAt: Double?
            try db.query("SELECT completed_at, promise_check, promise_check_at FROM days WHERE day_key = ?", [.text(key)]) { row in
                previousCompletion = row.optionalReal(0)
                previousCheck = row.optionalText(1)
                previousCheckAt = row.optionalReal(2)
            }
            let firstCompletion = normalized.isComplete && previousCompletion == nil
            let completedAt = previousCompletion ?? (normalized.isComplete ? now : nil)
            let check = normalized.promiseCheck?.rawValue
            let checkAt = check == previousCheck ? previousCheckAt : now
            try db.run("""
                INSERT INTO days (day_key, completed_at, updated_at, promise_check, promise_check_at) VALUES (?, ?, ?, ?, ?)
                ON CONFLICT(day_key) DO UPDATE SET completed_at = excluded.completed_at, updated_at = excluded.updated_at,
                    promise_check = excluded.promise_check, promise_check_at = excluded.promise_check_at
                """, [.text(key), completedAt.map(SQLiteValue.real) ?? .null, .real(now),
                      check.map(SQLiteValue.text) ?? .null, checkAt.map(SQLiteValue.real) ?? .null])
            try db.run("""
                INSERT INTO pending_days (day_key, revision, changed_at) VALUES (?, 1, ?)
                ON CONFLICT(day_key) DO UPDATE SET revision = revision + 1, changed_at = excluded.changed_at
                """, [.text(key), .real(now)])
            return SaveReceipt(entry: normalized, firstCompletion: firstCompletion)
        }
        // Every save rewrites the day, so the log now holds its previous version. Emptying it straight away means
        // an edit or a delete leaves no older copy behind. It is a few pages, at the pace someone types.
        try? db.checkpoint()
        return receipt
    }

    func pendingChanges(limit: Int) throws -> [PendingChange] {
        var waiting: [(day: DayKey, revision: Int64, changedAt: Double)] = []
        try db.query("SELECT day_key, revision, changed_at FROM pending_days ORDER BY changed_at, day_key LIMIT ?",
                     [.integer(Int64(limit))]) { row in
            guard let day = DayKey(string: row.text(0)) else { return }
            waiting.append((day, row.integer(1), row.real(2)))
        }
        return try waiting.map { change in
            PendingChange(day: change.day, revision: change.revision, payload: try snapshot(of: change.day),
                          changedAt: Date(timeIntervalSince1970: change.changedAt))
        }
    }

    /// Clears each change unless its day was saved again after it was read; that newer version stays pending.
    func markSynced(_ changes: [PendingChange]) throws {
        try db.transaction {
            for change in changes {
                try db.run("DELETE FROM pending_days WHERE day_key = ? AND revision = ?",
                           [.text(change.day.description), .integer(change.revision)])
            }
        }
    }

    /// The day as it is now, in the wire format. A day emptied by deletes comes out with no fields.
    private func snapshot(of day: DayKey) throws -> Data {
        let entry = try entry(for: day)
        var updatedAt = 0.0
        var completedAt: Double?
        try db.query("SELECT updated_at, completed_at FROM days WHERE day_key = ?", [.text(day.description)]) { row in
            updatedAt = row.real(0)
            completedAt = row.optionalReal(1)
        }
        let snapshot = DaySnapshot(
            schema: DaySnapshot.currentSchema,
            day: day.description,
            fields: Dictionary(uniqueKeysWithValues: entry.filledFields.map { ($0.rawValue, entry.value($0)) }),
            promiseCheck: entry.promiseCheck?.rawValue,
            updatedAt: Date(timeIntervalSince1970: updatedAt),
            completedAt: completedAt.map { Date(timeIntervalSince1970: $0) })
        return try encoder.encode(snapshot)
    }
}
