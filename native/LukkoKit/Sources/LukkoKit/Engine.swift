import Foundation

/// アプリの中身と、それを変える操作（Web 版 App.jsx の App クラスの setState する操作の写し）。
///
/// 中身（state）は Web 版と同じ形の JSON。画面（SwiftUI）はこの state を見て描き、押されたら同じ名前の操作を呼ぶ。
/// 時計（now）と待ち（setTimeout）もここで持つ。正解表の試験では、時計を進めて待ちを動かす。
public final class Engine {
    public typealias Obj = [String: JSONValue]

    public private(set) var state: Obj
    /// いまのミリ秒（JS の Date.now()）。clock があればそれ（アプリ）、無ければ試験の時計
    public var now: Double {
        get { clock?() ?? fixedNow }
        set { fixedNow = newValue }
    }
    private var fixedNow: Double
    /// 本物の時計。入れると、待ち（setTimeout）も本物の時間で動く
    public var clock: (() -> Double)? = nil
    /// 中身が変わったとき（画面と保存に知らせる）
    public var didChange: () -> Void = {}
    /// 地元の時刻の数え方（端末のタイムゾーン）
    public var timeZone: TimeZone
    /// 番号を作る（Web 版の uid）。試験では差し替えられる
    public var makeUid: (String, Double) -> String = { p, n in Loader.uid(p, now: n) }
    /// iPhone の部品を呼ぶところ（評価の小窓など）。画面の側から差し込む
    public var onRequestReview: () -> Void = {}
    /// 手ごたえ（"light" ＝ tapLight、"heavy" ＝ stampHeavy、"tick" ＝ penTick、"success" ＝ settleSuccess）
    public var haptic: (String) -> Void = { _ in }
    /// 中身がまとめて入れ替わる前に、控えを 1 つ残す（Web 版の writeBackup('before', …)）
    public var onBackup: (String) -> Void = { _ in }
    /// iPhone のカレンダーを読む許可を聞く（Web 版の _askImportNow）
    public var onAskImport: () -> Void = {}
    /// iPhone のカレンダー（無い端末・試験では nil か、代わりのもの）
    public var phone: PhoneCalendar? = nil

    struct Timer { let id: Int; let at: Double; let fn: () -> Void }
    private var timers: [Timer] = []
    private var nextTimer = 1
    var named: [String: Int] = [:]
    /// 取り消しの「前の値」の項目（JS では値が undefined の項目も「消す」として戻すため、項目の名前を持っておく）
    public var undoPrevKeys: [String] = []
    /// 取り込みの画面を開く前にいた画面（「やめる」「閉じる」でそこへ戻す）
    var importFrom: JSONValue?

    public init(state: Obj, now: Double, timeZone: TimeZone) {
        self.state = state; self.fixedNow = now; self.timeZone = timeZone
    }

    // MARK: 中身の差し替え（JS の setState。上の段だけ混ぜる。nil は「無い」）
    public func set(_ patch: [String: JSONValue?]) {
        // 取り込みを開いた元の画面を覚えておく（閉じたらそこへ戻す）。保存しない。
        // 開いた直後は画面がまだ入っていない（月の画面にいる）ので、そのときは月
        if case .some(.some(let s)) = patch["screen"], s == "import", state["screen"] != "import" { importFrom = state["screen"] ?? "month" }
        for (k, v) in patch { if let v { state[k] = v } else { state.removeValue(forKey: k) } }
        didChange()
    }
    func core() -> AppCore { AppCore(state: state) }
    func uid(_ prefix: String) -> String { makeUid(prefix, now) }

    // MARK: 待ち（setTimeout）
    private var live: [Int: DispatchWorkItem] = [:]
    @discardableResult
    func later(_ ms: Double, _ fn: @escaping () -> Void) -> Int {
        let id = nextTimer; nextTimer += 1
        if clock != nil {
            // アプリ：本物の時間で待つ
            let item = DispatchWorkItem { [weak self] in
                guard let self, self.live.removeValue(forKey: id) != nil else { return }
                fn()
            }
            live[id] = item
            DispatchQueue.main.asyncAfter(deadline: .now() + max(0, ms) / 1000, execute: item)
            return id
        }
        timers.append(Timer(id: id, at: now + ms, fn: fn))
        return id
    }
    func cancel(_ id: Int?) {
        guard let id else { return }
        timers.removeAll { $0.id == id }
        live.removeValue(forKey: id)?.cancel()
    }
    /// 試験用：いま待っているものを、時計を進めずに、入れた順にすべて動かす（動かした先で足された待ちは残す）
    func flushTimersNow() {
        let list = timers.sorted { $0.id < $1.id }
        timers.removeAll()
        for t in list { t.fn() }
    }
    /// 時計を ms だけ進め、そのあいだに来る待ちを時刻の順に動かす
    public func advance(_ ms: Double) {
        let end = now + ms
        for _ in 0..<200 {
            timers.sort { $0.at != $1.at ? $0.at < $1.at : $0.id < $1.id }
            guard let t = timers.first, t.at <= end else { break }
            timers.removeFirst()
            if t.at > now { now = t.at }
            t.fn()
        }
        now = end
    }

    // MARK: 便利なもの
    /// 予定（オブジェクトだけ）。同じ配列のあいだは索引に取っておいたものを返す（呼ぶたびに全件を作り直さない）
    var events: [Obj] { eventIndex.objs }
    var eventIndex: EventDayIndex { EventDayIndex.of(state["events"]?.array ?? []) }
    /// id で予定を引く（全件を前から探さない）。id が文字でなければ、これまでどおり前から探す
    public func event(id: JSONValue?) -> Obj? {
        let ix = eventIndex
        if case .string(let s)? = id { return ix.indexById[s].map { ix.objs[$0] } }
        return ix.objs.first { $0["id"] == id }
    }
    var settings: Obj { state["settings"]?.object ?? [:] }
    var today: (y: Int, m: Int, d: Int) {
        let t = state["today"]?.object ?? [:]
        return (JS.int(t["y"]), JS.int(t["m"]), JS.int(t["d"]))
    }
    func num(_ v: Double) -> JSONValue { .number(v) }
    func str(_ s: String) -> JSONValue { .string(s) }
    func eventsArray(_ list: [Obj]) -> JSONValue { .array(list.map { .object($0) }) }
    /// 消した印（iCloud 同期のため）
    func goneAdd(_ ids: [JSONValue]) -> JSONValue {
        let add = ids.filter { JS.truthy($0) }.map { JSONValue.array([$0, num(now)]) }
        return .array(Array((add + (state["gone"]?.array ?? [])).prefix(800)))
    }
    /// JS の `{...o, k: v}`（v が nil なら「無い」）
    public static func with(_ o: Obj, _ patch: [String: JSONValue?]) -> Obj {
        var r = o
        for (k, v) in patch { if let v { r[k] = v } else { r.removeValue(forKey: k) } }
        return r
    }
    static let somedayLabel = ["week": "今週のどこか", "month": "今月のどこか", "next": "来月あたり", "someday": "いつか"]

    // MARK: 種類
    func visibleTypes() -> [Obj] {
        let all = (state["types"]?.array ?? []).compactMap { $0.object }
        let v = all.filter { !JS.truthy($0["hidden"]) }
        return v.isEmpty ? all : v
    }
    public func defTimes(_ key: JSONValue?) -> (start: String, end: String) {
        let t = (state["types"]?.array ?? []).compactMap { $0.object }.first { $0["key"] == key } ?? [:]
        return (JS.truthy(t["defStart"]) ? JS.string(t["defStart"]) : "10:00", JS.truthy(t["defEnd"]) ? JS.string(t["defEnd"]) : "11:00")
    }

    // MARK: 知らせのひとこと
    public func toast(_ msg: String, _ ms: Double = 2400) {
        set(["shareToast": .bool(true), "shareMsg": str(msg)])
        cancel(named["toast"])
        named["toast"] = later(ms) { [weak self] in self?.set(["shareToast": .bool(false)]) }
    }
    func showUndo(_ text: String, _ data: JSONValue) {
        cancel(named["undo"])
        set(["undo": .object(["text": str(text), "data": data, "key": num(now)])])
        named["undo"] = later(5000) { [weak self] in self?.set(["undo": .null]) }  // JS は null を入れる（undefined ではない）
    }

    // MARK: 評価の小窓（うれしい瞬間にだけ、控えめに）
    public func maybeAskReview(_ reason: String) {
        let cfg = settings
        // 2.2 から少し早めに頼む（評価が 0 件で、ストアのページを開いた人が入れるのをためらうため）。
        // 使い始めて 3 日（前は 7 日）・前に頼んでから 30 日（前は 60 日）・確定 3 回目（前は 5 回目）・開いたとき 7 日と 10 件（前は 14 日と 20 件）。
        // 実際に小窓を出すかは iOS が決める（1 年に 3 回まで）
        if !JS.truthy(cfg["firstUseAt"]) || now - JS.number(cfg["firstUseAt"]) < 3 * 86_400_000 { return }
        if JS.truthy(cfg["lastReviewAsk"]) && now - JS.number(cfg["lastReviewAsk"]) < 30 * 86_400_000 { return }
        let n = JS.truthy(cfg["confirmCount"]) ? JS.number(cfg["confirmCount"]) : 0
        // cleared：その月の点線が全部片づいた。milestone：通知やウィジェットから決まったにして、3・10・25 回目を越えた（2.3）
        let good = reason == "share" || reason == "cleared" || reason == "milestone" || (reason == "confirm" && [3, 10, 25].contains(n))
            || (reason == "open" && now - JS.number(cfg["firstUseAt"]) > 7 * 86_400_000 && events.count >= 10)
        if !good { return }
        set(["settings": .object(Self.with(settings, ["lastReviewAsk": num(now)]))])
        later(1200) { [weak self] in self?.onRequestReview() }
    }

    /// その予定の月に、まだの予定が残っていないか（点線が全部片づいた）
    func monthCleared(_ ev: Obj?) -> Bool {
        guard let ev else { return false }
        return !events.contains { $0["status"] == "mikakutei" && $0["y"] == ev["y"] && $0["m"] == ev["m"] }
    }

    /// 通知のボタン・ウィジェットから決まったにした：回数を数え、節目を越えたか、その月の点線が全部片づいたら評価を頼む
    func noteConfirmed(_ list: [Obj]) {
        guard !list.isEmpty else { return }
        let prev = JS.truthy(settings["confirmCount"]) ? JS.number(settings["confirmCount"]) : 0
        let n = prev + Double(list.count)
        set(["settings": .object(Self.with(settings, ["confirmCount": num(n)]))])
        let crossed = [3.0, 10, 25].contains { prev < $0 && $0 <= n }
        let cleared = list.contains { monthCleared($0) }
        if crossed || cleared { later(600) { [weak self] in self?.maybeAskReview(cleared ? "cleared" : "milestone") } }
    }
}
