import Foundation
import SwiftData

/// One-time migration that populates `scene` and `subType` on all existing
/// Record objects that were created before Agent Focus v2.
actor MigrationService {
    static let shared = MigrationService()

    /// Call this once at app launch (e.g. from ContentView.onAppear).
    func migrateIfNeeded(context: ModelContext) async {
        // Guard: run only once per install.
        if UserDefaults.standard.bool(forKey: "agentFocusMigrated") { return }

        let descriptor = FetchDescriptor<Record>()
        guard let records = try? context.fetch(descriptor) else { return }

        for record in records {
            let (scene, subType) = mapOldCategory(record.category)
            record.scene = scene
            record.subType = subType
        }

        try? context.save()
        UserDefaults.standard.set(true, forKey: "agentFocusMigrated")
    }

    // MARK: - Private helpers

    /// Maps a legacy `category` string to the new (scene, subType) pair.
    private func mapOldCategory(_ category: String) -> (String, String) {
        switch category {
        case "food":    return ("physical", "food")
        case "scene":   return ("mental",   "environment")
        case "receipt": return ("physical", "bodyData")
        case "book":    return ("mental",   "social")
        case "nature":  return ("mental",   "environment")
        case "moment":  return ("mental",   "social")
        default:        return ("mental",   "social")
        }
    }
}
