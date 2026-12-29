import SwiftUI
import CoreText

// MARK: - Montserrat (v2.3, mirror of Android res/font)
// TTFs live in GREYFRAMECRM/Fonts, are copied to the app bundle
// (Resources build phase) and listed under UIAppFonts in Info.plist.
// registerMontserratFonts() is a runtime fallback; if a face is ever
// missing, Font.custom falls back to the system font automatically.
enum MontserratFonts {
    static let files = ["Montserrat-Regular", "Montserrat-Medium",
                        "Montserrat-SemiBold", "Montserrat-Bold",
                        "Montserrat-Italic"]
    static func register() {
        for name in files {
            guard let url = Bundle.main.url(forResource: name,
                                            withExtension: "ttf") else {
                continue
            }
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }
}

extension Font {
    /// Montserrat at a point size; weight picks the bundled face.
    static func montserrat(_ size: CGFloat,
                           weight: Font.Weight = .regular,
                           italic: Bool = false) -> Font {
        let face: String
        if italic {
            face = "Montserrat-Italic"
        } else {
            switch weight {
            case .bold, .heavy, .black: face = "Montserrat-Bold"
            case .semibold: face = "Montserrat-SemiBold"
            case .medium: face = "Montserrat-Medium"
            default: face = "Montserrat-Regular"
            }
        }
        return .custom(face, size: size)
    }
}

// MARK: - Crystal-glass silver/platinum palette (Dark + White themes)
// Silver tones are dynamic: bright silver on dark glass, deep grey on
// white (same values as Android applyTheme). No gold anywhere.
import UIKit
private func dynamicColor(dark: (Double, Double, Double),
                          light: (Double, Double, Double)) -> Color {
    Color(UIColor { trait in
        let c = trait.userInterfaceStyle == .dark ? dark : light
        return UIColor(red: c.0, green: c.1, blue: c.2, alpha: 1)
    })
}

extension Color {
    /// Android Silver: #C7CCD4 dark / #5A6270 light.
    static let silver = dynamicColor(dark: (0.78, 0.80, 0.83),
                                     light: (0.35, 0.38, 0.44))
    /// Android SilverSoft: #E9ECF0 dark / #2E333C light.
    static let silverSoft = dynamicColor(dark: (0.91, 0.93, 0.94),
                                         light: (0.18, 0.20, 0.24))
    /// Text sitting on a silver fill: black on bright silver (dark
    /// theme), white on deep grey silver (light theme).
    static let onSilver = dynamicColor(dark: (0, 0, 0), light: (1, 1, 1))
}

struct GlassBackground: View {
    @Environment(\.colorScheme) var scheme
    var body: some View {
        ZStack {
            if scheme == .dark {
                // Android v3.1.6 old colour: #23262C / #0A0A0C / #33373F
                LinearGradient(
                    colors: [Color(red: 0.137, green: 0.149, blue: 0.173),
                             Color(red: 0.039, green: 0.039, blue: 0.047),
                             Color(red: 0.20, green: 0.216, blue: 0.247)],
                    startPoint: .topLeading, endPoint: .bottomTrailing)
                // laser shine sweep
                LinearGradient(
                    colors: [.clear, Color.white.opacity(0.14), .clear],
                    startPoint: .topLeading, endPoint: .bottomTrailing)
                    .rotationEffect(.degrees(-18))
                    .scaleEffect(1.6)
                    .blur(radius: 30)
                RadialGradient(colors: [Color.white.opacity(0.10), .clear],
                               center: .top, startRadius: 10, endRadius: 520)
            } else {
                // White theme: white/grey glass, dark text (Android
                // #F4F5F7 / #E4E7EC / #D3D8E0).
                LinearGradient(
                    colors: [Color(red: 0.96, green: 0.96, blue: 0.97),
                             Color(red: 0.89, green: 0.91, blue: 0.93),
                             Color(red: 0.83, green: 0.85, blue: 0.88)],
                    startPoint: .topLeading, endPoint: .bottomTrailing)
                LinearGradient(
                    colors: [.clear, Color.white.opacity(0.55), .clear],
                    startPoint: .topLeading, endPoint: .bottomTrailing)
                    .rotationEffect(.degrees(-18))
                    .scaleEffect(1.6)
                    .blur(radius: 30)
                RadialGradient(colors: [Color.white.opacity(0.65), .clear],
                               center: .top, startRadius: 10, endRadius: 520)
            }
        }
        .ignoresSafeArea()
    }
}

struct GlassCard<Content: View>: View {
    @Environment(\.colorScheme) var scheme
    @ViewBuilder var content: Content
    var body: some View {
        content
            .padding(16)
            .background(.ultraThinMaterial,
                        in: RoundedRectangle(cornerRadius: 26,
                                             style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous)
                .stroke(LinearGradient(
                    colors: scheme == .dark
                        ? [.white.opacity(0.45), .white.opacity(0.08)]
                        : [Color.black.opacity(0.16),
                           Color.black.opacity(0.05)],
                    startPoint: .topLeading, endPoint: .bottomTrailing),
                    lineWidth: 1))
            .shadow(color: .black.opacity(scheme == .dark ? 0.35 : 0.10),
                    radius: 14, y: 6)
    }
}

struct LogoHeader: View {
    @Environment(\.colorScheme) var scheme
    var body: some View {
        Image(scheme == .dark ? "Logo" : "LogoBlack")
            .resizable().scaledToFit()
            .frame(height: 30)
            .accessibilityLabel("GREYFRAME.in")
    }
}

struct Eyebrow: View {
    var text: String
    var body: some View {
        Text(text.uppercased()).font(.montserrat(11, weight: .semibold))
            .tracking(3).foregroundStyle(Color.silver)
    }
}

struct ChipView: View {
    @Environment(\.colorScheme) var scheme
    var text: String
    var accent: Bool = false
    var body: some View {
        Text(text).font(.montserrat(12))
            .foregroundStyle(accent ? Color.silverSoft : .secondary)
            .padding(.horizontal, 9).padding(.vertical, 5)
            .background(scheme == .dark
                ? Color.black.opacity(0.45)
                : Color.white.opacity(0.65))
            .clipShape(Capsule())
            .overlay(Capsule().stroke(
                accent ? Color.silver.opacity(0.35)
                    : (scheme == .dark ? Color.white.opacity(0.16)
                       : Color.black.opacity(0.14))))
    }
}

/// Silver notification dot (exposing / album pending unseen).
struct DotBadgeView: View {
    @Environment(\.colorScheme) var scheme
    var show: Bool
    var body: some View {
        if show {
            Circle().fill(Color.silverSoft)
                .frame(width: 9, height: 9)
                .overlay(Circle().stroke(
                    scheme == .dark ? Color.black : Color.white,
                    lineWidth: 1))
        }
    }
}

/// Paid = green pill, Not paid = red pill (Android PaidChip colors
/// #1E7A46 / #B3261E). Callers wrap it in a Button to toggle.
struct PaidChipView: View {
    var paid: Bool
    var body: some View {
        Text(paid ? "Paid" : "Not paid")
            .font(.montserrat(10, weight: .bold)).tracking(1.5)
            .foregroundStyle(.white)
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(paid
                ? Color(red: 0.12, green: 0.48, blue: 0.27)
                : Color(red: 0.70, green: 0.15, blue: 0.12))
            .clipShape(Capsule())
            .overlay(Capsule().stroke(Color.silver.opacity(0.35)))
    }
}

// MARK: - Table-like module rows (Exposing / Album Editing, v2.3)

extension View {
    /// One table column: flexible width, layout priority = column weight
    /// (mirrors Compose Modifier.weight in Android Modules.kt).
    func gfColumn(_ weight: CGFloat,
                  alignment: Alignment = .leading) -> some View {
        frame(maxWidth: .infinity, alignment: alignment)
            .layoutPriority(Double(weight))
    }
}

/// Column header band above the month groups.
struct ModuleTableHeader: View {
    @Environment(\.colorScheme) var scheme
    var cells: [(String, CGFloat)]
    var body: some View {
        HStack(spacing: 6) {
            ForEach(Array(cells.enumerated()), id: \.offset) { _, cell in
                Text(cell.0.uppercased())
                    .font(.montserrat(10, weight: .bold)).tracking(1)
                    .foregroundStyle(.secondary)
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .gfColumn(cell.1)
            }
        }
        .padding(.horizontal, 8).padding(.vertical, 8)
        .background(scheme == .dark
            ? Color.white.opacity(0.10) : Color.black.opacity(0.08))
        .overlay(Rectangle().stroke(
            scheme == .dark ? Color.white.opacity(0.16)
                : Color.black.opacity(0.14)))
    }
}

/// Month separator band with the month total / pending on the right.
struct MonthBandView: View {
    var title: String
    var right: String
    var body: some View {
        HStack(spacing: 8) {
            Text(title)
                .font(.montserrat(12, weight: .bold)).tracking(2)
                .lineLimit(1)
            Spacer()
            Text(right)
                .font(.montserrat(11))
                .foregroundStyle(Color.silverSoft)
                .lineLimit(1).minimumScaleFactor(0.7)
        }
        .padding(.horizontal, 10).padding(.vertical, 7)
        .background(Color.silver.opacity(0.22))
    }
}

/// Alternating table row surface (glass / faint stripe).
struct ModuleRowBackground: ViewModifier {
    @Environment(\.colorScheme) var scheme
    var striped: Bool
    func body(content: Content) -> some View {
        content
            .background(striped
                ? (scheme == .dark ? Color.white.opacity(0.025)
                   : Color.black.opacity(0.03))
                : (scheme == .dark ? Color.white.opacity(0.055)
                   : Color.white.opacity(0.55)))
            .overlay(Rectangle().stroke(
                (scheme == .dark ? Color.white : Color.black)
                    .opacity(0.10)))
    }
}

extension View {
    func moduleRow(striped: Bool) -> some View {
        modifier(ModuleRowBackground(striped: striped))
    }
}

/// Load a stored booking photo (file path) as a SwiftUI Image.
func platformImage(atPath path: String) -> Image? {
    guard let ui = UIImage(contentsOfFile: path) else { return nil }
    return Image(uiImage: ui)
}
