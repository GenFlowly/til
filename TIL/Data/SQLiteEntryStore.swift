import Foundation

actor SQLiteEntryStore: EntryStore {
    /// 1: v0 bullets. 2: v0.2 fields and promise checks (v1 bullets migrated, table kept).
    static let schemaVersion = 2
    private let db: SQLiteDatabase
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
            try db.setUserVersion(schemaVersion)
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
        return try db.transaction {
            var createdAt: [String: Double] = [:]
            try db.query("SELECT field, created_at FROM fields WHERE day_key = ?", [.text(key)]) { row in
                createdAt[row.text(0)] = row.real(1)
            }
            try db.run("DELETE FROM fields WHERE day_key = ?", [.text(key)])
            for field in EntryField.allCases where normalized.has(field) {
                try db.run("INSERT INTO fields (day_key, field, value, created_at, updated_at) VALUES (?, ?, ?, ?, ?)",
                           [.text(key), .text(field.rawValue), .text(normalized.value(field)),
                            .real(createdAt[field.rawValue] ?? now), .real(now)])
            }
            var previousCompletion: Double?
            try db.query("SELECT completed_at FROM days WHERE day_key = ?", [.text(key)]) { row in
                previousCompletion = row.optionalReal(0)
            }
            let firstCompletion = normalized.isComplete && previousCompletion == nil
            let completedAt = previousCompletion ?? (normalized.isComplete ? now : nil)
            try db.run("""
                INSERT INTO days (day_key, completed_at, updated_at, promise_check) VALUES (?, ?, ?, ?)
                ON CONFLICT(day_key) DO UPDATE SET completed_at = excluded.completed_at, updated_at = excluded.updated_at,
                    promise_check = excluded.promise_check
                """, [.text(key), completedAt.map(SQLiteValue.real) ?? .null, .real(now),
                      normalized.promiseCheck.map { .text($0.rawValue) } ?? .null])
            let snapshot = DaySnapshot(
                schema: SQLiteEntryStore.schemaVersion,
                day: key,
                fields: Dictionary(uniqueKeysWithValues: normalized.filledFields.map { ($0.rawValue, normalized.value($0)) }),
                promiseCheck: normalized.promiseCheck?.rawValue,
                updatedAt: date,
                completedAt: completedAt.map { Date(timeIntervalSince1970: $0) })
            let payload = String(decoding: try encoder.encode(snapshot), as: UTF8.self)
            try db.run("INSERT INTO outbox (day_key, payload, created_at) VALUES (?, ?, ?)",
                       [.text(key), .text(payload), .real(now)])
            return SaveReceipt(entry: normalized, firstCompletion: firstCompletion)
        }
    }

    func pendingChanges(limit: Int) throws -> [PendingChange] {
        var changes: [PendingChange] = []
        try db.query("SELECT seq, day_key, payload, created_at FROM outbox ORDER BY seq LIMIT ?", [.integer(Int64(limit))]) { row in
            guard let day = DayKey(string: row.text(1)) else { return }
            changes.append(PendingChange(sequence: row.integer(0), day: day, payload: Data(row.text(2).utf8),
                                         createdAt: Date(timeIntervalSince1970: row.real(3))))
        }
        return changes
    }

    func markSynced(through sequence: Int64) throws {
        try db.run("DELETE FROM outbox WHERE seq <= ?", [.integer(sequence)])
    }
}
