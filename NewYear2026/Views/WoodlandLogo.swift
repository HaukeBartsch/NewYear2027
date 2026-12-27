//
//  WoodlandLogo.swift
//  NewYear2026
//
//  The game's emblem: a cut-away of the woods from sky to groundwater, with a
//  tree whose golden roots are linked by fungal threads. The same artwork is
//  rendered into the app icon.
//

import SwiftUI

/// Square emblem, drawn relative to its size so it scales to any resolution.
struct LogoMark: View {
    enum Style { case light, dark, tinted }
    var style: Style = .light

    var body: some View {
        Canvas { context, size in
            let s = min(size.width, size.height)
            func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * s, y: y * s) }
            func r(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect { CGRect(x: x * s, y: y * s, width: w * s, height: h * s) }
            let horizon: CGFloat = 0.58

            // Sky
            let skyTop = style == .dark ? Color(red: 0.05, green: 0.10, blue: 0.20) : Color(red: 0.36, green: 0.66, blue: 0.82)
            let skyBottom = style == .dark ? Color(red: 0.16, green: 0.26, blue: 0.32) : Color(red: 0.98, green: 0.85, blue: 0.55)
            context.fill(Path(r(0, 0, 1, horizon)), with: .linearGradient(Gradient(colors: [skyTop, skyBottom]),
                                                                          startPoint: p(0.5, 0), endPoint: p(0.5, horizon)))
            // Sun / moon
            let orb = style == .dark ? Color(red: 0.92, green: 0.93, blue: 0.85) : Color(red: 1.0, green: 0.86, blue: 0.35)
            context.fill(Path(ellipseIn: r(0.70, 0.10, 0.15, 0.15)), with: .color(orb))

            // Soil layers down to the groundwater
            context.fill(Path(r(0, horizon, 1, 1 - horizon)), with: .linearGradient(
                Gradient(colors: [Color(red: 0.42, green: 0.28, blue: 0.16), Color(red: 0.22, green: 0.14, blue: 0.09)]),
                startPoint: p(0.5, horizon), endPoint: p(0.5, 0.86)))
            var water = Path()
            water.move(to: p(0, 0.88))
            water.addCurve(to: p(1, 0.88), control1: p(0.33, 0.84), control2: p(0.66, 0.92))
            water.addLine(to: p(1, 1))
            water.addLine(to: p(0, 1))
            water.closeSubpath()
            context.fill(water, with: .color(Color(red: 0.18, green: 0.42, blue: 0.78)))

            // Roots with fungal threads between them
            let rootColor = Color(red: 0.98, green: 0.78, blue: 0.38)
            let base = p(0.5, horizon + 0.01)
            var roots = Path()
            let tips: [(CGFloat, CGFloat)] = [(0.16, 0.74), (0.28, 0.84), (0.42, 0.86), (0.58, 0.86), (0.72, 0.84), (0.84, 0.74)]
            for (x, y) in tips {
                roots.move(to: base)
                roots.addQuadCurve(to: p(x, y), control: p(0.5 + (x - 0.5) * 0.25, y - 0.02))
            }
            context.stroke(roots, with: .color(rootColor), style: StrokeStyle(lineWidth: 0.022 * s, lineCap: .round))
            var threads = Path()
            for i in 0..<(tips.count - 1) {
                threads.move(to: p(tips[i].0, tips[i].1))
                threads.addQuadCurve(to: p(tips[i + 1].0, tips[i + 1].1), control: p((tips[i].0 + tips[i + 1].0) / 2, 0.80))
            }
            context.stroke(threads, with: .color(.white.opacity(0.75)), style: StrokeStyle(lineWidth: 0.008 * s, dash: [0.018 * s, 0.012 * s]))
            for (x, y) in tips {
                context.fill(Path(ellipseIn: r(x - 0.018, y - 0.018, 0.036, 0.036)), with: .color(.white))
            }

            // Ground line with moss
            context.fill(Path(r(0, horizon - 0.025, 1, 0.04)), with: .color(Color(red: 0.36, green: 0.62, blue: 0.24)))

            // Trunk
            var trunk = Path()
            trunk.move(to: p(0.455, horizon + 0.01))
            trunk.addLine(to: p(0.475, 0.34))
            trunk.addLine(to: p(0.525, 0.34))
            trunk.addLine(to: p(0.545, horizon + 0.01))
            trunk.closeSubpath()
            context.fill(trunk, with: .color(Color(red: 0.36, green: 0.22, blue: 0.12)))

            // Crown
            let crownDark = Color(red: 0.10, green: 0.42, blue: 0.20)
            let crownLight = Color(red: 0.26, green: 0.64, blue: 0.30)
            for (x, y, d) in [(0.30, 0.20, 0.26), (0.44, 0.10, 0.30), (0.50, 0.24, 0.26), (0.58, 0.14, 0.26)] as [(CGFloat, CGFloat, CGFloat)] {
                context.fill(Path(ellipseIn: r(x, y, d, d)), with: .linearGradient(Gradient(colors: [crownLight, crownDark]),
                                                                                    startPoint: p(x, y), endPoint: p(x + d, y + d)))
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .grayscale(style == .tinted ? 1 : 0)
        .accessibilityHidden(true)
    }
}

/// Emblem plus wordmark, used on the splash screen and the victory screen.
struct WoodlandLogo: View {
    var markSize: CGFloat = 120

    var body: some View {
        VStack(spacing: 10) {
            LogoMark()
                .frame(width: markSize, height: markSize)
                .clipShape(.rect(cornerRadius: markSize * 0.22))
                .shadow(color: .black.opacity(0.4), radius: 10, y: 4)
            Text("ROOTWOOD")
                .font(.system(size: markSize * 0.3, weight: .black, design: .rounded))
                .tracking(markSize * 0.03)
                .foregroundStyle(LinearGradient(colors: [Color(red: 0.55, green: 0.85, blue: 0.45), Color(red: 0.98, green: 0.78, blue: 0.38)],
                                                startPoint: .top, endPoint: .bottom))
            Text("Heal the woods together – from treetops to roots")
                .font(.system(size: max(markSize * 0.11, 12), weight: .medium, design: .rounded))
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Rootwood. Heal the woods together, from treetops to roots.")
    }
}

#Preview {
    WoodlandLogo()
        .padding()
        .preferredColorScheme(.dark)
}
