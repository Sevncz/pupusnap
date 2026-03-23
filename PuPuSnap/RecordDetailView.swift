import SwiftUI
import SwiftData

struct RecordDetailView: View {
    @Bindable var record: Record
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    @State private var showingDeleteAlert = false

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                // Photo (full-bleed, 220pt tall)
                if !record.photoPath.isEmpty, let img = PhotoStore.load(path: record.photoPath) {
                    Image(uiImage: img)
                        .resizable()
                        .scaledToFill()
                        .frame(maxWidth: .infinity)
                        .frame(height: 280)
                        .clipped()
                } else {
                    ZStack {
                        Color(.systemGray5)
                            .frame(maxWidth: .infinity)
                            .frame(height: 280)
                        Text(record.categoryEmoji)
                            .font(.system(size: 64))
                    }
                }

                VStack(alignment: .leading, spacing: 16) {
                    // Title + confidence badge
                    HStack(alignment: .firstTextBaseline) {
                        Text(record.title)
                            .font(.title2).bold()
                        Spacer()
                        if record.confidence < 0.7 {
                            Text("估算")
                                .font(.caption)
                                .padding(.horizontal, 8).padding(.vertical, 3)
                                .background(Color.orange.opacity(0.15))
                                .foregroundColor(.orange)
                                .clipShape(Capsule())
                        }
                    }

                    // Category-specific content
                    RecordContentView(result: snapResult)

                    Divider()

                    // Timestamp
                    Text(record.createdAt, format: .dateTime.year().month().day().hour().minute())
                        .font(.caption)
                        .foregroundColor(.secondary)

                    // Delete button
                    Button("删除记录", role: .destructive) {
                        showingDeleteAlert = true
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 8)
                }
                .padding(16)
            }
        }
        .navigationTitle("详情")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                if !record.photoPath.isEmpty {
                    ShareLink(
                        item: URL(fileURLWithPath: record.photoPath),
                        subject: Text(record.title),
                        message: Text(record.captionXHS ?? record.captionWechat ?? record.title)
                    ) {
                        Image(systemName: "square.and.arrow.up")
                    }
                }
            }
        }
        .confirmationDialog("确认删除这条记录？", isPresented: $showingDeleteAlert, titleVisibility: .visible) {
            Button("删除", role: .destructive) {
                PhotoStore.delete(path: record.photoPath)
                context.delete(record)
                dismiss()
            }
            Button("取消", role: .cancel) {}
        }
    }

    private var snapResult: SnapResult {
        // Provide fallback values for optional fields
        let effectiveScene = record.scene ?? inferSceneFromCategory(record.category)
        let effectiveSubType = record.subType ?? inferSubTypeFromCategory(record.category)

        return SnapResult(
            scene:           effectiveScene,
            subType:         effectiveSubType,
            title:           record.title,
            confidence:      record.confidence,
            primaryDataJSON: record.primaryDataJSON,
            moodReflection:  record.moodReflection,
            captionXHS:      record.captionXHS,
            captionWechat:   record.captionWechat
        )
    }

    private func inferSceneFromCategory(_ category: String) -> String {
        switch category {
        case "food", "receipt": return "physical"
        default: return "mental"
        }
    }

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
}
