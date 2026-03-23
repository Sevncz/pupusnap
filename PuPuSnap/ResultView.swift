import SwiftUI

struct ResultView: View {
    @State var result: SnapResult
    let image: UIImage
    let todayCalories: Int
    let onDismiss: (Bool, String?) -> Void  // saved, moodReflection

    // User input for mood reflection
    @State private var userInput: String = ""
    @State private var selectedReflection: String? = nil
    @State private var generatedReflection: String? = nil
    @State private var reflectionOptions: [String] = []

    @State private var isGenerating = false
    @State private var generateError: String?
    @State private var dragOffset: CGFloat = 0
    @State private var showSwipeHint = false
    @AppStorage("swipeHintShown") private var swipeHintShown: Bool = false
    @State private var shareCardImage: UIImage?
    @State private var showingShareSheet = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 0) {
                    // Photo
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(maxWidth: .infinity)
                        .frame(height: 280)
                        .clipped()

                    VStack(alignment: .leading, spacing: 16) {
                        // Title + confidence badge
                        HStack(alignment: .firstTextBaseline) {
                            Text(result.title)
                                .font(.title2).bold()
                            Spacer()
                            if result.confidence < 0.7 {
                                Text("估算")
                                    .font(.caption)
                                    .padding(.horizontal, 8).padding(.vertical, 3)
                                    .background(Color.orange.opacity(0.15))
                                    .foregroundColor(.orange)
                                    .clipShape(Capsule())
                            }
                        }

                        // Scene badge
                        HStack {
                            Label(result.scene == "physical" ? "身体健康" : "情绪健康",
                                  systemImage: result.scene == "physical" ? "figure.run" : "brain.head.profile")
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                            Spacer()
                        }

                        // Category-specific content (food data, exercise data, etc.)
                        RecordContentView(
                            result: result,
                            todayCalories: todayCalories
                        )

                        Divider()

                        // MARK: - Mood Reflection Section

                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                Image(systemName: "heart.text.square.fill")
                                    .foregroundColor(.pink)
                                Text("当下心情")
                                    .font(.headline)
                                Spacer()
                            }

                            // User input field
                            TextEditor(text: $userInput)
                                .font(.body)
                                .frame(minHeight: 60)
                                .padding(8)
                                .background(Color(.systemGray6))
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                                .overlay(
                                    Group {
                                        if userInput.isEmpty {
                                            Text("记录下此刻的想法或感受...")
                                                .font(.body)
                                                .foregroundColor(.secondary)
                                                .padding(12)
                                                .allowsHitTesting(false)
                                        }
                                    },
                                    alignment: .topLeading
                                )

                            // Generate button
                            Button(action: generateMoodReflection) {
                                if isGenerating {
                                    HStack(spacing: 6) {
                                        ProgressView().scaleEffect(0.8)
                                        Text("生成中…")
                                    }
                                } else {
                                    Label(userInput.isEmpty ? "帮我写感悟" : "生成心情感悟",
                                          systemImage: "sparkles")
                                }
                            }
                            .font(.subheadline)
                            .buttonStyle(.borderedProminent)
                            .disabled(isGenerating || (userInput.isEmpty && reflectionOptions.isEmpty && generatedReflection == nil))

                            if let error = generateError {
                                Text(error)
                                    .font(.caption)
                                    .foregroundColor(.red)
                            }

                            // Generated reflection (when user provided input)
                            if let reflection = generatedReflection {
                                VStack(alignment: .leading, spacing: 8) {
                                    HStack {
                                        Text("✨ 心情感悟")
                                            .font(.caption)
                                            .foregroundColor(.pink)
                                        Spacer()
                                        Button(action: { generatedReflection = nil }) {
                                            Image(systemName: "xmark.circle.fill")
                                                .foregroundColor(.secondary)
                                        }
                                    }
                                    Text(reflection)
                                        .font(.body)
                                        .fixedSize(horizontal: false, vertical: true)
                                        .padding(12)
                                        .background(Color.pink.opacity(0.08))
                                        .clipShape(RoundedRectangle(cornerRadius: 10))
                                }
                            }

                            // Reflection options (when user didn't provide input)
                            if !reflectionOptions.isEmpty {
                                VStack(alignment: .leading, spacing: 8) {
                                    Text("选择一份心情感悟：")
                                        .font(.caption)
                                        .foregroundColor(.secondary)

                                    ForEach(Array(reflectionOptions.enumerated()), id: \.offset) { index, option in
                                        Button(action: { selectedReflection = option }) {
                                            HStack(alignment: .top, spacing: 8) {
                                                Text("\(index + 1)")
                                                    .font(.caption2)
                                                    .bold()
                                                    .frame(width: 20, height: 20)
                                                    .background(selectedReflection == option ? Color.pink : Color(.systemGray5))
                                                    .foregroundColor(selectedReflection == option ? .white : .primary)
                                                    .clipShape(Circle())

                                                Text(option)
                                                    .font(.body)
                                                    .multilineTextAlignment(.leading)
                                                    .fixedSize(horizontal: false, vertical: true)

                                                Spacer()

                                                if selectedReflection == option {
                                                    Image(systemName: "checkmark.circle.fill")
                                                        .foregroundColor(.pink)
                                                }
                                            }
                                            .padding(12)
                                            .background(selectedReflection == option ? Color.pink.opacity(0.08) : Color(.systemGray6))
                                            .clipShape(RoundedRectangle(cornerRadius: 10))
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                        }
                    }
                    .padding(16)
                }
            }
            .navigationTitle("记录当下")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("丢弃") { onDismiss(false, nil) }
                        .foregroundColor(.secondary)
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("保存") {
                        let finalReflection = selectedReflection ?? generatedReflection ?? (userInput.isEmpty ? nil : userInput)
                        onDismiss(true, finalReflection)
                    }
                    .bold()
                    .disabled(isGenerating)
                }
            }
            .overlay(alignment: .bottom) {
                if showSwipeHint {
                    Text("← 左滑丢弃　右滑保存 →")
                        .font(.caption)
                        .foregroundColor(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(Color.black.opacity(0.6))
                        .clipShape(Capsule())
                        .padding(.bottom, 24)
                        .transition(.opacity)
                }
            }
        }
        .offset(x: dragOffset * 0.25)
        .gesture(
            DragGesture()
                .onChanged { value in
                    guard abs(value.translation.width) > abs(value.translation.height) else { return }
                    dragOffset = value.translation.width
                }
                .onEnded { value in
                    guard abs(value.translation.width) > abs(value.translation.height) else {
                        dragOffset = 0
                        return
                    }
                    withAnimation(.spring(response: 0.3)) { dragOffset = 0 }
                    if value.translation.width > 100 {
                        let finalReflection = selectedReflection ?? generatedReflection ?? (userInput.isEmpty ? nil : userInput)
                        onDismiss(true, finalReflection)
                    } else if value.translation.width < -100 {
                        onDismiss(false, nil)
                    }
                }
        )
        .onAppear {
            if !swipeHintShown {
                swipeHintShown = true
                withAnimation(.easeIn(duration: 0.3).delay(0.8)) { showSwipeHint = true }
                Task {
                    try? await Task.sleep(for: .seconds(2.5))
                    withAnimation(.easeOut(duration: 0.4)) { showSwipeHint = false }
                }
            }
        }
    }

    // MARK: - Mood Reflection Generation

    private func generateMoodReflection() {
        isGenerating = true
        generateError = nil

        Task {
            do {
                if userInput.isEmpty {
                    // Generate 3 options
                    let options = try await AIService.shared.generateMoodReflectionOptions(
                        image: image,
                        subType: result.subType
                    )
                    await MainActor.run {
                        reflectionOptions = options
                        selectedReflection = nil
                        generatedReflection = nil
                    }
                } else {
                    // Generate single reflection based on user input
                    let reflection = try await AIService.shared.generateMoodReflection(
                        image: image,
                        userInput: userInput,
                        subType: result.subType
                    )
                    await MainActor.run {
                        generatedReflection = reflection
                        reflectionOptions = []
                        selectedReflection = nil
                    }
                }
            } catch {
                await MainActor.run {
                    generateError = error.localizedDescription
                }
            }
            await MainActor.run {
                isGenerating = false
            }
        }
    }
}
