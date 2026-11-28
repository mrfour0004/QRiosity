//
//  HistoryView.swift
//  QRiosity
//
//  Created by mrfour on 2020/9/9.
//

import SwiftData
import SwiftUI

struct HistoryView: View {
    @Environment(\.modelContext) private var modelContext

    @Query(filter: #Predicate<CodeRecord> { $0.isDeletedFromHistory == false }, sort: \CodeRecord.scannedAt, order: .reverse)
    private var records: [CodeRecord]

    @State private var showingDeleteConfirmation = false
    @State private var saveFailed = false
    @State private var recordIDWithRevealedActions: CodeRecord.ID?

    private func deleteAll() {
        do { try LabelStore.clearHistory(records, in: modelContext) }
        catch { saveFailed = true }
    }

    /// Removes a record from History using the same rules as deleting all history.
    private func delete(_ record: CodeRecord) {
        do { try LabelStore.clearHistory([record], in: modelContext) }
        catch { saveFailed = true }
    }

    var body: some View {
        NavigationView {
            ZStack {
                FlowingGradientBackground(palette: .history)

                if records.isEmpty {
                    EmptyStateView(
                        title: "No records, yet!",
                        message: "Start scanning QR codes and barcodes to see your history here."
                    )
                    .padding(.bottom, 24)
                } else {
                    ScrollView(showsIndicators: false) {
                        LazyVStack(alignment: .leading, spacing: 16) {
                            ForEach(records, id: \.id) { record in
                                SwipeToDeleteRow(
                                    id: record.id,
                                    revealedID: $recordIDWithRevealedActions,
                                    onDelete: { delete(record) }
                                ) {
                                    RecordListItem(record: record)
                                }
                            }
                        }
                        .padding()
                    }
                    .onScrollPhaseChange { _, phase in
                        if phase == .interacting { recordIDWithRevealedActions = nil }
                    }
                }
            }
            .alert("Unable to Save", isPresented: $saveFailed) {
                Button("OK", role: .cancel) {}
            } message: { Text("Your changes could not be saved. Please try again.") }
            .leadingNavigationTitle("History")
            .scrollEdgeEffectStyle(.soft, for: .all)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(role: .destructive) {
                        showingDeleteConfirmation = true
                    } label: {
                        Label("Empty", systemImage: "trash.fill")
                            .labelStyle(.iconOnly)
                    }
                    .disabled(records.isEmpty)
                    .confirmationDialog("Delete All History", isPresented: $showingDeleteConfirmation) {
                        Button("Delete All", role: .destructive) {
                            deleteAll()
                        }
                    } message: {
                        Text("Codes with labels will be kept. Other codes will be deleted.")
                    }
                }
            }
        }
    }
}

struct HistoryView_Previews: PreviewProvider {
    static var previews: some View {
        HistoryView()
            .modelContainer(PersistenceController.preview.modelContainer)
    }
}
