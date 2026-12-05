import XCTest
@testable import LukkoKit

/// 期限が近い・過ぎた「まだ」と、期限をのばす（2.4）
final class DeadlineTests: XCTestCase {
    private let tz = TimeZone(identifier: "Asia/Tokyo")!

    /// 今日は 2026年12月11日（12月＝m 11）
    private func engine(_ evs: [JSONValue]) -> Engine {
        let n = JSDate.make(2026, 11, 11, 9, 0, 0, tz)
        var st = Engine.defaultState(now: n, tz: tz)
        st["events"] = .array(evs)
        return Engine(state: st, now: n, timeZone: tz)
    }
    private func ev(_ id: String, m: Int = 11, _ day: Int, ask: (Int, Int)? = nil, status: String = "mikakutei") -> JSONValue {
        var e: [String: JSONValue] = ["id": .string(id), "type": "yoji", "title": "予定", "y": 2026, "m": .number(Double(m)), "day": .number(Double(day)),
                                      "start": "10:00", "end": "11:00", "status": .string(status), "updatedAt": 1]
        if let ask { e["askBy"] = ["y": 2026, "m": .number(Double(ask.0)), "d": .number(Double(ask.1))] }
        return .object(e)
    }

    func testKinds() {
        let e = engine([
            ev("askPast", 20, ask: (11, 10)),        // 期限が昨日 → 期限切れ
            ev("askToday", 20, ask: (11, 11)),       // 期限が今日 → もうすぐ
            ev("askTomorrow", 20, ask: (11, 12)),    // 期限が明日 → もうすぐ
            ev("askLater", 20, ask: (11, 14)),       // まだ先 → なし
            ev("dayPast", 5),                        // 予定の日が過ぎた（6日前）→ 期限切れ
            ev("old", m: 9, 30),                     // 予定の日が 30日より前 → 数えない
            ev("noAsk", 20),                         // 期限なし・まだ先 → なし
            ev("done", 5, ask: (11, 1), status: "kakutei"),  // 決まった → なし
        ])
        XCTAssertEqual(e.deadline(id: "askPast"), .late)
        XCTAssertEqual(e.deadline(id: "askToday"), .soon)
        XCTAssertEqual(e.deadline(id: "askTomorrow"), .soon)
        XCTAssertNil(e.deadline(id: "askLater"))
        XCTAssertEqual(e.deadline(id: "dayPast"), .late)
        XCTAssertNil(e.deadline(id: "old"), "30日より前の予定まで期限切れに数えた")
        XCTAssertNil(e.deadline(id: "noAsk"))
        XCTAssertNil(e.deadline(id: "done"), "決まった予定を期限切れに数えた")
        let c = e.deadlineCounts()
        XCTAssertEqual(c.late, 2)
        XCTAssertEqual(c.soon, 2)
    }

    func testWindowEdge() {
        // ちょうど 30 日前は数える、31 日前は数えない（12月11日から 30 日前＝11月11日）
        let e = engine([ev("d30", m: 10, 11), ev("d31", m: 10, 10)])
        XCTAssertEqual(e.deadline(id: "d30"), .late)
        XCTAssertNil(e.deadline(id: "d31"))
    }

    func testExtendChoicesNeverPassTheDay() {
        let e = engine([ev("far", 20, ask: (11, 10)), ev("near", 13, ask: (11, 10)), ev("tomorrow", 12, ask: (11, 10)), ev("past", 5)])
        XCTAssertEqual(e.extendChoices(id: "far").map(\.days), [1, 3, 7])
        XCTAssertEqual(e.extendChoices(id: "near").map(\.days), [1], "予定の日（13日）を越えてのばせる")
        XCTAssertEqual(e.extendChoices(id: "tomorrow").map(\.days), [1])
        XCTAssertEqual(e.extendChoices(id: "past").map(\.days), [], "予定の日が過ぎたのに、のばせる")
    }

    func testExtendAndUndo() {
        let e = engine([ev("a", 20, ask: (11, 10))])
        e.extendAskBy("a", days: 3)
        let a = (e.state["events"]?.array ?? []).first?["askBy"]
        XCTAssertEqual(a, ["y": 2026, "m": 11, "d": 14])
        XCTAssertNil(e.deadline(id: "a"), "のばしたのに期限切れのまま")
        XCTAssertEqual(e.state["undo"]?["text"], "決める期限を12月14日にしました")
        e.undoLast()
        XCTAssertEqual((e.state["events"]?.array ?? []).first?["askBy"], ["y": 2026, "m": 11, "d": 10], "元に戻すで期限が戻らない")
        // 選べない日数は何もしない
        e.extendAskBy("a", days: 30)
        XCTAssertEqual((e.state["events"]?.array ?? []).first?["askBy"], ["y": 2026, "m": 11, "d": 10])
    }

    func testExtendAcrossYearEnd() {
        // 今日が 12月28日：1週間後は 2027年1月4日（予定は 1月10日）
        let n = JSDate.make(2026, 11, 28, 9, 0, 0, tz)
        var st = Engine.defaultState(now: n, tz: tz)
        st["events"] = .array([.object(["id": "a", "type": "yoji", "title": "予定", "y": 2027, "m": 0, "day": 10, "start": "10:00", "end": "11:00",
                                        "status": "mikakutei", "askBy": ["y": 2026, "m": 11, "d": 27], "updatedAt": 1])])
        let e = Engine(state: st, now: n, timeZone: tz)
        XCTAssertEqual(e.deadline(id: "a"), .late)
        XCTAssertEqual(e.extendChoices(id: "a").map(\.days), [1, 3, 7])
        e.extendAskBy("a", days: 7)
        XCTAssertEqual((e.state["events"]?.array ?? []).first?["askBy"], ["y": 2027, "m": 0, "d": 4], "年をまたぐと日付がずれる")
        XCTAssertNil(e.deadline(id: "a"))
    }

    func testLookupsFollowChanges() {
        // id で引く・期限・運べる予定は、予定が同じあいだ取っておく。変えたら新しい中身になる
        let e = engine([ev("a", 20, ask: (11, 10)), ev("b", 21)])
        XCTAssertEqual(e.event(id: "b")?["day"], 21)
        XCTAssertEqual(e.deadlineMap(), ["a": .late])
        XCTAssertEqual(e.movableIdSet(), ["a", "b"])
        e.updateEvent("b", ["day": 22, "status": "nakunatta"])
        XCTAssertEqual(e.event(id: "b")?["day"], 22, "変えたあとも古い予定を返す")
        XCTAssertEqual(e.movableIdSet(), ["a"], "無くなった予定を運べるまま")
        e.extendAskBy("a", days: 3)
        XCTAssertEqual(e.deadlineMap(), [:], "期限をのばしたのに期限切れのまま")
        XCTAssertNil(e.event(id: "zz"))
    }

    func testDeadlineMapMatches() {
        let e = engine([ev("late", 20, ask: (11, 10)), ev("soon", 20, ask: (11, 12)), ev("none", 20)])
        XCTAssertEqual(e.deadlineMap(), ["late": .late, "soon": .soon])
    }
}
