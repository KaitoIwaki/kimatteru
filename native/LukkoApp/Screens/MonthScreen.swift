import SwiftUI
import LukkoKit

/// 月表示（Web 版の MONTH）。見出し・細い段・曜日・月のマス（横に払って月を送る）。
/// 週表示（月｜週の「週」）のときは、マスの代わりに週の帯（WeekStripView）
struct MonthScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.ink) private var ink

    var body: some View {
        let h = model.engine.monthHead()
        NavigationStack {
            VStack(spacing: 0) {
                MonthSubBar(h: h)
                if let f = model.engine.candFocus() { CandFocusBar(focus: f) }
                if h.calView == "week" {
                    WeekStripView()
                } else {
                    WeekdayHeader(h: h)
                    // 設定の「月を縦にスクロール」：週を縦につなげて、動かした分だけずらす
                    if JS.truthy(model.state["settings"]?["monthVertical"]) { MonthScroller() } else { MonthPager() }
                }
            }
            .background(ink("bg"))
            // シフト入力のパレットか、給料バー（下に浮かせる。マスの最終週が隠れないよう、そのぶん上に詰める）
            .safeAreaInset(edge: .bottom, spacing: 0) { MonthBottomBar() }
            // 予定がまだ 0 件のときの案内（浮かせて出す）
            .overlay(alignment: .top) { HintFirstRun() }
            .toolbar { MonthToolbar(h: h) }
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(isPresented: dayShown) { DayScreen() }
            .navigationDestination(isPresented: Binding(get: { model.state["screen"] == "notices" },
                                                        set: { on in if !on && model.state["screen"] == "notices" { model.act { $0.set(["screen": "month", "noticeOpen": .null]) } } })) { NoticesScreen() }
            // 一覧（その上に詳細・新しい予定が重なっているあいだも残す）
            .navigationDestination(isPresented: Binding(get: { model.state["screen"] == "list" || (["detail", "new"].contains(model.state["screen"]?.string ?? "") && model.state["returnTo"] == "list") },
                                                        set: { on in if !on && model.state["screen"] == "list" { model.act { $0.set(["screen": "month"]) } } })) { ListScreen() }
            .navigationDestination(isPresented: Binding(get: { model.state["screen"] == "detail" && !["day", "list"].contains(model.state["returnTo"]?.string ?? "") },
                                                        set: { on in if !on && model.state["screen"] == "detail" { model.act { $0.detailBack() } } })) { DetailScreen() }
            // 年月えらび（月名を押す）
            .sheet(isPresented: Binding(get: { JS.truthy(model.state["ymSheet"]) },
                                        set: { on in if !on && JS.truthy(model.state["ymSheet"]) { model.act { $0.ymSheetClose() } } })) {
                YMSheet().environment(\.ink, ink)
            }
        }
    }

    /// 日の画面（screen が "day" のとき）。戻ると、来たところ（月か空き状況）へ
    private var dayShown: Binding<Bool> {
        // 日の画面の上に、予定の画面（新しい予定・詳細）が重なっているあいだも、日の画面は残す
        Binding(get: { JS.truthy(model.state["dayNum"]) && (model.state["screen"] == "day" || model.state["returnTo"] == "day") }, set: { on in
            if !on && model.state["screen"] == "day" {
                let back: JSONValue = model.state["dayFrom"] == "free" ? .string("free") : .string("month")
                model.act { $0.set(["screen": back, "dayNum": .null]) }
            }
        })
    }
}

/// 見出し：‹ 10月 2026 ›・今日・探す・一覧・お知らせ。週表示のときは ‹ › が 7 日ずつ
struct MonthToolbar: ToolbarContent {
    let h: MonthHead
    @Environment(AppModel.self) private var model
    @Environment(\.ink) private var ink

    var body: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            HStack(spacing: 2) {
                Button { model.act { $0.headPrev() } } label: { Image(systemName: "chevron.left").frame(width: 28, height: 38) }
                    .accessibilityLabel(h.calView == "week" ? "前の週" : "前の月")
                Button { model.act { $0.tapMonthHead() } } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 7) {
                        Text("\(h.monthLabel)月").font(.system(size: 26, weight: .light)).tracking(-0.5).foregroundStyle(ink("ink"))
                        Text(h.year).font(.system(size: 14, weight: .medium)).foregroundStyle(ink("ink-mut"))
                    }
                    .lineLimit(1)
                }
                .accessibilityLabel("年と月をえらぶ")
                .accessibilityValue("\(h.year)年\(h.monthLabel)月")
                Button { model.act { $0.headNext() } } label: { Image(systemName: "chevron.right").frame(width: 28, height: 38) }
                    .accessibilityLabel(h.calView == "week" ? "次の週" : "次の月")
            }
            .fixedSize()
        }
        ToolbarItemGroup(placement: .topBarTrailing) {
            if h.todayBtnShown {
                Button("今日") { model.act { $0.headToday() } }
            }
            Button { model.act { e in e.haptic("light"); e.set(["screen": "list", "listTab": "search", "returnTo": "month"]) } } label: { Image(systemName: "magnifyingglass") }
                .accessibilityLabel("予定を探す")
            Button { model.act { e in e.haptic("light"); e.set(["screen": "list", "listTab": "upcoming", "returnTo": "month"]) } } label: { Image(systemName: "list.bullet") }
                .accessibilityLabel("これからの予定の一覧")
            Button { model.act { e in e.haptic("light"); e.set(["screen": "notices"]) } } label: {
                Image(systemName: "bell")
                    .overlay(alignment: .topTrailing) {
                        if h.bellCount > 0 {
                            Text(h.bellBadge).font(.system(size: 10, weight: .bold)).monospacedDigit().foregroundStyle(.white)
                                .padding(.horizontal, 4).frame(minWidth: 16, minHeight: 16)
                                .background(Color(red: 0x1D / 255, green: 0x9E / 255, blue: 0x75 / 255), in: Capsule())
                                .overlay(Capsule().strokeBorder(ink("bg"), lineWidth: 1.5))
                                .offset(x: 8, y: -6)
                        }
                    }
            }
            .accessibilityLabel("お知らせ")
        }
    }
}

/// 見出しの下の細い段：月｜週・まだ N・日にち未定・シフト入力・給料
struct MonthSubBar: View {
    let h: MonthHead
    @Environment(AppModel.self) private var model
    @Environment(\.ink) private var ink

    var body: some View {
        HStack(spacing: 8) {
            Picker("表示", selection: Binding(get: { h.calView }, set: { k in model.act { $0.setCalView(k) } })) {
                Text("月").tag("month")
                Text("週").tag("week")
            }
            .pickerStyle(.segmented)
            .frame(width: 84)
            .accessibilityIdentifier("month.viewSeg")
            if h.undecidedCount > 0 {
                Button { model.act { e in e.haptic("light"); e.set(["screen": "list", "listTab": "undecided", "returnTo": "month"]) } } label: {
                    HStack(spacing: 5) { Text("まだ \(h.undecidedCount)"); Text("›").foregroundStyle(ink("ink-faint")) }
                        .font(.system(size: 12)).foregroundStyle(ink("ink-soft"))
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .overlay(Capsule().strokeBorder(ink("ink-faint"), style: StrokeStyle(lineWidth: 1.3, dash: [3, 2])))
                        .fixedSize()
                        // 見た目はそのまま、押せる所だけ上下に広げる（期限の札と同じ。44pt 近く）
                        .padding(.vertical, 9).contentShape(Rectangle()).padding(.vertical, -9)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("まだ \(h.undecidedCount)件")
                .accessibilityHint("まだの予定の一覧を開きます")
            }
            // 期限が近い・過ぎた「まだ」（2.4。全体の数。0 件なら出さない。期限切れを先に出す）
            let dl: (late: Int, soon: Int) = { _ = model.state["events"]; return model.engine.deadlineCounts() }()
            if dl.late > 0 || dl.soon > 0 {
                let late = dl.late > 0
                let tone = late ? DeadlineTone.late : DeadlineTone.soon
                let text = DeadlineTone.text(late: late, dark: ink.dark)
                Button { model.act { e in e.haptic("light"); e.set(["screen": "list", "listTab": "undecided", "returnTo": "month"]) } } label: {
                    HStack(spacing: 4) {
                        Image(systemName: late ? "exclamationmark.circle.fill" : "hourglass.circle.fill")
                        Text(late ? "期限切れ \(dl.late)" : "もうすぐ \(dl.soon)")
                    }
                    .font(.system(size: 12, weight: .semibold)).foregroundStyle(text)
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(tone.opacity(0.1), in: Capsule())
                    .overlay(Capsule().strokeBorder(tone.opacity(0.45)))
                    .fixedSize()
                    // U-7：見た目はそのまま、押せる所だけ上下に広げる（44pt 近く）
                    .padding(.vertical, 9).contentShape(Rectangle()).padding(.vertical, -9)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(late ? "決める期限切れ \(dl.late)件" : "決める期限がもうすぐ \(dl.soon)件")
                .accessibilityHint("まだの予定の一覧を開きます")
                .accessibilityIdentifier("month.deadline")
            }
            if h.shelfCount > 0 {
                Button { model.act { e in e.haptic("light"); e.set(["screen": "list", "listTab": "undecided", "returnTo": "month"]) } } label: {
                    Text(h.shelfLabel).font(.system(size: 12)).foregroundStyle(ink("ink-soft")).lineLimit(1).truncationMode(.tail)
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(ink("bg2"), in: Capsule())
                }
                .buttonStyle(.plain)
                // 狭いときは、この札だけ詰める（…で切る）
                .layoutPriority(-1)
            }
            Spacer(minLength: 0)
            if h.stampChipShown {
                let on = JS.truthy(model.state["stamp"])
                Button { model.act { $0.toggleStamp() } } label: {
                    Text("シフト入力").font(.system(size: 12))
                        .foregroundStyle(on ? ink("card") : ink("ink-soft"))
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(on ? ink("ink") : .clear, in: Capsule())
                        .overlay(Capsule().strokeBorder(on ? .clear : ink("line")))
                        .fixedSize()
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("month.stampChip")
            }
            if h.wageToggleShown {
                // 給料のスイッチ（Web 版と同じ小さめの 44×26。段に全部が収まるように）
                let on = JS.truthy(model.state["wageOn"])
                Button { model.act { $0.toggleWage() } } label: {
                    HStack(spacing: 7) {
                        Text("給料").font(.system(size: 12)).foregroundStyle(on ? ink("ink") : ink("ink-mut"))
                        Capsule().fill(on ? Color(red: 0x7F / 255, green: 0xAE / 255, blue: 0x85 / 255) : ink("line"))
                            .frame(width: 44, height: 26)
                            .overlay(alignment: .leading) {
                                Circle().fill(ink("card")).frame(width: 22, height: 22)
                                    .shadow(color: .black.opacity(0.25), radius: 1, y: 1)
                                    .offset(x: on ? 20 : 2)
                            }
                            .animation(.timingCurve(0.2, 0.9, 0.2, 1, duration: 0.28), value: on)
                    }
                    .fixedSize()
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("給料")
                .accessibilityValue(on ? "オン" : "オフ")
                .accessibilityAddTraits(.isButton)
                .accessibilityIdentifier("month.wageToggle")
            }
        }
        .padding(.leading, 14).padding(.trailing, 12).padding(.bottom, 8).padding(.top, 2)
        .frame(minHeight: 30)
    }
}

/// 曜日の見出し（週のはじまりに合わせて並べる。日曜は赤、土曜は青）
struct WeekdayHeader: View {
    let h: MonthHead
    @Environment(\.ink) private var ink
    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(h.weekdays.enumerated()), id: \.offset) { _, w in
                Text(w.label).font(.system(size: 11, weight: .semibold)).foregroundStyle(ink.css(w.color)).frame(maxWidth: .infinity)
            }
        }
        .padding(.top, 6).padding(.bottom, 5)
        .overlay(alignment: .bottom) { Rectangle().fill(ink("line")).frame(height: 1) }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("month.weekdays")
    }
}

/// 月のマス。横に払うと隣の月へ（iOS 17 のページ送りのスクロール）。
/// 前は「いまの月の前後 2 か月」だけを並べ、払い終わるたびに並べ直していた。速く続けて払うと、
/// 並べ直しが追いつく前に端にぶつかって止まり、払っている途中で中身が入れ替わって引っかかっていた。
/// いまは 1970〜2119 年の月を最初から並べておき（描くのは見えている月と隣だけ）、並べ直さない。
/// 「いまの月」（state.ym）を書き換えるのは、払い終わって少し止まってから 1 回だけ
struct MonthPager: View {
    @Environment(AppModel.self) private var model
    /// 何か月目か（2000 年 1 月が 0）
    static func index(_ y: Int, _ m: Int) -> Int { (y - 2000) * 12 + m }
    static func ym(_ i: Int) -> (y: Int, m: Int) { (2000 + Int((Double(i) / 12).rounded(.down)), ((i % 12) + 12) % 12) }
    /// 並べる月：1970 年 1 月〜2119 年 12 月
    static let first = index(1970, 0), last = index(2119, 11)
    static func clamp(_ i: Int) -> Int { min(max(i, first), last) }

    /// いま見えている月（払っているあいだも動く）
    @State private var pos: Int?
    /// 払い終わってから state.ym へ書くまでの待ち
    @State private var commit: Task<Void, Never>?

    var body: some View {
        let ym = model.state["ym"] ?? .null
        let cur = Self.clamp(Self.index(JS.int(ym["y"]), JS.int(ym["m"])))
        // 月の大きさは「見えている所」（上の段の下〜下のタブの上）ぴったりにする。
        // containerRelativeFrame は下のタブの裏まで入った高さを返すので、はみ出して 1 週目が上にもぐったり、
        // タブの裏まで伸ばすと最後の週が半分隠れたりした。GeometryReader の大きさは見えている所だけ
        GeometryReader { geo in
        ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                ForEach(Self.first...Self.last, id: \.self) { i in
                    MonthGrid(y: Self.ym(i).y, m: Self.ym(i).m, active: i == (pos ?? cur))
                        .frame(width: geo.size.width, height: geo.size.height)
                        // 隣の月も用意されているので、読み上げ（と試験）は見えている月だけにする（同じ「20日」が並ばないように）
                        .accessibilityHidden(i != (pos ?? cur))
                        .id(i)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollIndicators(.hidden)
        .scrollPosition(id: $pos)
        }
        .onAppear { pos = cur }
        // ‹ › ・今日・年月えらびで月が変わった：そこへ送る
        .onChange(of: cur) { _, c in
            guard pos != c else { return }
            commit?.cancel()
            withAnimation(.snappy(duration: 0.3)) { pos = c }
        }
        // 払った：止まって 0.15 秒たったら、いまの月を書き換える（払っている途中では書かない）
        .onChange(of: pos) { _, p in
            commit?.cancel()
            guard let p, p != cur else { return }
            // 払って次の月に入った（ボタンで送ったときは pos が cur と同じなので鳴らない）
            AppModel.haptic("select")
            commit = Task { @MainActor in
                try? await Task.sleep(nanoseconds: 150_000_000)
                guard !Task.isCancelled, pos == p else { return }
                model.act { e in
                    // 払ったときに日付が変わっていないか確かめる（Web 版の _checkToday）
                    e.checkToday()
                    let n = Self.ym(p)
                    e.set(["ym": JSONValue.object(["y": .number(Double(n.y)), "m": .number(Double(n.m))]), "dayNum": .null])
                }
            }
        }
    }
}

/// 1 か月ぶんのマス。週ごとに、日付の段と帯の段を重ねる
struct MonthGrid: View {
    let y: Int, m: Int
    /// 見えている月か（隣に用意しておく月は、日付のボタンの名札を付けない）
    var active = true
    @Environment(AppModel.self) private var model
    @Environment(\.ink) private var ink

    var body: some View {
        GeometryReader { geo in
            let core = model.core
            let ws = JS.int(core.state["settings"]?["weekStart"])
            let first = ((Civil.weekday(y, m, 1) - ws) % 7 + 7) % 7
            let weekCount = Int((Double(first + Civil.daysInMonth(y, m)) / 7).rounded(.up))
            let es = model.evScale
            let barH = CGFloat(JS.round(MonthCore.barH * es))
            let laneH = barH + 2
            let rowH = geo.size.height / CGFloat(max(1, weekCount))
            // 入るぶんだけ積む（2〜7 段）。入らない予定は「+N件」
            let lanes = max(2, min(7, Int(((rowH - 22 - 14) / laneH).rounded(.down))))
            let wageOn = JS.truthy(model.state["wageOn"]) && model.engine.wageFeatureOn()
            let monthA = Civil.dayNo(y, m, 1)
            let weeks = core.buildWeeks(y, m, lanes: lanes, overlay: model.overlayFor(monthA, monthA + Civil.daysInMonth(y, m)), wageOn: wageOn, dark: model.dark)
            let morph = model.barCelebration
            VStack(spacing: 0) {
                ForEach(Array(weeks.enumerated()), id: \.offset) { w, week in
                    WeekRow(y: y, m: m, active: active, week: week, colW: geo.size.width / 7, laneH: laneH, barH: barH, scale: es, morph: morph)
                        .frame(height: rowH)
                        .overlay(alignment: .top) { if w > 0 { Rectangle().fill(ink("line")).frame(height: 1) } }
                }
            }
        }
        .background(ink("card"))
    }
}

/// 1 週。地（押せるマス）・日付・帯・「+N件」
struct WeekRow: View {
    /// 候補をまとめて見ているときの、その候補の予定の id
    private var candIds: Set<String>? { _ = model.state["candFocus"]; return model.engine.candFocus()?.ids }
    let y: Int, m: Int
    var active = true
    let week: MonthCore.Week
    let colW: CGFloat, laneH: CGFloat, barH: CGFloat, scale: Double
    var morph: AppModel.BarCelebration? = nil
    /// 縦につなげた表示のとき：列ごとの日と、見出しの月（その月の日にだけ名札を付ける）・押したとき
    var scroll: ScrollInfo? = nil
    struct ScrollInfo {
        let days: [MonthCore.DayRef]
        let cur: (y: Int, m: Int)
        let onTap: (Int, Int, Int) -> Void
    }
    @Environment(AppModel.self) private var model
    @Environment(\.ink) private var ink
    /// 帯を運んでいるあいだ、指の下にある列（置ける日を縁どる）
    @State private var dropCol: Int?
    /// 候補をまとめて見ているとき、押した候補（「この日に決める」を聞く。2.4）
    @State private var candPick: String?

    /// 「この日に決める」の小窓の見出し（例：「12月13日（日）19:00 の飲み会」）
    private var candPickTitle: String {
        guard let id = candPick, let ev = event(.string(id)) else { return "" }
        let y = JS.int(ev["y"]), m = JS.int(ev["m"]), d = JS.int(ev["day"])
        let dow = ["日", "月", "火", "水", "木", "金", "土"][Civil.weekday(y, m, d)]
        let time = JS.truthy(ev["allDay"]) ? "" : " " + JS.string(ev["start"])
        let title = JS.string(ev["title"])
        return "\(m + 1)月\(d)日（\(dow)）\(time)\(title.isEmpty ? "" : "の" + title)"
    }

    var body: some View {
        // 長押しで運べる予定（決まった・点線。シフト入力のあいだは運ばない）
        let movable: Set<String> = JS.truthy(model.state["stamp"]) ? [] : Set(model.engine.movableIds())
        // 期限が近い・過ぎた「まだ」（帯の札。週ごとに 1 回だけ数える）
        let deadlines = model.engine.deadlineMap()
        ZStack(alignment: .topLeading) {
            // 地とタップ領域。帯はこの上に載る（帯を押しても、その列の日が開く。長押しで帯を運んで、別の日に置ける）
            HStack(spacing: 0) {
                ForEach(0..<7, id: \.self) { i in
                    let sl = week.slots[i]
                    Rectangle().fill(ink.css(sl.bg))
                        .overlay { if sl.today { TodayFlash(at: model.state["flashToday"]?.number ?? 0) } }
                        .overlay(alignment: .trailing) { if i < 6 { Rectangle().fill(ink("line-faint")).frame(width: 1) } }
                        .overlay { if dropCol == i { RoundedRectangle(cornerRadius: 6).strokeBorder(FormTone.teal, lineWidth: 2).padding(1) } }
                        .contentShape(Rectangle())
                        .onTapGesture { tapDay(sl, i) }
                        .dropDestination(for: String.self) { items, _ in
                            dropCol = nil
                            guard let id = Engine.draggedId(items), let d = dayOf(sl, i) else { return false }
                            model.act { $0.moveEvent(.string(id), to: d.y, d.m, d.d) }
                            return true
                        } isTargeted: { on in
                            if on { dropCol = i } else if dropCol == i { dropCol = nil }
                        }
                        .accessibilityElement()
                        // 読み上げ：日付に、その日の予定の数と、まだ・期限の数を添える（例：「5日、予定2件・まだ1件・期限切れ1件」）
                        .accessibilityLabel(sl.blank ? "" : (scroll.map { "\($0.days[i].m + 1)月\(sl.day)日" } ?? "\(sl.day)日") + daySpeech(i, deadlines))
                        .accessibilityIdentifier(idOf(sl, i))
                        .accessibilityAddTraits(sl.blank ? [] : .isButton)
                }
            }
            // 日付
            HStack(spacing: 0) {
                ForEach(0..<7, id: \.self) { i in
                    let sl = week.slots[i]
                    HStack(spacing: 2) {
                        // 縦につなげた表示では、月のはじめの日に月の名前を添える
                        if let s = scroll, sl.day == 1 {
                            Text("\(s.days[i].m + 1)月").font(.system(size: 11, weight: .bold)).foregroundStyle(ink("ink"))
                        }
                        if sl.today {
                            Text("\(sl.day)").font(.system(size: 11, weight: .bold)).monospacedDigit()
                                .foregroundStyle(ink.css(sl.color))
                                .padding(.horizontal, 3).frame(minWidth: 18, minHeight: 18)
                                .background(ink.css(sl.todayBg), in: Capsule())
                        } else {
                            Text("\(sl.day)").font(.system(size: 11, weight: sl.weight >= 600 ? .semibold : .medium)).monospacedDigit()
                                .foregroundStyle(ink.css(sl.color))
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.leading, sl.today ? 2 : 4)
                    .frame(width: colW, height: 22, alignment: .leading)
                }
            }
            .allowsHitTesting(false)
            // 帯（候補をまとめて見ているときは、その候補だけを目立たせ、ほかを薄くする）
            let focus = candIds
            ForEach(week.bars, id: \.key) { b in
                let L = margin(b, "marginLeft") > 0, R = margin(b, "marginRight") > 0
                Group {
                    if let mo = morph, mo.id == b.id, let ev = event(b.id) {
                        CelebrateMorphBar(m: model.core.morphBar(ev, phase: "dash", startsHere: L, endsHere: R, dark: model.dark),
                                          start: mo.start, height: barH, scale: scale, left: L, right: R)
                    } else {
                        BarView(bar: b, height: barH, scale: scale)
                    }
                }
                .frame(width: max(0, colW * CGFloat(b.span) - margin(b, "marginLeft") - margin(b, "marginRight")), height: barH)
                // 期限が近い・過ぎた「まだ」：帯の左上に小さな札（帯の色はそのまま。色だけでなく形でも分かる。2.4）
                .overlay(alignment: .topLeading) {
                    if L, let dl = deadlines[JS.string(b.id)] { DeadlineBadge(kind: dl).offset(x: -3, y: -5).allowsHitTesting(false) }
                }
                .modifier(BarDrag(enabled: morph?.id != b.id && movable.contains(JS.string(b.id)), id: JS.string(b.id), title: b.text) { x in
                    // 候補をまとめて見ているときに候補の帯を押した：「この日に決める」を聞く
                    if focus?.contains(JS.string(b.id)) == true { candPick = JS.string(b.id); return }
                    // 帯を押した：押した所の列の日を開く（マスを押したのと同じ）
                    let col = min(6, max(0, b.c0 + Int((x + margin(b, "marginLeft")) / max(1, colW))))
                    tapDay(week.slots[col], col)
                })
                .offset(x: colW * CGFloat(b.c0) + margin(b, "marginLeft"), y: 22 + CGFloat(b.lane) * laneH)
                .opacity(focus == nil || focus!.contains(JS.string(b.id)) ? 1 : 0.2)
                .shadow(color: focus?.contains(JS.string(b.id)) == true ? FormTone.teal.opacity(0.55) : .clear, radius: 3)
            }
            // 入らなかった数
            ForEach(week.more, id: \.col) { mo in
                Text("+\(mo.n)件").font(.system(size: 10, weight: .medium)).foregroundStyle(ink("ink-mut"))
                    .lineLimit(1)
                    .frame(width: colW - 4, alignment: .leading)
                    .offset(x: colW * CGFloat(mo.col) + 4, y: 22 + CGFloat(week.lanes) * laneH)
                    .allowsHitTesting(false)
            }
        }
        .clipped()
        .confirmationDialog(candPickTitle, isPresented: Binding(get: { candPick != nil }, set: { if !$0 { candPick = nil } }), titleVisibility: .visible) {
            Button("この日に決める") {
                let id = candPick
                candPick = nil
                model.act { $0.decideCandidate(id.map { JSONValue.string($0) }) }
            }
            Button("開く") {
                let id = candPick
                candPick = nil
                if let ev = id.flatMap({ event(.string($0)) }) { model.act { $0.openFor(ev, "month") } }
            }
            Button("やめる", role: .cancel) { candPick = nil }
        }
        // 予定が変わった（置いた・元に戻した）ら、置き場所の縁を消す（運ぶのをやめたときに縁が残らないように）
        .onChange(of: model.state["events"]) { _, _ in dropCol = nil }
    }

    /// マスの読み上げに添える一言（予定が無ければ空）
    private func daySpeech(_ i: Int, _ deadlines: [String: Engine.Deadline]) -> String {
        let bs = week.bars.filter { $0.c0 <= i && i < $0.c0 + $0.span }
        let total = bs.count + (week.more.first { $0.col == i }?.n ?? 0)
        guard total > 0 else { return "" }
        var parts = ["予定\(total)件"]
        let undecided = bs.filter { event($0.id)?["status"] == "mikakutei" }.count
        let late = bs.filter { deadlines[JS.string($0.id)] == .late }.count
        let soon = bs.filter { deadlines[JS.string($0.id)] == .soon }.count
        if undecided > 0 { parts.append("まだ\(undecided)件") }
        if late > 0 { parts.append("期限切れ\(late)件") }
        if soon > 0 { parts.append("期限がもうすぐ\(soon)件") }
        return "、" + parts.joined(separator: "・")
    }

    private func margin(_ b: MonthCore.Bar, _ k: String) -> CGFloat { CGFloat(b.style[k]?.number ?? 0) }
    /// その列の日（月の外の空きマスは nil）
    private func dayOf(_ sl: MonthCore.Slot, _ i: Int) -> (y: Int, m: Int, d: Int)? {
        if let s = scroll { let r = s.days[i]; return (r.y, r.m, r.d) }
        return sl.blank ? nil : (y, m, sl.day)
    }
    private func event(_ id: JSONValue) -> [String: JSONValue]? {
        (model.state["events"]?.array ?? []).lazy.compactMap { $0.object }.first { $0["id"] == id }
    }

    private func idOf(_ sl: MonthCore.Slot, _ i: Int) -> String {
        if let s = scroll { return s.days[i].y == s.cur.y && s.days[i].m == s.cur.m ? "month.day.\(sl.day)" : "" }
        return sl.blank || !active ? "" : "month.day.\(sl.day)"
    }

    private func tapDay(_ sl: MonthCore.Slot, _ i: Int) {
        guard !sl.blank else { return }
        if let s = scroll { let r = s.days[i]; s.onTap(r.y, r.m, r.d); return }
        model.act { e in
            // シフト入力のあいだは、押した日に型を置く（その日の一覧は開かない）
            if JS.truthy(e.state["stamp"]) { e.stampDay(y, m, sl.day) }
            else { e.set(["ym": JSONValue.object(["y": .number(Double(y)), "m": .number(Double(m))])]); e.openDay(sl.day) }
        }
    }
}

/// 今日へ戻ったとき、今日のマスを一度だけ光らせる（1.2 秒。押してから 1.5 秒以内のときだけ）
struct TodayFlash: View {
    let at: Double
    @State private var on = false
    var body: some View {
        Rectangle().fill(Color(red: 29 / 255, green: 158 / 255, blue: 117 / 255).opacity(on ? 0.28 : 0))
            .allowsHitTesting(false)
            .onAppear { fire() }
            .onChange(of: at) { _, _ in fire() }
    }
    private func fire() {
        guard at > 0, AppModel.nowMs() - at < 1500 else { return }
        on = true
        DispatchQueue.main.async { withAnimation(.easeOut(duration: 1.2)) { on = false } }
    }
}

/// 帯 1 本。決まった＝塗り、まだ＝点線、記録＝塗り＋✓、無くなった＝取り消し線
struct BarView: View {
    let bar: MonthCore.Bar
    let height: CGFloat
    let scale: Double
    @Environment(\.ink) private var ink

    var body: some View {
        let st = bar.style
        let L = (st["marginLeft"]?.number ?? 0) > 0, R = (st["marginRight"]?.number ?? 0) > 0
        let r: CGFloat = 3
        let shape = UnevenRoundedRectangle(topLeadingRadius: L ? r : 0, bottomLeadingRadius: L ? r : 0, bottomTrailingRadius: R ? r : 0, topTrailingRadius: R ? r : 0)
        let dashed = st["border"]?.string?.contains("dashed") == true
        HStack(spacing: 0) {
            if !bar.mark.isEmpty {
                Text(bar.mark).font(.system(size: 9 * scale, weight: .heavy)).opacity(0.75).padding(.trailing, 2).fixedSize()
            }
            Text(bar.text).font(.system(size: 10 * scale, weight: .medium)).tracking(-0.4)
                .strikethrough(st["textDecoration"] == "line-through")
                .lineLimit(1).truncationMode(.tail)
            Spacer(minLength: 0)
        }
        .foregroundStyle(ink.css(st["color"]?.string))
        .padding(.horizontal, 3)
        .frame(height: height)
        .background(shape.fill(ink.css(st["background"]?.string)))
        .overlay {
            if dashed, let border = st["border"]?.string {
                let color = String(border.split(separator: " ", maxSplits: 2).last ?? "")
                OpenSidesRect(left: L, right: R, radius: r)
                    .stroke(ink.css(color), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
            }
            if let left = st["borderLeft"]?.string, left.hasPrefix("2px") {
                HStack { Rectangle().fill(ink("ink-faint")).frame(width: 2); Spacer() }
            }
            // 夜勤の「明け」は下線だけ
            if let bottom = st["borderBottom"]?.string, bottom.hasPrefix("2px") {
                VStack { Spacer(); Rectangle().fill(ink.css(String(bottom.split(separator: " ", maxSplits: 2).last ?? ""))).frame(height: 2) }
            }
        }
        .clipShape(shape)
        .opacity(st["opacity"]?.number ?? 1)
    }
}

/// 点線の枠。続きがある側（左右）の辺は描かない
struct OpenSidesRect: Shape {
    let left: Bool, right: Bool, radius: CGFloat
    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: 0.75, dy: 0.75)
        var p = Path()
        p.move(to: CGPoint(x: left ? r.minX + radius : r.minX, y: r.minY))
        p.addLine(to: CGPoint(x: right ? r.maxX - radius : r.maxX, y: r.minY))
        if right {
            p.addArc(tangent1End: CGPoint(x: r.maxX, y: r.minY), tangent2End: CGPoint(x: r.maxX, y: r.minY + radius), radius: radius)
            p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - radius))
            p.addArc(tangent1End: CGPoint(x: r.maxX, y: r.maxY), tangent2End: CGPoint(x: r.maxX - radius, y: r.maxY), radius: radius)
        } else {
            p.move(to: CGPoint(x: r.maxX, y: r.maxY))
        }
        p.addLine(to: CGPoint(x: left ? r.minX + radius : r.minX, y: r.maxY))
        if left {
            p.addArc(tangent1End: CGPoint(x: r.minX, y: r.maxY), tangent2End: CGPoint(x: r.minX, y: r.maxY - radius), radius: radius)
            p.addLine(to: CGPoint(x: r.minX, y: r.minY + radius))
            p.addArc(tangent1End: CGPoint(x: r.minX, y: r.minY), tangent2End: CGPoint(x: r.minX + radius, y: r.minY), radius: radius)
        }
        return p
    }
}

/// 候補をまとめて見ているときの帯（月の見出しの下）。✕ で戻す
struct CandFocusBar: View {
    let focus: Engine.CandFocus
    @Environment(AppModel.self) private var model
    @Environment(\.ink) private var ink
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "circle.dashed").foregroundStyle(FormTone.teal)
            Text("「\(focus.title)」の候補 \(focus.ids.count)日").font(.system(size: 13, weight: .semibold)).foregroundStyle(ink("ink")).lineLimit(1)
            Spacer(minLength: 6)
            Button { model.act { $0.clearCandFocus() } } label: {
                Image(systemName: "xmark").font(.system(size: 12, weight: .semibold)).foregroundStyle(ink("ink-mut")).frame(width: 30, height: 30)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("候補のまとめ表示をやめる")
        }
        .padding(.leading, 14).padding(.trailing, 6).padding(.vertical, 4)
        .background(ink("card"), in: Capsule())
        .overlay(Capsule().strokeBorder(FormTone.teal.opacity(0.5), style: StrokeStyle(lineWidth: 1, dash: [3, 2])))
        .padding(.horizontal, 12).padding(.vertical, 6)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("month.candFocus")
    }
}

/// 帯を長押しで運べるようにする（運べない帯は、今までどおり押せない＝下のマスが押される）
struct BarDrag: ViewModifier {
    let enabled: Bool, id: String, title: String
    let onTap: (CGFloat) -> Void
    func body(content: Content) -> some View {
        if enabled {
            content
                .contentShape(Rectangle())
                .onTapGesture(coordinateSpace: .local) { loc in onTap(loc.x) }
                .draggable(Engine.dragPrefix + id) {
                    Text(title.isEmpty ? "予定" : title).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                        .padding(.horizontal, 12).padding(.vertical, 7)
                        .background(.regularMaterial, in: Capsule())
                }
                .accessibilityHidden(true)
        } else {
            content.allowsHitTesting(false)
        }
    }
}

/// 期限の色（期限切れは朱、もうすぐは橙。日曜・祝日の赤とは別の色）
enum DeadlineTone {
    /// 札の地・縁（白い記号が 3:1 以上になる濃さ）
    static let late = Color(red: 0xD8 / 255, green: 0x57 / 255, blue: 0x4A / 255)
    static let soon = Color(red: 0xC7 / 255, green: 0x7A / 255, blue: 0x0A / 255)
    /// 上の札の字（地との比が 4.5:1 以上。明るい画面は濃く、暗い画面は明るく）
    static func text(late: Bool, dark: Bool) -> Color {
        switch (late, dark) {
        case (true, false): return Color(red: 0xB2 / 255, green: 0x3A / 255, blue: 0x2E / 255)
        case (false, false): return Color(red: 0x9A / 255, green: 0x5B / 255, blue: 0x00 / 255)
        case (true, true): return Color(red: 0xFF / 255, green: 0x8A / 255, blue: 0x7E / 255)
        case (false, true): return Color(red: 0xF2 / 255, green: 0xB1 / 255, blue: 0x54 / 255)
        }
    }
}

/// 帯の左上の小さな札：期限切れは「!」、もうすぐは砂時計
struct DeadlineBadge: View {
    let kind: Engine.Deadline
    var body: some View {
        let late = kind == .late
        Image(systemName: late ? "exclamationmark" : "hourglass")
            .font(.system(size: 7.5, weight: .black)).foregroundStyle(.white)
            .frame(width: 13, height: 13)
            .background(late ? DeadlineTone.late : DeadlineTone.soon, in: Circle())
            .overlay(Circle().strokeBorder(.white, lineWidth: 1))
            .accessibilityHidden(true)
    }
}
