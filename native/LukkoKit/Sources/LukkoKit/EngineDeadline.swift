import Foundation

/// 期限が近い・過ぎた「まだ」（2.4）。
/// - 期限切れ：決める期限が昨日より前、または予定の日が過ぎてもまだ点線のまま（過ぎてから 30 日まで。古いものは数えない）
/// - もうすぐ：決める期限が今日か明日
/// 月の帯の札・月の画面の上の札・一覧の「期限をのばす」に使う（「決まった」「無くなった」は一覧にもともとある）
extension Engine {
    public enum Deadline: Equatable { case late, soon }
    public struct ExtendChoice: Hashable { public let label: String; public let days: Int }

    /// 予定の日が過ぎた「まだ」を期限切れに数える日数
    static let lateWindowDays = 30

    public func deadline(_ ev: Obj) -> Deadline? {
        guard ev["status"] == str("mikakutei") else { return nil }
        let t = today, tn = Civil.dayNo(t.y, t.m, t.d)
        let end = AppCore.evTo(ev)
        if end < tn { return tn - end <= Self.lateWindowDays ? .late : nil }
        guard let a = AskBy.date(ev) else { return nil }
        let an = Civil.dayNo(a.y, a.m, a.d)
        if an < tn { return .late }
        return an - tn <= 1 ? .soon : nil
    }

    /// 画面から：予定の id で
    public func deadline(id: JSONValue?) -> Deadline? { events.first { $0["id"] == id }.flatMap { deadline($0) } }
    public func extendChoices(id: JSONValue?) -> [ExtendChoice] { events.first { $0["id"] == id }.map { extendChoices($0) } ?? [] }

    /// 期限が近い・過ぎた予定を id ごとに（月の画面で、帯ごとに予定を探さないように 1 回でまとめて）
    public func deadlineMap() -> [String: Deadline] {
        var m: [String: Deadline] = [:]
        for e in events { if let d = deadline(e) { m[JS.string(e["id"])] = d } }
        return m
    }

    /// 全体の数（いま見ている月だけでなく）
    public func deadlineCounts() -> (late: Int, soon: Int) {
        var late = 0, soon = 0
        for e in events {
            switch deadline(e) {
            case .late: late += 1
            case .soon: soon += 1
            case nil: break
            }
        }
        return (late, soon)
    }

    /// 「期限をのばす」の選び方：今日から 1・3・7 日後のうち、予定の日（はじまりの日）を越えないもの。予定の日が過ぎていたら無し
    public func extendChoices(_ ev: Obj) -> [ExtendChoice] {
        guard ev["status"] == str("mikakutei") else { return [] }
        let t = today, tn = Civil.dayNo(t.y, t.m, t.d)
        let start = Civil.dayNo(JS.int(ev["y"]), JS.int(ev["m"]), JS.int(ev["day"]))
        return [ExtendChoice(label: "明日", days: 1), ExtendChoice(label: "3日後", days: 3), ExtendChoice(label: "1週間後", days: 7)].filter { tn + $0.days <= start }
    }

    /// 決める期限を、今日から days 日後にする（元に戻せる）
    public func extendAskBy(_ id: JSONValue?, days: Int) {
        guard let ev = events.first(where: { $0["id"] == id }), extendChoices(ev).contains(where: { $0.days == days }) else { return }
        haptic("light")
        let t = today
        let d = Civil.fromDayNo(Civil.dayNo(t.y, t.m, t.d) + days)
        var prev: Obj = [:]
        if let a = ev["askBy"] { prev["askBy"] = a }
        undoPrevKeys = ["askBy"]
        updateEvent(id, ["askBy": AskBy.object(d)])
        showUndo("決める期限を\(d.m + 1)月\(d.d)日にしました", .object(["kind": str("status"), "id": id ?? .null, "prev": .object(prev)]))
    }
}
