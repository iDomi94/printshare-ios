import XCTest
@testable import PrintShare

/// Server 0.55.0 / app 0.9.23: why a print paused.
final class PauseReasonTests: XCTestCase {
    private func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
        try JSONDecoder().decode(type, from: Data(json.utf8))
    }

    func testStatusWithReason() throws {
        let s = try decode(PrinterStatus.self, #"""
        {"state": "paused", "kind": "paused", "layer": 84,
         "pause_reason": {"code": "tangle", "text": null, "lane": "CANVAS_2", "material": "PLA"}}
        """#)
        let r = try XCTUnwrap(s.pauseReason)
        XCTAssertEqual(r.slot, "Slot 2 · PLA")
        XCTAssertEqual(r.title(L10n(lang: .de)), "Filament verheddert")
        XCTAssertNotNil(r.hint(L10n(lang: .en)))
        // paused by hand, and servers before 0.55.0
        XCTAssertNil(try decode(PrinterStatus.self, #"{"kind": "paused", "pause_reason": null}"#).pauseReason)
        XCTAssertNil(try decode(PrinterStatus.self, #"{"kind": "paused"}"#).pauseReason)
    }

    func testUnknownCodeShowsThePrintersMessage() {
        let r = PauseReason(code: "something-new", text: "hub not clear", lane: "left")
        XCTAssertEqual(r.title(L10n(lang: .de)), "Pausiert")
        XCTAssertEqual(r.hint(L10n(lang: .de)), "hub not clear")
        XCTAssertEqual(r.slot, "left")
        XCTAssertNil(PauseReason(code: "cover").slot)
    }

    func testJobPauses() throws {
        let job = try decode(Job.self, #"""
        {"id": "j1", "kind": "prepare", "state": "started", "created": 1, "request": {"link": "x"}, "pauses": [
          {"at": 130.5, "until": 220, "layer": 84, "code": "tangle", "text": null, "lane": "CANVAS_2", "material": "PLA"},
          {"at": 300, "until": null, "layer": null, "code": null, "text": null, "lane": null, "material": null}]}
        """#)
        XCTAssertEqual(job.pauses.count, 2)
        XCTAssertEqual(job.pauses[0].reason.code, "tangle")
        XCTAssertEqual(job.pauses[0].layer, 84)
        XCTAssertNil(job.pauses[1].until)
        XCTAssertNil(job.pauses[1].reason.code)
        XCTAssertEqual(try JSONDecoder().decode(JobPause.self, from: JSONEncoder().encode(job.pauses[0])), job.pauses[0])
        let old = try decode(Job.self, #"{"id": "j2", "state": "started", "request": {"link": "x"}}"#)
        XCTAssertTrue(old.pauses.isEmpty)
    }

    func testLiveActivityState() throws {
        let s = try decode(PrintActivityAttributes.ContentState.self, #"{"s": "paused", "p": 5, "r": "tangle"}"#)
        XCTAssertEqual(s.r, "tangle")
        XCTAssertNil(try decode(PrintActivityAttributes.ContentState.self, #"{"s": "paused", "p": 5}"#).r)
    }
}
