//
//  OpenScannerIntent.swift
//  QRiosity
//

import AppIntents
import Observation

@MainActor
@Observable
final class AppNavigation {
    enum Tab: Hashable {
        case scan
        case collected
        case history
    }

    static let shared = AppNavigation()

    var selectedTab: Tab = .scan
    private(set) var scannerResetCount = 0

    private init() {}

    func openScanner() {
        selectedTab = .scan
        scannerResetCount += 1
    }
}

struct OpenScannerIntent: AppIntent {
    static let title: LocalizedStringResource = "Scan Code"
    static let description = IntentDescription("Open the QR and barcode scanner.")
    static let openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult {
        AppNavigation.shared.openScanner()
        return .result()
    }
}
