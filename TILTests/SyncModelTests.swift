import CloudKit
import Foundation
import Testing
@testable import TIL

@Suite("Merging a day from two devices")
struct DayStateMergeTests {
    private func state(_ values: [String: String], _ stamps: [String: Double], completedAt: Double? = nil) -> DayState {
        DayState(day: "2026-12-11", values: values, stamps: stamps, completedAt: completedAt)
    }

    @Test func eachAnswerKeepsItsLatestVersion() {
        // Phone A rewrote the outcome later; phone B added what helped later. Neither loses its edit.
        let phoneA = state(["outcome": "Shipped the fix today", "helped": "Pairing"], ["outcome": 300, "helped": 100])
        let phoneB = state(["outcome": "Shipped the fix", "helped": "Pairing with Mia"], ["outcome": 100, "helped": 200])
        let merged = phoneA.merged(with: phoneB)
        #expect(merged.values == ["outcome": "Shipped the fix today", "helped": "Pairing with Mia"])
        #expect(merged.stamps == ["outcome": 300, "helped": 200])
    }

    @Test func aLaterClearRemovesTheAnswerAndALaterSetBringsItBack() {
        let written = state(["prevented": "Estimated 2h, took 6"], ["prevented": 100])
        let cleared = state([:], ["prevented": 200])
        #expect(written.merged(with: cleared).values["prevented"] == nil)
        #expect(written.merged(with: cleared).stamps["prevented"] == 200, "the clearing itself is remembered")
        let rewritten = state(["prevented": "Took 3h"], ["prevented": 300])
        #expect(cleared.merged(with: rewritten).values["prevented"] == "Took 3h")
    }

    @Test func bothDevicesSettleOnTheSameDay() {
        let a = state(["outcome": "a", "cause": "planning", "promise_check": "yes"], ["outcome": 100, "cause": 100, "promise_check": 50])
        let b = state(["outcome": "b", "action": "x"], ["outcome": 100, "cause": 100, "action": 90, "promise_check": 60])
        #expect(a.merged(with: b) == b.merged(with: a))
        // Same instant: the text that sorts later wins; a set answer beats a clear.
        #expect(a.merged(with: b).values["outcome"] == "b")
        #expect(a.merged(with: b).values["cause"] == "planning")
        #expect(a.merged(with: b).values["promise_check"] == nil, "cleared later on b")
    }

    @Test func completionKeepsTheEarliestTimeAndMergingTwiceChangesNothing() {
        let a = state(["outcome": "a"], ["outcome": 1], completedAt: 500)
        let b = state(["outcome": "a"], ["outcome": 1], completedAt: 400)
        #expect(a.merged(with: b).completedAt == 400)
        #expect(a.merged(with: state([:], [:])).completedAt == 500)
        let merged = a.merged(with: b)
        #expect(merged.merged(with: b) == merged)
        #expect(merged.merged(with: merged) == merged)
    }
}

@Suite("A day as an iCloud record")
struct DayRecordTests {
    private let state = DayState(day: "2026-12-11", values: ["outcome": "Shipped the sync retry fix", "cause": "planning"],
                                 stamps: ["outcome": 100, "cause": 120, "helped": 90], completedAt: nil)

    @Test func roundTripsThroughAnEncryptedPayload() throws {
        let record = try DayRecord.record(for: state, systemFields: nil)
        #expect(record.recordType == "Day")
        #expect(record.recordID.recordName == "2026-12-11")
        #expect(record.recordID.zoneID.zoneName == "Journal")
        #expect(record[DayRecord.payloadKey] == nil, "nothing readable outside the encrypted values")
        #expect(record.encryptedValues[DayRecord.payloadKey] is Data)
        #expect(try DayRecord.state(from: record) == state)
    }

    @Test func reusesTheServersCopyOfItsOwnDayOnly() throws {
        let saved = try DayRecord.record(for: state, systemFields: nil)
        let fields = DayRecord.systemFields(of: saved)
        let again = try DayRecord.record(for: state, systemFields: fields)
        #expect(again.recordID == saved.recordID)
        var other = state
        other.day = "2026-12-10"
        #expect(try DayRecord.record(for: other, systemFields: fields).recordID.recordName == "2026-12-10",
                "another day's bookkeeping is ignored")
    }

    @Test func onlyDaysInTheJournalZoneAreRecognised() {
        #expect(DayRecord.day(of: DayRecord.recordID(for: Fixtures.today)) == Fixtures.today)
        #expect(DayRecord.day(of: CKRecord.ID(recordName: "2026-12-11")) == nil, "default zone")
        #expect(DayRecord.day(of: CKRecord.ID(recordName: "not-a-day", zoneID: DayRecord.zoneID)) == nil)
    }

    @Test func aRecordWithoutAPayloadIsRejected() {
        let empty = CKRecord(recordType: DayRecord.recordType, recordID: DayRecord.recordID(for: Fixtures.today))
        #expect(throws: DayRecord.Malformed.self) { try DayRecord.state(from: empty) }
    }
}
