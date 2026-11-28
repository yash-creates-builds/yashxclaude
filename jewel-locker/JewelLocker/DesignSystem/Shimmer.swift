import SwiftUI

/// A soft light sweep across the jewellery, played when an item is saved.
struct ShimmerModifier: ViewModifier {
    var active: Bool
    @State private var phase: CGFloat = -1
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .overlay {
                if active && !reduceMotion {
                    GeometryReader { geometry in
                        LinearGradient(
                            colors: [.clear, .white.opacity(0.75), .clear],
                            startPoint: .leading, endPoint: .trailing
                        )
                        .frame(width: geometry.size.width * 0.5)
                        .rotationEffect(.degrees(18))
                        .offset(x: phase * geometry.size.width * 1.4)
                        .blendMode(.plusLighter)
                    }
                    .mask(content)
                    .allowsHitTesting(false)
                    .onAppear {
                        phase = -1
                        withAnimation(.easeOut(duration: 1.3).delay(0.25).repeatCount(2, autoreverses: false)) {
                            phase = 1.4
                        }
                    }
                }
            }
    }
}

extension View {
    func shimmer(active: Bool) -> some View { modifier(ShimmerModifier(active: active)) }
}
