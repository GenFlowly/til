import Foundation
import SQLite3

enum SQLiteValue: Sendable {
    case text(String)
    case integer(Int64)
    case real(Double)
    case blob(Data)
    case null
}

struct SQLiteError: Error, CustomStringConvertible, Equatable {
    let code: Int32
    let message: String
    var description: String { "SQLite error \(code): \(message)" }
}

/// Minimal wrapper over the system SQLite library. Not thread-safe on its own:
/// it is only ever used from inside `SQLiteEntryStore`, an actor.
final class SQLiteDatabase {
    private var handle: OpaquePointer?
    private static let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

    init(path: String) throws {
        let flags = SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX
        let status = sqlite3_open_v2(path, &handle, flags, nil)
        guard status == SQLITE_OK else {
            let message = handle.map { String(cString: sqlite3_errmsg($0)) } ?? "cannot open \(path)"
            sqlite3_close_v2(handle)
            handle = nil
            throw SQLiteError(code: status, message: message)
        }
        sqlite3_busy_timeout(handle, 2_000)
        try execute("PRAGMA foreign_keys = ON")
        // Deleted rows are overwritten with zeros rather than left in free space, so text a person deletes is gone
        // from the file, not just from the screen.
        try execute("PRAGMA secure_delete = ON")
        if path != ":memory:" { try execute("PRAGMA journal_mode = WAL") }
    }

    /// Copies the write-ahead log into the database and empties it. The log keeps earlier versions of changed pages
    /// until then, including text that has since been edited or deleted.
    func checkpoint() throws {
        try query("PRAGMA wal_checkpoint(TRUNCATE)") { _ in }
    }

    deinit { sqlite3_close_v2(handle) }

    private func error(_ code: Int32) -> SQLiteError {
        SQLiteError(code: code, message: String(cString: sqlite3_errmsg(handle)))
    }

    func execute(_ sql: String) throws {
        let status = sqlite3_exec(handle, sql, nil, nil, nil)
        guard status == SQLITE_OK else { throw error(status) }
    }

    func run(_ sql: String, _ parameters: [SQLiteValue] = []) throws {
        try query(sql, parameters) { _ in }
    }

    func query(_ sql: String, _ parameters: [SQLiteValue] = [], row: (SQLiteRow) throws -> Void) throws {
        var statement: OpaquePointer?
        let prepared = sqlite3_prepare_v2(handle, sql, -1, &statement, nil)
        guard prepared == SQLITE_OK else { throw error(prepared) }
        defer { sqlite3_finalize(statement) }
        for (offset, value) in parameters.enumerated() {
            let index = Int32(offset + 1)
            let bound: Int32
            switch value {
            case .text(let text): bound = sqlite3_bind_text(statement, index, text, -1, SQLiteDatabase.transient)
            case .integer(let int): bound = sqlite3_bind_int64(statement, index, int)
            case .real(let double): bound = sqlite3_bind_double(statement, index, double)
            case .blob(let data):
                bound = data.withUnsafeBytes { bytes in
                    sqlite3_bind_blob(statement, index, bytes.baseAddress, Int32(bytes.count), SQLiteDatabase.transient)
                }
            case .null: bound = sqlite3_bind_null(statement, index)
            }
            guard bound == SQLITE_OK else { throw error(bound) }
        }
        while true {
            let step = sqlite3_step(statement)
            if step == SQLITE_DONE { return }
            guard step == SQLITE_ROW else { throw error(step) }
            try row(SQLiteRow(statement: statement!))
        }
    }

    /// Runs `body` inside BEGIN IMMEDIATE / COMMIT, rolling back if it throws.
    func transaction<T>(_ body: () throws -> T) throws -> T {
        try execute("BEGIN IMMEDIATE")
        do {
            let result = try body()
            try execute("COMMIT")
            return result
        } catch {
            try? execute("ROLLBACK")
            throw error
        }
    }

    var userVersion: Int {
        get throws {
            var version = 0
            try query("PRAGMA user_version") { version = Int($0.integer(0)) }
            return version
        }
    }

    func setUserVersion(_ version: Int) throws {
        try execute("PRAGMA user_version = \(version)")
    }

    var lastInsertRowID: Int64 { sqlite3_last_insert_rowid(handle) }
}

struct SQLiteRow {
    let statement: OpaquePointer

    func text(_ column: Int32) -> String {
        guard let pointer = sqlite3_column_text(statement, column) else { return "" }
        return String(cString: pointer)
    }

    func optionalText(_ column: Int32) -> String? {
        sqlite3_column_type(statement, column) == SQLITE_NULL ? nil : text(column)
    }

    func blob(_ column: Int32) -> Data {
        guard let bytes = sqlite3_column_blob(statement, column) else { return Data() }
        return Data(bytes: bytes, count: Int(sqlite3_column_bytes(statement, column)))
    }

    func optionalReal(_ column: Int32) -> Double? {
        sqlite3_column_type(statement, column) == SQLITE_NULL ? nil : sqlite3_column_double(statement, column)
    }

    func real(_ column: Int32) -> Double { sqlite3_column_double(statement, column) }

    func integer(_ column: Int32) -> Int64 { sqlite3_column_int64(statement, column) }
}
