import XCTest
@testable import LukkoKit

/// 候補を一押しで決める・候補に戻す（2.4）
final class DecideCandTests: XCTestCase {
    private let tz = TimeZone(identifier: "Asia/Tokyo")!

    /// 今日は 2026年12月11日。飲み会の候補 12・13・14日（k1）と、別の予定
    private func engine(today d: Int = 11) -> Engine {
        let n = JSDate.make(2026, 11, d, 9, 0, 0, tz)
        var st = Engine.defaultState(now: n, tz: tz)
        func ev(_ id: String, _ day: Int, cand: String?, status: String = "mikakutei") -> JSONValue {
            var e: [String: JSONValue] = ["id": .string(id), "type": "asobi", "title": "飲み会", "y": 2026, "m": 11, "day": .number(Double(day)),
                                          "start": "19:00", "end": "21:00", "status": .string(status), "updatedAt": 1]
            if let cand { e["candId"] = .string(cand) }
            return .object(e)
        }
        st["events"] = .array([ev("a", 12, cand: "k1"), ev("b", 13, cand: "k1"), ev("c", 14, cand: "k1"),
                               ev("x", 20, cand: "k2"), ev("y", 21, cand: nil)])
        st["candFocus"] = "k1"
        return Engine(state: st, now: n, timeZone: tz)
    }
    private func status(_ e: Engine, _ id: String) -> String {
        JS.string((e.state["events"]?.array ?? []).first { $0["id"] == .string(id) }?["status"])
    }

    func testDecideClearsOthersInOneStep() {
        let e = engine()
        e.decideCandidate("b")
        XCTAssertEqual(e.state["morph"]?["phase"], "dash", "帯が塗りに変わる演出が始まらない")
        XCTAssertNil(e.state["candFocus"].flatMap { JS.truthy($0) ? $0 : nil }, "まとめ表示が残る")
        e.advance(800)
        XCTAssertEqual(status(e, "b"), "kakutei")
        XCTAssertEqual(status(e, "a"), "nakunatta", "ほかの候補が片づかない")
        XCTAssertEqual(status(e, "c"), "nakunatta")
        XCTAssertEqual(status(e, "x"), "mikakutei", "別の候補まで片づけた")
        XCTAssertEqual(status(e, "y"), "mikakutei")
        XCTAssertFalse(JS.truthy(e.state["candAsk"]), "いままでの「ほかを片づけますか？」が出る")
        XCTAssertEqual(e.state["undo"]?["text"], "13日に決定・候補2日を片づけ")
        XCTAssertEqual(JS.number(e.settings["confirmCount"]), 1)
    }

    func testUndoBringsAllBack() {
        let e = engine()
        e.decideCandidate("b")
        e.advance(800)
        e.undoLast()
        for id in ["a", "b", "c"] { XCTAssertEqual(status(e, id), "mikakutei", "元に戻すで \(id) が点線に戻らない") }
    }

    func testOnlyCandidates() {
        let e = engine()
        e.decideCandidate("y")   // 候補でない
        e.advance(800)
        XCTAssertEqual(status(e, "y"), "mikakutei")
        XCTAssertNil(e.state["morph"].flatMap { JS.truthy($0) ? $0 : nil })
    }

    func testRestoreFromDetail() {
        let e = engine()
        e.decideCandidate("b")
        e.advance(800)
        e.set(["undo": nil])
        XCTAssertTrue(e.canRestoreCandidates("b"))
        XCTAssertFalse(e.canRestoreCandidates("a"), "片づけた側に「候補に戻す」が出る")
        e.set(["detailId": "b"])
        XCTAssertTrue(e.detailView().restoreCand)
        e.restoreCandidates("b")
        for id in ["a", "b", "c"] { XCTAssertEqual(status(e, id), "mikakutei", "候補に戻すで \(id) が点線に戻らない") }
        XCTAssertEqual(e.state["undo"]?["text"], "候補3日を点線に戻しました")
        // 元に戻すと、決まった形に戻る
        e.undoLast()
        XCTAssertEqual(status(e, "b"), "kakutei")
        XCTAssertEqual(status(e, "a"), "nakunatta")
    }

    func testRestoreSkipsPastDaysAndEndsAfterTheDay() {
        // 13日に決めたあと、今日が 13日：12日の候補は過ぎているので戻さない
        let e = engine()
        e.decideCandidate("b")
        e.advance(800)
        var st = e.state
        let n13 = JSDate.make(2026, 11, 13, 9, 0, 0, tz)
        st["undo"] = nil
        st["today"] = ["y": 2026, "m": 11, "d": 13]   // 今日の日付は state の today から読む
        let e13 = Engine(state: st, now: n13, timeZone: tz)
        e13.restoreCandidates("b")
        XCTAssertEqual(status(e13, "a"), "nakunatta", "日が過ぎた候補まで戻した")
        XCTAssertEqual(status(e13, "c"), "mikakutei")
        XCTAssertEqual(status(e13, "b"), "mikakutei")
        // 決まった日（13日）が過ぎたら、もう出さない
        let n14 = JSDate.make(2026, 11, 14, 9, 0, 0, tz)
        st["today"] = ["y": 2026, "m": 11, "d": 14]
        let e14 = Engine(state: st, now: n14, timeZone: tz)
        XCTAssertFalse(e14.canRestoreCandidates("b"))
    }

    func testRestoreOnlyWhatOneTapCleared() {
        // 決める前に、14日の候補（c）を自分で無くなったにしていた：候補に戻すで c は戻さない
        let e = engine()
        var list = (e.state["events"]?.array ?? []).compactMap { $0.object }
        for i in list.indices where list[i]["id"] == "c" { list[i]["status"] = "nakunatta"; list[i]["updatedAt"] = 5 }
        e.set(["events": .array(list.map { .object($0) })])
        e.decideCandidate("b")
        e.advance(800)
        XCTAssertEqual(e.state["undo"]?["text"], "13日に決定・候補1日を片づけ")
        e.restoreCandidates("b")
        XCTAssertEqual(status(e, "a"), "mikakutei")
        XCTAssertEqual(status(e, "b"), "mikakutei")
        XCTAssertEqual(status(e, "c"), "nakunatta", "自分で無くなったにした候補まで戻した")
    }

    func testDialogDecidesInOneStep() {
        // 「どうなった？」の小窓から 13日（b）を決める：聞かずに、ほかの候補もその場で片づく
        let e = engine()
        e.set(["candFocus": nil])
        let b = (e.state["events"]?.array ?? []).compactMap { $0.object }.first { $0["id"] == "b" }!
        e.openDialog(b, "confirm", nil)
        e.dlgPrimary(settleCands: true)
        e.advance(800)
        XCTAssertEqual(status(e, "b"), "kakutei")
        XCTAssertEqual(status(e, "a"), "nakunatta", "ほかの候補が片づかない")
        XCTAssertEqual(status(e, "c"), "nakunatta")
        XCTAssertEqual(status(e, "x"), "mikakutei", "別の候補まで片づけた")
        XCTAssertFalse(JS.truthy(e.state["candAsk"]), "「ほかの候補を片づけますか？」が出る")
        XCTAssertEqual(e.state["undo"]?["text"], "13日に決定・候補2日を片づけ")
        // 一押しと同じく、あとから「候補に戻す」が使える
        XCTAssertTrue(e.canRestoreCandidates("b"))
        // 元に戻すと、全部点線に戻る
        e.undoLast()
        for id in ["a", "b", "c"] { XCTAssertEqual(status(e, id), "mikakutei", "元に戻すで \(id) が点線に戻らない") }
    }

    func testDialogDefaultStillAsks() {
        // 既定（Web 版と同じ）は、いままでどおり聞く
        let e = engine()
        let b = (e.state["events"]?.array ?? []).compactMap { $0.object }.first { $0["id"] == "b" }!
        e.openDialog(b, "confirm", nil)
        e.dlgPrimary()
        e.advance(800)
        XCTAssertTrue(JS.truthy(e.state["candAsk"]))
        XCTAssertEqual(status(e, "a"), "mikakutei")
    }

    func testNoRestoreAfterEditingTheDecidedEvent() {
        // 決めたあとで予定を書き換えた（時刻がずれた）：候補に戻すは出さない
        let e = engine()
        e.decideCandidate("b")
        e.advance(800)
        e.advance(1000)
        e.updateEvent("b", ["memo": "店を予約した"])
        XCTAssertFalse(e.canRestoreCandidates("b"))
    }
}
