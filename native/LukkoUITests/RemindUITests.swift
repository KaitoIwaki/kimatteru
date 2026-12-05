import XCTest

/// 予定を作る画面で、お知らせを 2 つまで選ぶ
final class RemindUITests: XCTestCase {
    private func b64(_ s: String) -> String { Data(s.utf8).base64EncodedString() }

    func testPickTwoReminders() {
        let app = XCUIApplication()
        let store = "{\"savedAt\":8000,\"events\":[{\"id\":\"a\",\"y\":2026,\"m\":0,\"day\":5,\"start\":\"10:00\",\"end\":\"11:00\",\"title\":\"見本\",\"type\":\"yoji\",\"status\":\"kakutei\",\"updatedAt\":1}],\"settings\":{\"onboarded\":true}}"
        app.launchArguments = ["-lukkoTestReset", "-lukkoClearLocalStorage", "-lukkoSeedFile", b64(store)]
        app.launch()
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for label in ["Allow", "許可", "Don’t Allow", "許可しない"] where springboard.buttons[label].waitForExistence(timeout: 2) {
            springboard.buttons[label].tap()
            break
        }
        XCTAssertTrue(app.buttons["年と月をえらぶ"].waitForExistence(timeout: 60), "月の画面が出ない")
        // 日の画面を開いて「予定を追加」（起きたばかりで押し損ねたら、もう一度押す）
        let cell = app.buttons["month.day.20"]
        XCTAssertTrue(cell.waitForExistence(timeout: 10))
        sleep(1)
        let addButton = app.buttons["予定を追加"].firstMatch
        for _ in 0..<3 { cell.tap(); if addButton.waitForExistence(timeout: 3) { break } }
        addButton.tap()
        sleep(1)
        // お知らせの行を押すと、その場に小さなメニュー（選ぶと閉じる。2 つ目はもう一度開いて選ぶ）
        let row = app.descendants(matching: .any)["form.row.お知らせ"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5), "お知らせの行が無い")
        // 題名の欄のキーボードが出たままなので、行がキーボードの下に隠れていると押せない（押すとキーボードに当たる）。
        // 行がキーボードより上に来るまで、画面を上へ送る
        let kb = app.keyboards.firstMatch
        func hidden() -> Bool { !row.isHittable || (kb.exists && row.frame.maxY > kb.frame.minY - 8) }
        for _ in 0..<8 where hidden() { app.swipeUp(); sleep(1) }
        func pick(_ label: String) {
            row.tap()
            let item = app.buttons.matching(NSPredicate(format: "label == %@", label)).firstMatch
            XCTAssertTrue(item.waitForExistence(timeout: 5), "お知らせのメニューに「\(label)」が無い")
            item.tap()
            sleep(1)
        }
        func shows(_ text: String) -> Bool {
            app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch.waitForExistence(timeout: 3)
        }
        pick("前日")
        pick("1時間前")
        XCTAssertTrue(shows("前日・1時間前"), "2 つ選んでも「前日・1時間前」にならない")
        XCTAssertTrue(shows("前日と1時間前にお知らせします"))
        let a = XCTAttachment(screenshot: app.screenshot()); a.name = "R00-two-reminders"; a.lifetime = .keepAlways; add(a)
        // 3 つ目（10分前）を選ぶと、先に付けた「前日」が外れる
        pick("10分前")
        XCTAssertTrue(shows("1時間前・10分前"), "3 つ目で先に付けたほうが外れない")
    }
}

/// 点線の予定の「決める期限」
final class AskByUITests: XCTestCase {
    private func b64(_ s: String) -> String { Data(s.utf8).base64EncodedString() }

    func testPickDeadline() {
        let app = XCUIApplication()
        let store = "{\"savedAt\":8000,\"events\":[{\"id\":\"a\",\"y\":2026,\"m\":0,\"day\":5,\"start\":\"10:00\",\"end\":\"11:00\",\"title\":\"見本\",\"type\":\"yoji\",\"status\":\"kakutei\",\"updatedAt\":1}],\"settings\":{\"onboarded\":true}}"
        app.launchArguments = ["-lukkoTestReset", "-lukkoClearLocalStorage", "-lukkoSeedFile", b64(store)]
        app.launch()
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for label in ["Allow", "許可", "Don’t Allow", "許可しない"] where springboard.buttons[label].waitForExistence(timeout: 2) {
            springboard.buttons[label].tap()
            break
        }
        XCTAssertTrue(app.buttons["年と月をえらぶ"].waitForExistence(timeout: 60), "月の画面が出ない")
        // 来月の 20 日（今日がいつでも、期限の「明日」「3日後」を選べる）
        app.buttons["次の月"].tap()
        sleep(1)
        let cell = app.buttons["month.day.20"]
        XCTAssertTrue(cell.waitForExistence(timeout: 10))
        let addButton = app.buttons["予定を追加"].firstMatch
        for _ in 0..<3 { cell.tap(); if addButton.waitForExistence(timeout: 3) { break } }
        addButton.tap()
        sleep(1)
        let row = app.descendants(matching: .any)["form.row.決める期限"].firstMatch
        XCTAssertFalse(row.exists, "塗りの予定に期限の行が出る")
        // 「まだ」にすると、期限の行が出る
        // 予定の画面の「決まった｜まだ」（後ろの日の画面にも「一覧｜時間」の切り替えがあるので、名前で探す）
        let seg = app.segmentedControls["form.status"].buttons.element(boundBy: 1)
        XCTAssertTrue(seg.waitForExistence(timeout: 5))
        seg.tap()
        XCTAssertTrue(row.waitForExistence(timeout: 3), "点線にしても期限の行が出ない")
        row.tap()
        // その場のメニュー（「3日後」の下に日付が小さく出る）
        let three = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "3日後")).firstMatch
        XCTAssertTrue(three.waitForExistence(timeout: 3), "期限のメニューが出ない")
        three.tap()
        let a = XCTAttachment(screenshot: app.screenshot()); a.name = "K00-ask-by"; a.lifetime = .keepAlways; add(a)
        // 選ぶと「◯月◯日（◯）の朝9時に…」になる（選ぶ前は「期限の日の朝に…」）
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "の朝9時に、まだ決まっていなければ")).firstMatch.waitForExistence(timeout: 3), "選んでも期限が入らない")
    }
}

/// 月の画面で、帯を長押しして別の日へ運ぶ
final class MoveUITests: XCTestCase {
    private func b64(_ s: String) -> String { Data(s.utf8).base64EncodedString() }

    func testDragBarToAnotherDay() {
        let cal = Calendar(identifier: .gregorian)
        let c = cal.dateComponents([.year, .month], from: Date())
        let app = XCUIApplication()
        let store = "{\"savedAt\":8000,\"events\":[{\"id\":\"a\",\"y\":\(c.year!),\"m\":\(c.month! - 1),\"day\":10,\"start\":\"12:00\",\"end\":\"13:00\",\"title\":\"ランチ\",\"type\":\"asobi\",\"status\":\"kakutei\",\"updatedAt\":1}],\"settings\":{\"onboarded\":true}}"
        app.launchArguments = ["-lukkoTestReset", "-lukkoClearLocalStorage", "-lukkoSeedFile", b64(store)]
        app.launch()
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for label in ["Allow", "許可", "Don’t Allow", "許可しない"] where springboard.buttons[label].waitForExistence(timeout: 2) {
            springboard.buttons[label].tap()
            break
        }
        let from = app.descendants(matching: .any).matching(identifier: "month.day.10").firstMatch
        let to = app.descendants(matching: .any).matching(identifier: "month.day.17").firstMatch
        XCTAssertTrue(from.waitForExistence(timeout: 60), "月の画面が出ない")
        sleep(1)
        // 帯は日付の数字の下（マスの上から 30pt あたり）にある
        let grab = from.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0)).withOffset(CGVector(dx: 0, dy: 30))
        // 置く場所で少し止めてから離す（すぐ離すと、置いたことにならないことがある。人が置くときと同じ動き）
        grab.press(forDuration: 1.2, thenDragTo: to.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6)),
                   withVelocity: .slow, thenHoldForDuration: 0.8)
        let moved = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "17日に動かしました")).firstMatch
        XCTAssertTrue(moved.waitForExistence(timeout: 4), "運んでも予定が動かない")
        let a = XCTAttachment(screenshot: app.screenshot()); a.name = "V00-moved"; a.lifetime = .keepAlways; add(a)
        // 元に戻す
        app.buttons["undo.button"].tap()
        sleep(1)
        // 帯を押すと、その日の画面が開く（長押しでなければ、今までどおり）
        grab.tap()
        XCTAssertTrue(app.buttons["予定を追加"].firstMatch.waitForExistence(timeout: 5), "帯を押しても日の画面が開かない")
        XCTAssertTrue(app.staticTexts["ランチ"].firstMatch.exists, "元に戻したのに 10日に予定が無い")
    }
}
