import Foundation
import UIKit

// MARK: - Result Type

struct SnapResult: Equatable {
    let scene: String
    let subType: String
    let title: String
    let confidence: Double
    let primaryDataJSON: String
    // MARK: - Mood Reflection (v3 - replaces captionXHS/captionWechat)
    let moodReflection: String?           // 用户输入后 AI 生成的心情感悟
    let moodReflectionOptions: [String]?  // 用户无输入时，AI 提供的 3 份选项
    // Legacy fields (kept for compatibility, but no longer used in UI)
    let captionXHS: String?
    let captionWechat: String?
    // Other fields
    let healthTag: String?        // for physical (food)
    let suggestion: String?       // for physical (food)
    let moodScore: Int?           // for mental (social, moodCheck)
    let reflectionPrompt: String? // for mental (moodCheck)
    let mindfulnessPrompt: String? // for environment

    // Legacy accessor — callers that still use .category can read subType instead
    var category: String { subType }

    init(
        scene: String,
        subType: String,
        title: String,
        confidence: Double,
        primaryDataJSON: String,
        moodReflection: String? = nil,
        moodReflectionOptions: [String]? = nil,
        captionXHS: String? = nil,
        captionWechat: String? = nil,
        healthTag: String? = nil,
        suggestion: String? = nil,
        moodScore: Int? = nil,
        reflectionPrompt: String? = nil,
        mindfulnessPrompt: String? = nil
    ) {
        self.scene = scene
        self.subType = subType
        self.title = title
        self.confidence = confidence
        self.primaryDataJSON = primaryDataJSON
        self.moodReflection = moodReflection
        self.moodReflectionOptions = moodReflectionOptions
        self.captionXHS = captionXHS
        self.captionWechat = captionWechat
        self.healthTag = healthTag
        self.suggestion = suggestion
        self.moodScore = moodScore
        self.reflectionPrompt = reflectionPrompt
        self.mindfulnessPrompt = mindfulnessPrompt
    }
}

// MARK: - Errors

enum AIError: LocalizedError {
    case missingAPIKey(String)
    case network(Error)
    case unauthorized
    case rateLimited
    case badResponse(String)

    var errorDescription: String? {
        switch self {
        case .missingAPIKey(let provider): return "请先在设置中配置 \(provider) 的 API Key"
        case .network(let e):             return "网络连接失败：\(e.localizedDescription)"
        case .unauthorized:               return "API Key 无效，请在设置中重新检查"
        case .rateLimited:                return "请求过于频繁，请稍等片刻再试"
        case .badResponse(let msg):       return "识别失败：\(msg)"
        }
    }
}

// MARK: - Service

@MainActor
class AIService: ObservableObject {
    static let shared = AIService()

    @Published var selectedProviderId: String {
        didSet { UserDefaults.standard.set(selectedProviderId, forKey: "selectedProviderId") }
    }
    @Published var selectedModelId: String {
        didSet { UserDefaults.standard.set(selectedModelId, forKey: "selectedModelId") }
    }

    var selectedProvider: Provider {
        Provider.all.first { $0.id == selectedProviderId } ?? Provider.all[0]
    }

    init() {
        let savedProvider = UserDefaults.standard.string(forKey: "selectedProviderId") ?? "claude"
        let provider = Provider.all.first { $0.id == savedProvider } ?? Provider.all[0]
        self.selectedProviderId = provider.id
        let savedModel = UserDefaults.standard.string(forKey: "selectedModelId")
        if let m = savedModel, provider.models.contains(where: { $0.id == m }) {
            self.selectedModelId = m
        } else {
            self.selectedModelId = provider.models[0].id
        }
    }

    // MARK: - Analyze (two-step pipeline)

    /// Two-step AI pipeline: classify first (lightweight), then deep-analyze.
    /// `onProgress` is called on the main actor with a status string at each step.
    func analyze(image: UIImage, onProgress: ((String) -> Void)? = nil) async throws -> SnapResult {
        let provider = selectedProvider
        let keychainAccount = "\(provider.id)_api_key"
        guard let apiKey = KeychainHelper.load(account: keychainAccount) else {
            throw AIError.missingAPIKey(provider.name)
        }
        guard let imageData = await Task.detached(priority: .userInitiated, operation: {
            PhotoStore.compress(image)
        }).value else {
            throw AIError.badResponse("图片压缩失败")
        }

        let stored = UserDefaults.standard.string(forKey: "\(provider.id)_baseURL") ?? ""
        let baseURL = stored.isEmpty ? provider.defaultBaseURL : stored

        // Step 1: Classify → (scene, subType)
        onProgress?("AI 识别中")
        let classifyResult: (scene: String, subType: String)
        do {
            classifyResult = try await classify(imageData: imageData, apiKey: apiKey, baseURL: baseURL, format: provider.format)
        } catch {
            classifyResult = (scene: "mental", subType: "social") // graceful fallback
        }

        let resolvedSubType = SubType(rawValue: classifyResult.subType) ?? .social

        // Step 2: Deep analysis
        let stepMsg: String
        switch resolvedSubType {
        case .food:        stepMsg = "分析营养信息"
        case .exercise:    stepMsg = "分析运动数据"
        case .bodyData:    stepMsg = "分析身体数据"
        case .environment: stepMsg = "生成文案"
        case .social:      stepMsg = "生成文案"
        case .moodCheck:   stepMsg = "分析情绪状态"
        }
        onProgress?(stepMsg)

        let payload = buildPayload(provider: provider, imageData: imageData, subType: resolvedSubType)
        let responseData = try await sendRequest(payload: payload, apiKey: apiKey, baseURL: baseURL, format: provider.format)
        return try parseResponse(data: responseData, format: provider.format, scene: classifyResult.scene, subType: classifyResult.subType)
    }

    // MARK: - Validate Key

    func validateKey(_ key: String, provider: Provider) async throws {
        let stored = UserDefaults.standard.string(forKey: "\(provider.id)_baseURL") ?? ""
        let baseURL = stored.isEmpty ? provider.defaultBaseURL : stored
        let payload: [String: Any]
        switch provider.format {
        case .anthropic:
            payload = [
                "model": selectedModelId,
                "max_tokens": 1,
                "thinking": ["type": "disabled"],
                "messages": [["role": "user", "content": "hi"]]
            ]
        case .openAI:
            payload = [
                "model": selectedModelId,
                "max_tokens": 1,
                "messages": [["role": "user", "content": "hi"]]
            ]
        }
        _ = try await sendRequest(payload: payload, apiKey: key, baseURL: baseURL, format: provider.format)
    }

    // MARK: - Classify (Step 1)

    private let classifyToolSchema: [String: Any] = [
        "name": "classify_image",
        "description": "Classify the photo into health scene and subtype",
        "input_schema": [
            "type": "object",
            "required": ["scene", "subType"],
            "properties": [
                "scene": [
                    "type": "string",
                    "enum": ["physical", "mental"],
                    "description": "physical=身体健康(饮食/运动/身体数据), mental=情绪健康(环境/社交/心情)"
                ],
                "subType": [
                    "type": "string",
                    "enum": ["food", "exercise", "bodyData", "environment", "social", "moodCheck"],
                    "description": "food=饮食营养, exercise=运动健身, bodyData=身体数据, environment=环境氛围, social=社交时刻, moodCheck=心情检查"
                ]
            ]
        ]
    ]

    private func classify(imageData: Data, apiKey: String, baseURL: String, format: ProviderFormat) async throws -> (scene: String, subType: String) {
        let base64 = imageData.base64EncodedString()
        let validSubTypes = Set(["food", "exercise", "bodyData", "environment", "social", "moodCheck"])
        let validScenes = Set(["physical", "mental"])

        let payload: [String: Any]
        switch format {
        case .anthropic:
            payload = [
                "model": selectedModelId,
                "max_tokens": 64,
                "thinking": ["type": "disabled"],
                "system": "判断图片属于哪个健康场景和子类型，只调用工具返回结果。",
                "tools": [classifyToolSchema],
                "tool_choice": ["type": "tool", "name": "classify_image"],
                "messages": [[
                    "role": "user",
                    "content": [["type": "image", "source": ["type": "base64", "media_type": "image/jpeg", "data": base64]]]
                ]]
            ]
        case .openAI:
            payload = [
                "model": selectedModelId,
                "max_tokens": 64,
                "response_format": ["type": "json_object"],
                "messages": [
                    ["role": "system", "content": "判断图片类别，只返回JSON：{\"scene\":\"...\",\"subType\":\"...\"}。scene可选：physical, mental。subType可选：food, exercise, bodyData, environment, social, moodCheck"],
                    ["role": "user", "content": [
                        ["type": "text", "text": "这张图片属于哪个健康场景和子类型？"],
                        ["type": "image_url", "image_url": ["url": "data:image/jpeg;base64,\(base64)"]]
                    ]]
                ]
            ]
        }

        let data = try await sendRequest(payload: payload, apiKey: apiKey, baseURL: baseURL, format: format)

        switch format {
        case .anthropic:
            guard
                let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                let content = json["content"] as? [[String: Any]],
                let toolBlock = content.first(where: { $0["type"] as? String == "tool_use" }),
                let input = toolBlock["input"] as? [String: Any],
                let scene = input["scene"] as? String,
                let subType = input["subType"] as? String,
                validScenes.contains(scene),
                validSubTypes.contains(subType)
            else { throw AIError.badResponse("分类失败") }
            return (scene: scene, subType: subType)

        case .openAI:
            guard
                let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                let choices = json["choices"] as? [[String: Any]],
                let message = choices.first?["message"] as? [String: Any],
                let content = message["content"] as? String,
                let contentData = content.data(using: .utf8),
                let input = try? JSONSerialization.jsonObject(with: contentData) as? [String: Any],
                let scene = input["scene"] as? String,
                let subType = input["subType"] as? String,
                validScenes.contains(scene),
                validSubTypes.contains(subType)
            else { throw AIError.badResponse("分类失败") }
            return (scene: scene, subType: subType)
        }
    }

    // MARK: - Build Payload

    private func buildPayload(provider: Provider, imageData: Data, subType: SubType) -> [String: Any] {
        let base64 = imageData.base64EncodedString()
        let prompt = AnalysisPrompt.systemPrompt(for: subType)
        let schema = AnalysisPrompt.toolSchema(for: subType)

        switch provider.format {
        case .anthropic:
            return [
                "model": selectedModelId,
                "max_tokens": 1024,
                "thinking": ["type": "disabled"],
                "system": prompt,
                "tools": [schema],
                "tool_choice": ["type": "tool", "name": "record_snap"],
                "messages": [[
                    "role": "user",
                    "content": [[
                        "type": "image",
                        "source": [
                            "type": "base64",
                            "media_type": "image/jpeg",
                            "data": base64
                        ]
                    ]]
                ]]
            ]
        case .openAI:
            let userPrompt = """
            分析图片，以 JSON 格式返回以下字段：
            title, confidence, primary_data 以及其他适用字段。
            严格按系统提示的规则填写。只返回 JSON，不要额外文字。
            """
            return [
                "model": selectedModelId,
                "max_tokens": 1024,
                "response_format": ["type": "json_object"],
                "messages": [
                    ["role": "system", "content": prompt],
                    [
                        "role": "user",
                        "content": [
                            ["type": "text", "text": userPrompt],
                            [
                                "type": "image_url",
                                "image_url": ["url": "data:image/jpeg;base64,\(base64)"]
                            ]
                        ]
                    ]
                ]
            ]
        }
    }

    // MARK: - Network

    private func sendRequest(payload: [String: Any], apiKey: String, baseURL: String, format: ProviderFormat) async throws -> Data {
        let endpoint: String
        switch format {
        case .anthropic: endpoint = "\(baseURL)/v1/messages"
        case .openAI:    endpoint = "\(baseURL)/chat/completions"
        }
        guard let url = URL(string: endpoint) else {
            throw AIError.badResponse("Invalid URL: \(endpoint)")
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        switch format {
        case .anthropic:
            request.setValue(apiKey,    forHTTPHeaderField: "x-api-key")
            request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        case .openAI:
            request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        }
        request.timeoutInterval = 60

        do {
            request.httpBody = try JSONSerialization.data(withJSONObject: payload)
        } catch {
            throw AIError.badResponse("Payload serialization failed: \(error)")
        }

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            throw AIError.network(error)
        }

        let statusCode = (response as? HTTPURLResponse)?.statusCode ?? 0
        switch statusCode {
        case 200:  return data
        case 401:  throw AIError.unauthorized
        case 429:  throw AIError.rateLimited
        default:
            let body = String(data: data, encoding: .utf8) ?? ""
            throw AIError.badResponse("HTTP \(statusCode): \(body.prefix(200))")
        }
    }

    // MARK: - Parse

    private func parseResponse(data: Data, format: ProviderFormat, scene: String, subType: String) throws -> SnapResult {
        switch format {
        case .anthropic:
            return try parseAnthropic(data: data, scene: scene, subType: subType)
        case .openAI:
            return try parseOpenAI(data: data, scene: scene, subType: subType)
        }
    }

    private func parseAnthropic(data: Data, scene: String, subType: String) throws -> SnapResult {
        guard
            let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let content = json["content"] as? [[String: Any]],
            let toolBlock = content.first(where: { $0["type"] as? String == "tool_use" }),
            let input = toolBlock["input"] as? [String: Any]
        else {
            let raw = String(data: data, encoding: .utf8) ?? "(empty)"
            throw AIError.badResponse("无法解析响应: \(raw.prefix(300))")
        }
        return snapResult(from: input, scene: scene, subType: subType)
    }

    private func parseOpenAI(data: Data, scene: String, subType: String) throws -> SnapResult {
        guard
            let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let choices = json["choices"] as? [[String: Any]],
            let message = choices.first?["message"] as? [String: Any],
            let content = message["content"] as? String,
            let contentData = content.data(using: .utf8),
            let input = try? JSONSerialization.jsonObject(with: contentData) as? [String: Any]
        else {
            let raw = String(data: data, encoding: .utf8) ?? "(empty)"
            throw AIError.badResponse("无法解析响应: \(raw.prefix(300))")
        }
        return snapResult(from: input, scene: scene, subType: subType)
    }

    private func snapResult(from input: [String: Any], scene: String, subType: String) -> SnapResult {
        let title = input["title"] as? String ?? "记录"
        let confidence = input["confidence"] as? Double ?? 0.5
        let captionXHS = input["caption_xhs"] as? String
        let captionWechat = input["caption_wechat"] as? String
        let primaryData = input["primary_data"] as? [String: Any] ?? [:]
        let primaryDataJSON: String = {
            guard let d = try? JSONSerialization.data(withJSONObject: primaryData),
                  let s = String(data: d, encoding: .utf8) else { return "{}" }
            return s
        }()

        let healthTag = input["health_tag"] as? String
        let suggestion = input["suggestion"] as? String
        let moodScore = input["mood_score"] as? Int
        let reflectionPrompt = input["reflection_prompt"] as? String
        let mindfulnessPrompt = input["mindfulness_prompt"] as? String

        return SnapResult(
            scene: scene,
            subType: subType,
            title: title,
            confidence: confidence,
            primaryDataJSON: primaryDataJSON,
            captionXHS: captionXHS,
            captionWechat: captionWechat,
            healthTag: healthTag,
            suggestion: suggestion,
            moodScore: moodScore,
            reflectionPrompt: reflectionPrompt,
            mindfulnessPrompt: mindfulnessPrompt
        )
    }

    // MARK: - Mood Reflection Generation (v3)

    /// Generate a mood reflection based on user input + image
    func generateMoodReflection(image: UIImage, userInput: String, subType: String) async throws -> String {
        let provider = selectedProvider
        let keychainAccount = "\(provider.id)_api_key"
        guard let apiKey = KeychainHelper.load(account: keychainAccount) else {
            throw AIError.missingAPIKey(provider.name)
        }
        guard let imageData = await Task.detached(priority: .userInitiated, operation: {
            PhotoStore.compress(image)
        }).value else {
            throw AIError.badResponse("图片压缩失败")
        }

        let stored = UserDefaults.standard.string(forKey: "\(provider.id)_baseURL") ?? ""
        let baseURL = stored.isEmpty ? provider.defaultBaseURL : stored

        let prompt = """
        基于这张图片和用户的当下感受，写一段深刻的心情感悟。

        用户输入："\(userInput)"

        要求：
        1. 50-100字左右
        2. 真诚、有共鸣
        3. 结合图片内容和用户情绪
        4. 用中文，文学性强一点
        5. 不要emoji，不要标签

        只返回感悟文字，不要任何其他内容。
        """

        let payload = buildTextPayload(provider: provider, prompt: prompt, imageData: imageData)
        let responseData = try await sendRequest(payload: payload, apiKey: apiKey, baseURL: baseURL, format: provider.format)

        // Parse text response
        switch provider.format {
        case .anthropic:
            guard let json = try? JSONSerialization.jsonObject(with: responseData) as? [String: Any],
                  let content = json["content"] as? [[String: Any]],
                  let textBlock = content.first(where: { $0["type"] as? String == "text" }),
                  let text = textBlock["text"] as? String else {
                throw AIError.badResponse("无法解析AI响应")
            }
            return text.trimmingCharacters(in: .whitespacesAndNewlines)
        case .openAI:
            guard let json = try? JSONSerialization.jsonObject(with: responseData) as? [String: Any],
                  let choices = json["choices"] as? [[String: Any]],
                  let message = choices.first?["message"] as? [String: Any],
                  let text = message["content"] as? String else {
                throw AIError.badResponse("无法解析AI响应")
            }
            return text.trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }

    /// Generate 3 mood reflection options when user didn't provide input
    func generateMoodReflectionOptions(image: UIImage, subType: String) async throws -> [String] {
        let provider = selectedProvider
        let keychainAccount = "\(provider.id)_api_key"
        guard let apiKey = KeychainHelper.load(account: keychainAccount) else {
            throw AIError.missingAPIKey(provider.name)
        }
        guard let imageData = await Task.detached(priority: .userInitiated, operation: {
            PhotoStore.compress(image)
        }).value else {
            throw AIError.badResponse("图片压缩失败")
        }

        let stored = UserDefaults.standard.string(forKey: "\(provider.id)_baseURL") ?? ""
        let baseURL = stored.isEmpty ? provider.defaultBaseURL : stored

        let prompt = """
        基于这张图片，提供3份不同风格的心情感悟供用户选择。

        要求：
        1. 每份30-60字
        2. 风格区分：
           - 第1份：文艺细腻，富有诗意
           - 第2份：温暖治愈，正能量
           - 第3份：简洁克制，留白感
        3. 用中文
        4. 不要emoji，不要标签

        返回JSON格式：
        {
          "options": [
            "第一份感悟...",
            "第二份感悟...",
            "第三份感悟..."
          ]
        }
        """

        let payload = buildTextPayload(provider: provider, prompt: prompt, imageData: imageData)
        let responseData = try await sendRequest(payload: payload, apiKey: apiKey, baseURL: baseURL, format: provider.format)

        // Parse JSON response
        switch provider.format {
        case .anthropic:
            guard let json = try? JSONSerialization.jsonObject(with: responseData) as? [String: Any],
                  let content = json["content"] as? [[String: Any]],
                  let textBlock = content.first(where: { $0["type"] as? String == "text" }),
                  let text = textBlock["text"] as? String,
                  let textData = text.data(using: .utf8),
                  let result = try? JSONSerialization.jsonObject(with: textData) as? [String: Any],
                  let options = result["options"] as? [String] else {
                throw AIError.badResponse("无法解析AI响应")
            }
            return options
        case .openAI:
            guard let json = try? JSONSerialization.jsonObject(with: responseData) as? [String: Any],
                  let choices = json["choices"] as? [[String: Any]],
                  let message = choices.first?["message"] as? [String: Any],
                  let text = message["content"] as? String,
                  let textData = text.data(using: .utf8),
                  let result = try? JSONSerialization.jsonObject(with: textData) as? [String: Any],
                  let options = result["options"] as? [String] else {
                throw AIError.badResponse("无法解析AI响应")
            }
            return options
        }
    }

    private func buildTextPayload(provider: Provider, prompt: String, imageData: Data) -> [String: Any] {
        let base64 = imageData.base64EncodedString()
        switch provider.format {
        case .anthropic:
            return [
                "model": selectedModelId,
                "max_tokens": 1024,
                "thinking": ["type": "disabled"],
                "messages": [[
                    "role": "user",
                    "content": [
                        ["type": "image", "source": ["type": "base64", "media_type": "image/jpeg", "data": base64]],
                        ["type": "text", "text": prompt]
                    ]
                ]]
            ]
        case .openAI:
            return [
                "model": selectedModelId,
                "max_tokens": 1024,
                "messages": [
                    ["role": "user", "content": [
                        ["type": "text", "text": prompt],
                        ["type": "image_url", "image_url": ["url": "data:image/jpeg;base64,\(base64)"]]
                    ]]
                ]
            ]
        }
    }
}
