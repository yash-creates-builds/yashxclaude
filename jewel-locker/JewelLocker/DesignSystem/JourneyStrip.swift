import SwiftUI

/// Onboarding "journey strip" — a catalogue-style process diagram:
/// Snap your bill → We read it → We check it → Safely locked → Know its value.
struct JourneyStrip: View {
    struct Step: Identifiable {
        let id: Int
        let illustration: Illustration
        let title: LocalizedStringKey
    }

    static let steps: [Step] = [
        Step(id: 0, illustration: .bill, title: "Snap your bill"),
        Step(id: 1, illustration: .magnifier, title: "We read it"),
        Step(id: 2, illustration: .ringBox, title: "We check it"),
        Step(id: 3, illustration: .lock, title: "Safely locked"),
        Step(id: 4, illustration: .necklace, title: "Know its value"),
    ]

    @State private var appeared = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 0) {
                ForEach(Self.steps) { step in
                    VStack(spacing: 10) {
                        IllustrationView(illustration: step.illustration)
                            .frame(width: 64, height: 64)
                        Text(verbatim: "\(step.id + 1)")
                            .font(JLFont.serif(13, .medium, italic: true, relativeTo: .caption))
                            .foregroundStyle(.sindoor)
                        Text(step.title)
                            .font(JLFont.serif(17, .medium, relativeTo: .body))
                            .foregroundStyle(.ink)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(width: 96)
                    .opacity(appeared ? 1 : 0)
                    .offset(y: appeared || reduceMotion ? 0 : 8)
                    .animation(reduceMotion ? nil : Motion.standard.delay(Double(step.id) * 0.12), value: appeared)

                    if step.id < Self.steps.count - 1 {
                        JourneyArrow()
                            .frame(width: 30, height: 64)
                            .opacity(appeared ? 1 : 0)
                            .animation(reduceMotion ? nil : Motion.standard.delay(Double(step.id) * 0.12 + 0.06), value: appeared)
                    }
                }
            }
            .padding(.horizontal, Metrics.gutter)
            .padding(.vertical, 8)
        }
        .onAppear { appeared = true }
        .accessibilityElement(children: .combine)
    }
}

/// Thin hand-drawn arrow between journey steps.
struct JourneyArrow: View {
    var body: some View {
        Canvas { context, size in
            let y = size.height / 2
            var path = Path()
            path.move(to: CGPoint(x: 3, y: y + 1))
            path.addQuadCurve(to: CGPoint(x: size.width - 4, y: y), control: CGPoint(x: size.width / 2, y: y - 3))
            path.move(to: CGPoint(x: size.width - 10, y: y - 5))
            path.addLine(to: CGPoint(x: size.width - 4, y: y))
            path.addLine(to: CGPoint(x: size.width - 10, y: y + 5))
            context.stroke(path, with: .color(.sindoor), style: StrokeStyle(lineWidth: 1, lineCap: .round, lineJoin: .round))
        }
        .accessibilityHidden(true)
    }
}
