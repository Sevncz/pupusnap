import SwiftUI

// MARK: - Share Card Template

/// 9:16 visual card suitable for sharing on XHS/WeChat moments.
/// Rendered to UIImage via ImageRenderer at screen scale.
struct ShareCardView: View {
    let result: SnapResult
    let image: UIImage

    private let cardWidth: CGFloat = 360
    private let cardHeight: CGFloat = 640

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            // Full-bleed photo
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: cardWidth, height: cardHeight)
                .clipped()

            // Bottom gradient overlay
            LinearGradient(
                colors: [.clear, .black.opacity(0.75)],
                startPoint: .init(x: 0, y: 0.45),
                endPoint: .bottom
            )
            .frame(width: cardWidth, height: cardHeight)

            // Text content
            VStack(alignment: .leading, spacing: 10) {
                Text(result.title)
                    .font(.title2).bold()
                    .foregroundColor(.white)

                if let caption = result.captionXHS ?? result.captionWechat {
                    Text(caption)
                        .font(.subheadline)
                        .foregroundColor(.white.opacity(0.9))
                        .lineLimit(5)
                }

                HStack {
                    Spacer()
                    Text("PuPu Snap")
                        .font(.caption)
                        .foregroundColor(.white.opacity(0.5))
                }
            }
            .padding(24)
        }
        .frame(width: cardWidth, height: cardHeight)
        .clipShape(RoundedRectangle(cornerRadius: 20))
    }
}

// MARK: - Renderer

extension ShareCardView {
    /// Render this card to a UIImage at the device's native scale.
    @MainActor
    static func render(result: SnapResult, image: UIImage) -> UIImage? {
        let card = ShareCardView(result: result, image: image)
        let renderer = ImageRenderer(content: card)
        renderer.scale = UIScreen.main.scale
        return renderer.uiImage
    }
}

// MARK: - Share Sheet

/// UIActivityViewController wrapper for sharing images.
struct ShareSheetView: UIViewControllerRepresentable {
    let activityItems: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: activityItems, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
