// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.
//
// Controls: AppKit's own controls (NSButton, NSTextField, NSProgressIndicator)
// as platform views, their behavior from the public documentation.

import AppKit

// MARK: Buttons

/// A control that runs an action when the user clicks it.
public struct Button<Label: View>: View {
    internal var action: () -> Void
    internal var label: Label
    public init(action: @escaping () -> Void, @ViewBuilder label: () -> Label) {
        self.action = action
        self.label = label()
    }
    public typealias Body = Never
}

extension Button where Label == Text {
    public init(_ titleKey: LocalizedStringKey, action: @escaping () -> Void) {
        self.init(action: action) { Text(titleKey) }
    }
    @_disfavoredOverload public init<S: StringProtocol>(_ title: S, action: @escaping () -> Void) {
        self.init(action: action) { Text(title) }
    }
}

extension Button: PrimitiveView {
    func makeNode() -> ViewNode {
        let label = ViewNode.make(self.label)
        let environment = MakeContext.current?.environment ?? EnvironmentValues()
        if let style = environment.customButtonStyle {
            return style.makeNode(label: label, action: action)
        }
        return .platform(PlatformButton(label: label, action: action))
    }
}

/// How the buttons in a view look and behave.
public protocol PrimitiveButtonStyle {
    associatedtype Body: View
    typealias Configuration = PrimitiveButtonStyleConfiguration
    @ViewBuilder func makeBody(configuration: Configuration) -> Body
}

/// What a button style is given: the button's label and its action.
public struct PrimitiveButtonStyleConfiguration {
    /// A button's label, in its style's body.
    public struct Label: View {
        internal var node: ViewNode
        public typealias Body = Never
    }
    public let label: Label
    internal let action: () -> Void
    public func trigger() { action() }
}

extension PrimitiveButtonStyleConfiguration.Label: PrimitiveView {
    func makeNode() -> ViewNode { node }
}

/// A button without a border: only its label.
public struct PlainButtonStyle: PrimitiveButtonStyle {
    public init() {}
    public func makeBody(configuration: Configuration) -> some View {
        ButtonStyleBody(configuration: configuration, kind: .plain)
    }
}

/// A button whose bezel is filled with the accent color.
public struct BorderedProminentButtonStyle: PrimitiveButtonStyle {
    public init() {}
    public func makeBody(configuration: Configuration) -> some View {
        ButtonStyleBody(configuration: configuration, kind: .borderedProminent)
    }
}

/// A button with a bezel.
public struct BorderedButtonStyle: PrimitiveButtonStyle {
    public init() {}
    public func makeBody(configuration: Configuration) -> some View {
        ButtonStyleBody(configuration: configuration, kind: .bordered)
    }
}

/// The platform's default button.
public struct DefaultButtonStyle: PrimitiveButtonStyle {
    public init() {}
    public func makeBody(configuration: Configuration) -> some View {
        ButtonStyleBody(configuration: configuration, kind: .automatic)
    }
}

extension PrimitiveButtonStyle where Self == PlainButtonStyle {
    public static var plain: PlainButtonStyle { PlainButtonStyle() }
}

extension PrimitiveButtonStyle where Self == BorderedProminentButtonStyle {
    public static var borderedProminent: BorderedProminentButtonStyle { BorderedProminentButtonStyle() }
}

extension PrimitiveButtonStyle where Self == BorderedButtonStyle {
    public static var bordered: BorderedButtonStyle { BorderedButtonStyle() }
}

/// The kinds of button AppKit draws.
internal enum ButtonStyleKind {
    case automatic, plain, bordered, borderedProminent
}

/// A built-in style's body: an AppKit button.
internal struct ButtonStyleBody: View, PrimitiveView {
    let configuration: PrimitiveButtonStyleConfiguration
    let kind: ButtonStyleKind
    typealias Body = Never
    func makeNode() -> ViewNode {
        ViewNode(kind: .environment({ $0.buttonStyle = kind }), children: [
            .platform(PlatformButton(label: configuration.label.node, action: configuration.action, kind: kind))
        ])
    }
}

/// A style the buttons under a view use.
internal struct AnyButtonStyle {
    let makeNode: (ViewNode, @escaping () -> Void) -> ViewNode
    func makeNode(label: ViewNode, action: @escaping () -> Void) -> ViewNode { makeNode(label, action) }
}

extension EnvironmentValues {
    internal var customButtonStyle: AnyButtonStyle? {
        get { self[key: CustomButtonStyleKey.self, default: nil] }
        set { self[key: CustomButtonStyleKey.self, default: nil] = newValue }
    }
}

private enum CustomButtonStyleKey {}

/// Sets the style of the buttons in a view.
internal struct ButtonStyleModifier<Style: PrimitiveButtonStyle>: ViewModifier, EnvironmentModifier {
    let style: Style
    typealias Body = Never
    var change: (inout EnvironmentValues) -> Void {
        let style = self.style
        if let builtIn = builtInKind {
            return { $0.customButtonStyle = nil; $0.buttonStyle = builtIn }
        }
        return {
            $0.customButtonStyle = AnyButtonStyle { label, action in
                ViewNode.make(style.makeBody(configuration: PrimitiveButtonStyleConfiguration(
                    label: .init(node: label), action: action)))
            }
        }
    }
    private var builtInKind: ButtonStyleKind? {
        switch style {
        case is PlainButtonStyle: return .plain
        case is BorderedProminentButtonStyle: return .borderedProminent
        case is BorderedButtonStyle: return .bordered
        case is DefaultButtonStyle: return .automatic
        default: return nil
        }
    }
}

extension View {
    public func buttonStyle<S: PrimitiveButtonStyle>(_ style: S) -> some View {
        modifier(ButtonStyleModifier(style: style))
    }
}

/// A button as AppKit draws it: its label's first text is its title and its
/// first image its image.
internal struct PlatformButton: PlatformView {
    let label: ViewNode
    let action: () -> Void
    var kind: ButtonStyleKind? = nil

    func makeView(_ environment: EnvironmentValues) -> NSView {
        let button = ActionButton(frame: .zero)
        updateView(button, environment)
        return button
    }

    func updateView(_ view: NSView, _ environment: EnvironmentValues) {
        guard let button = view as? ActionButton else { return }
        button.handler = action
        let title = label.firstText() ?? ""
        if button.title != title { button.title = title }
        button.image = label.firstImage(environment)
        button.imagePosition = title.isEmpty ? NSImageOnly : (button.image == nil ? NSNoImage : NSImageLeft)
        switch kind ?? environment.buttonStyle {
        case .plain:
            button.isBordered = false
            button.bezelColor = nil
        case .borderedProminent:
            button.isBordered = true
            button.bezelStyle = .rounded
            button.bezelColor = .controlAccentColor
        case .automatic, .bordered:
            button.isBordered = true
            button.bezelStyle = .rounded
            button.bezelColor = nil
        }
        button.isEnabled = environment.isEnabled
        button.controlSize = environment.controlSize.nsControlSize
        button.toolTip = environment.help
        if let font = environment.font?.nsFont { button.font = font }
        if let shortcut = environment.keyboardShortcut {
            button.keyEquivalent = shortcut.key.character.lowercased()
            button.keyEquivalentModifierMask = Int(bitPattern: UInt(shortcut.modifiers.nsModifiers.rawValue))
        } else if !button.keyEquivalent.isEmpty {
            button.keyEquivalent = ""
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, view: NSView, horizontal: Bool) -> CGSize {
        let size = (view as? NSControl)?.sizeThatFits(NSSize(width: 10_000, height: 10_000)) ?? view.fittingSize
        return CGSize(width: ceil(size.width), height: ceil(size.height))
    }
}

/// An NSButton that runs a closure.
internal final class ActionButton: NSButton {
    var handler: (() -> Void)?
    override init(frame: NSRect) {
        super.init(frame: frame)
        target = self
        action = #selector(run(_:))
        setButtonType(.momentaryPushIn)
    }
    required init?(coder: NSCoder) { fatalError("ActionButton is not made from an archive") }
    @objc private func run(_ sender: Any?) { handler?() }
}

/// A key and the modifier keys pressed with it.
internal struct KeyboardShortcut {
    var key: KeyEquivalent
    var modifiers: EventModifiers
}

/// A key a keyboard shortcut uses.
public struct KeyEquivalent: Hashable, Sendable, ExpressibleByExtendedGraphemeClusterLiteral {
    public var character: Character
    public init(_ character: Character) { self.character = character }
    public init(extendedGraphemeClusterLiteral character: Character) { self.init(character) }
    public static var upArrow: KeyEquivalent { KeyEquivalent(Character(UnicodeScalar(NSUpArrowFunctionKey)!)) }
    public static var downArrow: KeyEquivalent { KeyEquivalent(Character(UnicodeScalar(NSDownArrowFunctionKey)!)) }
    public static var leftArrow: KeyEquivalent { KeyEquivalent(Character(UnicodeScalar(NSLeftArrowFunctionKey)!)) }
    public static var rightArrow: KeyEquivalent { KeyEquivalent(Character(UnicodeScalar(NSRightArrowFunctionKey)!)) }
    public static var escape: KeyEquivalent { KeyEquivalent("\u{1B}") }
    public static var delete: KeyEquivalent { KeyEquivalent("\u{8}") }
    public static var deleteForward: KeyEquivalent { KeyEquivalent("\u{7F}") }
    public static var home: KeyEquivalent { KeyEquivalent(Character(UnicodeScalar(NSHomeFunctionKey)!)) }
    public static var end: KeyEquivalent { KeyEquivalent(Character(UnicodeScalar(NSEndFunctionKey)!)) }
    public static var pageUp: KeyEquivalent { KeyEquivalent(Character(UnicodeScalar(NSPageUpFunctionKey)!)) }
    public static var pageDown: KeyEquivalent { KeyEquivalent(Character(UnicodeScalar(NSPageDownFunctionKey)!)) }
    public static var clear: KeyEquivalent { KeyEquivalent(Character(UnicodeScalar(NSClearLineFunctionKey)!)) }
    public static var tab: KeyEquivalent { KeyEquivalent("\t") }
    public static var space: KeyEquivalent { KeyEquivalent(" ") }
    public static var `return`: KeyEquivalent { KeyEquivalent("\r") }
}

/// Modifier keys.
public struct EventModifiers: OptionSet, Hashable, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static var capsLock: EventModifiers { EventModifiers(rawValue: 1 << 0) }
    public static var shift: EventModifiers { EventModifiers(rawValue: 1 << 1) }
    public static var control: EventModifiers { EventModifiers(rawValue: 1 << 2) }
    public static var option: EventModifiers { EventModifiers(rawValue: 1 << 3) }
    public static var command: EventModifiers { EventModifiers(rawValue: 1 << 4) }
    public static var numericPad: EventModifiers { EventModifiers(rawValue: 1 << 5) }
    public static var function: EventModifiers { EventModifiers(rawValue: 1 << 7) }
    public static var all: EventModifiers { EventModifiers(rawValue: 0xBF) }

    internal var nsModifiers: NSEvent.ModifierFlags {
        var flags: NSEvent.ModifierFlags = []
        if contains(.capsLock) { flags.insert(.capsLock) }
        if contains(.shift) { flags.insert(.shift) }
        if contains(.control) { flags.insert(.control) }
        if contains(.option) { flags.insert(.option) }
        if contains(.command) { flags.insert(.command) }
        if contains(.numericPad) { flags.insert(.numericPad) }
        if contains(.function) { flags.insert(.function) }
        return flags
    }
}

extension View {
    /// Gives the buttons in the view a keyboard shortcut.
    public func keyboardShortcut(_ key: KeyEquivalent, modifiers: EventModifiers = .command) -> some View {
        environment(\.keyboardShortcut, KeyboardShortcut(key: key, modifiers: modifiers))
    }

    /// A tip shown when the pointer rests on the view.
    public func help(_ textKey: LocalizedStringKey) -> some View {
        modifier(HelpModifier(text: textKey.resolved(table: nil, bundle: nil)))
    }
    @_disfavoredOverload public func help<S: StringProtocol>(_ text: S) -> some View {
        modifier(HelpModifier(text: String(text)))
    }

    /// Runs an action when the view is clicked count times in a row.
    public func onTapGesture(count: Int = 1, perform action: @escaping () -> Void) -> some View {
        modifier(TapModifier(count: count, action: action))
    }

    /// Runs an action when the user submits a text field in the view.
    public func onSubmit(of triggers: SubmitTriggers = .text, _ action: @escaping () -> Void) -> some View {
        transformEnvironment(\.onSubmit) { outer in
            let inner = outer
            outer = { inner?(); action() }
        }
    }
}

/// What submits a text field.
public struct SubmitTriggers: OptionSet, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static var text: SubmitTriggers { SubmitTriggers(rawValue: 1 << 0) }
    public static var search: SubmitTriggers { SubmitTriggers(rawValue: 1 << 1) }
}

internal struct HelpModifier: ViewModifier, PrimitiveModifier {
    let text: String
    typealias Body = Never
    func apply(to node: ViewNode) -> ViewNode {
        ViewNode(kind: .environment({ $0.help = self.text }), children: [
            .platform(HostedNode(node: node, configure: { $0.toolTip = self.text }))
        ])
    }
}

internal struct TapModifier: ViewModifier, PrimitiveModifier {
    let count: Int
    let action: () -> Void
    typealias Body = Never
    func apply(to node: ViewNode) -> ViewNode {
        .platform(HostedNode(node: node, configure: { view in
            view.clicks = (self.count, self.action)
        }))
    }
}

/// A node tree in a view of its own, for what AppKit does to a view (a tool
/// tip, clicks).
internal struct HostedNode: PlatformView {
    let node: ViewNode
    var configure: (NodeHostView) -> Void = { _ in }

    func makeView(_ environment: EnvironmentValues) -> NSView {
        let view = NodeHostView(node)
        configure(view)
        return view
    }

    func updateView(_ view: NSView, _ environment: EnvironmentValues) {
        guard let view = view as? NodeHostView else { return }
        configure(view)
        view.node = node.within(environment)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, view: NSView, horizontal: Bool) -> CGSize {
        guard let view = view as? NodeHostView else { return .zero }
        return view.size(proposal)
    }
}

// MARK: Text fields

/// A control that edits a string.
public struct TextField<Label: View>: View {
    internal var placeholder: String
    internal var text: Binding<String>
    internal var onEditingChanged: (Bool) -> Void
    internal var onCommit: () -> Void
    public typealias Body = Never
}

extension TextField where Label == Text {
    public init(_ titleKey: LocalizedStringKey, text: Binding<String>, onEditingChanged: @escaping (Bool) -> Void = { _ in }, onCommit: @escaping () -> Void = {}) {
        self.init(placeholder: titleKey.resolved(table: nil, bundle: nil), text: text,
                  onEditingChanged: onEditingChanged, onCommit: onCommit)
    }
    @_disfavoredOverload public init<S: StringProtocol>(_ title: S, text: Binding<String>, onEditingChanged: @escaping (Bool) -> Void = { _ in }, onCommit: @escaping () -> Void = {}) {
        self.init(placeholder: String(title), text: text, onEditingChanged: onEditingChanged, onCommit: onCommit)
    }
}

extension TextField: PrimitiveView {
    func makeNode() -> ViewNode {
        .platform(PlatformTextField(placeholder: placeholder, text: text,
                                    onEditingChanged: onEditingChanged, onCommit: onCommit))
    }
}

/// How the text fields in a view look.
public protocol TextFieldStyle {}

/// A text field with a rounded border.
public struct RoundedBorderTextFieldStyle: TextFieldStyle {
    public init() {}
}

/// A text field as the platform draws it.
public struct DefaultTextFieldStyle: TextFieldStyle {
    public init() {}
}

/// A text field without a border.
public struct PlainTextFieldStyle: TextFieldStyle {
    public init() {}
}

extension TextFieldStyle where Self == RoundedBorderTextFieldStyle {
    public static var roundedBorder: RoundedBorderTextFieldStyle { RoundedBorderTextFieldStyle() }
}

extension TextFieldStyle where Self == PlainTextFieldStyle {
    public static var plain: PlainTextFieldStyle { PlainTextFieldStyle() }
}

extension View {
    public func textFieldStyle<S: TextFieldStyle>(_ style: S) -> some View {
        environment(\.textFieldStyleKind, style is RoundedBorderTextFieldStyle ? 1 : style is PlainTextFieldStyle ? 2 : 0)
    }
}

extension EnvironmentValues {
    internal var textFieldStyleKind: Int {
        get { self[key: TextFieldKindKey.self, default: 0] }
        set { self[key: TextFieldKindKey.self, default: 0] = newValue }
    }
}

private enum TextFieldKindKey {}

internal struct PlatformTextField: PlatformView {
    let placeholder: String
    let text: Binding<String>
    let onEditingChanged: (Bool) -> Void
    let onCommit: () -> Void

    func makeView(_ environment: EnvironmentValues) -> NSView {
        let field = BindingTextField(frame: NSRect(x: 0, y: 0, width: 100, height: 22))
        field.isEditable = true
        field.isSelectable = true
        updateView(field, environment)
        return field
    }

    func updateView(_ view: NSView, _ environment: EnvironmentValues) {
        guard let field = view as? BindingTextField else { return }
        field.binding = text
        field.onEditingChanged = onEditingChanged
        let submit = environment.onSubmit
        let commit = onCommit
        field.onCommit = { commit(); submit?() }
        if field.stringValue != text.wrappedValue { field.stringValue = text.wrappedValue }
        field.placeholderString = placeholder
        switch environment.textFieldStyleKind {
        case 2:
            field.isBordered = false
            field.isBezeled = false
            field.drawsBackground = false
        default:
            field.isBordered = true
            field.isBezeled = true
            field.drawsBackground = true
        }
        field.isEnabled = environment.isEnabled
        field.controlSize = environment.controlSize.nsControlSize
        field.toolTip = environment.help
        if let font = environment.font?.nsFont { field.font = font }
    }

    /// As wide as it is offered (a text field grows along its stack), as high
    /// as one line.
    func sizeThatFits(_ proposal: ProposedViewSize, view: NSView, horizontal: Bool) -> CGSize {
        let height = ceil((view as? NSTextField)?.cell?.cellSize.height ?? 22)
        let width = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? 100
        return CGSize(width: width, height: max(height, 21))
    }
}

/// An NSTextField that writes what is typed to a binding.
internal final class BindingTextField: NSTextField, NSTextFieldDelegate {
    var binding: Binding<String>?
    var onEditingChanged: ((Bool) -> Void)?
    var onCommit: (() -> Void)?

    override init(frame: NSRect) {
        super.init(frame: frame)
        delegate = self
        target = self
        action = #selector(commit(_:))
    }
    required init?(coder: NSCoder) { fatalError("BindingTextField is not made from an archive") }

    func controlTextDidBeginEditing(_ notification: Notification) { onEditingChanged?(true) }
    func controlTextDidEndEditing(_ notification: Notification) { onEditingChanged?(false) }
    func controlTextDidChange(_ notification: Notification) {
        let value = stringValue ?? ""
        if binding?.wrappedValue != value { binding?.wrappedValue = value }
    }
    @objc private func commit(_ sender: Any?) {
        let value = stringValue ?? ""
        if binding?.wrappedValue != value { binding?.wrappedValue = value }
        onCommit?()
    }
}

// MARK: Links, progress, dividers

/// A control that opens a URL.
public struct Link<Label: View>: View {
    internal var destination: URL
    internal var label: Label
    public init(destination: URL, @ViewBuilder label: () -> Label) {
        self.destination = destination
        self.label = label()
    }
    public typealias Body = Never
}

extension Link where Label == Text {
    public init(_ titleKey: LocalizedStringKey, destination: URL) {
        self.init(destination: destination) { Text(titleKey) }
    }
    @_disfavoredOverload public init<S: StringProtocol>(_ title: S, destination: URL) {
        self.init(destination: destination) { Text(title) }
    }
}

extension Link: PrimitiveView {
    func makeNode() -> ViewNode {
        let destination = self.destination
        let label = ViewNode.make(self.label)
        return ViewNode(kind: .environment({ $0.foregroundColor = Color(nsColor: .linkColor) }), children: [
            .platform(HostedNode(node: label, configure: { view in
                view.clicks = (1, { NSWorkspace.shared.open(destination) })
                view.pointingCursor = true
            }))
        ])
    }
}

/// An indicator of progress: spinning while the amount is unknown.
public struct ProgressView<Label: View, CurrentValueLabel: View>: View {
    internal var label: Label?
    internal var fraction: Double?
    public typealias Body = Never
}

extension ProgressView where CurrentValueLabel == EmptyView {
    public init() where Label == EmptyView {
        self.init(label: nil, fraction: nil)
    }
    public init(_ titleKey: LocalizedStringKey) where Label == Text {
        self.init(label: Text(titleKey), fraction: nil)
    }
    @_disfavoredOverload public init<S: StringProtocol>(_ title: S) where Label == Text {
        self.init(label: Text(title), fraction: nil)
    }
    public init(@ViewBuilder label: () -> Label) {
        self.init(label: label(), fraction: nil)
    }
    public init<V: BinaryFloatingPoint>(value: V?, total: V = 1.0) where Label == EmptyView {
        self.init(label: nil, fraction: value.map { Double($0) / Double(total) })
    }
}

extension ProgressView: PrimitiveView {
    func makeNode() -> ViewNode {
        let indicator = ViewNode.platform(PlatformProgress(fraction: fraction))
        guard let label else { return indicator }
        return ViewNode(kind: .vstack(alignment: .center, spacing: 6), children: [indicator, ViewNode.make(label)])
    }
}

internal struct PlatformProgress: PlatformView {
    let fraction: Double?

    func makeView(_ environment: EnvironmentValues) -> NSView {
        let indicator = NSProgressIndicator(frame: NSRect(x: 0, y: 0, width: 32, height: 32))
        updateView(indicator, environment)
        return indicator
    }

    func updateView(_ view: NSView, _ environment: EnvironmentValues) {
        guard let indicator = view as? NSProgressIndicator else { return }
        indicator.controlSize = environment.controlSize.nsControlSize
        if let fraction {
            indicator.style = .bar
            indicator.isIndeterminate = false
            indicator.minValue = 0
            indicator.maxValue = 1
            indicator.doubleValue = fraction
        } else {
            indicator.style = .spinning
            indicator.isIndeterminate = true
            indicator.startAnimation(nil)
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, view: NSView, horizontal: Bool) -> CGSize {
        if fraction != nil {
            return CGSize(width: proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? 100, height: 6)
        }
        let size = (view as? NSProgressIndicator)?.controlSize ?? .regular
        let side: CGFloat = size == .mini ? 10 : size == .small ? 16 : 32
        return CGSize(width: side, height: side)
    }

    func dismantleView(_ view: NSView) {
        (view as? NSProgressIndicator)?.stopAnimation(nil)
    }
}

/// A line that separates content: across a vertical stack, along a
/// horizontal one.
public struct Divider: View {
    public init() {}
    public typealias Body = Never
}

extension Divider: PrimitiveView {
    func makeNode() -> ViewNode { .platform(PlatformDivider()) }
}

internal struct PlatformDivider: PlatformView {
    func makeView(_ environment: EnvironmentValues) -> NSView { SeparatorView(frame: .zero) }
    func updateView(_ view: NSView, _ environment: EnvironmentValues) { view.needsDisplay = true }
    func sizeThatFits(_ proposal: ProposedViewSize, view: NSView, horizontal: Bool) -> CGSize {
        func length(_ value: CGFloat?) -> CGFloat { value.flatMap { $0.isFinite ? $0 : nil } ?? 10 }
        return horizontal ? CGSize(width: 1, height: length(proposal.height))
            : CGSize(width: length(proposal.width), height: 1)
    }
}

internal final class SeparatorView: NSView {
    override func draw(_ dirtyRect: NSRect) {
        NSColor.separatorColor.setFill()
        bounds.fill()
    }
}

// MARK: Labels and groups

/// A title with an icon.
public struct Label<Title: View, Icon: View>: View {
    internal var title: Title
    internal var icon: Icon
    public init(@ViewBuilder title: () -> Title, @ViewBuilder icon: () -> Icon) {
        self.title = title()
        self.icon = icon()
    }
    public typealias Body = Never
}

extension Label where Title == Text, Icon == Image {
    public init(_ titleKey: LocalizedStringKey, systemImage name: String) {
        self.init(title: { Text(titleKey) }, icon: { Image(systemName: name) })
    }
    @_disfavoredOverload public init<S: StringProtocol>(_ title: S, systemImage name: String) {
        self.init(title: { Text(title) }, icon: { Image(systemName: name) })
    }
}

extension Label: PrimitiveView {
    func makeNode() -> ViewNode {
        ViewNode(kind: .hstack(alignment: .center, spacing: 6), children: [ViewNode.make(icon), ViewNode.make(title)])
    }
}

/// Content in a box.
public struct GroupBox<Label: View, Content: View>: View {
    internal var label: Label?
    internal var content: Content
    public typealias Body = Never
}

extension GroupBox where Label == EmptyView {
    public init(@ViewBuilder content: () -> Content) {
        self.init(label: nil, content: content())
    }
}

extension GroupBox {
    public init(@ViewBuilder content: () -> Content, @ViewBuilder label: () -> Label) {
        self.init(label: label(), content: content())
    }
}

extension GroupBox: PrimitiveView {
    func makeNode() -> ViewNode {
        let box = ViewNode(kind: .layered(alignment: .center, mainIndex: 1), children: [
            ViewNode.make(RoundedRectangle(cornerRadius: 6).fill(Color(nsColor: NSColor.labelColor.withAlphaComponent(0.05)))),
            ViewNode(kind: .padding(EdgeInsets(_all: 10)), children: [ViewNode.make(content)]),
        ])
        guard let label else { return box }
        return ViewNode(kind: .vstack(alignment: .leading, spacing: 6), children: [ViewNode.make(label), box])
    }
}

/// Content with a header and a footer, in a list or a form.
public struct Section<Parent, Content, Footer> {
    internal var header: Parent?
    internal var content: Content
    internal var footer: Footer?
}

extension Section: View where Parent: View, Content: View, Footer: View {
    public typealias Body = Never
}

extension Section where Parent == Text, Content: View, Footer == EmptyView {
    public init(_ titleKey: LocalizedStringKey, @ViewBuilder content: () -> Content) {
        self.init(header: Text(titleKey), content: content(), footer: nil)
    }
    @_disfavoredOverload public init<S: StringProtocol>(_ title: S, @ViewBuilder content: () -> Content) {
        self.init(header: Text(title), content: content(), footer: nil)
    }
}

extension Section where Parent == EmptyView, Content: View, Footer == EmptyView {
    public init(@ViewBuilder content: () -> Content) {
        self.init(header: nil, content: content(), footer: nil)
    }
}

extension Section where Parent: View, Content: View, Footer: View {
    public init(@ViewBuilder content: () -> Content, @ViewBuilder header: () -> Parent, @ViewBuilder footer: () -> Footer) {
        self.init(header: header(), content: content(), footer: footer())
    }
}

extension Section: PrimitiveView where Parent: View, Content: View, Footer: View {
    /// Its header, its rows and its footer, as rows of the list it is in:
    /// the header and the footer are not selected.
    func makeNode() -> ViewNode {
        var rows: [ViewNode] = []
        if let header {
            let node = ViewNode(kind: .environment({
                $0.font = .headline
                $0.foregroundColor = .secondary
            }), children: [ViewNode.make(header)])
            rows.append(ViewNode(kind: .identified(SectionPart.header), children: [node]))
        }
        rows += ViewNode.makeList(content)
        if let footer {
            let node = ViewNode(kind: .environment({
                $0.font = .footnote
                $0.foregroundColor = .secondary
            }), children: [ViewNode.make(footer)])
            rows.append(ViewNode(kind: .identified(SectionPart.footer), children: [node]))
        }
        return ViewNode(kind: .group, children: rows)
    }
}

/// The parts of a section that are not rows.
internal enum SectionPart: Hashable {
    case header, footer
}

/// What a view shows when it has nothing to show.
public struct ContentUnavailableView<Label: View, Description: View, Actions: View>: View {
    internal var label: Label
    internal var description: Description
    internal var actions: Actions
    public typealias Body = Never
}

extension ContentUnavailableView where Label == SwiftUI.Label<Text, Image>, Description == Text?, Actions == EmptyView {
    public init(_ title: LocalizedStringKey, systemImage name: String, description: Text? = nil) {
        self.init(label: SwiftUI.Label(title, systemImage: name), description: description, actions: EmptyView())
    }
    @_disfavoredOverload public init<S: StringProtocol>(_ title: S, systemImage name: String, description: Text? = nil) {
        self.init(label: SwiftUI.Label(title, systemImage: name), description: description, actions: EmptyView())
    }
}

extension ContentUnavailableView: PrimitiveView {
    /// Its icon large above its title, its description under them, all
    /// centered in the space it is given.
    func makeNode() -> ViewNode {
        var children: [ViewNode] = []
        if let label = label as? SwiftUI.Label<Text, Image> {
            children.append(ViewNode(kind: .environment({
                $0.font = Font.system(size: 40)
                $0.foregroundColor = .secondary
            }), children: [ViewNode.make(label.icon)]))
            children.append(ViewNode(kind: .environment({ $0.font = Font.title2.bold() }), children: [ViewNode.make(label.title)]))
        } else {
            children.append(ViewNode.make(label))
        }
        children.append(ViewNode(kind: .environment({ $0.foregroundColor = .secondary }), children: [ViewNode.make(description)]))
        children.append(ViewNode.make(actions))
        let stack = ViewNode(kind: .vstack(alignment: .center, spacing: 8), children: children)
        return ViewNode(kind: .flexFrame(minWidth: nil, idealWidth: nil, maxWidth: .infinity,
                                         minHeight: nil, idealHeight: nil, maxHeight: .infinity,
                                         alignment: .center), children: [stack])
    }
}

// MARK: Text selection

/// Whether the text in a view can be selected.
public protocol TextSelectability {
    static var allowsSelection: Bool { get }
}

/// Text that can be selected.
public struct EnabledTextSelectability: TextSelectability {
    public init() {}
    public static var allowsSelection: Bool { true }
}

/// Text that cannot be selected.
public struct DisabledTextSelectability: TextSelectability {
    public init() {}
    public static var allowsSelection: Bool { false }
}

extension TextSelectability where Self == EnabledTextSelectability {
    public static var enabled: EnabledTextSelectability { EnabledTextSelectability() }
}

extension TextSelectability where Self == DisabledTextSelectability {
    public static var disabled: DisabledTextSelectability { DisabledTextSelectability() }
}

extension View {
    public func textSelection<S: TextSelectability>(_ selectability: S) -> some View {
        if S.allowsSelection {
            Engine.warnOnce("textSelection(.enabled): text is shown but cannot be selected yet")
        }
        return environment(\.textSelectable, S.allowsSelection)
    }
}

// MARK: Helpers

extension ViewNode {
    /// The first text in the tree: a control's title.
    func firstText() -> String? {
        if case .text(let string) = kind { return string }
        for child in children { if let text = child.firstText() { return text } }
        return nil
    }

    /// The image of the first image in the tree, for a control's image.
    func firstImage(_ environment: EnvironmentValues) -> NSImage? {
        if case .platform(let view) = kind, let image = view as? PlatformImage { return image.resolved(environment) }
        for child in children { if let image = child.firstImage(environment) { return image } }
        return nil
    }

    /// The tree with the environment it was drawn in applied first.
    func within(_ environment: EnvironmentValues) -> ViewNode {
        ViewNode(kind: .environment({ $0 = environment }), children: [self])
    }
}
