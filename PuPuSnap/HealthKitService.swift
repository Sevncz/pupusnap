import Foundation
import HealthKit

/// Writes dietary calorie data to HealthKit.
///
/// ⚠️ MANUAL SETUP REQUIRED before use:
/// 1. In Xcode: Target → Signing & Capabilities → + Capability → HealthKit
/// 2. In project.pbxproj: add INFOPLIST_KEY_NSHealthUpdateUsageDescription for all configs
///
/// This service is NOT @MainActor — HKHealthStore operations run on their own queues.
final class HealthKitService {
    static let shared = HealthKitService()
    private let store = HKHealthStore()
    private let calorieType = HKQuantityType(.dietaryEnergyConsumed)

    private init() {}

    // MARK: - Authorization

    /// Request HealthKit write permission for dietary energy. Safe to call multiple times.
    func requestAuthorization() async throws {
        guard HKHealthStore.isHealthDataAvailable() else { return }
        try await store.requestAuthorization(toShare: [calorieType], read: [])
    }

    /// Returns true if the app has write permission for dietary energy.
    var isAuthorized: Bool {
        guard HKHealthStore.isHealthDataAvailable() else { return false }
        return store.authorizationStatus(for: calorieType) == .sharingAuthorized
    }

    // MARK: - Write

    /// Save a dietary calorie sample to HealthKit.
    /// Silently skips if HealthKit is unavailable or permission is not granted.
    func saveCalories(_ calories: Int, date: Date) async {
        guard HKHealthStore.isHealthDataAvailable() else { return }
        guard isAuthorized else { return }
        guard calories > 0 else { return }

        let quantity = HKQuantity(unit: .kilocalorie(), doubleValue: Double(calories))
        let sample = HKQuantitySample(
            type: calorieType,
            quantity: quantity,
            start: date,
            end: date
        )
        do {
            try await store.save(sample)
        } catch {
            // Non-fatal — HealthKit write failure should not surface to the user
            print("HealthKitService.saveCalories error: \(error)")
        }
    }
}
