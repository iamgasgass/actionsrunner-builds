import SwiftUI

// MARK: - Native iOS 26 Liquid Glass Modifiers & Containers

struct LiquidGlassRoundedModifier: ViewModifier {
    var cornerRadius: CGFloat
    var interactive: Bool
    var tint: Color?

    @Environment(\.colorScheme) private var colorScheme

    @ViewBuilder
    func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            if let tint {
                if interactive {
                    content.glassEffect(.regular.tint(tint.opacity(0.28)).interactive(), in: shape)
                } else {
                    content.glassEffect(.regular.tint(tint.opacity(0.28)), in: shape)
                }
            } else {
                if interactive {
                    content.glassEffect(.regular.interactive(), in: shape)
                } else {
                    content.glassEffect(.regular, in: shape)
                }
            }
        } else {
            fallbackGlass(content)
        }
        #else
        fallbackGlass(content)
        #endif
    }

    @ViewBuilder
    private func fallbackGlass(_ content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content
            .background {
                ZStack {
                    shape.fill(.ultraThinMaterial)
                    if let tint {
                        shape.fill(tint.opacity(0.14))
                    }
                    shape.fill(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(colorScheme == .dark ? 0.14 : 0.55),
                                Color.white.opacity(0.02)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                }
            }
            .overlay {
                shape.strokeBorder(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(colorScheme == .dark ? 0.34 : 0.75),
                            Color.white.opacity(colorScheme == .dark ? 0.08 : 0.22)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 0.85
                )
            }
            .shadow(color: Color.black.opacity(colorScheme == .dark ? 0.32 : 0.08), radius: 14, x: 0, y: 6)
    }
}

struct LiquidGlassCapsuleModifier: ViewModifier {
    var interactive: Bool
    var tint: Color?

    @Environment(\.colorScheme) private var colorScheme

    @ViewBuilder
    func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            if let tint {
                if interactive {
                    content.glassEffect(.regular.tint(tint.opacity(0.32)).interactive(), in: Capsule())
                } else {
                    content.glassEffect(.regular.tint(tint.opacity(0.32)), in: Capsule())
                }
            } else {
                if interactive {
                    content.glassEffect(.regular.interactive(), in: Capsule())
                } else {
                    content.glassEffect(.regular, in: Capsule())
                }
            }
        } else {
            fallbackCapsule(content)
        }
        #else
        fallbackCapsule(content)
        #endif
    }

    @ViewBuilder
    private func fallbackCapsule(_ content: Content) -> some View {
        content
            .background {
                ZStack {
                    Capsule().fill(.ultraThinMaterial)
                    if let tint {
                        Capsule().fill(tint.opacity(0.16))
                    }
                    Capsule().fill(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(colorScheme == .dark ? 0.16 : 0.6),
                                Color.clear
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                }
            }
            .overlay {
                Capsule().strokeBorder(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(colorScheme == .dark ? 0.36 : 0.8),
                            Color.white.opacity(0.1)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 0.85
                )
            }
            .shadow(color: Color.black.opacity(colorScheme == .dark ? 0.28 : 0.07), radius: 10, x: 0, y: 4)
    }
}

struct LiquidGlassCircleModifier: ViewModifier {
    var interactive: Bool
    var tint: Color?

    @Environment(\.colorScheme) private var colorScheme

    @ViewBuilder
    func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            if let tint {
                if interactive {
                    content.glassEffect(.regular.tint(tint.opacity(0.35)).interactive(), in: Circle())
                } else {
                    content.glassEffect(.regular.tint(tint.opacity(0.35)), in: Circle())
                }
            } else {
                if interactive {
                    content.glassEffect(.regular.interactive(), in: Circle())
                } else {
                    content.glassEffect(.regular, in: Circle())
                }
            }
        } else {
            fallbackCircle(content)
        }
        #else
        fallbackCircle(content)
        #endif
    }

    @ViewBuilder
    private func fallbackCircle(_ content: Content) -> some View {
        content
            .background {
                ZStack {
                    Circle().fill(.ultraThinMaterial)
                    if let tint {
                        Circle().fill(tint.opacity(0.18))
                    }
                }
            }
            .overlay {
                Circle().strokeBorder(
                    Color.white.opacity(colorScheme == .dark ? 0.32 : 0.72),
                    lineWidth: 0.85
                )
            }
            .shadow(color: Color.black.opacity(colorScheme == .dark ? 0.25 : 0.07), radius: 8, x: 0, y: 3)
    }
}

extension View {
    func liquidGlass(cornerRadius: CGFloat = 22, interactive: Bool = false, tint: Color? = nil) -> some View {
        modifier(LiquidGlassRoundedModifier(cornerRadius: cornerRadius, interactive: interactive, tint: tint))
    }

    func liquidGlassCapsule(interactive: Bool = true, tint: Color? = nil) -> some View {
        modifier(LiquidGlassCapsuleModifier(interactive: interactive, tint: tint))
    }

    func liquidGlassCircle(interactive: Bool = true, tint: Color? = nil) -> some View {
        modifier(LiquidGlassCircleModifier(interactive: interactive, tint: tint))
    }
}

struct LiquidGlassGroup<Content: View>: View {
    var spacing: CGFloat
    @ViewBuilder var content: () -> Content

    init(spacing: CGFloat = 10, @ViewBuilder content: @escaping () -> Content) {
        self.spacing = spacing
        self.content = content
    }

    var body: some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) {
                content()
            }
        } else {
            content()
        }
        #else
        content()
        #endif
    }
}

// MARK: - Ambient Backdrop so Liquid Glass refracts realistically

struct AuroraGlassBackdrop: View {
    var style: Int // 0: Aurora, 1: Pure, 2: Obsidian
    @Environment(\.colorScheme) private var colorScheme
    @State private var animate = false

    var body: some View {
        ZStack {
            baseColor.ignoresSafeArea()

            if style == 0 {
                GeometryReader { geo in
                    ZStack {
                        Circle()
                            .fill(
                                RadialGradient(
                                    colors: [
                                        Color.teal.opacity(colorScheme == .dark ? 0.16 : 0.14),
                                        Color.clear
                                    ],
                                    center: .center,
                                    startRadius: 10,
                                    endRadius: geo.size.width * 0.65
                                )
                            )
                            .frame(width: geo.size.width * 0.95)
                            .offset(
                                x: animate ? -geo.size.width * 0.18 : geo.size.width * 0.14,
                                y: animate ? -geo.size.height * 0.22 : -geo.size.height * 0.12
                            )

                        Circle()
                            .fill(
                                RadialGradient(
                                    colors: [
                                        Color.indigo.opacity(colorScheme == .dark ? 0.15 : 0.10),
                                        Color.clear
                                    ],
                                    center: .center,
                                    startRadius: 10,
                                    endRadius: geo.size.width * 0.6
                                )
                            )
                            .frame(width: geo.size.width * 0.85)
                            .offset(
                                x: animate ? geo.size.width * 0.22 : -geo.size.width * 0.15,
                                y: animate ? geo.size.height * 0.28 : geo.size.height * 0.18
                            )
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .ignoresSafeArea()
                .onAppear {
                    withAnimation(.easeInOut(duration: 12).repeatForever(autoreverses: true)) {
                        animate = true
                    }
                }
            }
        }
    }

    private var baseColor: Color {
        if style == 2 {
            return colorScheme == .dark ? Color(red: 0.03, green: 0.03, blue: 0.04) : Color(red: 0.96, green: 0.97, blue: 0.98)
        }
        return colorScheme == .dark
            ? Color(red: 0.06, green: 0.065, blue: 0.08)
            : Color(red: 0.965, green: 0.97, blue: 0.985)
    }
}

// MARK: - ChatGPT-Inspired Interlocking Knot Emblem

struct ChatGPTKnotLogo: View {
    var size: CGFloat = 44
    var isSpinning: Bool = false

    @State private var rotation: Double = 0
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack {
            ForEach(0..<6, id: \.self) { idx in
                RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
                    .strokeBorder(
                        colorScheme == .dark ? Color.white.opacity(0.92) : Color.black.opacity(0.86),
                        lineWidth: max(1.4, size * 0.048)
                    )
                    .frame(width: size * 0.44, height: size * 0.66)
                    .offset(y: -size * 0.14)
                    .rotationEffect(.degrees(Double(idx) * 60.0))
            }
        }
        .frame(width: size, height: size)
        .rotationEffect(.degrees(rotation))
        .onAppear {
            if isSpinning {
                withAnimation(.linear(duration: 7).repeatForever(autoreverses: false)) {
                    rotation = 360
                }
            }
        }
        .onChange(of: isSpinning) { _, newValue in
            if newValue {
                withAnimation(.linear(duration: 4).repeatForever(autoreverses: false)) {
                    rotation = 360
                }
            } else {
                withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) {
                    rotation = 0
                }
            }
        }
    }
}
