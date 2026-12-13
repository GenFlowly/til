import Foundation

/// What iCloud sync reads and writes: each answer with the time it last changed, cleared answers (a time, never the
/// text), and the server's bookkeeping for each day.
extension SQLiteEntryStore: SyncStore {
    func syncState(for day: DayKey) throws -> DayState {
        let key = day.description
        var state = DayState(day: key)
        try db.query("SELECT field, value, updated_at FROM fields WHERE day_key = ?", [.text(key)]) { row in
            state.values[row.text(0)] = row.text(1)
            state.stamps[row.text(0)] = row.real(2)
        }
        try db.query("SELECT field, cleared_at FROM cleared_fields WHERE day_key = ?", [.text(key)]) { row in
            if state.values[row.text(0)] == nil { state.stamps[row.text(0)] = row.real(1) }
        }
        try db.query("SELECT promise_check, promise_check_at, completed_at FROM days WHERE day_key = ?", [.text(key)]) { row in
            if let check = row.optionalText(0) { state.values[DayState.promiseCheckKey] = check }
            if let stamp = row.optionalReal(1) { state.stamps[DayState.promiseCheckKey] = stamp }
            state.completedAt = row.optionalReal(2)
        }
        return state
    }

    func apply(_ state: DayState) throws {
        guard let day = DayKey(string: state.day) else { return }
        let key = day.description
        try db.transaction {
            var createdAt: [String: Double] = [:]
            try db.query("SELECT field, created_at FROM fields WHERE day_key = ?", [.text(key)]) { createdAt[$0.text(0)] = $0.real(1) }
            try db.run("DELETE FROM fields WHERE day_key = ?", [.text(key)])
            try db.run("DELETE FROM cleared_fields WHERE day_key = ?", [.text(key)])
            var values: [EntryField: String] = [:]
            for name in Set(state.stamps.keys).union(state.values.keys) where name != DayState.promiseCheckKey {
                guard let field = EntryField(rawValue: name) else { continue }
                let stamp = state.stamps[name] ?? 0
                let text = DayEntry.trimmed(state.values[name] ?? "")
                if text.isEmpty {
                    try db.run("INSERT INTO cleared_fields (day_key, field, cleared_at) VALUES (?, ?, ?)",
                               [.text(key), .text(name), .real(stamp)])
                } else {
                    values[field] = text
                    try db.run("INSERT INTO fields (day_key, field, value, created_at, updated_at) VALUES (?, ?, ?, ?, ?)",
                               [.text(key), .text(name), .text(text), .real(createdAt[name] ?? stamp), .real(stamp)])
                }
            }
            guard let latest = state.stamps.values.max() else {
                try db.run("DELETE FROM days WHERE day_key = ?", [.text(key)])
                return
            }
            let check = state.values[DayState.promiseCheckKey].flatMap(PromiseCheck.init(rawValue:))
            // Completed on another device without saying when (or only just, by this merge): it completed now.
            let isComplete = DayEntry(day: day, values: values, promiseCheck: check).isComplete
            let completedAt = state.completedAt ?? (isComplete ? latest : nil)
            try db.run("""
                INSERT INTO days (day_key, completed_at, updated_at, promise_check, promise_check_at) VALUES (?, ?, ?, ?, ?)
                ON CONFLICT(day_key) DO UPDATE SET completed_at = excluded.completed_at, updated_at = excluded.updated_at,
                    promise_check = excluded.promise_check, promise_check_at = excluded.promise_check_at
                """, [.text(key), completedAt.map(SQLiteValue.real) ?? .null, .real(latest),
                      check.map { .text($0.rawValue) } ?? .null, state.stamps[DayState.promiseCheckKey].map(SQLiteValue.real) ?? .null])
        }
        try? db.checkpoint()
    }

    func markPending(_ days: [DayKey], at date: Date) throws {
        try db.transaction {
            for day in days {
                try db.run("""
                    INSERT INTO pending_days (day_key, revision, changed_at) VALUES (?, 1, ?)
                    ON CONFLICT(day_key) DO UPDATE SET revision = revision + 1, changed_at = excluded.changed_at
                    """, [.text(day.description), .real(date.timeIntervalSince1970)])
            }
        }
    }

    func syncedDays() throws -> [DayKey] {
        var days: [DayKey] = []
        try db.query("SELECT day_key FROM days UNION SELECT day_key FROM fields UNION SELECT day_key FROM cleared_fields ORDER BY 1") { row in
            if let day = DayKey(string: row.text(0)) { days.append(day) }
        }
        return days
    }

    func deleteAll() throws {
        try db.transaction {
            for table in ["fields", "cleared_fields", "days", "pending_days", "cloud_records"] {
                try db.run("DELETE FROM \(table)")
            }
        }
        // Secure delete zeroed the rows; folding the log in removes its older copies of them too.
        try db.checkpoint()
    }

    // MARK: iCloud bookkeeping

    func systemFields(for day: DayKey) throws -> Data? {
        var data: Data?
        try db.query("SELECT system_fields FROM cloud_records WHERE day_key = ?", [.text(day.description)]) { data = $0.blob(0) }
        return data
    }

    func setSystemFields(_ data: Data?, for day: DayKey) throws {
        if let data {
            try db.run("INSERT OR REPLACE INTO cloud_records (day_key, system_fields) VALUES (?, ?)", [.text(day.description), .blob(data)])
        } else {
            try db.run("DELETE FROM cloud_records WHERE day_key = ?", [.text(day.description)])
        }
    }

    func clearSystemFields() throws {
        try db.run("DELETE FROM cloud_records")
    }

    func syncValue(_ key: String) throws -> Data? {
        var data: Data?
        try db.query("SELECT value FROM sync_values WHERE key = ?", [.text(key)]) { data = $0.blob(0) }
        return data
    }

    func setSyncValue(_ data: Data?, for key: String) throws {
        if let data {
            try db.run("INSERT OR REPLACE INTO sync_values (key, value) VALUES (?, ?)", [.text(key), .blob(data)])
        } else {
            try db.run("DELETE FROM sync_values WHERE key = ?", [.text(key)])
        }
    }
}
