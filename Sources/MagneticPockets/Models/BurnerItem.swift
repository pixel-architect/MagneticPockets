import Foundation

/// One file on the Temporary File Burner shelf.
///
/// `filePath` always points at the app's own COPY in
/// `~/Library/Caches/MagneticPockets/Burner/` — burning an item deletes that
/// copy only and never touches the user's original file.
struct BurnerItem: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var fileName: String
    var filePath: String
    var createdAt: Date = .now
    var expiresAt: Date
    var burnAfterDrag: Bool = false
}
