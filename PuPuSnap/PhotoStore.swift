import UIKit

/// Manages photo storage in the app's Documents/Photos directory.
/// ⚠️ Never store full-resolution images or BLOBs in SwiftData — always use file URLs.
struct PhotoStore {

    // MARK: - Cache

    private static let cache: NSCache<NSString, UIImage> = {
        let c = NSCache<NSString, UIImage>()
        c.countLimit = 100
        return c
    }()

    // MARK: - Directories

    private static var photosDir: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let dir = docs.appendingPathComponent("Photos", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    // MARK: - Save

    /// Compress and save an image to disk. Returns the file path string, or nil on failure.
    /// ⚠️ Runs compression on background thread — safe to call from async context.
    static func save(_ image: UIImage) async -> String? {
        await Task.detached(priority: .userInitiated) {
            guard let data = compress(image) else { return nil }
            let filename = UUID().uuidString + ".jpg"
            let url = photosDir.appendingPathComponent(filename)
            do {
                try data.write(to: url)
                return url.path
            } catch {
                print("PhotoStore.save error: \(error)")
                return nil
            }
        }.value
    }

    // MARK: - Load

    static func load(path: String) -> UIImage? {
        let key = path as NSString
        if let cached = cache.object(forKey: key) { return cached }
        guard let img = UIImage(contentsOfFile: path) else { return nil }
        cache.setObject(img, forKey: key)
        return img
    }

    // MARK: - Delete

    /// Delete the JPEG file. Always call this when deleting a Record from SwiftData
    /// to avoid orphaned files consuming storage.
    static func delete(path: String) {
        guard !path.isEmpty else { return }
        cache.removeObject(forKey: path as NSString)
        try? FileManager.default.removeItem(atPath: path)
    }

    // MARK: - Compress

    /// Compress image to < 800KB JPEG. Runs synchronously — call from background thread.
    /// Steps: 1) resize to max 1920px, 2) iterative quality reduction, floor at 0.1.
    static func compress(_ image: UIImage) -> Data? {
        let maxDimension: CGFloat = 1920
        let targetBytes = 800 * 1024

        // Step 1: Resize
        var working = image
        let size = image.size
        if max(size.width, size.height) > maxDimension {
            let scale = maxDimension / max(size.width, size.height)
            let newSize = CGSize(width: (size.width * scale).rounded(),
                                 height: (size.height * scale).rounded())
            let renderer = UIGraphicsImageRenderer(size: newSize)
            working = renderer.image { _ in image.draw(in: CGRect(origin: .zero, size: newSize)) }
        }

        // Step 2: Compress iteratively
        var quality: CGFloat = 0.75
        while quality >= 0.1 {
            if let data = working.jpegData(compressionQuality: quality),
               data.count <= targetBytes {
                return data
            }
            quality -= 0.15
        }
        // Floor
        return working.jpegData(compressionQuality: 0.1)
    }
}
