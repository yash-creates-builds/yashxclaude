import SwiftUI

/// Hand-drawn line-art avatar in Sindoor on a light-blue circle. The drawing comes from the relation
/// (mother, wife, daughter…); anyone else gets a neutral portrait. "Everyone" shows a small family group.
struct AvatarView: View {
    enum Kind { case neutral, man, mother, wife, daughter, group }

    let kind: Kind
    var size: CGFloat = 48
    var highlighted = false

    var body: some View {
        Canvas { context, canvasSize in
            let s = canvasSize.width / 48
            // Draw a little low so the shoulders run off the bottom of the circle.
            context.translateBy(x: 0, y: 5 * s)
            let style = StrokeStyle(lineWidth: 1.4 * s, lineCap: .round, lineJoin: .round)
            context.stroke(Self.path(for: kind, scale: s), with: .color(.sindoor), style: style)
            for dot in Self.dots(for: kind) {
                context.fill(Path(ellipseIn: CGRect(x: (dot.x - 0.9) * s, y: (dot.y - 0.9) * s, width: 1.8 * s, height: 1.8 * s)),
                             with: .color(.sindoor))
            }
        }
        .frame(width: size, height: size)
        .background(Circle().fill(highlighted ? Color.paper : Color.tileSky))
        .clipShape(Circle())
        .overlay(Circle().stroke(highlighted ? Color.sindoor : Color.goldHairline, lineWidth: 0.75))
        .accessibilityHidden(true)
    }

    static func kind(for relation: Relation) -> Kind {
        switch relation {
        case .mother, .grandmother, .motherInLaw: .mother
        case .wife, .daughterInLaw, .sister: .wife
        case .daughter: .daughter
        case .husband, .son: .man
        case .me, .other: .neutral
        }
    }

    // MARK: Drawing (48 × 48 design grid)

    private static func p(_ x: CGFloat, _ y: CGFloat, _ s: CGFloat) -> CGPoint { CGPoint(x: x * s, y: y * s) }

    private static func circle(_ path: inout Path, _ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat, _ s: CGFloat) {
        path.addEllipse(in: CGRect(x: (cx - r) * s, y: (cy - r) * s, width: 2 * r * s, height: 2 * r * s))
    }

    private static func curve(_ path: inout Path, _ pts: [(CGFloat, CGFloat)], _ s: CGFloat) {
        // pts: start, then groups of (control1, control2, end)
        path.move(to: p(pts[0].0, pts[0].1, s))
        var i = 1
        while i + 2 < pts.count {
            path.addCurve(to: p(pts[i + 2].0, pts[i + 2].1, s),
                          control1: p(pts[i].0, pts[i].1, s), control2: p(pts[i + 1].0, pts[i + 1].1, s))
            i += 3
        }
    }

    private static func shoulders(_ path: inout Path, base: CGFloat, top: CGFloat, _ s: CGFloat) {
        curve(&path, [(11, base), (12.5, base - 8), (17.5, top), (24, top), (30.5, top), (35.5, base - 8), (37, base)], s)
    }

    static func path(for kind: Kind, scale s: CGFloat) -> Path {
        var path = Path()
        switch kind {
        case .neutral:
            circle(&path, 24, 19, 7.5, s)
            shoulders(&path, base: 41, top: 29, s)
        case .man:
            circle(&path, 24, 19.5, 7.5, s)
            curve(&path, [(16.6, 17.5), (17.4, 12.5), (20.6, 9.9), (24.2, 9.9), (28, 9.9), (31.1, 12.3), (31.5, 17.3)], s)
            shoulders(&path, base: 41, top: 29, s)
            path.move(to: p(21, 29.5, s)); path.addLine(to: p(24, 33.5, s)); path.addLine(to: p(27, 29.5, s))
        case .mother:
            circle(&path, 24, 10, 3.4, s)
            circle(&path, 24, 20.5, 7.5, s)
            curve(&path, [(16.7, 19), (17.3, 14.4), (20.4, 11.8), (24, 11.8), (27.6, 11.8), (30.7, 14.4), (31.3, 19)], s)
            shoulders(&path, base: 42, top: 30, s)
            curve(&path, [(18, 31.5), (20, 34.7), (22, 36.1), (24, 36.1), (26, 36.1), (28, 34.7), (30, 31.5)], s)
        case .wife:
            circle(&path, 24, 19.5, 7.5, s)
            curve(&path, [(16.5, 19), (16.5, 14), (19.8, 10.4), (24, 10.4), (28.2, 10.4), (31.5, 14), (31.5, 19),
                          (31.5, 24), (32.5, 27.4), (34.1, 29.6)], s)
            curve(&path, [(16.5, 19), (16.5, 24), (15.5, 27.4), (13.9, 29.6)], s)
            shoulders(&path, base: 42, top: 30, s)
            curve(&path, [(19, 32), (20.6, 34.6), (22.3, 35.8), (24, 35.8), (25.7, 35.8), (27.4, 34.6), (29, 32)], s)
        case .daughter:
            circle(&path, 24, 20, 7, s)
            curve(&path, [(17.2, 19), (17.7, 14.6), (20.5, 12.2), (24, 12.2), (27.5, 12.2), (30.3, 14.6), (30.8, 19)], s)
            curve(&path, [(17.4, 21.5), (15.6, 24.5), (15.4, 27.9), (16.2, 31)], s)
            curve(&path, [(30.6, 21.5), (32.4, 24.5), (32.6, 27.9), (31.8, 31)], s)
            path.move(to: p(27.5, 11.5, s)); path.addLine(to: p(30.5, 9.3, s)); path.addLine(to: p(30.5, 13.7, s))
            path.closeSubpath()
            curve(&path, [(13, 42), (14.4, 35), (18.5, 31.4), (24, 31.4), (29.5, 31.4), (33.6, 35), (35, 42)], s)
        case .group:
            circle(&path, 15, 20, 5, s)
            circle(&path, 33, 20, 5, s)
            circle(&path, 24, 17, 6, s)
            curve(&path, [(6, 38), (7, 32.5), (10.2, 29.5), (15, 29.5)], s)
            curve(&path, [(42, 38), (41, 32.5), (37.8, 29.5), (33, 29.5)], s)
            curve(&path, [(13.5, 40), (14.7, 33.5), (18.5, 30), (24, 30), (29.5, 30), (33.3, 33.5), (34.5, 40)], s)
        }
        return path
    }

    static func dots(for kind: Kind) -> [CGPoint] {
        switch kind {
        case .mother: [CGPoint(x: 24, y: 17.4)]
        case .wife: [CGPoint(x: 24, y: 16.6)]
        default: []
        }
    }
}
