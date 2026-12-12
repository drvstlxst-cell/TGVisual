import AVKit
import ImageIO
import SwiftUI
import UIKit
import TGVisualCore
import TGVisualData
import TGVisualTelegram

struct TelegramPhotoView: View {
    let fileID: Int32?
    let initials: String
    let size: CGFloat
    let seed: String
    @EnvironmentObject private var themeManager: ThemeManager
    @EnvironmentObject private var session: TelegramSessionManager
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                TGAvatar(initials: initials, size: size, seed: seed)
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(Circle().stroke(themeManager.theme.border, lineWidth: 1))
        .task(id: fileID) {
            guard let fileID else { return }
            if let url = await session.downloadPhoto(fileID: fileID),
               let data = try? Data(contentsOf: url),
               let loaded = UIImage(data: data) {
                image = loaded
            }
        }
    }
}

struct LocalMediaView: View {
    let mediaAssetID: UUID?
    let fallbackSymbol: String
    var contentMode: ContentMode = .fill
    @EnvironmentObject private var themeManager: ThemeManager
    @EnvironmentObject private var container: DependencyContainer
    @State private var image: UIImage?
    @State private var rawData: Data?
    @State private var mediaKind: AttachmentKind = .none

    var body: some View {
        ZStack {
            if let image {
                if mediaKind == .video {
                    VideoAttachmentView(url: temporaryVideoURL ?? URL(fileURLWithPath: "/dev/null"))
                } else {
                    AnimatedImageView(data: rawData, fallback: image)
                        .aspectRatio(contentMode: contentMode)
                }
            } else {
                LinearGradient(
                    colors: [themeManager.theme.accent.opacity(0.28), themeManager.theme.card],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                Image(systemName: fallbackSymbol)
                    .font(.system(size: 28, weight: .light))
                    .foregroundStyle(themeManager.theme.accent)
            }
        }
        .clipped()
        .task(id: mediaAssetID) {
            guard let mediaAssetID,
                  let asset = try? container.mediaAssets.asset(id: mediaAssetID),
                  let url = try? container.mediaStorage.url(for: asset),
                  let data = try? Data(contentsOf: url),
                  let loaded = UIImage(data: data) else { return }
            mediaKind = asset.kind
            rawData = data
            image = loaded
            if asset.kind == .video {
                temporaryVideoURL = url
            }
        }
    }

    @State private var temporaryVideoURL: URL?
}

struct AnimatedImageView: UIViewRepresentable {
    let data: Data?
    let fallback: UIImage

    func makeUIView(context: Context) -> UIImageView {
        let view = UIImageView()
        view.contentMode = .scaleAspectFill
        view.clipsToBounds = true
        configure(view)
        return view
    }

    func updateUIView(_ uiView: UIImageView, context: Context) {
        configure(uiView)
    }

    private func configure(_ view: UIImageView) {
        guard let data,
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              CGImageSourceGetCount(source) > 1 else {
            view.image = data.flatMap { UIImage(data: $0) } ?? fallback
            view.animationImages = nil
            return
        }
        var frames: [UIImage] = []
        var duration: Double = 0
        for index in 0..<CGImageSourceGetCount(source) {
            guard let cgImage = CGImageSourceCreateImageAtIndex(source, index, nil) else { continue }
            frames.append(UIImage(cgImage: cgImage))
            if let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any],
               let gif = properties[kCGImagePropertyGIFDictionary] as? [CFString: Any],
               let delay = gif[kCGImagePropertyGIFUnclampedDelayTime] as? Double {
                duration += max(delay, 0.05)
            } else {
                duration += 0.1
            }
        }
        view.image = frames.first ?? fallback
        view.animationImages = frames
        view.animationDuration = max(duration, 0.1)
        view.startAnimating()
    }
}

struct VideoAttachmentView: View {
    let url: URL

    var body: some View {
        VideoPlayer(player: AVPlayer(url: url))
            .aspectRatio(16 / 9, contentMode: .fit)
    }
}
