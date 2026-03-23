import Foundation

enum ProviderFormat {
    case anthropic
    case openAI
}

struct Provider: Identifiable {
    let id: String
    let name: String
    let defaultBaseURL: String
    let format: ProviderFormat
    let models: [(id: String, name: String)]
}

extension Provider {
    static let all: [Provider] = [
        Provider(
            id: "claude",
            name: "Claude",
            defaultBaseURL: "https://api.anthropic.com",
            format: .anthropic,
            models: [
                ("claude-opus-4-6",  "Opus 4.6（最佳质量）"),
                ("claude-haiku-4-5", "Haiku 4.5（更快更省）"),
            ]
        ),
        Provider(
            id: "kimi",
            name: "Kimi",
            defaultBaseURL: "https://api.kimi.com/coding",
            format: .anthropic,
            models: [
                ("kimi2.5", "Kimi 2.5"),
            ]
        ),
        Provider(
            id: "minimax",
            name: "MiniMax",
            defaultBaseURL: "https://api.minimax.chat/v1",
            format: .openAI,
            models: [
                ("MiniMax-VL-01", "MiniMax VL-01"),
            ]
        ),
    ]
}
