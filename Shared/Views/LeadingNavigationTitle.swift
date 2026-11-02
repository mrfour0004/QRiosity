import SwiftUI

extension View {
    /// Shows a large, leading-aligned navigation title that stays in place while content scrolls.
    func leadingNavigationTitle(_ title: LocalizedStringResource) -> some View {
        navigationTitle(Text(title))
            .toolbarTitleDisplayMode(.inline)
            .toolbar(removing: .title)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Text(title)
                        .font(.title.bold())
                        .fixedSize()
                        .accessibilityAddTraits(.isHeader)
                }
                .sharedBackgroundVisibility(.hidden)
            }
    }
}
