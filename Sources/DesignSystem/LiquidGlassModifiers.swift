import SwiftUI

public struct LiquidMeshBackground: View {
    @State private var animate = false

    public init() {}

    public var body: some View {
        ZStack {
            Color(red: 0.04, green: 0.05, blue: 0.09)
                .ignoresSafeArea()

            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            Color(red: 0.14, green: 0.68, blue: 0.96).opacity(0.30),
                            Color.clear
                        ],
                        center: .center,
                        startRadius: 10,
                        endRadius: 260
                    )
                )
                .frame(width: 460, height: 460)
                .offset(x: animate ? -95 : -135, y: animate ? -210 : -170)

            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            Color(red: 0.42, green: 0.34, blue: 0.96).opacity(0.24),
                            Color.clear
                        ],
                        center: .center,
                        startRadius: 10,
                        endRadius: 250
                    )
                )
                .frame(width: 440, height: 440)
                .offset(x: animate ? 125 : 85, y: animate ? 220 : 180)
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 9.0).repeatForever(autoreverses: true)) {
                animate = true
            }
        }
    }
}

public struct LiquidGlassSurfaceModifier: ViewModifier {
    public let cornerRadius: CGFloat
    public let tintOpacity: Double

    public init(cornerRadius: CGFloat = 22, tintOpacity: Double = 0.09) {
        self.cornerRadius = cornerRadius
        self.tintOpacity = tintOpacity
    }

    public func body(content: Content) -> some View {
        content
            .background {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .overlay {
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [
                                        Color.white.opacity(tintOpacity),
                                        Color.cyan.opacity(tintOpacity * 0.45),
                                        Color.white.opacity(0.02)
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                    }
                    .overlay {
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .strokeBorder(
                                LinearGradient(
                                    colors: [
                                        Color.white.opacity(0.42),
                                        Color.cyan.opacity(0.22),
                                        Color.white.opacity(0.08)
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                lineWidth: 0.85
                            )
                    }
            }
            .shadow(color: Color.black.opacity(0.28), radius: 14, x: 0, y: 8)
    }
}

public extension View {
    func liquidGlassSurface(cornerRadius: CGFloat = 22, tintOpacity: Double = 0.09) -> some View {
        modifier(LiquidGlassSurfaceModifier(cornerRadius: cornerRadius, tintOpacity: tintOpacity))
    }
}
