import SwiftUI

/// Displays category-specific content for a SnapResult.
struct RecordContentView: View {
    let result: SnapResult
    var todayCalories: Int = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Category-specific data
            switch result.subType {
            case "food":        foodContent()
            case "exercise":    exerciseContent()
            case "bodyData":    bodyDataContent()
            default:            EmptyView()
            }

            // Mood Reflection (v3 - main feature)
            if let reflection = result.moodReflection {
                moodReflectionContent(reflection)
            }
        }
    }

    // MARK: - Food

    @ViewBuilder
    func foodContent() -> some View {
        let food = parseFoodData()

        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
            NutrientCell(label: "热量 kcal", value: food.calories.map { "\($0)" } ?? "—", highlight: true)
            NutrientCell(label: "蛋白质 g",  value: food.protein.map { String(format: "%.0f", $0) } ?? "—")
            NutrientCell(label: "碳水 g",    value: food.carbs.map { String(format: "%.0f", $0) } ?? "—")
            NutrientCell(label: "脂肪 g",    value: food.fat.map { String(format: "%.0f", $0) } ?? "—")
        }

        if let note = food.note {
            Text(note)
                .font(.caption)
                .foregroundColor(.secondary)
        }

        let newTotal = todayCalories + (food.calories ?? 0)
        let goal = 2000
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("今日累计")
                    .font(.caption).foregroundColor(.secondary)
                Spacer()
                Text("\(newTotal) / \(goal) kcal")
                    .font(.caption).bold()
            }
            ProgressView(value: Double(min(newTotal, goal)), total: Double(goal))
                .tint(newTotal > goal ? .orange : .green)
        }
        .padding(12)
        .background(Color(.systemGray6))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    private struct FoodInfo {
        var calories: Int?; var protein: Double?; var carbs: Double?; var fat: Double?; var note: String?
    }
    private func parseFoodData() -> FoodInfo {
        guard let data = result.primaryDataJSON.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return FoodInfo()
        }
        return FoodInfo(
            calories: json["calories"] as? Int,
            protein:  json["protein_g"] as? Double,
            carbs:    json["carbs_g"] as? Double,
            fat:      json["fat_g"] as? Double,
            note:     json["portion_note"] as? String
        )
    }

    // MARK: - Exercise

    @ViewBuilder
    func exerciseContent() -> some View {
        let exercise = parseExerciseData()
        VStack(alignment: .leading, spacing: 12) {
            if let type_ = exercise.exerciseType {
                InfoRow(label: "运动", value: type_)
            }
            HStack(spacing: 10) {
                if let duration = exercise.durationMinutes {
                    NutrientCell(label: "时长 min", value: "\(duration)", highlight: true)
                }
                if let burned = exercise.caloriesBurned {
                    NutrientCell(label: "消耗 kcal", value: "\(burned)")
                }
            }
            if let note = exercise.note {
                Text(note)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
    }

    private struct ExerciseInfo {
        var exerciseType: String?; var durationMinutes: Int?; var caloriesBurned: Int?; var note: String?
    }
    private func parseExerciseData() -> ExerciseInfo {
        guard let data = result.primaryDataJSON.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return ExerciseInfo()
        }
        return ExerciseInfo(
            exerciseType:    json["exercise_type"] as? String,
            durationMinutes: json["duration_minutes"] as? Int,
            caloriesBurned:  json["calories_burned"] as? Int,
            note:            json["note"] as? String
        )
    }

    // MARK: - Body Data

    @ViewBuilder
    func bodyDataContent() -> some View {
        let bd = parseBodyData()
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                if let value = bd.value, let unit = bd.unit {
                    NutrientCell(label: unit, value: value, highlight: true)
                }
                if let trend = bd.trend {
                    VStack(spacing: 4) {
                        Image(systemName: trend == "up" ? "arrow.up.circle.fill"
                                         : trend == "down" ? "arrow.down.circle.fill"
                                         : "minus.circle.fill")
                            .font(.title2)
                            .foregroundColor(trend == "up" ? .orange : trend == "down" ? .green : .secondary)
                        Text(trend == "up" ? "上升" : trend == "down" ? "下降" : "平稳")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(Color(.systemGray6))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                }
            }
            if let note = bd.note {
                Text(note)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
    }

    private struct BodyDataInfo {
        var value: String?; var unit: String?; var trend: String?; var note: String?
    }
    private func parseBodyData() -> BodyDataInfo {
        guard let data = result.primaryDataJSON.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return BodyDataInfo()
        }
        let rawValue = json["value"]
        let valueStr: String?
        if let d = rawValue as? Double {
            valueStr = String(format: "%.1f", d)
        } else if let i = rawValue as? Int {
            valueStr = "\(i)"
        } else {
            valueStr = rawValue as? String
        }
        return BodyDataInfo(
            value: valueStr,
            unit:  json["unit"] as? String,
            trend: json["trend"] as? String,
            note:  json["note"] as? String
        )
    }

    // MARK: - Mood Reflection

    @ViewBuilder
    func moodReflectionContent(_ reflection: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: "heart.fill")
                    .foregroundColor(.pink)
                Text("心情感悟")
                    .font(.caption)
                    .foregroundColor(.pink)
                Spacer()
            }

            Text(reflection)
                .font(.body)
                .fixedSize(horizontal: false, vertical: true)
                .lineSpacing(4)
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color.pink.opacity(0.08))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.pink.opacity(0.2), lineWidth: 1)
        )
    }
}

// MARK: - Shared Sub-components

struct NutrientCell: View {
    let label: String
    let value: String
    var highlight = false
    @Environment(\.colorScheme) var colorScheme

    var body: some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.title3).bold()
                .foregroundColor(highlight ? (colorScheme == .dark ? .black : .white) : .primary)
            Text(label)
                .font(.caption2)
                .foregroundColor(highlight ? (colorScheme == .dark ? Color.black.opacity(0.6) : Color.white.opacity(0.8)) : .secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(highlight ? Color.primary : Color(.systemGray6))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }
}

struct InfoRow: View {
    let label: String
    let value: String

    var body: some View {
        HStack {
            Text(label)
                .font(.caption).foregroundColor(.secondary)
                .frame(width: 48, alignment: .leading)
            Text(value)
                .font(.body)
        }
    }
}
