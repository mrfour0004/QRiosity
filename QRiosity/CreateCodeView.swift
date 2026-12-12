//
//  CreateCodeView.swift
//  QRiosity
//

import AVFoundation
import SwiftData
import SwiftUI
import UIKit
import WidgetKit

// MARK: - ManualBarcodeType

/// Symbologies supported for manual barcode generation, matching `BarcodeGeneratorFactory` and
/// `AVFoundation` metadata object raw values.
enum ManualBarcodeType: String, CaseIterable, Identifiable, Sendable {
    case qrCode = "org.iso.QRCode"
    case code128 = "org.iso.Code128"
    case code39 = "org.iso.Code39"
    case aztec = "org.iso.Aztec"
    case pdf417 = "org.iso.PDF417"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .qrCode: "QR Code"
        case .code128: "Code 128"
        case .code39: "Code 39"
        case .aztec: "Aztec"
        case .pdf417: "PDF417"
        }
    }

    var is2D: Bool {
        switch self {
        case .qrCode, .aztec, .pdf417: true
        case .code128, .code39: false
        }
    }

    var placeholderSymbolName: String {
        is2D ? "qrcode" : "barcode"
    }

    var formatHint: LocalizedStringKey {
        switch self {
        case .qrCode: "Enter text, URL, or Wi-Fi credentials"
        case .code128: "Supports ASCII characters"
        case .code39: "Supports A–Z, 0–9, space, and - . $ / + %"
        case .aztec: "Enter text or pass data"
        case .pdf417: "Enter text or structured data"
        }
    }

    /// Trims surrounding whitespace and normalizes casing for symbologies that require uppercase.
    func normalizedContent(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        switch self {
        case .code39:
            return trimmed.uppercased()
        case .qrCode, .code128, .aztec, .pdf417:
            return trimmed
        }
    }
}

// MARK: - CreateCodeView

/// Liquid Glass sheet for manually creating and saving a QR code or barcode record.
///
/// Follows a top-to-bottom creation flow: symbology -> content -> optional title & labels ->
/// live barcode preview -> primary Create action, with a dedicated keyboard accessory toolbar
/// for Paste and keyboard dismissal.
struct CreateCodeView: View {
    private enum Field: Hashable {
        case content
        case title
    }

    private struct PreviewRequest: Equatable {
        let type: ManualBarcodeType
        let content: String
    }

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.barcodeImageStorage) private var barcodeImageStorage

    @Query(sort: \CodeLabel.creationDate)
    private var availableLabels: [CodeLabel]

    var onCreate: ((CodeRecord) -> Void)?

    @State private var selectedType: ManualBarcodeType = .qrCode
    @State private var contentText = ""
    @State private var titleText = ""
    @State private var selectedLabelIDs: Set<UUID> = []
    @State private var hasAppliedDefaultLabel = false
    @State private var previewImage: UIImage?
    @State private var isRenderingPreview = false
    @State private var hasEncodingError = false
    @State private var isShowingSaveError = false
    @FocusState private var focusedField: Field?

    private var normalizedContent: String {
        selectedType.normalizedContent(contentText)
    }

    private var trimmedTitle: String? {
        let trimmed = titleText.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private var canSave: Bool {
        !normalizedContent.isEmpty && previewImage != nil && !hasEncodingError && !isRenderingPreview
    }

    private var previewRequest: PreviewRequest {
        PreviewRequest(type: selectedType, content: normalizedContent)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                FlowingGradientBackground(palette: .collected)

                ScrollViewReader { scrollProxy in
                    ScrollView(showsIndicators: false) {
                        VStack(spacing: 18) {
                            typeSelector
                            contentCard
                                .id(Field.content)
                            titleCard
                                .id(Field.title)

                            if !availableLabels.isEmpty {
                                labelsSection
                            }

                            previewCard
                            createButton
                        }
                        .padding(.horizontal, 20)
                        .padding(.top, 12)
                        .padding(.bottom, 32)
                    }
                    .scrollDismissesKeyboard(.interactively)
                    .scrollEdgeEffectStyle(.soft, for: .all)
                    .safeAreaInset(edge: .bottom, spacing: 0) {
                        if focusedField != nil {
                            keyboardAccessoryBar
                                .transition(.move(edge: .bottom).combined(with: .opacity))
                        }
                    }
                    .animation(.snappy(duration: 0.25), value: focusedField)
                    .onChange(of: focusedField) { _, field in
                        guard let field else { return }
                        Task { @MainActor in
                            try? await Task.sleep(for: .milliseconds(120))
                            withAnimation(.easeOut(duration: 0.25)) {
                                scrollProxy.scrollTo(field, anchor: .center)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Create Code")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        dismiss()
                    } label: {
                        Label("Cancel", systemImage: "xmark")
                            .labelStyle(.iconOnly)
                    }
                }
            }
        }
        .task(id: previewRequest) {
            await renderPreview(for: previewRequest)
        }
        .onAppear {
            applyDefaultBookmarkSelectionIfNeeded()
        }
        .onChange(of: availableLabels.map(\.id)) { _, _ in
            applyDefaultBookmarkSelectionIfNeeded()
        }
        .alert("Unable to Save", isPresented: $isShowingSaveError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Your changes could not be saved. Please try again.")
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    // MARK: - Subviews

    private var typeSelector: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Barcode Type")
                .font(.avenir(.footnote).weight(.bold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 4)

            ScrollView(.horizontal, showsIndicators: false) {
                GlassEffectContainer(spacing: 8) {
                    HStack(spacing: 8) {
                        ForEach(ManualBarcodeType.allCases) { type in
                            let isSelected = selectedType == type
                            Button {
                                selectedType = type
                            } label: {
                                Text(type.displayName)
                                    .font(.avenir(.subheadline).weight(isSelected ? .bold : .medium))
                            }
                            .buttonStyle(CreateCodeGlassChipStyle(isSelected: isSelected))
                            .tint(isSelected ? .accentColor : .primary)
                            .accessibilityAddTraits(isSelected ? .isSelected : [])
                            .accessibilityIdentifier("barcodeType-\(type.rawValue)")
                        }
                    }
                    .padding(.vertical, 4)
                    .padding(.horizontal, 2)
                }
            }
        }
    }

    private var contentCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Content")
                .font(.avenir(.title3))
                .fontWeight(.black)
                .foregroundStyle(.primary)

            HStack(alignment: .top, spacing: 8) {
                TextField(
                    selectedType.formatHint,
                    text: $contentText,
                    axis: .vertical
                )
                .textFieldStyle(.plain)
                .font(.avenir(.body).weight(.semibold))
                .lineLimit(2...5)
                .autocorrectionDisabled()
                .textInputAutocapitalization(selectedType == .code39 ? .characters : .never)
                .focused($focusedField, equals: .content)
                .accessibilityIdentifier("createCodeContent")

                if !contentText.isEmpty {
                    Button {
                        contentText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary.opacity(0.6))
                    }
                    .transition(.scale(scale: 0.7).combined(with: .opacity))
                }
            }
            .animation(.spring(response: 0.15, dampingFraction: 0.5), value: contentText.isEmpty)

            if hasEncodingError {
                Label {
                    Text("Content cannot be encoded as \(selectedType.displayName)")
                        .font(.avenir(.caption).weight(.semibold))
                } icon: {
                    Image(systemName: "exclamationmark.triangle.fill")
                }
                .foregroundStyle(.orange)
                .accessibilityIdentifier("createCodeEncodingError")
            } else {
                Text(selectedType.formatHint)
                    .font(.avenir(.caption))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private var titleCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Title")
                .font(.avenir(.title3))
                .fontWeight(.black)
                .foregroundStyle(.primary)

            HStack(spacing: 8) {
                TextField("Title (optional)", text: $titleText)
                    .textFieldStyle(.plain)
                    .font(.avenir(.body).weight(.semibold))
                    .submitLabel(.done)
                    .onSubmit {
                        focusedField = nil
                    }
                    .focused($focusedField, equals: .title)
                    .accessibilityIdentifier("createCodeTitle")

                if !titleText.isEmpty {
                    Button {
                        titleText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary.opacity(0.6))
                    }
                    .transition(.scale(scale: 0.7).combined(with: .opacity))
                }
            }
            .animation(.spring(response: 0.15, dampingFraction: 0.5), value: titleText.isEmpty)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private var labelsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Labels")
                .font(.avenir(.footnote).weight(.bold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 4)

            ScrollView(.horizontal, showsIndicators: false) {
                GlassEffectContainer(spacing: 8) {
                    HStack(spacing: 8) {
                        ForEach(availableLabels) { label in
                            let isSelected = selectedLabelIDs.contains(label.id)
                            Button {
                                toggleLabel(label)
                            } label: {
                                CodeLabelBadge(label: label)
                                    .font(.avenir(.subheadline).weight(isSelected ? .bold : .medium))
                            }
                            .buttonStyle(CreateCodeGlassChipStyle(isSelected: isSelected))
                            .tint(isSelected ? .accentColor : .primary)
                            .accessibilityAddTraits(isSelected ? .isSelected : [])
                        }
                    }
                    .padding(.vertical, 4)
                    .padding(.horizontal, 2)
                }
            }
        }
    }

    private var previewCard: some View {
        VStack(spacing: 10) {
            Group {
                if let image = previewImage {
                    Group {
                        if selectedType.is2D {
                            Image(uiImage: image)
                                .interpolation(.none)
                                .resizable()
                                .scaledToFit()
                                .frame(maxWidth: 156, maxHeight: 156)
                        } else {
                            Image(uiImage: image)
                                .interpolation(.none)
                                .resizable()
                                .scaledToFit()
                                .frame(maxWidth: .infinity, maxHeight: 84)
                                .padding(.horizontal, 8)
                        }
                    }
                    .padding(14)
                    .background(
                        Color.white.opacity(0.94),
                        in: RoundedRectangle(cornerRadius: 18, style: .continuous)
                    )
                    .environment(\.colorScheme, .light)
                } else if hasEncodingError {
                    VStack(spacing: 8) {
                        Image(systemName: "exclamationmark.triangle")
                            .font(.system(size: 32, weight: .medium))
                            .foregroundStyle(.orange)
                        Text("Content cannot be encoded as \(selectedType.displayName)")
                            .font(.avenir(.subheadline).weight(.semibold))
                            .foregroundStyle(.primary)
                            .multilineTextAlignment(.center)
                    }
                    .padding(.horizontal, 16)
                } else if isRenderingPreview {
                    ProgressView()
                } else {
                    VStack(spacing: 10) {
                        Image(systemName: selectedType.placeholderSymbolName)
                            .font(.system(size: 40, weight: .light))
                            .foregroundStyle(.secondary)
                        Text("Enter content to preview")
                            .font(.avenir(.subheadline).weight(.medium))
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 176)

            Text(selectedType.displayName)
                .font(.avenir(.caption).weight(.bold))
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 16)
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity)
        .glassEffect(in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("createCodePreview")
    }

    private var createButton: some View {
        Button {
            focusedField = nil
            saveRecord()
        } label: {
            Text("Create Code")
                .font(.avenir(.headline).weight(.bold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
        }
        .controlSize(.large)
        .buttonStyle(.glassProminent)
        .disabled(!canSave)
        .padding(.top, 4)
        .accessibilityIdentifier("saveCreatedCode")
    }

    private var keyboardAccessoryBar: some View {
        GlassEffectContainer(spacing: 8) {
            HStack(spacing: 8) {
                if focusedField == .content {
                    Button {
                        pasteFromClipboard()
                    } label: {
                        Label("Paste", systemImage: "doc.on.clipboard")
                    }
                    .buttonStyle(.glass)
                    .accessibilityIdentifier("pasteCodeContent")
                }

                Spacer()

                if focusedField == .content {
                    Button {
                        focusedField = .title
                    } label: {
                        Image(systemName: "chevron.down")
                    }
                    .buttonStyle(.glass)
                    .buttonBorderShape(.circle)
                    .accessibilityLabel("Title")
                }

                Button("Done") {
                    focusedField = nil
                }
                .fontWeight(.semibold)
                .buttonStyle(.glass)
                .accessibilityIdentifier("dismissCreateCodeKeyboard")
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
        .padding(.bottom, 10)
    }

    // MARK: - Actions

    private func pasteFromClipboard() {
        guard let pasted = UIPasteboard.general.string, !pasted.isEmpty else { return }
        contentText = pasted
    }

    private func applyDefaultBookmarkSelectionIfNeeded() {
        guard !hasAppliedDefaultLabel,
            let bookmark = availableLabels.first(where: { $0.isBookmark })
        else {
            return
        }
        selectedLabelIDs.insert(bookmark.id)
        hasAppliedDefaultLabel = true
    }

    private func toggleLabel(_ label: CodeLabel) {
        if selectedLabelIDs.contains(label.id) {
            selectedLabelIDs.remove(label.id)
        } else {
            selectedLabelIDs.insert(label.id)
        }
    }

    private func renderPreview(for request: PreviewRequest) async {
        guard !request.content.isEmpty else {
            previewImage = nil
            hasEncodingError = false
            isRenderingPreview = false
            return
        }

        isRenderingPreview = true
        hasEncodingError = false
        try? await Task.sleep(for: .milliseconds(80))
        guard !Task.isCancelled else { return }

        let rendered = await CreateCodePreviewRenderer.shared.image(
            type: request.type.rawValue,
            content: request.content
        )
        guard !Task.isCancelled else { return }

        previewImage = rendered
        hasEncodingError = rendered == nil
        isRenderingPreview = false
    }

    private func saveRecord() {
        let finalContent = normalizedContent
        guard !finalContent.isEmpty, let renderedImage = previewImage else { return }

        let selectedLabels = availableLabels.filter { selectedLabelIDs.contains($0.id) }
        let record = CodeRecord(
            stringValue: finalContent,
            metadataObjectType: selectedType.rawValue,
            scannedAt: Date()
        )
        record.title = trimmedTitle

        do {
            try modelContext.transaction {
                modelContext.insert(record)
                if !selectedLabels.isEmpty {
                    record.labels = selectedLabels
                }
                try modelContext.save()
            }

            if !selectedLabels.isEmpty {
                barcodeImageStorage.saveImage(
                    renderedImage,
                    barcodeType: record.metadataObjectType,
                    stringValue: record.stringValue
                )
                WidgetCenter.shared.reloadAllTimelines()
            }

            if let url = record.url, record.title == nil {
                fetchLinkMetadata(for: record, url: url)
            }

            onCreate?(record)
            dismiss()
        } catch {
            modelContext.rollback()
            isShowingSaveError = true
        }
    }

    private func fetchLinkMetadata(for record: CodeRecord, url: URL) {
        let context = modelContext
        Task { @MainActor in
            guard let metadata = try? await LinkMetadataFetcher.fetchMetadata(from: url) else {
                return
            }
            if record.title == nil {
                record.updateMetadata(
                    title: metadata.title,
                    description: metadata.description,
                    previewImageURLString: metadata.previewImageURL
                )
                try? context.save()
            }
        }
    }
}

// MARK: - CreateCodeGlassChipStyle

private struct CreateCodeGlassChipStyle: PrimitiveButtonStyle {
    let isSelected: Bool

    func makeBody(configuration: Configuration) -> some View {
        if isSelected {
            Button(configuration)
                .buttonStyle(.glassProminent)
        } else {
            Button(configuration)
                .buttonStyle(.glass)
        }
    }
}

// MARK: - CreateCodePreviewRenderer

private actor CreateCodePreviewRenderer {
    static let shared = CreateCodePreviewRenderer()

    func image(type: String, content: String) -> UIImage? {
        BarcodeGeneratorFactory.makeGenerator(type: type)?.generateImage(from: content)
    }
}
