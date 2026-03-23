import Foundation

enum SubType: String {
    case food = "food"
    case exercise = "exercise"
    case bodyData = "bodyData"
    case environment = "environment"
    case social = "social"
    case moodCheck = "moodCheck"

    var scene: String {
        switch self {
        case .food, .exercise, .bodyData: return "physical"
        case .environment, .social, .moodCheck: return "mental"
        }
    }
}

enum AnalysisPrompt {
    static func systemPrompt(for subType: SubType) -> String {
        switch subType {
        case .food:
            return """
            你是专业营养师。分析食物图片，返回JSON：
            {
              "title": "菜品名称",
              "confidence": 0.95,
              "primary_data": {
                "calories": 520,
                "protein_g": 18.5,
                "carbs_g": 72.0,
                "fat_g": 14.2,
                "portion_note": "按1人份约350g估算"
              },
              "health_tag": "均衡",
              "suggestion": "今日蛋白质摄入充足"
            }
            caption_xhs 和 caption_wechat 设为 null
            """

        case .exercise:
            return """
            你是运动教练。分析运动场景，返回JSON：
            {
              "title": "运动类型",
              "confidence": 0.9,
              "primary_data": {
                "activity": "跑步/游泳/健身等",
                "duration_min": 30,
                "calories_burned": 280,
                "intensity": "moderate/high/low"
              }
            }
            caption_xhs 和 caption_wechat 设为 null
            """

        case .bodyData:
            return """
            你是健康数据分析师。分析身体测量数据，返回JSON：
            {
              "title": "测量类型",
              "confidence": 0.95,
              "primary_data": {
                "metric": "体重/体脂率/血压等",
                "value": 68.5,
                "unit": "kg/%/mmHg等",
                "trend": "-0.3",
                "trend_period": "7天"
              }
            }
            caption_xhs 和 caption_wechat 设为 null
            """

        case .environment:
            return """
            你是生活方式文案创作者。分析环境/风景图片，返回JSON：
            {
              "title": "场景描述",
              "confidence": 0.9,
              "primary_data": {
                "description": "海边夕阳",
                "mood": "治愈/宁静/活力等",
                "time_of_day": "morning/afternoon/evening/night"
              },
              "caption_xhs": "小红书风格文案，emoji+话题",
              "caption_wechat": "朋友圈风格文案，简洁留白",
              "mindfulness_prompt": "正念提示，如'此刻深呼吸'"
            }
            """

        case .social:
            return """
            你是心理健康伙伴。分析社交/独处时刻，返回JSON：
            {
              "title": "时刻描述",
              "confidence": 0.85,
              "primary_data": {
                "context": "朋友聚会/独处时光/宠物陪伴等",
                "social_energy": "充电/消耗/平衡",
                "mood_tags": ["开心", "温暖"]
              },
              "caption_xhs": "小红书风格文案",
              "caption_wechat": "朋友圈风格文案",
              "mood_score": 8
            }
            """

        case .moodCheck:
            return """
            你是情绪健康助手。分析心情/自拍，返回JSON：
            {
              "title": "今日心情",
              "confidence": 0.8,
              "primary_data": {
                "detected_mood": "平静/开心/疲惫等",
                "energy_level": 6,
                "suggested_action": "适合冥想/散步/社交等"
              },
              "mood_score": 7,
              "reflection_prompt": "反思引导问题，如'今天感恩的小事？'"
            }
            caption_xhs 和 caption_wechat 设为 null
            """
        }
    }

    static func toolSchema(for subType: SubType) -> [String: Any] {
        let baseProperties: [String: Any] = [
            "title": ["type": "string"],
            "confidence": [
                "type": "number",
                "description": "0.0 to 1.0 classification confidence"
            ],
            "primary_data": [
                "type": "object",
                "description": "Category-specific structured fields"
            ]
        ]

        var properties = baseProperties

        switch subType {
        case .food:
            properties["health_tag"] = ["type": "string"]
            properties["suggestion"] = ["type": "string"]
            properties["caption_xhs"] = ["type": "null"]
            properties["caption_wechat"] = ["type": "null"]

        case .exercise, .bodyData:
            properties["caption_xhs"] = ["type": "null"]
            properties["caption_wechat"] = ["type": "null"]

        case .environment:
            properties["caption_xhs"] = [
                "type": "string",
                "description": "小红书 style caption"
            ]
            properties["caption_wechat"] = [
                "type": "string",
                "description": "朋友圈 style caption"
            ]
            properties["mindfulness_prompt"] = ["type": "string"]

        case .social:
            properties["caption_xhs"] = [
                "type": "string",
                "description": "小红书 style caption"
            ]
            properties["caption_wechat"] = [
                "type": "string",
                "description": "朋友圈 style caption"
            ]
            properties["mood_score"] = [
                "type": "integer",
                "description": "1-10 mood score"
            ]

        case .moodCheck:
            properties["mood_score"] = [
                "type": "integer",
                "description": "1-10 mood score"
            ]
            properties["reflection_prompt"] = ["type": "string"]
            properties["caption_xhs"] = ["type": "null"]
            properties["caption_wechat"] = ["type": "null"]
        }

        return [
            "name": "record_snap",
            "description": "Analyze a photo and return structured life-log data",
            "input_schema": [
                "type": "object",
                "required": ["title", "confidence", "primary_data"],
                "properties": properties
            ]
        ]
    }
}
