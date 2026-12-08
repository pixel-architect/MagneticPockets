import SwiftUI

/// Shared layout constants for the drawer UI. Introduced in the UI cleanup
/// batch so spacing and corner radii stop drifting between cards.
enum LayoutTokens {
    static let cardCornerRadius: CGFloat = 12
    static let controlCornerRadius: CGFloat = 8
    static let cardSpacing: CGFloat = 12
    static let contentPadding: CGFloat = 16
    static let compactSpacing: CGFloat = 8
}
