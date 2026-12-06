// Navigates the app and attaches raw screens for App Store screenshots.
// capture.sh copies this file into QRiosityUITests/ temporarily and removes it afterwards; do not commit it there.
import XCTest

final class ScreenshotTour: XCTestCase {
    private var isChinese: Bool { ProcessInfo.processInfo.environment["SEED_LANG"] == "zh" }
    private func t(_ en: String, _ zh: String) -> String { isChinese ? zh : en }

    private func snap(_ name: String) {
        sleep(2)
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testTour() throws {
        continueAfterFailure = true
        let app = XCUIApplication()
        app.launchArguments += isChinese
            ? ["-AppleLanguages", "(zh-Hant)", "-AppleLocale", "zh_TW"]
            : ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        sleep(2)

        let tabs = app.otherElements["dewTabBar"]
        snap("00-launch")

        tabs.buttons[t("History", "紀錄")].tap()
        sleep(4) // allow preview images to load
        snap("01-history")

        // Wi-Fi record (non-URL) opens details on tap.
        app.staticTexts[t("Lumière Café Wi‑Fi", "Lumière 咖啡 Wi‑Fi")].firstMatch.tap()
        snap("02-detail-wifi")

        app.buttons[t("Labels", "標籤")].firstMatch.tap()
        snap("03-label-selection")
        app.buttons[t("Cancel", "取消")].firstMatch.tap()
        sleep(1)
        app.swipeDown()
        sleep(1)
        if app.buttons["xmark"].exists { app.buttons["xmark"].firstMatch.tap() }
        sleep(1)

        app.staticTexts[t("Boarding Pass · TPE → NRT", "登機證 · 台北 → 東京")].firstMatch.tap()
        snap("04-detail-boarding")
        app.swipeDown(velocity: .fast)
        sleep(1)

        app.staticTexts[t("Parcel Tracking", "包裹追蹤")].firstMatch.tap()
        snap("05-detail-parcel")
        app.swipeDown(velocity: .fast)
        sleep(1)

        tabs.buttons[t("Collected", "收藏")].tap()
        sleep(3)
        snap("06-collected")

        app.buttons[t("Travel", "旅行")].firstMatch.tap()
        snap("07-collected-travel")

        app.buttons[t("Manage Labels", "管理標籤")].firstMatch.tap()
        snap("08-manage-labels")
        app.buttons[t("New Label", "新增標籤")].firstMatch.tap()
        sleep(1)
        let titleField = app.textFields["labelTitle"].firstMatch
        titleField.tap()
        titleField.typeText(t("Cafés", "咖啡廳") + "\n")
        app.buttons["symbol-fork.knife"].firstMatch.tap()
        snap("10-new-label")
        app.buttons[t("Cancel", "取消")].firstMatch.tap()
        sleep(1)
        app.buttons[t("Done", "完成")].firstMatch.tap()
        sleep(1)

        tabs.buttons[t("Scan", "掃描")].tap()
        snap("09-scan")
    }
}
