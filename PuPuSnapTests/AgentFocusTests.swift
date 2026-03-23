import XCTest
import SwiftData
@testable import PuPuSnap

final class AgentFocusTests: XCTestCase {

    // MARK: - Classification Tests

    func testSubTypeEnum() {
        XCTAssertEqual(SubType.food.scene, "physical")
        XCTAssertEqual(SubType.exercise.scene, "physical")
        XCTAssertEqual(SubType.bodyData.scene, "physical")
        XCTAssertEqual(SubType.environment.scene, "mental")
        XCTAssertEqual(SubType.social.scene, "mental")
        XCTAssertEqual(SubType.moodCheck.scene, "mental")
    }

    // MARK: - Record Model Tests

    func testRecordGenericDecoder() {
        let record = Record(
            photoPath: "test.jpg",
            category: "food",
            title: "Test",
            confidence: 0.9,
            primaryDataJSON: """
            {"calories": 500, "protein_g": 20, "carbs_g": 60, "fat_g": 15}
            """,
            scene: "physical",
            subType: "food"
        )

        let foodData = record.decoded(Record.FoodData.self)
        XCTAssertNotNil(foodData)
        XCTAssertEqual(foodData?.calories, 500)
    }

    func testRecordSceneBadge() {
        let physicalRecord = Record(
            photoPath: "test.jpg",
            category: "food",
            title: "Test",
            confidence: 0.9,
            primaryDataJSON: "{}",
            scene: "physical",
            subType: "food"
        )
        XCTAssertEqual(physicalRecord.sceneBadge, "🏃‍♂️")

        let mentalRecord = Record(
            photoPath: "test.jpg",
            category: "scene",
            title: "Test",
            confidence: 0.9,
            primaryDataJSON: "{}",
            scene: "mental",
            subType: "environment"
        )
        XCTAssertEqual(mentalRecord.sceneBadge, "🧠")
    }

    func testSubtitleTextForSubTypes() {
        // Test food subtitle
        let foodRecord = Record(
            photoPath: "test.jpg",
            category: "food",
            title: "牛肉面",
            confidence: 0.9,
            primaryDataJSON: """
            {"calories": 520, "protein_g": 18, "carbs_g": 72, "fat_g": 14}
            """,
            scene: "physical",
            subType: "food"
        )
        XCTAssertTrue(foodRecord.subtitleText.contains("520"))
        XCTAssertTrue(foodRecord.subtitleText.contains("kcal"))

        // Test exercise subtitle
        let exerciseRecord = Record(
            photoPath: "test.jpg",
            category: "moment",
            title: "晨跑",
            confidence: 0.85,
            primaryDataJSON: """
            {"activity": "跑步", "duration_min": 30, "calories_burned": 280}
            """,
            scene: "physical",
            subType: "exercise"
        )
        XCTAssertTrue(exerciseRecord.subtitleText.contains("跑步"))
        XCTAssertTrue(exerciseRecord.subtitleText.contains("30"))
    }

    // MARK: - Migration Tests

    func testCategoryMapping() {
        // Test the mapping logic that would be used in MigrationService
        let mappings: [(String, String, String)] = [
            ("food", "physical", "food"),
            ("scene", "mental", "environment"),
            ("receipt", "physical", "bodyData"),
            ("book", "mental", "social"),
            ("nature", "mental", "environment"),
            ("moment", "mental", "social"),
        ]

        for (oldCategory, expectedScene, expectedSubType) in mappings {
            // Simulate the mapping logic
            let (scene, subType): (String, String) = {
                switch oldCategory {
                case "food": return ("physical", "food")
                case "scene": return ("mental", "environment")
                case "receipt": return ("physical", "bodyData")
                case "book": return ("mental", "social")
                case "nature": return ("mental", "environment")
                case "moment": return ("mental", "social")
                default: return ("mental", "social")
                }
            }()

            XCTAssertEqual(scene, expectedScene, "Failed for \(oldCategory)")
            XCTAssertEqual(subType, expectedSubType, "Failed for \(oldCategory)")
        }
    }

    // MARK: - Prompt Tests

    func testAnalysisPromptsExist() {
        let subTypes: [SubType] = [.food, .exercise, .bodyData, .environment, .social, .moodCheck]

        for subType in subTypes {
            let prompt = AnalysisPrompt.systemPrompt(for: subType)
            XCTAssertFalse(prompt.isEmpty, "Prompt should not be empty for \(subType)")
            XCTAssertTrue(prompt.contains("JSON"), "Prompt should mention JSON for \(subType)")
        }
    }

    func testSnapResultCreation() {
        let result = SnapResult(
            scene: "physical",
            subType: "food",
            title: "Test Food",
            confidence: 0.95,
            primaryDataJSON: "{}",
            captionXHS: nil,
            captionWechat: nil,
            healthTag: "均衡",
            suggestion: "今日营养充足",
            moodScore: nil,
            reflectionPrompt: nil,
            mindfulnessPrompt: nil
        )

        XCTAssertEqual(result.scene, "physical")
        XCTAssertEqual(result.subType, "food")
        XCTAssertEqual(result.healthTag, "均衡")
    }
}
