import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var ai = AIService.shared
    @Environment(\.modelContext) private var context

    // Per-provider transient state: [providerId: ...]
    @State private var apiKeyInputs: [String: String] = [:]
    @State private var keyVisible: [String: Bool] = [:]
    @State private var saveStatus: [String: SaveStatus] = [:]
    @State private var isSaving: [String: Bool] = [:]
    @State private var showClearAlert = false

    enum SaveStatus: Equatable {
        case idle, validating, saved, error(String)
    }

    var body: some View {
        NavigationStack {
            Form {
                // Provider picker
                Section("AI 服务商") {
                    Picker("服务商", selection: $ai.selectedProviderId) {
                        ForEach(Provider.all) { p in
                            Text(p.name).tag(p.id)
                        }
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: ai.selectedProviderId) { _, newId in
                        if let p = Provider.all.first(where: { $0.id == newId }) {
                            // Reset model to first if current doesn't belong to new provider
                            if !p.models.contains(where: { $0.id == ai.selectedModelId }) {
                                ai.selectedModelId = p.models[0].id
                            }
                        }
                    }
                }

                // Per-provider config sections
                ForEach(Provider.all) { provider in
                    providerSection(provider)
                }

                // Danger zone
                Section("数据") {
                    Button(role: .destructive) {
                        showClearAlert = true
                    } label: {
                        Label("清除所有记录", systemImage: "trash")
                    }
                }

                Section("关于") {
                    HStack {
                        Text("版本")
                        Spacer()
                        Text(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0")
                            .foregroundColor(.secondary)
                    }
                }
            }
            .navigationTitle("设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
            .onAppear { loadStoredKeys() }
            .alert("清除所有记录？", isPresented: $showClearAlert) {
                Button("取消", role: .cancel) {}
                Button("清除", role: .destructive) { clearAllRecords() }
            } message: {
                Text("此操作无法撤销。所有照片和记录将被永久删除。")
            }
        }
    }

    // MARK: - Provider Section

    @ViewBuilder
    private func providerSection(_ provider: Provider) -> some View {
        let pid = provider.id
        let keychainAccount = "\(pid)_api_key"
        let baseURLKey = "\(pid)_baseURL"
        let storedBaseURL = UserDefaults.standard.string(forKey: baseURLKey) ?? provider.defaultBaseURL
        let status = saveStatus[pid] ?? .idle
        let saving = isSaving[pid] ?? false

        Section {
            // Base URL
            HStack {
                Text("Base URL")
                    .foregroundColor(.secondary)
                    .font(.caption)
                Spacer()
                TextField(provider.defaultBaseURL, text: Binding(
                    get: { UserDefaults.standard.string(forKey: baseURLKey) ?? provider.defaultBaseURL },
                    set: { UserDefaults.standard.set($0, forKey: baseURLKey) }
                ))
                .multilineTextAlignment(.trailing)
                .font(.system(.caption, design: .monospaced))
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
            }

            // API Key
            HStack {
                Group {
                    if keyVisible[pid] == true {
                        TextField("API Key", text: Binding(
                            get: { apiKeyInputs[pid] ?? "" },
                            set: { apiKeyInputs[pid] = $0 }
                        ))
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                    } else {
                        SecureField("API Key", text: Binding(
                            get: { apiKeyInputs[pid] ?? "" },
                            set: { apiKeyInputs[pid] = $0 }
                        ))
                    }
                }
                .font(.system(.body, design: .monospaced))

                Button {
                    keyVisible[pid] = !(keyVisible[pid] ?? false)
                } label: {
                    Image(systemName: keyVisible[pid] == true ? "eye.slash" : "eye")
                        .foregroundColor(.secondary)
                }
            }

            // Status feedback
            switch status {
            case .validating:
                HStack {
                    ProgressView().scaleEffect(0.8)
                    Text("验证中…").font(.caption).foregroundColor(.secondary)
                }
            case .saved:
                Label("已保存", systemImage: "checkmark.circle.fill")
                    .font(.caption).foregroundColor(.green)
            case .error(let msg):
                Label(msg, systemImage: "xmark.circle.fill")
                    .font(.caption).foregroundColor(.red)
            case .idle:
                EmptyView()
            }

            Button(action: { saveKey(for: provider) }) {
                if saving { ProgressView() } else { Text("保存 API Key") }
            }
            .disabled((apiKeyInputs[pid] ?? "").trimmingCharacters(in: .whitespaces).isEmpty || saving)

            // Model picker — only show when this provider is selected
            if ai.selectedProviderId == pid {
                Picker("模型", selection: $ai.selectedModelId) {
                    ForEach(provider.models, id: \.id) { m in
                        Text(m.name).tag(m.id)
                    }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            }

        } header: {
            Text(provider.name)
        } footer: {
            switch pid {
            case "claude":
                Text("Key 存储在设备 Keychain 中，不会上传至任何服务器。\n申请：console.anthropic.com")
                    .font(.caption)
            case "kimi":
                Text("申请：kimi.com → 会员 → API Key")
                    .font(.caption)
            case "minimax":
                Text("申请：api.minimax.chat")
                    .font(.caption)
            default:
                EmptyView()
            }
        }
    }

    // MARK: - Actions

    private func loadStoredKeys() {
        for p in Provider.all {
            let account = "\(p.id)_api_key"
            if let stored = KeychainHelper.load(account: account) {
                apiKeyInputs[p.id] = stored
            }
        }
    }

    private func saveKey(for provider: Provider) {
        let pid = provider.id
        let key = (apiKeyInputs[pid] ?? "").trimmingCharacters(in: .whitespaces)
        guard !key.isEmpty else { return }

        isSaving[pid] = true
        saveStatus[pid] = .validating

        Task {
            do {
                try await ai.validateKey(key, provider: provider)
                KeychainHelper.save(key, account: "\(pid)_api_key")
                saveStatus[pid] = .saved
                isSaving[pid] = false
            } catch {
                saveStatus[pid] = .error(error.localizedDescription)
                isSaving[pid] = false
            }
        }
    }

    private func clearAllRecords() {
        let photosDir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Photos")
        try? FileManager.default.removeItem(at: photosDir)
        try? context.delete(model: Record.self)
    }
}
