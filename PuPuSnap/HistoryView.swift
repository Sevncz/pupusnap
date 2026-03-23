import SwiftUI
import SwiftData

struct HistoryView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Record.createdAt, order: .reverse) private var records: [Record]

    @State private var showingSettings = false
    @State private var searchText = ""
    @State private var selectedScene: String? = nil
    @AppStorage("firstLaunchSettingsShown") private var firstLaunchSettingsShown = false

    private let filterScenes: [(id: String, label: String, emoji: String)] = [
        ("physical", "身体健康", "🏃‍♂️"),
        ("mental", "情绪健康", "🧠")
    ]

    var body: some View {
        NavigationStack {
            Group {
                if records.isEmpty {
                    emptyStateView
                } else {
                    timelineView
                }
            }
            .navigationTitle("PuPu Snap")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button { showingSettings = true } label: {
                        Image(systemName: "gearshape")
                    }
                }
            }
            .navigationDestination(for: Record.self) { record in
                RecordDetailView(record: record)
            }
            .searchable(text: $searchText, prompt: "搜索记录")
        }
        .sheet(isPresented: $showingSettings) {
            SettingsView()
        }
        .onAppear {
            guard !firstLaunchSettingsShown else { return }
            firstLaunchSettingsShown = true
            if !KeychainHelper.exists() {
                showingSettings = true
            }
        }
    }

    // MARK: - Empty / No-Results State

    var emptyStateView: some View {
        VStack(spacing: 24) {
            Image(systemName: "clock.arrow.circlepath")
                .font(.system(size: 64))
                .foregroundColor(.secondary)
            Text("还没有记录")
                .font(.title3).bold()
            Text("切换到「拍照」标签，AI 帮你记录生活")
                .font(.body)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(32)
    }

    var noResultsView: some View {
        VStack(spacing: 16) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 48))
                .foregroundColor(.secondary)
            Text("没有匹配的记录")
                .font(.title3).bold()
            Text("试试其他关键词或分类")
                .font(.body)
                .foregroundColor(.secondary)
            if selectedScene != nil || !searchText.isEmpty {
                Button("清除筛选") {
                    selectedScene = nil
                    searchText = ""
                }
                .buttonStyle(.bordered)
            }
        }
        .padding(32)
    }

    // MARK: - Timeline

    var timelineView: some View {
        List {
            // Scene filter chips
            Section {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        CategoryChip(label: "全部", emoji: nil, isSelected: selectedScene == nil) {
                            selectedScene = nil
                        }
                        ForEach(filterScenes, id: \.id) { scene in
                            CategoryChip(label: scene.label, emoji: scene.emoji, isSelected: selectedScene == scene.id) {
                                selectedScene = selectedScene == scene.id ? nil : scene.id
                            }
                        }
                    }
                    .padding(.horizontal, 4)
                    .padding(.vertical, 4)
                }
            }
            .listRowInsets(EdgeInsets(top: 4, leading: 12, bottom: 4, trailing: 12))
            .listRowBackground(Color.clear)

            // Calorie summary (today only, food subType only)
            if todayCalories > 0 && (selectedScene == nil || selectedScene == "physical") {
                Section {
                    CalorieSummaryRow(calories: todayCalories, goal: 2000)
                }
                .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
                .listRowBackground(Color.clear)
            }

            if filteredRecords.isEmpty {
                Section {
                    noResultsView
                        .frame(maxWidth: .infinity)
                        .listRowBackground(Color.clear)
                }
                .listRowInsets(EdgeInsets())
            }

            ForEach(groupedRecords, id: \.date) { group in
                Section(header: Text(group.date).font(.caption).foregroundColor(.secondary)) {
                    ForEach(group.records) { record in
                        NavigationLink(value: record) {
                            RecordRow(record: record)
                        }
                    }
                    .onDelete { offsets in
                        delete(records: group.records, at: offsets)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
    }

    // MARK: - Delete

    func delete(records: [Record], at offsets: IndexSet) {
        for i in offsets {
            let record = records[i]
            PhotoStore.delete(path: record.photoPath)
            context.delete(record)
        }
    }

    // MARK: - Computed

    var filteredRecords: [Record] {
        records.filter { record in
            // Use effective scene (handles nil by inferring from legacy category)
            let recordScene = record.scene ?? inferSceneFromCategory(record.category)
            let sceneMatch = selectedScene == nil || recordScene == selectedScene
            let searchMatch = searchText.isEmpty
                || record.title.localizedCaseInsensitiveContains(searchText)
                || record.subtitleText.localizedCaseInsensitiveContains(searchText)
            return sceneMatch && searchMatch
        }
    }

    /// Helper to infer scene from legacy category
    private func inferSceneFromCategory(_ category: String) -> String {
        switch category {
        case "food", "receipt": return "physical"
        default: return "mental"
        }
    }

    var todayCalories: Int {
        records
            .filter {
                let effectiveSubType = $0.subType ?? inferSubTypeFromCategory($0.category)
                return effectiveSubType == "food" && Calendar.current.isDateInToday($0.createdAt)
            }
            .compactMap { record -> Int? in
                guard let data = record.primaryDataJSON.data(using: .utf8),
                      let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
                else { return nil }
                return json["calories"] as? Int
            }
            .reduce(0, +)
    }

    /// Helper to infer subType from legacy category
    private func inferSubTypeFromCategory(_ category: String) -> String {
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

    var groupedRecords: [(date: String, records: [Record])] {
        let grouped = Dictionary(grouping: filteredRecords) { record -> String in
            if Calendar.current.isDateInToday(record.createdAt) { return "今天" }
            if Calendar.current.isDateInYesterday(record.createdAt) { return "昨天" }
            let fmt = DateFormatter()
            fmt.dateStyle = .medium
            fmt.timeStyle = .none
            return fmt.string(from: record.createdAt)
        }
        return grouped
            .sorted { a, b in
                if a.key == "今天" { return true }
                if b.key == "今天" { return false }
                if a.key == "昨天" { return true }
                if b.key == "昨天" { return false }
                return a.key > b.key
            }
            .map { (date: $0.key, records: $0.value.sorted { $0.createdAt > $1.createdAt }) }
    }
}

// MARK: - Sub-views

struct CalorieSummaryRow: View {
    let calories: Int
    let goal: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("今日热量")
                    .font(.caption).foregroundColor(.secondary)
                Spacer()
                Text("\(calories) / \(goal) kcal")
                    .font(.caption).bold()
            }
            ProgressView(value: Double(min(calories, goal)), total: Double(goal))
                .tint(calories > goal ? .orange : .green)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }
}

struct RecordRow: View {
    let record: Record

    var body: some View {
        HStack(spacing: 12) {
            // Thumbnail or emoji placeholder with scene badge overlay
            ZStack(alignment: .bottomTrailing) {
                if !record.photoPath.isEmpty, let img = PhotoStore.load(path: record.photoPath) {
                    Image(uiImage: img)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 48, height: 48)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                } else {
                    ZStack {
                        RoundedRectangle(cornerRadius: 8)
                            .fill(Color(.systemGray5))
                            .frame(width: 48, height: 48)
                        Text(record.categoryEmoji)
                            .font(.title3)
                    }
                }

                // Scene badge
                Text(record.sceneBadge)
                    .font(.system(size: 10))
                    .background(
                        Circle()
                            .fill(Color.white)
                            .frame(width: 18, height: 18)
                    )
                    .offset(x: 4, y: 4)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(record.title)
                    .font(.body)
                    .lineLimit(1)
                if !record.subtitleText.isEmpty {
                    Text(record.subtitleText)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer()

            Text(record.createdAt, format: .dateTime.hour().minute())
                .font(.caption2)
                .foregroundColor(.secondary)
        }
        .padding(.vertical, 6)
    }
}

struct CategoryChip: View {
    let label: String
    let emoji: String?
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if let emoji { Text(emoji).font(.caption) }
                Text(label).font(.caption).fontWeight(isSelected ? .semibold : .regular)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(isSelected ? Color.primary : Color(.systemGray5))
            .foregroundColor(isSelected ? Color(uiColor: .systemBackground) : .primary)
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}
