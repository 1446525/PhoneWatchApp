//
//  Theme.swift
//  PhoneWatch
//

import SwiftUI

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        let red = Double((hex >> 16) & 0xFF) / 255
        let green = Double((hex >> 8) & 0xFF) / 255
        let blue = Double(hex & 0xFF) / 255
        self.init(.sRGB, red: red, green: green, blue: blue, opacity: alpha)
    }

    static let pwBackground = Color(hex: 0x071226)
    static let pwBackgroundDeep = Color(hex: 0x050D1C)
    static let pwCard = Color(hex: 0x0E1F3A)
    static let pwCardRaised = Color(hex: 0x132A4B)
    static let pwCardHighlight = Color(hex: 0x183257)
    static let pwStroke = Color(hex: 0xAAC6FF, alpha: 0.12)
    static let pwStrokeStrong = Color(hex: 0xAAC6FF, alpha: 0.22)
    static let pwText = Color(hex: 0xF4F8FF)
    static let pwSecondary = Color(hex: 0x93A7C8)
    static let pwTertiary = Color(hex: 0x6F84A6)
    static let pwMint = Color(hex: 0x2EE6A6)
    static let pwMintInk = Color(hex: 0x04271D)
    static let pwBlue = Color(hex: 0x3B82F6)
    static let pwAmber = Color(hex: 0xFFB547)
    static let pwRed = Color(hex: 0xFF5D6C)
}

struct PWCardModifier: ViewModifier {
    var padding: CGFloat = 20
    var radius: CGFloat = 24

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(Color.pwCard)
            )
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(Color.pwStroke, lineWidth: 1)
            )
    }
}

extension View {
    func pwCard(padding: CGFloat = 20, radius: CGFloat = 24) -> some View {
        modifier(PWCardModifier(padding: padding, radius: radius))
    }

    func pwScreenBackground() -> some View {
        background(Color.pwBackground.ignoresSafeArea())
    }
}

/// A pressed state that is subtle enough for cards and list rows.
struct PWPressButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .opacity(configuration.isPressed ? 0.86 : 1)
            .animation(.easeOut(duration: 0.16), value: configuration.isPressed)
    }
}

struct PWPrimaryButtonStyle: ButtonStyle {
    var fill: Color = .pwMint

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(Color.pwMintInk)
            .frame(maxWidth: .infinity)
            .frame(height: 54)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(fill.opacity(configuration.isPressed ? 0.82 : 1))
            )
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .animation(.easeOut(duration: 0.16), value: configuration.isPressed)
    }
}

struct PWSecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(Color.pwText)
            .frame(maxWidth: .infinity)
            .frame(height: 48)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color.pwCardRaised.opacity(configuration.isPressed ? 0.7 : 1))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Color.pwStrokeStrong, lineWidth: 1)
            )
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .animation(.easeOut(duration: 0.16), value: configuration.isPressed)
    }
}
