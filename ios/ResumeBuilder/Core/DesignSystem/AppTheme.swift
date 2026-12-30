import SwiftUI
import UIKit

// MARK: - Tokens

/// Shared look for the whole app. Every screen uses these tokens, and every color is
/// adaptive, so light and dark mode both work without per-screen code.
enum AppTheme {
    static let cardRadius: CGFloat = 16
    static let fieldRadius: CGFloat = 10
    static let spacing: CGFloat = 16

    /// Indigo in light mode, a lighter indigo in dark mode for contrast.
    static let accentUIColor = UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(red: 0.51, green: 0.55, blue: 0.97, alpha: 1)
            : UIColor(red: 0.31, green: 0.27, blue: 0.90, alpha: 1)
    }
}

extension Color {
    static let appAccent = Color(uiColor: AppTheme.accentUIColor)
    static let appBackground = Color(.systemGroupedBackground)
    static let appCard = Color(.secondarySystemGroupedBackground)
    static let appNested = Color(.tertiarySystemGroupedBackground)
    static let appField = Color(.tertiarySystemFill)
}

// MARK: - Appearance (light / dark / system)

enum AppearanceMode: String, CaseIterable, Identifiable {
    case system, light, dark

    static let storageKey = "appearanceMode"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .system: return "System"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }

    var symbol: String {
        switch self {
        case .system: return "circle.lefthalf.filled"
        case .light: return "sun.max"
        case .dark: return "moon"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

/// Inline picker for use inside a `Menu`.
struct AppearancePicker: View {
    @AppStorage(AppearanceMode.storageKey) private var modeRaw: String = AppearanceMode.system.rawValue

    var body: some View {
        Picker("Appearance", selection: $modeRaw) {
            ForEach(AppearanceMode.allCases) { mode in
                Label(mode.label, systemImage: mode.symbol).tag(mode.rawValue)
            }
        }
        .pickerStyle(.inline)
    }
}

// MARK: - Containers

struct CardStyle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(AppTheme.spacing)
            .background(Color.appCard, in: RoundedRectangle(cornerRadius: AppTheme.cardRadius, style: .continuous))
    }
}

extension View {
    /// Rounded grouped-style card.
    func card() -> some View { modifier(CardStyle()) }
}

/// A titled card with an icon. Used for Profile, Links, and the Design panel groups.
struct CardSection<Content: View>: View {
    let title: String
    let symbol: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label {
                Text(title).font(.headline)
            } icon: {
                Image(systemName: symbol).foregroundStyle(Color.appAccent)
            }
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }
}

/// Small icon badge used in card headers.
struct IconBadge: View {
    let symbol: String
    var body: some View {
        Image(systemName: symbol)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Color.appAccent)
            .frame(width: 30, height: 30)
            .background(Color.appAccent.opacity(0.14), in: Circle())
    }
}

// MARK: - Inputs

/// Caption above a rounded text field.
struct LabeledField<Accessory: View>: View {
    let title: String
    @Binding var text: String
    var axis: Axis = .horizontal
    /// Inline validation message; shown under the field in red when non-nil.
    var error: String? = nil
    /// Small buttons drawn inside the field on the right, such as a mic. Keeps every field the same width.
    let accessory: Accessory

    init(title: String, text: Binding<String>, axis: Axis = .horizontal, error: String? = nil,
         @ViewBuilder accessory: () -> Accessory) {
        self.title = title
        self._text = text
        self.axis = axis
        self.error = error
        self.accessory = accessory()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
            HStack(alignment: .center, spacing: 0) {
                TextField(title, text: $text, axis: axis)
                    .padding(.leading, 12)
                    .padding(.vertical, 10)
                    .padding(.trailing, Accessory.self == EmptyView.self ? 12 : 6)
                accessory
                    .padding(.trailing, 4)
            }
            .background(Color.appField, in: RoundedRectangle(cornerRadius: AppTheme.fieldRadius, style: .continuous))
                .overlay {
                    if error != nil {
                        RoundedRectangle(cornerRadius: AppTheme.fieldRadius, style: .continuous)
                            .strokeBorder(Color.red.opacity(0.8), lineWidth: 1)
                    }
                }
            if let error {
                Label(error, systemImage: "exclamationmark.circle.fill")
                    .font(.caption)
                    .foregroundStyle(.red)
                    .accessibilityLabel("\(title) error: \(error)")
            }
        }
    }
}

extension LabeledField where Accessory == EmptyView {
    init(title: String, text: Binding<String>, axis: Axis = .horizontal, error: String? = nil) {
        self.init(title: title, text: text, axis: axis, error: error, accessory: { EmptyView() })
    }
}

// MARK: - Buttons

struct PrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(.white)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity)
            .background(Color.appAccent, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .opacity(configuration.isPressed ? 0.85 : 1)
    }
}

struct SoftButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Color.appAccent)
            .padding(.vertical, 10)
            .padding(.horizontal, 14)
            .background(Color.appAccent.opacity(configuration.isPressed ? 0.2 : 0.12),
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

extension ButtonStyle where Self == PrimaryButtonStyle {
    static var primary: PrimaryButtonStyle { PrimaryButtonStyle() }
}

extension ButtonStyle where Self == SoftButtonStyle {
    static var soft: SoftButtonStyle { SoftButtonStyle() }
}
