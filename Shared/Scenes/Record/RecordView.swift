//
//  RecordView.swift
//  QRiosity
//
//  Created by mrfour on 2020/9/9.
//

import SwiftUI

/// A record row with the same tap, long-press, and label actions in every list.
struct RecordListItem: View {
    let record: CodeRecord

    @EnvironmentObject private var modalStore: ModalStore
    @State private var recordBeingLabeled: CodeRecord?

    var body: some View {
        HStack(spacing: 0) {
            if let url = record.url {
                RecordView(record: record)
                    .gesture(
                        LongPressGesture()
                            .exclusively(before: TapGesture())
                            .onEnded { value in
                                switch value {
                                case .first:
                                    present(record)
                                case .second:
                                    present(IdentifiableURL(url))
                                }
                            }
                    )
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction { present(IdentifiableURL(url)) }
                    .accessibilityAction(named: Text("Details")) { present(record) }
            } else {
                RecordView(record: record)
                    .onTapGesture { present(record) }
                    .contextMenu {
                        Button("Details", systemImage: "info.circle") { present(record) }
                        Button("Labels", systemImage: "tag") { recordBeingLabeled = record }
                    }
            }
        }
        .sheet(item: $recordBeingLabeled) { record in LabelSelectionView(record: record) }
    }

    private func present(_ object: any Equatable) {
        withAnimation {
            modalStore.presentedObject = object
        }
    }
}

// MARK: - RecordView

struct RecordView: View {
    private enum Design {
        static let gutterWidth = 28.0
        static let gutterSpacing = 12.0
        static let gutterTopPadding = 16.0
        static let iconBoxSize = 18.0
        static let lightPipeWidth = 3.0
        static let cardCornerRadius = 24.0
        static let chamberCornerRadius = 16.0
        static let thumbnailSize = 56.0
        static let thumbnailCornerRadius = 12.0
    }

    @Environment(\.colorScheme) private var colorScheme

    private let record: CodeRecord

    init(record: CodeRecord) {
        self.record = record
    }

    var body: some View {
        card
            .padding(.leading, Design.gutterWidth + Design.gutterSpacing)
            .overlay(alignment: .leading) {
                gutter
            }
            .contentShape(Rectangle())
    }

    // MARK: - Derived Content

    private var isDark: Bool {
        colorScheme == .dark
    }

    private var customTitle: String? {
        guard let trimmed = record.title?.trimmed, !trimmed.isEmpty else { return nil }
        return trimmed
    }

    private var customDescription: String? {
        guard let trimmed = record.recordDescription?.trimmed, !trimmed.isEmpty else { return nil }
        return trimmed
    }

    private var previewURL: URL? {
        guard let urlString = record.previewImageURLString?.trimmed, !urlString.isEmpty else { return nil }
        return URL(string: urlString)
    }

    private var chamberText: String? {
        if let customDescription {
            return customDescription
        }
        if customTitle != nil {
            return record.stringValue
        }
        return nil
    }

    private var isMonospacedHeadline: Bool {
        customTitle == nil && record.url == nil && !record.is2DBarcode
    }

    private var isMonospacedDetail: Bool {
        customDescription == nil && record.url == nil
    }

    private var displayHost: String? {
        guard let host = record.url?.host, !host.isEmpty else { return nil }
        if host.lowercased().hasPrefix("www."), host.count > 4 {
            return String(host.dropFirst(4))
        }
        return host
    }

    private var symbologyDisplayName: String {
        let rawSuffix = record.metadataObjectType.split(separator: ".").last.map { String($0) }
            ?? record.metadataObjectType
        switch rawSuffix {
        case "QRCode", "QR":
            return "QR Code"
        case "Code128":
            return "Code 128"
        case "Code39", "Code39Mod43":
            return "Code 39"
        case "Code93":
            return "Code 93"
        case "DataMatrix":
            return "Data Matrix"
        default:
            return rawSuffix
        }
    }

    private var nonURLEyebrowText: String {
        let firstNamedLabel = record.labels
            .sorted { $0.creationDate < $1.creationDate }
            .first { !($0.title?.trimmed.isEmpty ?? true) }
        if let labelTitle = firstNamedLabel?.title?.trimmed {
            return "\(symbologyDisplayName) · \(labelTitle)"
        }
        return symbologyDisplayName
    }

    private var gutterTint: Color {
        if record.type == .url {
            return isDark
                ? Color(red: 0.35, green: 0.76, blue: 0.98)
                : Color(red: 0.08, green: 0.52, blue: 0.86)
        }
        if record.is2DBarcode {
            return isDark
                ? Color(red: 0.75, green: 0.60, blue: 0.98)
                : Color(red: 0.48, green: 0.33, blue: 0.84)
        }
        return isDark
            ? Color(red: 0.34, green: 0.86, blue: 0.68)
            : Color(red: 0.10, green: 0.62, blue: 0.48)
    }

    // MARK: - Left Gutter

    @ViewBuilder
    private var gutter: some View {
        if record.hasLabels {
            ViewThatFits(in: .vertical) {
                VStack(spacing: 6) {
                    typeIcon
                    labeledLightPipe
                        .frame(minHeight: 10, maxHeight: .infinity)
                    RecordLabelSummary(labels: record.labels)
                }
                .padding(.top, Design.gutterTopPadding)
                .padding(.bottom, 12)

                VStack(spacing: 2) {
                    typeIcon
                    Spacer(minLength: 2)
                    RecordLabelSummary(labels: record.labels)
                }
                .padding(.top, Design.gutterTopPadding)
                .padding(.bottom, 6)
            }
            .frame(width: Design.gutterWidth)
            .frame(maxHeight: .infinity, alignment: .top)
        } else {
            ViewThatFits(in: .vertical) {
                VStack(spacing: 6) {
                    typeIcon
                    unlabeledLightPipe
                        .frame(minHeight: 22, maxHeight: .infinity)
                }
                .padding(.top, Design.gutterTopPadding)
                .padding(.bottom, 12)

                typeIcon
                    .padding(.top, Design.gutterTopPadding)
            }
            .frame(width: Design.gutterWidth)
            .frame(maxHeight: .infinity, alignment: .top)
        }
    }

    private var typeIcon: some View {
        let iconName = record.type == .url
            ? "link"
            : record.is2DBarcode ? "qrcode" : "barcode"
        return Image(systemName: iconName)
            .font(.system(size: 15, weight: .semibold, design: .rounded))
            .foregroundStyle(gutterTint)
            .frame(width: Design.iconBoxSize, height: Design.iconBoxSize)
            .accessibilityHidden(true)
    }

    private var unlabeledLightPipe: some View {
        Capsule()
            .fill(
                LinearGradient(
                    stops: [
                        Gradient.Stop(color: gutterTint.opacity(isDark ? 0.62 : 0.52), location: 0),
                        Gradient.Stop(color: gutterTint.opacity(isDark ? 0.26 : 0.22), location: 0.55),
                        Gradient.Stop(color: gutterTint.opacity(isDark ? 0.06 : 0.05), location: 1)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .frame(width: Design.lightPipeWidth)
            .accessibilityHidden(true)
    }

    private var labeledLightPipe: some View {
        let firstLabel = record.labels.min(by: { $0.creationDate < $1.creationDate })
        let bottomColor = (firstLabel?.isBookmark == true) ? Color.accentColor : gutterTint
        return Capsule()
            .fill(
                LinearGradient(
                    colors: [
                        gutterTint.opacity(isDark ? 0.58 : 0.48),
                        bottomColor.opacity(isDark ? 0.34 : 0.28)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .frame(width: Design.lightPipeWidth)
            .accessibilityHidden(true)
    }

    // MARK: - Main Liquid Glass Card

    private var card: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                eyebrow
                headline
            }

            if let chamberText {
                detailChamber(for: chamberText)
            }
        }
        .padding(EdgeInsets(top: 14, leading: 16, bottom: 14, trailing: 16))
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(in: RoundedRectangle(cornerRadius: Design.cardCornerRadius, style: .continuous))
    }

    private var eyebrow: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            if let host = displayHost {
                HStack(spacing: 3) {
                    Text(verbatim: host.uppercased())
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 9, weight: .bold))
                        .accessibilityHidden(true)
                }
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .tracking(0.5)
                .foregroundStyle(.secondary)
            } else {
                Text(verbatim: nonURLEyebrowText.uppercased())
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .tracking(0.5)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 8)

            Text(timestampText(for: record.scannedAt))
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .layoutPriority(1)
        }
    }

    private var headline: some View {
        Text(verbatim: customTitle ?? record.stringValue)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .lineLimit(2)
            .font(
                isMonospacedHeadline
                    ? .system(.headline, design: .monospaced).weight(.bold)
                    : .avenir(.headline)
            )
            .foregroundStyle(.primary)
    }

    private func detailChamber(for text: String) -> some View {
        HStack(spacing: 0) {
            if let previewURL {
                AsyncImage(
                    url: previewURL,
                    transaction: Transaction(animation: .easeInOut(duration: 0.2))
                ) { phase in
                    switch phase {
                    case .success(let image):
                        image
                            .resizable()
                            .scaledToFill()
                            .frame(width: Design.thumbnailSize, height: Design.thumbnailSize)
                            .clipShape(
                                RoundedRectangle(
                                    cornerRadius: Design.thumbnailCornerRadius,
                                    style: .continuous
                                )
                            )
                            .padding(.trailing, 12)
                    case .empty:
                        RoundedRectangle(
                            cornerRadius: Design.thumbnailCornerRadius,
                            style: .continuous
                        )
                        .fill(.primary.opacity(0.08))
                        .frame(width: Design.thumbnailSize, height: Design.thumbnailSize)
                        .padding(.trailing, 12)
                    case .failure:
                        EmptyView()
                    @unknown default:
                        EmptyView()
                    }
                }
            }

            Text(verbatim: text)
                .multilineTextAlignment(.leading)
                .lineLimit(previewURL == nil ? 2 : 3)
                .font(
                    isMonospacedDetail
                        ? .system(.caption, design: .monospaced)
                        : .avenir(.subheadline)
                )
                .foregroundStyle(.primary.opacity(0.88))
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12))
        .background {
            RoundedRectangle(cornerRadius: Design.chamberCornerRadius, style: .continuous)
                .fill(.white.opacity(isDark ? 0.07 : 0.42))
                .overlay {
                    RoundedRectangle(cornerRadius: Design.chamberCornerRadius, style: .continuous)
                        .strokeBorder(
                            LinearGradient(
                                colors: [
                                    .white.opacity(isDark ? 0.24 : 0.78),
                                    .white.opacity(isDark ? 0.06 : 0.22)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 0.8
                        )
                }
        }
    }

    private func timestampText(for date: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) || calendar.isDateInYesterday(date) {
            return Self.relativeDateFormatter.string(from: date)
        }
        if calendar.isDate(date, equalTo: .now, toGranularity: .year) {
            return date.formatted(.dateTime.month(.abbreviated).day().hour().minute())
        }
        return date.formatted(date: .abbreviated, time: .shortened)
    }

    private static let relativeDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.doesRelativeDateFormatting = true
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter
    }()
}
