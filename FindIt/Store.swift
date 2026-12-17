import Foundation
import UIKit

@MainActor
final class Store: ObservableObject {
    @Published var items: [Item] = []

    private let fileURL: URL
    let mediaDir: URL

    init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        fileURL = docs.appendingPathComponent("findit.json")
        mediaDir = docs.appendingPathComponent("Media", isDirectory: true)
        try? FileManager.default.createDirectory(at: mediaDir, withIntermediateDirectories: true)
        load()
    }

    func mediaURL(_ ref: MediaRef) -> URL {
        mediaDir.appendingPathComponent(ref.filename)
    }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL) else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let decoded = try? decoder.decode([Item].self, from: data) {
            items = decoded
        }
    }

    private func save() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(items) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }

    /// 写入一张照片（自动压缩），返回引用
    func savePhoto(_ image: UIImage) -> MediaRef? {
        let resized = image.resized(maxDimension: 2048)
        guard let data = resized.jpegData(compressionQuality: 0.85) else { return nil }
        let name = UUID().uuidString + ".jpg"
        do {
            try data.write(to: mediaDir.appendingPathComponent(name), options: .atomic)
            return MediaRef(kind: .photo, filename: name)
        } catch {
            return nil
        }
    }

    /// 把选中的视频文件拷进沙盒
    func saveVideo(from source: URL) -> MediaRef? {
        let ext = source.pathExtension.isEmpty ? "mov" : source.pathExtension
        let name = UUID().uuidString + "." + ext
        let dest = mediaDir.appendingPathComponent(name)
        do {
            if FileManager.default.fileExists(atPath: dest.path) {
                try FileManager.default.removeItem(at: dest)
            }
            try FileManager.default.copyItem(at: source, to: dest)
            return MediaRef(kind: .video, filename: name)
        } catch {
            return nil
        }
    }

    func add(_ item: Item) {
        items.insert(item, at: 0)
        save()
    }

    func update(_ item: Item) {
        guard let idx = items.firstIndex(where: { $0.id == item.id }) else { return }
        var updated = item
        updated.updatedAt = Date()
        // 删除被移除的媒体文件
        let kept = Set(updated.media.map(\.filename))
        for old in items[idx].media where !kept.contains(old.filename) {
            try? FileManager.default.removeItem(at: mediaURL(old))
        }
        items[idx] = updated
        save()
    }

    func delete(_ item: Item) {
        for ref in item.media {
            try? FileManager.default.removeItem(at: mediaURL(ref))
        }
        items.removeAll { $0.id == item.id }
        save()
    }

    func delete(at offsets: IndexSet, in list: [Item]) {
        for index in offsets {
            delete(list[index])
        }
    }

    var totalMediaCount: Int { items.reduce(0) { $0 + $1.media.count } }

    var mediaBytes: Int64 {
        var total: Int64 = 0
        for item in items {
            for ref in item.media {
                let attrs = try? FileManager.default.attributesOfItem(atPath: mediaURL(ref).path)
                total += (attrs?[.size] as? NSNumber)?.int64Value ?? 0
            }
        }
        return total
    }
}

extension UIImage {
    func resized(maxDimension: CGFloat) -> UIImage {
        let longest = max(size.width, size.height)
        guard longest > maxDimension else { return self }
        let scale = maxDimension / longest
        let newSize = CGSize(width: size.width * scale, height: size.height * scale)
        let renderer = UIGraphicsImageRenderer(size: newSize)
        return renderer.image { _ in
            draw(in: CGRect(origin: .zero, size: newSize))
        }
    }
}
