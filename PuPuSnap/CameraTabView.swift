import SwiftUI
import SwiftData
import PhotosUI
import AVFoundation

private struct PendingResult: Identifiable {
    let id = UUID()
    let result: SnapResult
    let image: UIImage
}

struct CameraTabView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Record.createdAt, order: .reverse) private var records: [Record]

    @State private var selectedPhoto: PhotosPickerItem?
    @State private var analyzingImage: UIImage?
    @State private var analyzingStatus = "AI 识别中"
    @State private var pendingResult: PendingResult?
    @State private var isAnalyzing = false
    @State private var showingCamera = false
    @State private var showingCameraDenied = false
    @State private var errorMessage: String?
    @State private var showingError = false

    var body: some View {
        VStack(spacing: 32) {
            Spacer()
            Image(systemName: "camera.viewfinder")
                .font(.system(size: 80))
                .foregroundColor(.secondary)
            Text("拍一张，AI 帮你记录")
                .font(.title2).bold()
            HStack(spacing: 16) {
                Button {
                    if isCameraDenied() {
                        showingCameraDenied = true
                    } else {
                        showingCamera = true
                    }
                } label: {
                    Label("拍照", systemImage: "camera.fill")
                        .font(.headline)
                        .padding(.horizontal, 28)
                        .padding(.vertical, 14)
                        .background(Color.primary)
                        .foregroundColor(Color(uiColor: .systemBackground))
                        .clipShape(Capsule())
                }
                PhotosPicker(selection: $selectedPhoto, matching: .images) {
                    Label("相册", systemImage: "photo.on.rectangle")
                        .font(.headline)
                        .padding(.horizontal, 28)
                        .padding(.vertical, 14)
                        .background(Color(.systemGray5))
                        .foregroundColor(.primary)
                        .clipShape(Capsule())
                }
            }
            Spacer()
        }
        .onChange(of: selectedPhoto) { _, newItem in
            guard let newItem else { return }
            Task { await handlePhotoSelected(newItem) }
        }
        .onAppear {
            Task { try? await HealthKitService.shared.requestAuthorization() }
        }
        .sheet(isPresented: $isAnalyzing) {
            AnalyzingView(image: analyzingImage, statusMessage: $analyzingStatus)
                .presentationDetents([.medium])
        }
        .sheet(item: $pendingResult) { pending in
            ResultView(
                result: pending.result,
                image: pending.image,
                todayCalories: todayCalories,
                onDismiss: { saved, moodReflection in
                    if saved { saveRecord(result: pending.result, image: pending.image, moodReflection: moodReflection) }
                    pendingResult = nil
                    analyzingImage = nil
                }
            )
        }
        .sheet(isPresented: $showingCamera) {
            CameraCapture { capturedImage in
                showingCamera = false
                handleImageReady(capturedImage)
            }
        }
        .alert("识别失败", isPresented: $showingError) {
            Button("好", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "未知错误")
        }
        .alert("需要相机权限", isPresented: $showingCameraDenied) {
            Button("去设置") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("请在「设置」中允许 PuPu Snap 访问相机。")
        }
    }

    // MARK: - Photo Handling

    func handlePhotoSelected(_ item: PhotosPickerItem) async {
        guard let data = try? await item.loadTransferable(type: Data.self),
              let uiImage = UIImage(data: data) else { return }
        await MainActor.run { selectedPhoto = nil }
        handleImageReady(uiImage)
    }

    /// Shared analyze flow for both gallery and camera sources.
    func handleImageReady(_ image: UIImage) {
        analyzingImage = image
        analyzingStatus = "AI 识别中"
        isAnalyzing = true
        Task {
            do {
                let result = try await AIService.shared.analyze(image: image) { status in
                    analyzingStatus = status
                }
                await MainActor.run {
                    isAnalyzing = false
                    pendingResult = PendingResult(result: result, image: image)
                }
            } catch {
                await MainActor.run {
                    isAnalyzing = false
                    errorMessage = error.localizedDescription
                    showingError = true
                    analyzingImage = nil
                }
            }
        }
    }

    // MARK: - Save Record

    func saveRecord(result: SnapResult, image: UIImage, moodReflection: String? = nil) {
        Task {
            let path = await PhotoStore.save(image) ?? ""
            let record = Record(
                photoPath: path,
                category: result.subType,
                title: result.title,
                confidence: result.confidence,
                primaryDataJSON: result.primaryDataJSON,
                captionXHS: result.captionXHS,
                captionWechat: result.captionWechat,
                moodReflection: moodReflection,
                scene: result.scene,
                subType: result.subType
            )
            await MainActor.run { context.insert(record) }

            // Write dietary calories to HealthKit for food records
            if result.subType == "food",
               let data = result.primaryDataJSON.data(using: .utf8),
               let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let calories = json["calories"] as? Int {
                await HealthKitService.shared.saveCalories(calories, date: record.createdAt)
            }
        }
    }

    // MARK: - Computed

    var todayCalories: Int {
        records
            .filter { $0.subType == "food" && Calendar.current.isDateInToday($0.createdAt) }
            .compactMap { record -> Int? in
                guard let data = record.primaryDataJSON.data(using: .utf8),
                      let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
                else { return nil }
                return json["calories"] as? Int
            }
            .reduce(0, +)
    }
}
