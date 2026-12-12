import Foundation

actor SQLiteEntryStore: EntryStore {
    static let schemaVersion = 1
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

    private static func migrate(_ db: SQLiteDatabase) throws {
        let version = try db.userVersion
        guard version < schemaVersion else { return }
        try db.transaction {
            if version < 1 {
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
            try db.setUserVersion(schemaVersion)
        }
    }

    func entry(for day: DayKey) throws -> DayEntry {
        try entries(from: day, through: day)[day] ?? DayEntry(day: day)
    }

    func entries(from start: DayKey, through end: DayKey) throws -> [DayKey: DayEntry] {
        var grouped: [DayKey: [Prompt: [Bullet]]] = [:]
        try db.query("""
            SELECT day_key, prompt, id, text FROM bullets
            WHERE day_key BETWEEN ? AND ?
            ORDER BY day_key, prompt, position
            """, [.text(start.description), .text(end.description)]) { row in
            guard let day = DayKey(string: row.text(0)), let prompt = Prompt(rawValue: row.text(1)),
                  let id = UUID(uuidString: row.text(2)) else { return }
            grouped[day, default: [:]][prompt, default: []].append(Bullet(id: id, text: row.text(3)))
        }
        return grouped.reduce(into: [:]) { result, item in
            result[item.key] = DayEntry(day: item.key, bullets: item.value)
        }
    }

    func completeDays() throws -> Set<DayKey> {
        var days = Set<DayKey>()
        try db.query("""
            SELECT day_key FROM bullets GROUP BY day_key HAVING COUNT(DISTINCT prompt) = 3
            """) { row in
            if let day = DayKey(string: row.text(0)) { days.insert(day) }
        }
        return days
    }

    func save(_ entry: DayEntry, at date: Date) throws -> SaveReceipt {
        let normalized = entry.normalized
        let key = normalized.day.description
        let now = date.timeIntervalSince1970
        return try db.transaction {
            var createdAt: [String: Double] = [:]
            try db.query("SELECT id, created_at FROM bullets WHERE day_key = ?", [.text(key)]) { row in
                createdAt[row.text(0)] = row.real(1)
            }
            try db.run("DELETE FROM bullets WHERE day_key = ?", [.text(key)])
            for prompt in Prompt.allCases {
                for (position, bullet) in normalized.bullets(for: prompt).enumerated() {
                    let id = bullet.id.uuidString
                    try db.run("""
                        INSERT INTO bullets (id, day_key, prompt, position, text, created_at, updated_at)
                        VALUES (?, ?, ?, ?, ?, ?, ?)
                        """, [.text(id), .text(key), .text(prompt.rawValue), .integer(Int64(position)),
                              .text(bullet.text), .real(createdAt[id] ?? now), .real(now)])
                }
            }
            var previousCompletion: Double?
            try db.query("SELECT completed_at FROM days WHERE day_key = ?", [.text(key)]) { row in
                previousCompletion = row.optionalReal(0)
            }
            let firstCompletion = normalized.isComplete && previousCompletion == nil
            let completedAt = previousCompletion ?? (normalized.isComplete ? now : nil)
            try db.run("""
                INSERT INTO days (day_key, completed_at, updated_at) VALUES (?, ?, ?)
                ON CONFLICT(day_key) DO UPDATE SET completed_at = excluded.completed_at, updated_at = excluded.updated_at
                """, [.text(key), completedAt.map(SQLiteValue.real) ?? .null, .real(now)])
            let snapshot = DaySnapshot(
                day: key,
                bullets: Dictionary(uniqueKeysWithValues: Prompt.allCases.map { ($0.rawValue, normalized.bullets(for: $0)) }),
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
