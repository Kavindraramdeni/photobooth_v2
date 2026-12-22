import SwiftUI
import UIKit

/// Apple-native design tokens, SF Symbols styling, glass materials, and haptics.
enum SBTheme {
    static let cornerRadiusLarge: CGFloat = 24
    static let cornerRadiusMedium: CGFloat = 16
    static let cornerRadiusPill: CGFloat = 999

    static func hapticLight() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    static func hapticMedium() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    static func hapticSuccess() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    static func hapticError() {
        UINotificationFeedbackGenerator().notificationOccurred(.error)
    }
}

extension Color {
    init(hex: String, fallback: Color = .accentColor) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        guard Scanner(string: cleaned).scanHexInt64(&int) else {
            self = fallback
            return
        }
        let a, r, g, b: UInt64
        switch cleaned.count {
        case 3:
            (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6:
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8:
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            self = fallback
            return
        }
        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue: Double(b) / 255,
            opacity: Double(a) / 255
        )
    }
}

/// Apple-style frosted glass card container.
struct SBGlassCard<Content: View>: View {
    var cornerRadius: CGFloat = SBTheme.cornerRadiusLarge
    @ViewBuilder var content: () -> Content

    var body: some View {
        content()
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(.white.opacity(0.18), lineWidth: 1)
            )
    }
}

/// Apple-style capsule button with SF Symbol.
struct SBPillButton: View {
    let title: String
    let systemImage: String
    var tint: Color = .accentColor
    var isProminent: Bool = true
    let action: () -> Void

    var body: some View {
        Button {
            SBTheme.hapticMedium()
            action()
        } label: {
            Label(title, systemImage: systemImage)
                .font(.headline.weight(.semibold))
                .symbolRenderingMode(.hierarchical)
                .padding(.horizontal, 22)
                .padding(.vertical, 14)
                .foregroundStyle(isProminent ? .white : .primary)
                .background(
                    Group {
                        if isProminent {
                            Capsule().fill(tint.gradient)
                        } else {
                            Capsule().fill(.ultraThinMaterial)
                        }
                    }
                )
                .overlay(
                    Capsule()
                        .strokeBorder(.white.opacity(isProminent ? 0.25 : 0.18), lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }
}

/// Compact Apple-style status badge (e.g., Camera, Printer, Sync).
struct SBStatusPill: View {
    let title: String
    let systemImage: String
    let statusColor: Color

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: systemImage)
                .font(.caption.weight(.semibold))
                .foregroundStyle(statusColor)
                .symbolRenderingMode(.hierarchical)
            Text(title)
                .font(.caption.weight(.medium))
                .foregroundStyle(.primary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(
            Capsule().strokeBorder(.white.opacity(0.16), lineWidth: 1)
        )
    }
}
