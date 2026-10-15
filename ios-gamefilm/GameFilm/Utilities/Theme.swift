import SwiftUI

enum Theme {
    static let canvas = Color(red: 0xED / 255, green: 0xED / 255, blue: 0xEE / 255)
    static let card = Color.white
    static let ink = Color(red: 0x11 / 255, green: 0x11 / 255, blue: 0x11 / 255)
    static let secondary = Color(red: 0x8A / 255, green: 0x8A / 255, blue: 0x8E / 255)
    static let accent = Color(red: 0xFF / 255, green: 0x5A / 255, blue: 0x1F / 255)
    static let accentSoft = Color(red: 0xFF / 255, green: 0x5A / 255, blue: 0x1F / 255).opacity(0.12)
    static let success = Color(red: 0x2F / 255, green: 0xB3 / 255, blue: 0x6B / 255)
    static let miss = Color(red: 0xFF / 255, green: 0x3B / 255, blue: 0x30 / 255)
    static let hairline = Color.black.opacity(0.07)
    static let chip = Color(red: 0xF3 / 255, green: 0xF3 / 255, blue: 0xF4 / 255)
    static let field = Color(red: 0xDC / 255, green: 0xE7 / 255, blue: 0xD8 / 255)
    static let fieldLine = Color.white

    static let cardRadius: CGFloat = 24
}

struct CardStyle: ViewModifier {
    var padding: CGFloat = 18

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card, in: .rect(cornerRadius: Theme.cardRadius))
            .shadow(color: .black.opacity(0.04), radius: 12, y: 4)
    }
}

extension View {
    func card(padding: CGFloat = 18) -> some View {
        modifier(CardStyle(padding: padding))
    }
}

struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .opacity(configuration.isPressed ? 0.9 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    var tint: Color = Theme.accent

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 54)
            .background(tint, in: .capsule)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(Theme.ink)
            .frame(maxWidth: .infinity)
            .frame(height: 54)
            .background(Theme.card, in: .capsule)
            .overlay(Capsule().stroke(Theme.hairline, lineWidth: 1))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}
