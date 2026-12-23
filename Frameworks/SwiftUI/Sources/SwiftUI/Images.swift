// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.
//
// Images, fonts and the styles of text.

import AppKit

// MARK: Images

/// An image: a system symbol, an image of the app's bundle or an NSImage.
@frozen public struct Image: Equatable {
    @usableFromInline internal var provider: ImageBox
    public typealias Body = Never

    internal init(_ provider: ImageBox) { self.provider = provider }

    public init(systemName name: String) { self.init(ImageBox(.symbol(name))) }
    public init(_ name: String, bundle: Bundle? = nil) { self.init(ImageBox(.named(name, bundle))) }
    public init(nsImage: NSImage) { self.init(ImageBox(.image(nsImage))) }

    public static func == (a: Image, b: Image) -> Bool { a.provider === b.provider }

    /// How an image fills a size larger than its own.
    public enum ResizingMode: Hashable, Sendable {
        case tile
        case stretch
    }

    /// Whether an image is drawn in its own colors or in the foreground color.
    public enum TemplateRenderingMode: Hashable, Sendable {
        case template
        case original
    }

    public func resizable(capInsets: EdgeInsets = EdgeInsets(), resizingMode: ResizingMode = .stretch) -> Image {
        Image(provider.with { $0.resizable = true })
    }

    public func renderingMode(_ renderingMode: TemplateRenderingMode?) -> Image {
        Image(provider.with { $0.renderingMode = renderingMode })
    }
}

extension Image: View, PrimitiveView {
    func makeNode() -> ViewNode { .platform(PlatformImage(provider: provider)) }
}

@usableFromInline internal final class ImageBox {
    enum Source {
        case symbol(String)
        case named(String, Bundle?)
        case image(NSImage)
    }
    let source: Source
    var resizable = false
    var renderingMode: Image.TemplateRenderingMode?

    init(_ source: Source) { self.source = source }

    func with(_ change: (ImageBox) -> Void) -> ImageBox {
        let copy = ImageBox(source)
        copy.resizable = resizable
        copy.renderingMode = renderingMode
        change(copy)
        return copy
    }

    var isSymbol: Bool {
        if case .symbol = source { return true }
        return false
    }

    func image() -> NSImage? {
        switch source {
        case .symbol(let name): return NSImage(systemSymbolName: name, accessibilityDescription: nil)
        case .named(let name, let bundle):
            return (bundle ?? .main).image(forResource: name) ?? (NSImage.imageNamed(name) as? NSImage)
        case .image(let image): return image
        }
    }
}

internal struct PlatformImage: PlatformView {
    let provider: ImageBox

    /// The image as drawn in an environment: a symbol as large as the font's
    /// text, and in the foreground color when it is a template.
    func resolved(_ environment: EnvironmentValues) -> NSImage? {
        guard let image = provider.image()?.copy() as? NSImage else { return nil }
        if provider.isSymbol, !provider.resizable, image.size.height > 0 {
            let height = ceil((environment.font?.nsFont.pointSize ?? NSFont.systemFontSize) * 1.15)
            image.size = NSSize(width: ceil(image.size.width * height / image.size.height), height: height)
        }
        image.isTemplate = provider.renderingMode.map { $0 == .template } ?? provider.isSymbol
        return image
    }

    func makeView(_ environment: EnvironmentValues) -> NSView {
        let view = NSImageView(frame: .zero)
        updateView(view, environment)
        return view
    }

    func updateView(_ view: NSView, _ environment: EnvironmentValues) {
        guard let view = view as? NSImageView else { return }
        let image = resolved(environment)
        view.image = image
        view.imageScaling = provider.resizable ? .scaleAxesIndependently : .scaleNone
        view.contentTintColor = image?.isTemplate == true ? (environment.foregroundColor?.nsColor ?? .labelColor) : nil
    }

    func sizeThatFits(_ proposal: ProposedViewSize, view: NSView, horizontal: Bool) -> CGSize {
        let size = (view as? NSImageView)?.image?.size ?? .zero
        guard provider.resizable else { return size }
        return CGSize(width: proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? size.width,
                      height: proposal.height.flatMap { $0.isFinite ? $0 : nil } ?? size.height)
    }
}

/// An image loaded from a URL, and what is shown while it loads.
public struct AsyncImage<Content: View>: View {
    internal var url: URL?
    internal var scale: CGFloat
    internal var content: (AsyncImagePhase) -> Content
    public init(url: URL?, scale: CGFloat = 1, transaction: Transaction = Transaction(),
                @ViewBuilder content: @escaping (AsyncImagePhase) -> Content) {
        self.url = url
        self.scale = scale
        self.content = content
    }
    public typealias Body = Never
}

extension AsyncImage {
    public init<I: View, P: View>(url: URL?, scale: CGFloat = 1, @ViewBuilder content: @escaping (Image) -> I,
                                  @ViewBuilder placeholder: @escaping () -> P) where Content == _ConditionalContent<I, P> {
        self.init(url: url, scale: scale) { phase in
            if let image = phase.image { content(image) } else { placeholder() }
        }
    }
}

extension AsyncImage where Content == Image? {
    public init(url: URL?, scale: CGFloat = 1) {
        self.init(url: url, scale: scale) { phase in phase.image }
    }
}

/// Where an AsyncImage's load is.
public enum AsyncImagePhase {
    case empty
    case success(Image)
    case failure(Error)

    public var image: Image? {
        if case .success(let image) = self { return image }
        return nil
    }
    public var error: Error? {
        if case .failure(let error) = self { return error }
        return nil
    }
}

extension AsyncImage: PrimitiveView {
    func makeNode() -> ViewNode {
        var loader: ImageLoader?
        if let context = MakeContext.current {
            let slot = context.slot(0)
            if let kept = context.object(at: slot) as? ImageLoader, kept.url == url {
                loader = kept
            } else {
                let made = ImageLoader(url: url, scale: scale)
                context.setObject(made, at: slot)
                loader = made
            }
        }
        return ViewNode.make(content(loader?.phase ?? .empty))
    }
}

/// Loads an image once; the views are redrawn when it is in.
internal final class ImageLoader {
    let url: URL?
    private(set) var phase: AsyncImagePhase = .empty
    private var task: URLSessionDataTask?

    init(url: URL?, scale: CGFloat) {
        self.url = url
        guard let url else { return }
        task = URLSession.shared.dataTask(with: url) { [weak self] data, _, error in
            DispatchQueue.main.async {
                guard let self else { return }
                if let data, let image = NSImage(data: data) {
                    if scale > 0, scale != 1 {
                        image.size = NSSize(width: image.size.width / scale, height: image.size.height / scale)
                    }
                    self.phase = .success(Image(nsImage: image))
                } else {
                    self.phase = .failure(error ?? URLError(.cannotDecodeContentData))
                }
                ViewNode.invalidateSoon()
            }
        }
        task?.resume()
    }

    deinit { task?.cancel() }
}

// MARK: Fonts

extension Font {
    /// The designs of the system font.
    public enum Design: Hashable, Sendable {
        case `default`
        case serif
        case rounded
        case monospaced
    }

    /// The weights of a font.
    public struct Weight: Hashable, Sendable {
        internal var value: CGFloat
        public static var ultraLight: Weight { Weight(value: NSFont.Weight.ultraLight.rawValue) }
        public static var thin: Weight { Weight(value: NSFont.Weight.thin.rawValue) }
        public static var light: Weight { Weight(value: NSFont.Weight.light.rawValue) }
        public static var regular: Weight { Weight(value: NSFont.Weight.regular.rawValue) }
        public static var medium: Weight { Weight(value: NSFont.Weight.medium.rawValue) }
        public static var semibold: Weight { Weight(value: NSFont.Weight.semibold.rawValue) }
        public static var bold: Weight { Weight(value: NSFont.Weight.bold.rawValue) }
        public static var heavy: Weight { Weight(value: NSFont.Weight.heavy.rawValue) }
        public static var black: Weight { Weight(value: NSFont.Weight.black.rawValue) }
    }

    /// The styles of text, each a size of the system font.
    public enum TextStyle: CaseIterable, Hashable, Sendable {
        case largeTitle, title, title2, title3, headline, subheadline, body, callout, footnote, caption, caption2

        internal var size: CGFloat {
            switch self {
            case .largeTitle: return 26
            case .title: return 22
            case .title2: return 17
            case .title3: return 15
            case .headline, .body: return NSFont.systemFontSize
            case .subheadline: return 11
            case .callout: return 12
            case .footnote, .caption: return 10
            case .caption2: return 10
            }
        }

        internal var weight: Weight { self == .headline ? .bold : .regular }
    }

    public static var title2: Font { system(.title2) }
    public static var title3: Font { system(.title3) }
    public static var subheadline: Font { system(.subheadline) }
    public static var caption2: Font { system(.caption2) }

    public static func system(size: CGFloat, weight: Weight = .regular, design: Design = .default) -> Font {
        Font({ makeSystemFont(size, weight, design) }, key: "system \(size) \(weight.value) \(design)")
    }

    public static func system(_ style: TextStyle, design: Design = .default) -> Font {
        system(size: style.size, weight: style.weight, design: design)
    }

    public static func system(_ style: TextStyle, design: Design? = nil, weight: Weight? = nil) -> Font {
        system(size: style.size, weight: weight ?? style.weight, design: design ?? .default)
    }

    /// The font in its fixed-width design.
    public func monospaced() -> Font {
        let base = provider
        return Font({
            let font = base.make()
            return NSFont.monospacedSystemFont(ofSize: font.pointSize, weight: Font.weight(of: font))
        }, key: base.key + " monospaced")
    }

    public func bold() -> Font { weight(.bold) }

    public func weight(_ weight: Weight) -> Font {
        let base = provider
        return Font({
            let font = base.make()
            if font.isFixedPitch {
                return NSFont.monospacedSystemFont(ofSize: font.pointSize, weight: NSFont.Weight(weight.value))
            }
            return NSFont.systemFont(ofSize: font.pointSize, weight: NSFont.Weight(weight.value))
        }, key: base.key + " weight \(weight.value)")
    }

    public func italic() -> Font {
        let base = provider
        return Font({
            NSFontManager.shared.convert(base.make(), toHaveTrait: .italicFontMask)
        }, key: base.key + " italic")
    }

    private static func makeSystemFont(_ size: CGFloat, _ weight: Weight, _ design: Design) -> NSFont {
        switch design {
        case .monospaced: return NSFont.monospacedSystemFont(ofSize: size, weight: NSFont.Weight(weight.value))
        default: return NSFont.systemFont(ofSize: size, weight: NSFont.Weight(weight.value))
        }
    }

    private static func weight(of font: NSFont) -> NSFont.Weight {
        NSFontManager.shared.traits(of: font).contains(.boldFontMask) ? .bold : .regular
    }
}

// MARK: Colors and materials

extension Color {
    public static var brown: Color { Color(nsColor: .systemBrown) }
    public static var mint: Color { Color(nsColor: NSColor(srgbRed: 0, green: 0.78, blue: 0.75, alpha: 1)) }
    public static var teal: Color { Color(nsColor: .systemTeal) }
    public static var cyan: Color { Color(nsColor: NSColor(srgbRed: 0.2, green: 0.68, blue: 0.9, alpha: 1)) }
    public static var indigo: Color { Color(nsColor: .systemIndigo) }
}

/// A translucent background: in Minkar, the window's background with the
/// material's opacity (no blur yet).
public struct Material: ShapeStyle, Sendable {
    internal var opacity: CGFloat
    public static var ultraThick: Material { Material(opacity: 0.95) }
    public static var thick: Material { Material(opacity: 0.85) }
    public static var regular: Material { Material(opacity: 0.75) }
    public static var thin: Material { Material(opacity: 0.6) }
    public static var ultraThin: Material { Material(opacity: 0.45) }
    public static var bar: Material { Material(opacity: 0.9) }

    internal var color: NSColor { NSColor.windowBackgroundColor.withAlphaComponent(opacity) }
}

extension ShapeStyle where Self == Material {
    public static var ultraThickMaterial: Material { .ultraThick }
    public static var thickMaterial: Material { .thick }
    public static var regularMaterial: Material { .regular }
    public static var thinMaterial: Material { .thin }
    public static var ultraThinMaterial: Material { .ultraThin }
    public static var bar: Material { Material.bar }
}

// MARK: Styles of a text

extension Text {
    public func font(_ font: Font?) -> Text { styled { $0.font = font } }
    public func foregroundColor(_ color: Color?) -> Text { styled { $0.color = color } }
    public func bold() -> Text { styled { $0.bold = true } }
    public func bold(_ isActive: Bool) -> Text { styled { $0.bold = isActive } }
    public func italic() -> Text { styled { $0.italic = true } }
    public func fontWeight(_ weight: Font.Weight?) -> Text { styled { $0.weight = weight } }

    /// Text's layout is fixed (one string, the layout iTerm2 runs with): its
    /// styles are kept in a registry, the string ending with the index of
    /// its style after a marker no text has.
    private func styled(_ change: (inout TextStyleSet) -> Void) -> Text {
        var (base, style) = TextStyleSet.split(string)
        change(&style)
        var text = self
        text.string = base + style.marker
        return text
    }
}

internal struct TextStyleSet: Hashable {
    var font: Font?
    var color: Color?
    var bold = false
    var italic = false
    var weight: Font.Weight?

    static let marker = "\u{0}\u{F8FE}"
    nonisolated(unsafe) private static var styles: [TextStyleSet] = []
    nonisolated(unsafe) private static var indexes: [TextStyleSet: Int] = [:]

    var marker: String {
        let index: Int
        if let known = Self.indexes[self] {
            index = known
        } else {
            index = Self.styles.count
            Self.styles.append(self)
            Self.indexes[self] = index
        }
        return Self.marker + String(index)
    }

    /// A text's string and its style.
    static func split(_ string: String) -> (String, TextStyleSet) {
        guard let range = string.range(of: marker, options: .backwards),
              let index = Int(string[range.upperBound...]), styles.indices.contains(index) else {
            return (string, TextStyleSet())
        }
        return (String(string[..<range.lowerBound]), styles[index])
    }

    /// The style as the environment its text is drawn in.
    func apply(to environment: inout EnvironmentValues) {
        if let color { environment.foregroundColor = color }
        var font = self.font ?? environment.font
        if let weight { font = (font ?? .body).weight(weight) }
        if bold { font = (font ?? .body).bold() }
        if italic { font = (font ?? .body).italic() }
        if let font { environment.font = font }
    }
}
