import SwiftUI

struct AnalyzingView: View {
    let image: UIImage?
    @Binding var statusMessage: String
    @State private var dotCount = 0
    let timer = Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(spacing: 24) {
            // Photo preview
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 220, height: 220)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16)
                            .stroke(Color(.systemGray5), lineWidth: 1)
                    )
            } else {
                RoundedRectangle(cornerRadius: 16)
                    .fill(Color(.systemGray5))
                    .frame(width: 220, height: 220)
            }

            // Status
            VStack(spacing: 8) {
                Text(statusMessage + String(repeating: ".", count: dotCount + 1))
                    .font(.headline)
                    .onReceive(timer) { _ in
                        dotCount = (dotCount + 1) % 3
                    }
                Text("通常 2–4 秒完成")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .padding(32)
        .interactiveDismissDisabled()
    }
}
