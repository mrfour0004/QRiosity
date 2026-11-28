import SwiftData
import SwiftUI

// MARK: - CollectedList

struct CollectedList: View {
    @Query(sort: \CodeLabel.creationDate) private var labels: [CodeLabel]
    @State private var selectedLabelID: UUID?
    @State private var isManagingLabels = false

    var body: some View {
        NavigationView {
            LabeledRecordsView(labelID: selectedLabelID) {
                LabelFilterBar(labels: labels, selection: $selectedLabelID)
                    .accessibilityIdentifier("labelFilterBar")
            }
            .background { FlowingGradientBackground(palette: .collected) }
            .leadingNavigationTitle(.collected)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { isManagingLabels = true } label: {
                        Label("Manage Labels", systemImage: "slider.horizontal.3")
                    }
                }
            }
            .sheet(isPresented: $isManagingLabels) { LabelManagementView() }
            .onChange(of: labels.map(\.id)) { _, ids in
                if let selectedLabelID, !ids.contains(selectedLabelID) { self.selectedLabelID = nil }
            }
        }
    }
}

// MARK: - LabelFilterBar

private struct LabelFilterBar: View {
    let labels: [CodeLabel]
    @Binding var selection: UUID?

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Button { selection = nil } label: { Text("All") }
                    .tint(selection == nil ? .accentColor : .secondary)
                    .accessibilityAddTraits(selection == nil ? .isSelected : [])
                    .buttonStyle(LabelFilterButtonStyle(isSelected: selection == nil))
                ForEach(labels) { label in
                    Button { selection = label.id } label: {
                        Label {
                            if label.title != nil { CodeLabelTitle(label: label) }
                        } icon: { Image(systemName: label.displaySymbolName) }
                    }
                    .buttonStyle(LabelFilterButtonStyle(isSelected: selection == label.id))
                    .tint(selection == label.id ? .accentColor : .secondary)
                    .accessibilityLabel(CodeLabelTitle(label: label).text)
                    .accessibilityAddTraits(selection == label.id ? .isSelected : [])
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 8)
        }
    }
}

// MARK: - LabelFilterButtonStyle

/// A glass button style that emphasizes the selected label filter.
private struct LabelFilterButtonStyle: PrimitiveButtonStyle {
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

// MARK: - LabeledRecordsView

private struct LabeledRecordsView<FilterBar: View>: View {
    @Query private var records: [CodeRecord]
    private let filterBar: FilterBar

    init(labelID: UUID?, @ViewBuilder filterBar: () -> FilterBar) {
        self.filterBar = filterBar()
        let predicate: Predicate<CodeRecord>
        if let labelID {
            predicate = #Predicate { $0.labels.contains { $0.id == labelID } }
        } else {
            predicate = #Predicate { !$0.labels.isEmpty }
        }
        _records = Query(filter: predicate, sort: \CodeRecord.scannedAt, order: .reverse)
    }

    var body: some View {
        GeometryReader { geometry in
            ScrollView(showsIndicators: false) {
                GlassEffectContainer {
                    LazyVStack(alignment: .leading, spacing: 16) {
                        ForEach(records) { record in
                            RecordListItem(record: record)
                        }
                    }
                    .padding()
                }
                .frame(minHeight: geometry.size.height, alignment: .top)
            }
            .accessibilityIdentifier("collectedScrollView")
            .scrollEdgeEffectStyle(.soft, for: .all)
            .safeAreaBar(edge: .top) { filterBar }
        }
        // Keep the empty state outside the filter bar's inset so it lines up with History.
        .background {
            if records.isEmpty {
                EmptyStateView(title: "No Labeled Codes", message: "Add labels to a code from its details or History.")
                    .padding(.bottom, 24)
            }
        }
    }
}
