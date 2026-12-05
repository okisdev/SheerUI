import SwiftUI

#if os(macOS)
import AppKit
typealias AvatarImage = NSImage
#else
import UIKit
typealias AvatarImage = UIImage
#endif

/// A person's picture, or their initials on a hue that stays with their name. A dot at its foot can carry their state.
public struct Avatar: View {
    public enum Source {
        case url(URL)
        #if os(macOS)
        case image(NSImage)
        #else
        case image(UIImage)
        #endif
    }

    public enum Shape: Sendable { case roundedSquare, circle }

    private let name: String
    private let source: Source?
    let size: CGFloat
    private let shape: Shape
    private let badge: Color?
    @Environment(\.theme) private var theme
    @Environment(\.displayScale) private var displayScale
    @State private var loaded: (url: URL, image: AvatarImage)?

    public init(_ name: String, source: Source? = nil, size: CGFloat = 24, shape: Shape = .roundedSquare, badge: Color? = nil) {
        self.name = name
        self.source = source
        self.size = max(0, size)
        self.shape = shape
        self.badge = badge
    }

    public var body: some View {
        let outline = outline(radius: theme.radius.avatar)
        let image = picture
        ZStack {
            if let image {
                #if os(macOS)
                let picture = Image(nsImage: image)
                #else
                let picture = Image(uiImage: image)
                #endif
                picture.resizable().interpolation(.high).scaledToFill()
            } else {
                fallbackColor
                Text(verbatim: Self.initials(for: name))
                    .textRole(.rowMeta)
                    .fontWeight(.semibold)
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.4)
                    .padding(.horizontal, size / 10)
            }
        }
        .frame(width: size, height: size)
        .clipShape(outline)
        .overlay {
            if image != nil { outline.strokeBorder(theme.palette.hairline, lineWidth: 1 / displayScale) }
        }
        .overlay(alignment: .bottomTrailing) {
            if let badge {
                Circle()
                    .fill(badge)
                    .frame(width: size / 3, height: size / 3)
                    .background(theme.palette.sheet, in: Circle().inset(by: -1.5))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: name))
        .accessibilityAddTraits(.isImage)
        .task(id: url) {
            loaded = nil
            guard let url else { return }
            let image = await AvatarPictures.image(at: url)
            if !Task.isCancelled { loaded = image.map { (url, $0) } }
        }
    }

    private func outline(radius: CGFloat) -> RoundedRectangle {
        RoundedRectangle(cornerRadius: shape == .circle ? size / 2 : radius, style: shape == .circle ? .circular : .continuous)
    }

    private var url: URL? {
        if case .url(let url) = source { url } else { nil }
    }

    private var picture: AvatarImage? {
        if case .image(let image) = source { return image }
        return loaded?.url == url ? loaded?.image : nil
    }

    private var fallbackColor: Color {
        guard let index = Self.hueIndex(for: name, count: theme.palette.kinds.count) else { return theme.palette.secondaryInk }
        return theme.palette.kinds[index]
    }

    nonisolated static func initials(for name: String) -> String {
        let words = name.split(whereSeparator: \.isWhitespace)
        guard let first = words.first?.first else { return "" }
        var initials = String(first.uppercased().prefix(1))
        if words.count > 1, let last = words.last?.first { initials += last.uppercased().prefix(1) }
        return initials
    }

    nonisolated static func hueIndex(for name: String, count: Int) -> Int? {
        guard count > 0 else { return nil }
        let hash = name.precomposedStringWithCanonicalMapping.utf8.reduce(UInt64(0xcbf29ce484222325)) {
            ($0 ^ UInt64($1)) &* 0x100000001b3
        }
        return Int(hash % UInt64(count))
    }
}

@MainActor enum AvatarPictures {
    private static let sharedSession: URLSession = {
        let configuration = URLSessionConfiguration.default
        configuration.urlCache = URLCache(
            memoryCapacity: 4 * 1024 * 1024, diskCapacity: 64 * 1024 * 1024,
            directory: URL.cachesDirectory.appending(path: "SheerUI/Avatars"))
        return URLSession(configuration: configuration)
    }()

    static func image(at url: URL, session: URLSession = sharedSession) async -> AvatarImage? {
        guard let (data, response) = try? await session.data(from: url),
            (response as? HTTPURLResponse).map({ (200..<300).contains($0.statusCode) }) ?? true
        else { return nil }
        return AvatarImage(data: data)
    }
}
