import Foundation

/// 候補を一押しで決める（2.4）。
/// 候補をまとめて見ているとき、候補の帯から「この日に決める」。決まって、ほかのまだの候補はその場で「無くなった」になる
/// （いままでの「決まった → ほかの候補を片づけますか？ → はい」の 2 段を 1 段に）。下の帯の「元に戻す」で全部戻る。
/// 帯が消えたあとは、決まった予定の詳細の「候補に戻す」で戻せる（予定の日が過ぎるまで）
extension Engine {
    /// 候補の 1 つを決める。帯が塗りに変わる演出（morph）は「どうなった？」の小窓と同じ時刻で進める
    public func decideCandidate(_ id: JSONValue?) {
        guard let ev0 = events.first(where: { $0["id"] == id }), ev0["status"] == str("mikakutei"),
              let cid = ev0["candId"], JS.truthy(cid) else { return }
        // 元に戻すと、決めた予定も片づけた候補も、まだに戻る
        let others = events.filter { $0["candId"] == cid && $0["id"] != id && $0["status"] == str("mikakutei") }
        var prev: Obj = [JS.string(id): .object(["status": str("mikakutei")])]
        for o in others { prev[JS.string(o["id"])] = .object(["status": str("mikakutei")]) }
        let otherIds = others.map { $0["id"] ?? .null }
        set(["candFocus": nil, "morph": .object(["id": id ?? .null, "phase": str("dash")]),
             "ym": .object(["y": ev0["y"] ?? .null, "m": ev0["m"] ?? .null])])
        let morphIs = { [weak self] () -> Bool in guard let m = self?.state["morph"], JS.truthy(m) else { return false }; return m["id"] == id }
        later(150) { [weak self] in if morphIs() { self?.set(["morph": .object(["id": id ?? .null, "phase": .string("fill")])]) } }
        later(470) { [weak self] in if morphIs() { self?.set(["morph": .object(["id": id ?? .null, "phase": .string("settle")])]) } }
        later(760) { [weak self] in
            guard let self, morphIs() else { return }
            let t = self.num(self.now)
            self.set(["events": self.eventsArray(self.events.map { e in
                if e["id"] == id { return Self.with(e, ["status": self.str("kakutei"), "updatedAt": t]) }
                if otherIds.contains(e["id"] ?? .null) && e["status"] == self.str("mikakutei") {
                    return Self.with(e, ["status": self.str("nakunatta"), "updatedAt": t])
                }
                return e
            })])
            let cc = JS.truthy(self.settings["confirmCount"]) ? JS.number(self.settings["confirmCount"]) : 0
            self.set(["morph": .null, "settings": .object(Self.with(self.settings, ["confirmCount": self.num(cc + 1)]))])
            let day = JS.int(ev0["day"])
            self.showUndo(otherIds.isEmpty ? "\(day)日に決定" : "\(day)日に決定・候補\(otherIds.count)日を片づけ",
                          .object(["kind": self.str("many"), "prev": .object(prev)]))
            // その月の点線が全部片づいた：画面全体のお祝い（同じ月は 1 回だけ。画面側が決める）
            if self.monthCleared(ev0) {
                let n = self.events.filter { $0["y"] == ev0["y"] && $0["m"] == ev0["m"] && ($0["status"] == "kakutei" || $0["status"] == "jisseki") }.count
                self.set(["celebrate": .object(["y": ev0["y"] ?? .null, "m": ev0["m"] ?? .null, "decided": self.num(Double(n))])])
            }
            self.later(600) { [weak self] in guard let self else { return }; self.maybeAskReview(self.monthCleared(ev0) ? "cleared" : "confirm") }
        }
    }

    /// 「どうなった？」の小窓で候補の 1 つが決まったとき（2.4）：ほかのまだの候補を、聞かずにその場で片づける。
    /// 決めた予定と片づけた候補に同じ時刻（updatedAt）を付けるので、あとで「候補に戻す」が使える。下の帯の「元に戻す」で、時刻も含めて全部戻る
    func settleCandsNow(_ did: JSONValue?, _ ev0: Obj, _ prevDecided: Obj, _ others: [Obj]) {
        let t = num(now)
        let otherIds = others.map { $0["id"] ?? .null }
        var p0 = prevDecided
        for k in ["status", "start", "end", "want"] where p0[k] == nil { p0[k] = .null }
        var prev: Obj = [JS.string(did): .object(p0)]
        for o in others { prev[JS.string(o["id"])] = .object(["status": str("mikakutei")]) }
        set(["events": eventsArray(events.map { e in
            if e["id"] == did { return Self.with(e, ["updatedAt": t]) }
            if otherIds.contains(e["id"] ?? .null) { return Self.with(e, ["status": str("nakunatta"), "updatedAt": t]) }
            return e
        })])
        let cur = events.first { $0["id"] == did } ?? ev0
        showUndo("\(JS.int(cur["day"]))日に決定・候補\(otherIds.count)日を片づけ", .object(["kind": str("many"), "prev": .object(prev)]))
    }

    /// 決まった予定から戻せる、片づけた候補（一押しで決めたときに片づけた「無くなった」で、日が過ぎていないもの）
    func restorableCandidates(_ ev: Obj) -> [Obj] {
        guard ev["status"] == str("kakutei"), let cid = ev["candId"], JS.truthy(cid) else { return [] }
        let t = today, tn = Civil.dayNo(t.y, t.m, t.d)
        // 決まった予定の日が過ぎたら、もう戻さない（終わった予定を候補に戻しても意味がない）
        if Civil.dayNo(JS.int(ev["y"]), JS.int(ev["m"]), JS.int(ev["day"])) < tn { return [] }
        // 一押しで決めたとき、決めた予定と片づけた候補には同じ時刻（updatedAt）を付けている。
        // それで「そのとき片づけた候補」だけを見分ける（決める前に自分で無くなったにした候補は戻さない。保存の形は変えない）。
        // 決めたあとで予定を書き換えたら時刻がずれるので、そのときは戻せない（出さない）
        let at = ev["updatedAt"]
        return events.filter { $0["candId"] == cid && $0["id"] != ev["id"] && $0["status"] == str("nakunatta") && $0["updatedAt"] == at
            && Civil.dayNo(JS.int($0["y"]), JS.int($0["m"]), JS.int($0["day"])) >= tn }
    }

    /// 詳細に「候補に戻す」を出すか
    public func canRestoreCandidates(_ id: JSONValue?) -> Bool {
        guard let ev = events.first(where: { $0["id"] == id }) else { return false }
        return !restorableCandidates(ev).isEmpty
    }

    /// 決まった予定と、片づけた候補を、まだ（点線）に戻す。下の帯の「元に戻す」で、決まった形に戻せる
    public func restoreCandidates(_ id: JSONValue?) {
        guard let ev = events.first(where: { $0["id"] == id }) else { return }
        let back = restorableCandidates(ev)
        guard !back.isEmpty else { return }
        haptic("light")
        var prev: Obj = [JS.string(id): .object(["status": ev["status"] ?? .null])]
        for o in back { prev[JS.string(o["id"])] = .object(["status": o["status"] ?? .null]) }
        let ids = Set(prev.keys)
        let t = num(now)
        set(["events": eventsArray(events.map { e in
            ids.contains(JS.string(e["id"])) ? Self.with(e, ["status": str("mikakutei"), "updatedAt": t]) : e
        })])
        showUndo("候補\(back.count + 1)日を点線に戻しました", .object(["kind": str("many"), "prev": .object(prev)]))
    }
}
