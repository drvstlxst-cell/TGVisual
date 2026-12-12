import CoreFoundation
import Foundation
import ImageIO
import SwiftUI
import TGVisualConfig
import TGVisualCore
import UniformTypeIdentifiers

public enum PreviewExportError: Error, LocalizedError, Sendable {
    case renderingFailed
    case encodingFailed
    case writeFailed

    public var errorDescription: String? {
        switch self {
        case .renderingFailed: "The demonstration preview could not be rendered."
        case .encodingFailed: "The demonstration preview could not be encoded as PNG."
        case .writeFailed: "The exported preview could not be written."
        }
    }
}

/// A watermark that is part of the rendered pixels, not a SwiftUI overlay applied
/// after export. There is intentionally no way to turn it off.
public struct DemoWatermarkOverlay: View {
    public init() {}

    public var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill")
            Text(ThemeConfiguration.demoWatermarkText)
                .tracking(0.8)
        }
        .font(.system(size: 12, weight: .black, design: .rounded))
        .foregroundStyle(.white)
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(
            Capsule().fill(Color(hex: "#C93030").opacity(0.94))
        )
        .overlay(Capsule().stroke(Color.white.opacity(0.35), lineWidth: 1))
        .padding(14)
        .accessibilityLabel("Demonstration image. Not real Telegram data.")
    }
}

@MainActor
public struct PreviewRenderer {
    public init() {}

    /// Always adds `DemoWatermarkOverlay` to the rendered content.
    public func renderPNG<Content: View>(
        content: Content,
        size: CGSize,
        scale: CGFloat = 3
    ) throws -> Data {
        let framed = content
            .frame(width: size.width, height: size.height)
            .overlay(alignment: .bottomTrailing) {
                DemoWatermarkOverlay()
            }
            .environment(\.colorScheme, .dark)
        let renderer = ImageRenderer(content: framed)
        renderer.scale = max(1, min(scale, 4))
        renderer.proposedSize = ProposedViewSize(width: size.width, height: size.height)
        guard let image = renderer.cgImage else {
            throw PreviewExportError.renderingFailed
        }
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            data as CFMutableData,
            UTType.png.identifier as CFString,
            1,
            nil
        ) else {
            throw PreviewExportError.encodingFailed
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else {
            throw PreviewExportError.encodingFailed
        }
        return data as Data
    }

    public func writeTemporaryPNG<Content: View>(
        content: Content,
        size: CGSize,
        scale: CGFloat = 3
    ) throws -> URL {
        let data = try renderPNG(content: content, size: size, scale: scale)
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("TGVisualExports", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("TGVisual-DEMO-\(Int(Date().timeIntervalSince1970)).png")
        do {
            #if os(iOS)
            try data.write(to: url, options: [.atomic, .completeFileProtection])
            #else
            try data.write(to: url, options: .atomic)
            #endif
        } catch {
            throw PreviewExportError.writeFailed
        }
        return url
    }
}
