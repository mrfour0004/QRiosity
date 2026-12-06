import SwiftUI

extension EnvironmentValues {
    /// A Boolean value indicating whether the enclosing `DewTab` is currently selected.
    ///
    /// Defaults to `true` when accessed outside a ``DewTabView`` so standalone views remain active.
    @Entry public var isDewTabSelected: Bool = true
}
