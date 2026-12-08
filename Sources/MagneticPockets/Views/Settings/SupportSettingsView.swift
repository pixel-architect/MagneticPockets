import AppKit
import SwiftUI

/// Support tab. MagneticPockets is completely free; if it saves you time,
/// you can buy a coffee. The button opens the configured Buy Me a Coffee page.
struct SupportSettingsView: View {
    /// 👉 Your Buy Me a Coffee handle (the part after buymeacoffee.com/).
    private static let handle = "iamrakesh1m"
    static let coffeeURL = URL(string: "https://buymeacoffee.com/\(handle)")!

    var body: some View {
        VStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 1.0, green: 0.91, blue: 0.28),
                                Color(red: 1.0, green: 0.80, blue: 0.0),
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: 64, height: 64)
                Image(systemName: "cup.and.saucer.fill")
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundStyle(.black.opacity(0.75))
            }

            Text("MagneticPockets is free")
                .font(.title3.bold())

            Text("Every tool and feature is unlocked for everyone. If this app saves you time, you can buy me a coffee — it keeps development going.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 360)

            Button {
                NSWorkspace.shared.open(Self.coffeeURL)
            } label: {
                Label("Buy Me a Coffee", systemImage: "cup.and.saucer.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 9)
                    .background(Capsule().fill(Color(red: 1.0, green: 0.87, blue: 0.0)))
            }
            .buttonStyle(.plain)
            .help("buymeacoffee.com/\(Self.handle)")

            Text("buymeacoffee.com/\(Self.handle)")
                .font(.caption)
                .foregroundStyle(.secondary)
                .textSelection(.enabled)

            Text("Thank you for supporting the project ♥")
                .font(.caption)
                .foregroundStyle(.tertiary)

            Spacer(minLength: 0)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
