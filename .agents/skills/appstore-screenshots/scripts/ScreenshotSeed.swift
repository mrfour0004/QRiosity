// Seeds demo data for App Store screenshots.
// capture.sh copies this file into QRiosityTests/ temporarily and removes it afterwards; do not commit it there.
import AVFoundation
import Foundation
import SwiftData
import Testing
@testable import QRiosity

@Suite("Screenshot seed")
@MainActor
struct ScreenshotSeed {
    @Test func seed() throws {
        let isChinese = ProcessInfo.processInfo.environment["SEED_LANG"] == "zh"
        func t(_ en: String, _ zh: String) -> String { isChinese ? zh : en }

        let context = try PersistenceController.shared.modelContext
        for record in try context.fetch(FetchDescriptor<CodeRecord>()) { context.delete(record) }
        for label in try context.fetch(FetchDescriptor<CodeLabel>()) where !label.isBookmark { context.delete(label) }
        try context.save()

        let bookmark = try #require(context.fetch(FetchDescriptor<CodeLabel>()).first { $0.isBookmark })
        let base = Date.now.addingTimeInterval(-3_600 * 24 * 40)
        func label(_ title: String, _ symbol: String, _ offset: Double) -> CodeLabel {
            let label = CodeLabel(title: title, symbolName: symbol, creationDate: base.addingTimeInterval(offset))
            context.insert(label)
            return label
        }
        let travel = label(t("Travel", "旅行"), "airplane", 1)
        let shopping = label(t("Shopping", "購物"), "cart.fill", 2)
        let work = label(t("Work", "工作"), "briefcase.fill", 3)
        let cards = label(t("Cards", "會員卡"), "creditcard.fill", 4)
        let tickets = label(t("Tickets", "票券"), "ticket.fill", 5)
        try context.save()

        struct Seed {
            var value: String
            var type: AVMetadataObject.ObjectType
            var title: String?
            var detail: String?
            var preview: String?
            var labels: [CodeLabel]
        }

        let seeds: [Seed] = [
            Seed(
                value: "https://www.taipei-101.com.tw/en/observatory",
                type: .qr,
                title: t("Taipei 101 Observatory", "台北 101 觀景台"),
                detail: t(
                    "Book tickets for the 89F observatory and enjoy the skyline.",
                    "預約 89 樓觀景台門票，飽覽城市天際線。"
                ),
                preview: "https://picsum.photos/id/1067/240/240",
                labels: [travel, bookmark]
            ),
            Seed(
                value: "WIFI:S:Lumière Café;T:WPA;P:latte-2026;;",
                type: .qr,
                title: t("Lumière Café Wi‑Fi", "Lumière 咖啡 Wi‑Fi"),
                detail: nil,
                preview: nil,
                labels: [bookmark]
            ),
            Seed(
                value: "M1CHEN/WEI EK7Q2PA TPENRTBR 0198 312Y027A0045 100",
                type: .aztec,
                title: t("Boarding Pass · TPE → NRT", "登機證 · 台北 → 東京"),
                detail: nil,
                preview: nil,
                labels: [travel, tickets]
            ),
            Seed(
                value: "TW8820461193057",
                type: .code128,
                title: t("Parcel Tracking", "包裹追蹤"),
                detail: nil,
                preview: nil,
                labels: [shopping]
            ),
            Seed(
                value: "https://developer.apple.com/swift/",
                type: .qr,
                title: t("Swift - Apple Developer", "Swift - Apple Developer"),
                detail: t(
                    "Swift is a powerful and intuitive programming language for all Apple platforms.",
                    "Swift 是適用於所有 Apple 平台的強大直覺程式語言。"
                ),
                preview: "https://picsum.photos/id/0/240/240",
                labels: [work]
            ),
            Seed(
                value: "MEMBER-0042-7781",
                type: .code39,
                title: t("Gym Membership", "健身房會員卡"),
                detail: nil,
                preview: nil,
                labels: [cards]
            ),
            Seed(
                value: "EVT-2026-1214-A12-0388",
                type: .pdf417,
                title: t("Concert · Row A, Seat 12", "演唱會 · A 排 12 號"),
                detail: nil,
                preview: nil,
                labels: [tickets]
            ),
            Seed(
                value: "https://www.example.com/menu",
                type: .qr,
                title: t("Seasonal Menu", "季節菜單"),
                detail: t("Scan to order from your table.", "掃描即可在座位上點餐。"),
                preview: "https://picsum.photos/id/431/240/240",
                labels: []
            ),
            Seed(
                value: "4710088412345",
                type: .code128,
                title: nil,
                detail: nil,
                preview: nil,
                labels: []
            ),
        ]

        let morning = Calendar.current.date(bySettingHour: 9, minute: 24, second: 0, of: .now)!
        let hoursAgo: [Double] = [0, 13, 18, 23, 26, 49, 74, 98, 122]
        for (index, seed) in seeds.enumerated() {
            let record = CodeRecord(
                stringValue: seed.value,
                metadataObjectType: seed.type.rawValue,
                scannedAt: morning.addingTimeInterval(-hoursAgo[index] * 3_600)
            )
            record.title = seed.title
            record.recordDescription = seed.detail
            record.previewImageURLString = seed.preview
            context.insert(record)
            try LabelStore.setLabels(seed.labels, for: record, in: context)
        }
        try context.save()
    }
}
