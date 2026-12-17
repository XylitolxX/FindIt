import SwiftUI
import UIKit
import AVFoundation
import ImageIO

/// 媒体缩略图：照片直接读，视频抽首帧
struct MediaThumb: View {
    @EnvironmentObject var store: Store
    let ref: MediaRef
    var corner: CGFloat = 14

    @State private var image: UIImage?

    var body: some View {
        ZStack {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Rectangle().fill(Color.secondary.opacity(0.15))
                Image(systemName: ref.kind == .video ? "video" : "photo")
                    .foregroundStyle(.secondary)
            }
            if ref.kind == .video {
                Image(systemName: "play.circle.fill")
                    .font(.title2)
                    .foregroundStyle(.white)
                    .shadow(radius: 4)
            }
        }
        .clipped()
        .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
        .task(id: ref.filename) {
            image = await Self.loadThumb(url: store.mediaURL(ref), kind: ref.kind)
        }
    }

    /// 缩略图缓存：列表滚动不重复解码原图
    private static let cache = NSCache<NSString, UIImage>()

    static func loadThumb(url: URL, kind: MediaKind) async -> UIImage? {
        let key = url.lastPathComponent as NSString
        if let cached = cache.object(forKey: key) { return cached }
        let image: UIImage?
        switch kind {
        case .photo:
            image = downsampled(url: url, maxPixel: 360)
        case .video:
            let asset = AVURLAsset(url: url)
            let generator = AVAssetImageGenerator(asset: asset)
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = CGSize(width: 600, height: 600)
            let time = CMTime(seconds: 0.1, preferredTimescale: 600)
            if let cg = try? await generator.image(at: time).image {
                image = UIImage(cgImage: cg)
            } else {
                image = nil
            }
        }
        if let image {
            cache.setObject(image, forKey: key)
        }
        return image
    }

    /// ImageIO 降采样解码，避免整张大图进内存
    private static func downsampled(url: URL, maxPixel: CGFloat) -> UIImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
            kCGImageSourceCreateThumbnailWithTransform: true
        ]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return nil
        }
        return UIImage(cgImage: cg)
    }
}

/// 详情页大图
struct MediaLargeImage: View {
    @EnvironmentObject var store: Store
    let ref: MediaRef

    var body: some View {
        if let image = UIImage(contentsOfFile: store.mediaURL(ref).path) {
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
        } else {
            ContentUnavailableView("照片读不出来", systemImage: "photo.badge.exclamationmark")
        }
    }
}
