import SwiftUI
import UIKit

// The glass look of Nirvaish Studio: a soft coloured backdrop, translucent
// panels over it, a fine light edge, and short springy movement.
//
// Three rules keep it honest:
//  - Blur is only ever laid over the still backdrop or over a sheet, never
//    over the playing video, so playback and scrubbing do not pay for it.
//  - With "Reduce Transparency" switched on, every panel is a solid colour.
//    With "Increase Contrast" the edges are drawn stronger.
//  - With "Reduce Motion" switched on, nothing scales or slides.

extension Theme {
    /// Filled buttons: teal into blue. Both ends are dark enough for white
    /// text (contrast above 6 to 1).
    static let accentGradient = LinearGradient(
        colors: accentGradientStops.map { Color(red: $0.red, green: $0.green, blue: $0.blue) },
        startPoint: .topLeading, endPoint: .bottomTrailing
    )

    /// The two ends of the gradient, kept as numbers so a test can check
    /// that white text stays readable on both.
    static let accentGradientStops: [(red: Double, green: Double, blue: Double)] = [
        (0.00, 0.42, 0.47),
        (0.10, 0.36, 0.72)
    ]

    /// How strongly white text stands out from a colour, by the WCAG
    /// formula: 4.5 is the least for ordinary text, 21 the most possible.
    static func contrastWithWhite(red: Double, green: Double, blue: Double) -> Double {
        func linear(_ value: Double) -> Double {
            value <= 0.03928 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        let luminance = 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
        return 1.05 / (luminance + 0.05)
    }

    /// The one movement used for presses, panels and selections.
    static func motion(reduced: Bool) -> Animation? {
        reduced ? nil : .spring(response: 0.28, dampingFraction: 0.82)
    }
}

/// The backdrop behind the editor and the project list: a deep gradient with
/// two soft glows. It is drawn once and never animates.
struct StudioBackdrop: View {
    /// The editor is always dark; the project list follows the phone.
    var alwaysDark = false

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    private var dark: Bool { alwaysDark || colorScheme == .dark }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: dark
                    ? [Color(red: 0.04, green: 0.06, blue: 0.11), Color(red: 0.07, green: 0.09, blue: 0.17)]
                    : [Color(red: 0.95, green: 0.97, blue: 0.99), Color(red: 0.90, green: 0.94, blue: 0.98)],
                startPoint: .top, endPoint: .bottom
            )
            if !reduceTransparency {
                glow(Color(red: 0.10, green: 0.75, blue: 0.75), at: .topLeading)
                glow(Color(red: 0.42, green: 0.36, blue: 0.95), at: .bottomTrailing)
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }

    private func glow(_ color: Color, at corner: UnitPoint) -> some View {
        RadialGradient(
            colors: [color.opacity(dark ? 0.30 : 0.22), color.opacity(0)],
            center: corner, startRadius: 0, endRadius: 420
        )
    }
}

/// A translucent panel with a fine light edge.
private struct GlassPanel<S: InsettableShape>: ViewModifier {
    let shape: S
    /// How much of the panel's own colour is laid over the blur. More makes
    /// text on the panel easier to read; less shows more of what is behind.
    let tint: Double
    let edge: Bool

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        content
            .background {
                if reduceTransparency {
                    shape.fill(Theme.panel)
                } else {
                    shape.fill(.ultraThinMaterial)
                    shape.fill(Theme.panel.opacity(tint))
                }
            }
            .overlay {
                if edge {
                    shape
                        .strokeBorder(
                            LinearGradient(
                                colors: contrast == .increased
                                    ? [.white.opacity(0.55), .white.opacity(0.35)]
                                    : [.white.opacity(0.22), .white.opacity(0.04)],
                                startPoint: .top, endPoint: .bottom
                            ),
                            lineWidth: 1
                        )
                        .allowsHitTesting(false)
                }
            }
    }
}

extension View {
    /// A glass panel in the given shape. For dark surfaces: the editor.
    func glass<S: InsettableShape>(_ shape: S, tint: Double = 0.45, edge: Bool = true) -> some View {
        modifier(GlassPanel(shape: shape, tint: tint, edge: edge))
    }

    /// A full-width glass band, such as the timeline or a row of tools.
    /// `reaching` lets the band run under the home indicator or the side of
    /// the screen, so no strip of backdrop shows beyond it.
    func glassBand(tint: Double = 0.45, reaching edges: Edge.Set = []) -> some View {
        background {
            Color.clear
                .modifier(GlassPanel(shape: Rectangle(), tint: tint, edge: false))
                .overlay(alignment: .top) {
                    // A single light line along the top edge.
                    Color.white.opacity(0.10).frame(height: 1)
                }
                .ignoresSafeArea(edges: edges)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    /// A card that follows the phone's light or dark setting, for the
    /// project list. The system material turns solid by itself when
    /// "Reduce Transparency" is on.
    func glassCard(cornerRadius: CGFloat = 18) -> some View {
        modifier(GlassCard(cornerRadius: cornerRadius))
    }

    /// The look shared by every sheet: rounder corners. Sheets keep the
    /// system's solid background: a frosted one doubled the contrast
    /// failures in Apple's accessibility audit (run 51148078100).
    func studioSheet() -> some View {
        presentationCornerRadius(28)
    }
}

private struct GlassCard: ViewModifier {
    let cornerRadius: CGFloat

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content
            .background(.regularMaterial, in: shape)
            .background(Color(uiColor: .systemBackground).opacity(0.6), in: shape)
            .overlay {
                shape
                    .strokeBorder(
                        colorScheme == .dark
                            ? Color.white.opacity(contrast == .increased ? 0.5 : 0.14)
                            : Color.black.opacity(contrast == .increased ? 0.45 : 0.08),
                        lineWidth: 1
                    )
                    .allowsHitTesting(false)
            }
    }
}

/// A button that gives a little under the finger.
struct PressableStyle: ButtonStyle {
    /// Colours the label with the tint, as a plain button would, and greys
    /// it when the button is switched off.
    var tinted = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(
                !tinted ? AnyShapeStyle(.foreground)
                    : (isEnabled ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary))
            )
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.93 : 1)
            .opacity(configuration.isPressed ? 0.7 : 1)
            .animation(Theme.motion(reduced: reduceMotion), value: configuration.isPressed)
    }
}

/// The filled button for the main action on a screen.
struct PrimaryGlassButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .fontWeight(.semibold)
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(Theme.accentGradient, in: Capsule())
            .overlay {
                Capsule()
                    .strokeBorder(Color.white.opacity(0.25), lineWidth: 1)
                    .allowsHitTesting(false)
            }
            .contentShape(Capsule())
            .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.45)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.96 : 1)
            .animation(Theme.motion(reduced: reduceMotion), value: configuration.isPressed)
    }
}
