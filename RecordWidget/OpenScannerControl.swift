//
//  OpenScannerControl.swift
//  RecordWidget
//

import SwiftUI
import WidgetKit

struct OpenScannerControl: ControlWidget {
    static let kind = "com.mrfour.8codereader.OpenScannerControl"

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind) {
            ControlWidgetButton(action: OpenScannerIntent()) {
                Label("Scan", systemImage: "qrcode.viewfinder")
            }
        }
        .displayName("Scan Code")
        .description("Quickly open the QR and barcode scanner.")
    }
}
