import Foundation

/// One collected item in a Cross-App Bridge batch (roadmap Phase 3).
struct BridgeItem: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var content: String
    /// App that was frontmost when the item was collected (best effort).
    var sourceAppName: String? = nil
    var createdAt: Date = .now
}
