import Foundation
import SwiftData

@Model
final class Record {
    var id: UUID
    var createdAt: Date
    var photoPath: String
    var category: String   // food | scene | receipt | book | nature | moment (legacy)
    /// Agent Focus v2: top-level scene context. Values: "physical" | "mental"
    var scene: String?
    /// Agent Focus v2: data subtype. Values: "food" | "exercise" | "bodyData" | "environment" | "social" | "moodCheck"
    var subType: String?
    var title: String
    var confidence: Double
    var primaryDataJSON: String
    var captionXHS: String?
    var captionWechat: String?
    /// User's mood reflection / insight for this moment (v3)
    var moodReflection: String?

    init(
        photoPath: String,
        category: String,
        title: String,
        confidence: Double,
        primaryDataJSON: String,
        captionXHS: String? = nil,
        captionWechat: String? = nil,
        moodReflection: String? = nil,
        scene: String = "mental",
        subType: String = "social"
    ) {
        self.id = UUID()
        self.createdAt = Date()
        self.photoPath = photoPath
        self.category = category
        self.title = title
        self.confidence = confidence
        self.primaryDataJSON = primaryDataJSON
        self.captionXHS = captionXHS
        self.captionWechat = captionWechat
        self.moodReflection = moodReflection
        self.scene = scene
        self.subType = subType
    }

    // MARK: - Per-category primary_data structs (legacy)

    struct FoodData: Codable {
        var calories: Int
        var protein_g: Double
        var carbs_g: Double
        var fat_g: Double
        var portion_note: String?
    }

    struct SceneData: Codable {
        var description: String
        var mood: String?
        var time_of_day: String?
    }

    struct BookData: Codable {
        var author: String
        var genre: String?
        var synopsis_one_line: String?
    }

    struct ReceiptData: Codable {
        var merchant: String
        var amount: Double?
        var currency: String?
    }

    struct NatureData: Codable {
        var species: String
        var interesting_fact: String?
    }

    // MARK: - Agent Focus v2 primary_data structs

    /// Physical activity / workout data
    struct ExerciseData: Codable {
        var activity: String
        var duration_min: Int
        var calories_burned: Int?
        var intensity: String?
    }

    /// Body metric measurement (weight, BP, steps, etc.)
    struct BodyData: Codable {
        var metric: String
        var value: Double
        var unit: String
        var trend: String?
        var trend_period: String?
    }

    /// AI-detected mood / mental state
    struct MoodData: Codable {
        var detected_mood: String
        var energy_level: Int?
        var suggested_action: String?
        var mood_score: Double?
    }

    // MARK: - Generic decoder (replaces 5 duplicate methods)

    /// Decode primaryDataJSON into any Decodable type.
    func decoded<T: Decodable>(_ type: T.Type) -> T? {
        guard let data = primaryDataJSON.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    // MARK: - Computed properties

    /// Badge emoji representing the top-level scene.
    /// Falls back to legacy category mapping if scene is not set.
    var sceneBadge: String {
        // Use stored scene if available, otherwise infer from legacy category
        let effectiveScene = scene ?? inferSceneFromCategory()
        switch effectiveScene {
        case "physical": return "🏃‍♂️"
        case "mental":   return "🧠"
        default:         return "📷"
        }
    }

    /// Infer scene from legacy category for backward compatibility
    private func inferSceneFromCategory() -> String {
        switch category {
        case "food", "receipt": return "physical"
        default: return "mental"
        }
    }

    var categoryEmoji: String {
        // Prefer subType-based emoji for v2 records; fall back to legacy category.
        let effectiveSubType = subType ?? inferSubTypeFromCategory()
        switch effectiveSubType {
        case "food":        return "🍽"
        case "exercise":    return "🏋️"
        case "bodyData":    return "🧾"
        case "environment": return "🌅"
        case "social":      return "💬"
        case "moodCheck":   return "🧠"
        default:            return "📷"
        }
    }

    /// Infer subType from legacy category for backward compatibility
    private func inferSubTypeFromCategory() -> String {
        switch category {
        case "food":    return "food"
        case "scene":   return "environment"
        case "receipt": return "bodyData"
        case "book":    return "social"
        case "nature":  return "environment"
        case "moment":  return "social"
        default:        return "social"
        }
    }

    var subtitleText: String {
        // v2 subType paths with fallback to legacy category
        let effectiveSubType = subType ?? inferSubTypeFromCategory()
        switch effectiveSubType {
        case "food":
            if let food = decoded(FoodData.self) {
                return "\(food.calories) kcal · 蛋白质 \(Int(food.protein_g))g"
            }
        case "exercise":
            if let ex = decoded(ExerciseData.self) {
                let kcal = ex.calories_burned.map { " · \($0) kcal" } ?? ""
                return "\(ex.activity) \(ex.duration_min) min\(kcal)"
            }
        case "bodyData":
            if let body = decoded(BodyData.self) {
                return "\(body.metric): \(body.value) \(body.unit)"
            }
        case "environment", "social":
            // Prefer mood reflection over legacy captions
            return moodReflection ?? captionWechat ?? captionXHS?.prefix(30).description ?? ""
        case "moodCheck":
            if let mood = decoded(MoodData.self) {
                return mood.detected_mood + (mood.suggested_action.map { " · \($0)" } ?? "")
            }
        default: break
        }
        return ""
    }
}
