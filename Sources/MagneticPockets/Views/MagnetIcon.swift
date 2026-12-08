import AppKit
import SwiftUI

/// The magnet mark, used both in the menu bar and in the pocket header.
///
/// This OS's SF Symbols catalog has no "magnet" symbol (probed via
/// `NSImage(systemSymbolName:)` — it returns nil, which would make a
/// `MenuBarExtra(systemImage:)` item invisible). We draw a template
/// magnet instead (see MagnetMark.swift) and switch to the SF symbol
/// automatically if a future symbol catalog ships one.
struct MagnetIcon: View {
    var size: CGFloat = 14

    private static let symbolName: String? =
        NSImage(systemSymbolName: "magnet", accessibilityDescription: nil) != nil ? "magnet" : nil

    var body: some View {
        Group {
            if let name = Self.symbolName {
                Image(systemName: name)
                    .font(.system(size: size, weight: .bold))
            } else {
                Image(nsImage: MagnetMark.image)
                    .resizable()
                    .renderingMode(.template)
                    .interpolation(.high)
                    .frame(width: size, height: size)
            }
        }
        .accessibilityLabel("MagneticPockets")
    }
}
