import CloudKit
import Foundation

/// A day in iCloud: one record per day in the private "Journal" zone, named by its date. The whole day travels as
/// one end-to-end encrypted payload, so only the person's own devices can read it, and the CloudKit schema never
/// changes when the template does.
enum DayRecord {
    static let recordType: CKRecord.RecordType = "Day"
    static let payloadKey = "payload"
    static let zoneID = CKRecordZone.ID(zoneName: "Journal", ownerName: CKCurrentUserDefaultName)
    static var zone: CKRecordZone { CKRecordZone(zoneID: zoneID) }

    struct Malformed: Error {}

    static func recordID(for day: DayKey) -> CKRecord.ID {
        CKRecord.ID(recordName: day.description, zoneID: zoneID)
    }

    static func day(of recordID: CKRecord.ID) -> DayKey? {
        recordID.zoneID == zoneID ? DayKey(string: recordID.recordName) : nil
    }

    /// A record for `state`, built on the last copy the server returned (when there is one) so CloudKit sees an
    /// update rather than a conflicting new record.
    static func record(for state: DayState, systemFields: Data?) throws -> CKRecord {
        let id = CKRecord.ID(recordName: state.day, zoneID: zoneID)
        let record = systemFields.flatMap(restore).flatMap { $0.recordID == id ? $0 : nil }
            ?? CKRecord(recordType: recordType, recordID: id)
        record.encryptedValues[payloadKey] = try encoder.encode(state)
        return record
    }

    static func state(from record: CKRecord) throws -> DayState {
        guard record.recordType == recordType, let data = record.encryptedValues[payloadKey] as? Data else { throw Malformed() }
        var state = try JSONDecoder().decode(DayState.self, from: data)
        // The record's name is the day; trust it over whatever the payload says.
        state.day = record.recordID.recordName
        return state
    }

    /// The server's bookkeeping for a record (change tag and the like) without its contents, kept per day so the
    /// next save of that day goes in as an update.
    static func systemFields(of record: CKRecord) -> Data {
        let coder = NSKeyedArchiver(requiringSecureCoding: true)
        record.encodeSystemFields(with: coder)
        coder.finishEncoding()
        return coder.encodedData
    }

    private static func restore(_ data: Data) -> CKRecord? {
        guard let coder = try? NSKeyedUnarchiver(forReadingFrom: data) else { return nil }
        coder.requiresSecureCoding = true
        defer { coder.finishDecoding() }
        return CKRecord(coder: coder)
    }

    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }()
}
