//
//  MicrobeDiveView.swift
//  NewYear2026
//
//  Renders the Microbe Dive like a bright-field light microscope: a round,
//  vignetted field of view, translucent organisms with dark outlines, and
//  out-of-focus soil grains drifting above and below the focal plane.
//

import SwiftUI

struct MicrobeDiveView: View {
    /// Called when the player surfaces: improvement in water quality and number of discoveries.
    let onSurface: (Double, Int) -> Void

    @State private var world = MicrobeWorld()

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                Color.black.ignoresSafeArea()
                TimelineView(.animation) { _ in
                    Canvas { context, size in
                        MicroscopeRenderer(world: world, size: size).draw(in: context)
                    }
                }
                .ignoresSafeArea()
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            world.steering = CGVector(dx: value.location.x - proxy.size.width / 2,
                                                      dy: value.location.y - proxy.size.height / 2)
                        }
                        .onEnded { _ in world.steering = nil }
                )
                .accessibilityLabel("Microscope view. Touch and hold to steer your bacterium towards your finger.")

                hud
            }
        }
        // The microscope HUD uses white text on dark panels; keep it dark even
        // though the woodland map around it uses the light paper scheme.
        .environment(\.colorScheme, .dark)
        .task {
            var last = Date()
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(16))
                let now = Date()
                world.step(dt: now.timeIntervalSince(last))
                last = now
            }
        }
    }

    private var hud: some View {
        VStack {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Microbe Dive · 1000×").font(.headline)
                    Meter(label: "Energy", value: world.energy, color: .yellow)
                    Meter(label: "Cell health", value: world.health, color: .green)
                }
                .frame(width: 190)
                .padding(10)
                .panel()
                Spacer()
                VStack(alignment: .leading, spacing: 4) {
                    Text("Water quality \(Int(world.waterQuality * 100))%").font(.headline)
                    Meter(label: "Poison", value: world.toxicity, color: .red)
                    Meter(label: "Nutrients", value: world.nutrients, color: .cyan)
                    Text("Filtered: \(world.poisonsFiltered) · Journal: \(world.discovered.count)/\(MicrobeDiscovery.allCases.count)")
                        .font(.caption2)
                    MilestoneTrack(quality: world.waterQuality, reached: world.milestonesReached, next: world.nextMilestone)
                }
                .frame(width: 210)
                .padding(10)
                .panel()
            }
            if let message = world.message {
                Text(message)
                    .font(.callout.weight(.medium))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .panel(cornerRadius: 20)
                    .transition(.opacity)
            }
            if let milestone = world.latestMilestone {
                MilestoneBanner(milestone: milestone)
                    .transition(.scale.combined(with: .opacity))
            }
            Spacer()
            if let discovery = world.latestDiscovery {
                DiscoveryCard(discovery: discovery) { world.dismissDiscovery() }
            }
            HStack(spacing: 12) {
                journal
                Spacer()
                Button {
                    world.releaseNutrients()
                } label: {
                    Label("Release nutrients", systemImage: "sparkles")
                }
                .buttonStyle(.borderedProminent)
                .tint(.cyan)
                Button {
                    onSurface(world.waterQuality - world.startQuality, world.discovered.count)
                } label: {
                    Label("Surface", systemImage: "arrow.up.circle.fill")
                }
                .buttonStyle(.borderedProminent)
                .tint(.green)
            }
        }
        .padding()
        .foregroundStyle(.white)
        .animation(.spring(duration: 0.4), value: world.latestMilestone)
    }

    private var journal: some View {
        HStack(spacing: 6) {
            ForEach(MicrobeDiscovery.allCases) { discovery in
                let found = world.discovered.contains(discovery)
                Text(found ? icon(for: discovery) : "?")
                    .font(.title3)
                    .frame(width: 34, height: 34)
                    .background(.white.opacity(found ? 0.25 : 0.08), in: .circle)
                    .accessibilityLabel(found ? discovery.title : "Undiscovered")
            }
        }
        .padding(8)
        .panel(cornerRadius: 24)
    }

    private func icon(for discovery: MicrobeDiscovery) -> String {
        switch discovery {
        case .tailedPhage, .filamentousPhage, .envelopedVirus: "🦠"
        case .roundSpore, .ovalSpore: "🟤"
        case .mycelium: "🕸️"
        case .amoeba: "🫧"
        case .diatom: "💠"
        case .desmid: "❇️"
        case .heliozoan: "☀️"
        case .testateAmoeba: "🐚"
        }
    }
}

private struct Meter: View {
    let label: String
    let value: Double
    let color: Color

    var body: some View {
        HStack(spacing: 6) {
            Text(label).font(.caption2).frame(width: 64, alignment: .leading)
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.2))
                    Capsule().fill(color).frame(width: proxy.size.width * CGFloat(min(max(value, 0), 1)))
                }
            }
            .frame(height: 7)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label) \(Int(value * 100)) percent")
    }
}

/// Water quality bar with a tick for each cleaning milestone.
private struct MilestoneTrack: View {
    let quality: Double
    let reached: Set<WaterMilestone>
    let next: WaterMilestone?

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            GeometryReader { proxy in
                let w = proxy.size.width
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.2)).frame(height: 5)
                    Capsule().fill(.mint).frame(width: w * CGFloat(min(max(quality, 0), 1)), height: 5)
                    ForEach(WaterMilestone.allCases) { milestone in
                        let done = reached.contains(milestone)
                        Image(systemName: milestone.symbol)
                            .font(.system(size: 8, weight: .bold))
                            .frame(width: 14, height: 14)
                            .background(done ? Color.mint : Color.black.opacity(0.6), in: .circle)
                            .overlay(Circle().stroke(.white.opacity(done ? 0.9 : 0.4), lineWidth: 1))
                            .position(x: w * CGFloat(milestone.threshold), y: 7)
                    }
                }
            }
            .frame(height: 14)
            Text(next.map { "Next: \($0.title) at \(Int($0.threshold * 100))%" } ?? "All milestones reached!")
                .font(.caption2)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Water milestones: \(reached.count) of \(WaterMilestone.allCases.count) reached")
    }
}

/// Celebration shown when a cleaning milestone is reached.
private struct MilestoneBanner: View {
    let milestone: WaterMilestone

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: milestone.symbol)
                .font(.title)
                .foregroundStyle(.mint)
            VStack(alignment: .leading, spacing: 4) {
                Text("Milestone \(milestone.rawValue + 1)/\(WaterMilestone.allCases.count): \(milestone.title)")
                    .font(.headline)
                Text(milestone.detail).font(.callout)
            }
        }
        .padding(14)
        .frame(maxWidth: 480)
        .panel(cornerRadius: 18)
    }
}

private struct DiscoveryCard: View {
    let discovery: MicrobeDiscovery
    let onClose: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "book.closed.fill").font(.title2)
            VStack(alignment: .leading, spacing: 4) {
                Text("New in your journal: \(discovery.title)").font(.headline)
                Text(discovery.fact).font(.callout)
            }
            Button(action: onClose) {
                Image(systemName: "xmark.circle.fill").font(.title2)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close")
        }
        .padding(14)
        .frame(maxWidth: 520)
        .panel(cornerRadius: 18)
    }
}

/// Draws one frame of the microscope view.
private struct MicroscopeRenderer {
    let world: MicrobeWorld
    let size: CGSize

    /// Screen position of a world point, using its nearest image on the torus
    /// (the camera follows the cell).
    private func screen(_ p: CGPoint) -> CGPoint {
        let d = MicrobeWorld.delta(from: world.cellPosition, to: p)
        return CGPoint(x: d.dx + size.width / 2, y: d.dy + size.height / 2)
    }

    /// Lattice for an out-of-focus plane that repeats exactly once per world
    /// period (scaled by parallax), so wrapping around the torus is seamless.
    private func periodicLattice(parallax: CGFloat, spacing: CGFloat) -> (spacing: CGFloat, period: Int) {
        let periodLength = MicrobeWorld.size.width * parallax
        let period = max(1, Int((periodLength / spacing).rounded()))
        return (periodLength / CGFloat(period), period)
    }

    private func mod(_ a: Int, _ n: Int) -> Int { ((a % n) + n) % n }

    private func visible(_ p: CGPoint, margin: CGFloat = 60) -> Bool {
        p.x > -margin && p.y > -margin && p.x < size.width + margin && p.y < size.height + margin
    }

    func draw(in context: GraphicsContext) {
        let t = world.time
        let rect = CGRect(origin: .zero, size: size)

        // Water: clear and slightly green when healthy, murky amber when poisoned.
        let tox = world.toxicity, nut = world.nutrients
        let water = Color(red: 0.92 - 0.10 * tox, green: 0.92 - 0.18 * tox + 0.03 * nut, blue: 0.86 - 0.34 * tox)
        context.fill(Path(rect), with: .color(water))

        // Out-of-focus soil grains below the focal plane (slower parallax, blurred).
        context.drawLayer { layer in
            layer.addFilter(.blur(radius: 10))
            drawGrains(in: layer, parallax: 0.55, salt: 1, color: Color(red: 0.55, green: 0.48, blue: 0.36).opacity(0.35), scale: 1.6)
        }
        // Small, out-of-focus creatures deeper in the water film.
        drawPlaneCreatures(in: context, parallax: 0.55, salt: 3, scale: 0.5, blur: 2.2, opacity: 0.75, time: t)

        drawHyphae(in: context)
        for amoeba in world.amoebas {
            let p = screen(amoeba.position)
            guard visible(p, margin: amoeba.radius * 1.6) else { continue }
            drawAmoeba(amoeba, at: p, in: context, time: t)
        }
        for particle in world.particles {
            let p = screen(particle.position)
            guard visible(p) else { continue }
            drawParticle(particle, at: p, in: context, time: t)
        }
        drawCell(in: context, time: t)

        // Debris above the focal plane: faster parallax, heavily blurred.
        context.drawLayer { layer in
            layer.addFilter(.blur(radius: 16))
            drawGrains(in: layer, parallax: 1.5, salt: 2, color: Color(red: 0.35, green: 0.30, blue: 0.22).opacity(0.25), scale: 2.2)
        }
        // Large, strongly blurred creatures drifting just above the focal plane.
        drawPlaneCreatures(in: context, parallax: 1.5, salt: 4, scale: 2.2, blur: 6, opacity: 0.55, time: t)

        // Round field of view with a soft vignette, like looking down an eyepiece.
        let radius = min(size.width, size.height) * 0.62
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        context.fill(Path(rect), with: .radialGradient(Gradient(stops: [
            .init(color: .clear, location: 0.0),
            .init(color: .clear, location: 0.72),
            .init(color: .black.opacity(0.55), location: 0.92),
            .init(color: .black, location: 1.0),
        ]), center: center, startRadius: 0, endRadius: radius))
        var outside = Path(rect)
        outside.addEllipse(in: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
        context.fill(outside, with: .color(.black), style: FillStyle(eoFill: true))

        // Scale bar.
        let bar = CGRect(x: center.x - 30, y: center.y + radius * 0.78, width: 60, height: 3)
        context.fill(Path(bar), with: .color(.black.opacity(0.6)))
        context.draw(Text("10 µm").font(.caption2).foregroundStyle(.black.opacity(0.7)), at: CGPoint(x: bar.midX, y: bar.minY - 8))
    }

    private func drawGrains(in context: GraphicsContext, parallax: CGFloat, salt: Int, color: Color, scale: CGFloat) {
        // A fixed lattice of grains in world space, jittered deterministically.
        let (spacing, period) = periodicLattice(parallax: parallax, spacing: 260)
        let o = CGPoint(x: world.cellPosition.x * parallax, y: world.cellPosition.y * parallax)
        let startX = Int(floor((o.x - size.width) / spacing)) - 1, endX = Int(floor((o.x + size.width) / spacing)) + 1
        let startY = Int(floor((o.y - size.height) / spacing)) - 1, endY = Int(floor((o.y + size.height) / spacing)) + 1
        for gx in startX...endX {
            for gy in startY...endY {
                // Hash the lattice index modulo the period so the plane tiles the torus.
                let hx = mod(gx, period), hy = mod(gy, period)
                let h = cellHash(hx * 977 + hy, salt)
                guard h < 0.55 else { continue }
                let wx = CGFloat(gx) * spacing + CGFloat(cellHash(hx, hy + salt)) * spacing
                let wy = CGFloat(gy) * spacing + CGFloat(cellHash(hy, hx + salt * 7)) * spacing
                let p = CGPoint(x: wx - o.x + size.width / 2, y: wy - o.y + size.height / 2)
                let r = CGFloat(40 + 60 * h) * scale
                context.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r * 0.8, width: r * 2, height: r * 1.6)), with: .color(color))
            }
        }
    }

    /// Haeckel-style creatures on an out-of-focus plane above (parallax > 1,
    /// larger) or below (parallax < 1, smaller) the focal plane. They sit on a
    /// fixed, jittered lattice in plane space and drift gently.
    private func drawPlaneCreatures(in context: GraphicsContext, parallax: CGFloat, salt: Int, scale: CGFloat,
                                    blur: CGFloat, opacity: Double, time: Double) {
        let (spacing, period) = periodicLattice(parallax: parallax, spacing: 340 * max(scale * 0.8, 1))
        let baseRadius: [ParticleKind: CGFloat] = [.diatom: 42, .desmid: 48, .heliozoan: 30, .testateAmoeba: 36]
        let o = CGPoint(x: world.cellPosition.x * parallax, y: world.cellPosition.y * parallax)
        let startX = Int(floor((o.x - size.width) / spacing)) - 1, endX = Int(floor((o.x + size.width) / spacing)) + 1
        let startY = Int(floor((o.y - size.height) / spacing)) - 1, endY = Int(floor((o.y + size.height) / spacing)) + 1
        context.drawLayer { layer in
            layer.addFilter(.blur(radius: blur))
            layer.opacity = opacity
            // Composite the whole plane first so the blur is applied once.
            layer.drawLayer { plane in
                for gx in startX...endX {
                    for gy in startY...endY {
                        let hx = mod(gx, period), hy = mod(gy, period)
                        let h = cellHash(hx * 613 + hy, salt)
                        guard h < 0.6 else { continue }
                        let kinds = ParticleKind.haeckelKinds
                        let kind = kinds[Int(cellHash(hy * 389 + hx, salt + 9) * Double(kinds.count)) % kinds.count]
                        let drift = CGPoint(x: sin(time * 0.08 + h * 40) * 30, y: cos(time * 0.07 + h * 23) * 30)
                        let wx = (CGFloat(gx) + CGFloat(cellHash(hx, hy + salt))) * spacing + drift.x
                        let wy = (CGFloat(gy) + CGFloat(cellHash(hy, hx + salt * 7))) * spacing + drift.y
                        let p = CGPoint(x: wx - o.x + size.width / 2, y: wy - o.y + size.height / 2)
                        let r = (baseRadius[kind] ?? 36) * scale
                        guard visible(p, margin: r * 2.5) else { continue }
                        let creature = Particle(kind: kind, position: p, radius: r, phase: h * 2 * .pi)
                        drawHaeckel(creature, at: p, in: plane, time: time)
                    }
                }
            }
        }
    }

    private func drawHyphae(in context: GraphicsContext) {
        for hypha in world.hyphae where hypha.points.count > 1 {
            // Points are stored unwrapped, so draw the whole thread relative
            // to the nearest image of its base.
            let base = hypha.points[0], baseOnScreen = screen(base)
            func place(_ point: CGPoint) -> CGPoint {
                CGPoint(x: baseOnScreen.x + point.x - base.x, y: baseOnScreen.y + point.y - base.y)
            }
            var path = Path()
            path.move(to: baseOnScreen)
            for point in hypha.points.dropFirst() { path.addLine(to: place(point)) }
            guard path.boundingRect.insetBy(dx: -60, dy: -60).intersects(CGRect(origin: .zero, size: size)) else { continue }
            context.stroke(path, with: .color(Color(red: 0.30, green: 0.32, blue: 0.36).opacity(0.45)),
                           style: StrokeStyle(lineWidth: 7, lineCap: .round, lineJoin: .round))
            context.stroke(path, with: .color(Color(red: 0.95, green: 0.96, blue: 0.92).opacity(0.75)),
                           style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
            // Septa: cross-walls every few segments.
            for (index, point) in hypha.points.enumerated() where index % 4 == 2 {
                let p = place(point)
                context.fill(Path(ellipseIn: CGRect(x: p.x - 1.5, y: p.y - 1.5, width: 3, height: 3)), with: .color(.black.opacity(0.35)))
            }
        }
        if world.onHighway {
            let p = screen(world.cellPosition)
            context.stroke(Path(ellipseIn: CGRect(x: p.x - 30, y: p.y - 30, width: 60, height: 60)),
                           with: .color(.white.opacity(0.5)), style: StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
        }
    }

    /// Outline radius of an amoeba in direction `angle`: a wobbling body plus
    /// pseudopods that slowly extend and retract.
    private func amoebaRadius(_ amoeba: Amoeba, angle: Double) -> CGFloat {
        let t = amoeba.phase
        var r = 1 + 0.07 * sin(3 * angle + t * 0.7) + 0.05 * sin(5 * angle - t * 1.1 + 2)
        for (k, pod) in amoeba.pods.enumerated() {
            var delta = angle - pod
            while delta > .pi { delta -= 2 * .pi }
            while delta < -.pi { delta += 2 * .pi }
            let extension_ = max(0, sin(t * 0.45 + Double(k) * 2.1)) * (k == 1 ? 0.8 : 0.55)
            r += extension_ * exp(-delta * delta / 0.05)
        }
        return amoeba.radius * CGFloat(r)
    }

    /// A smooth closed blob through the outline, scaled by `inset`.
    private func amoebaPath(_ amoeba: Amoeba, at p: CGPoint, inset: CGFloat) -> Path {
        let n = 48
        let points = (0..<n).map { k -> CGPoint in
            let a = Double(k) / Double(n) * 2 * .pi
            let r = amoebaRadius(amoeba, angle: a) * inset
            return CGPoint(x: p.x + cos(a) * r, y: p.y + sin(a) * r)
        }
        return Path { path in
            func mid(_ a: CGPoint, _ b: CGPoint) -> CGPoint { CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2) }
            path.move(to: mid(points[n - 1], points[0]))
            for k in 0..<n {
                path.addQuadCurve(to: mid(points[k], points[(k + 1) % n]), control: points[k])
            }
            path.closeSubpath()
        }
    }

    private func drawAmoeba(_ amoeba: Amoeba, at p: CGPoint, in context: GraphicsContext, time: Double) {
        let r = amoeba.radius
        // Clear outer ectoplasm with a dark membrane, granular endoplasm inside.
        let outer = amoebaPath(amoeba, at: p, inset: 1)
        context.fill(outer, with: .color(Color(red: 0.80, green: 0.84, blue: 0.78).opacity(0.45)))
        let inner = amoebaPath(amoeba, at: p, inset: 0.78)
        context.fill(inner, with: .color(Color(red: 0.66, green: 0.70, blue: 0.60).opacity(0.45)))
        context.stroke(outer, with: .color(.black.opacity(0.45)), lineWidth: 1.4)

        // Granules streaming slowly in the cytoplasm.
        context.drawLayer { granules in
            granules.clip(to: inner)
            for k in 0..<40 {
                let h1 = cellHash(k, 11), h2 = cellHash(k, 12)
                let a = h1 * 2 * .pi + amoeba.phase * 0.15 * (h2 - 0.3)
                let d = r * 0.85 * CGFloat(sqrt(h2))
                let g = CGPoint(x: p.x + cos(a) * d, y: p.y + sin(a) * d)
                granules.fill(Path(ellipseIn: CGRect(x: g.x - 1.6, y: g.y - 1.6, width: 3.2, height: 3.2)),
                              with: .color(.black.opacity(0.22)))
            }
        }

        // Food vacuoles with half-digested amber detritus.
        for v in amoeba.vacuoles {
            let c = CGPoint(x: p.x + v.x * r, y: p.y + v.y * r)
            let vac = Path(ellipseIn: CGRect(x: c.x - 8, y: c.y - 8, width: 16, height: 16))
            context.fill(vac, with: .color(Color(red: 0.95, green: 0.95, blue: 0.88).opacity(0.6)))
            context.stroke(vac, with: .color(.black.opacity(0.3)), lineWidth: 0.8)
            context.fill(Path(ellipseIn: CGRect(x: c.x - 3.5, y: c.y - 3, width: 7, height: 6)),
                         with: .color(Color(red: 0.85, green: 0.58, blue: 0.22).opacity(0.7)))
        }

        // Nucleus with a dark nucleolus, trailing behind the direction of travel.
        let nucleus = CGPoint(x: p.x - cos(amoeba.heading) * r * 0.25, y: p.y - sin(amoeba.heading) * r * 0.25)
        let nucleusPath = Path(ellipseIn: CGRect(x: nucleus.x - r * 0.17, y: nucleus.y - r * 0.15, width: r * 0.34, height: r * 0.30))
        context.fill(nucleusPath, with: .color(Color(red: 0.55, green: 0.58, blue: 0.62).opacity(0.55)))
        context.stroke(nucleusPath, with: .color(.black.opacity(0.5)), lineWidth: 1)
        context.fill(Path(ellipseIn: CGRect(x: nucleus.x - r * 0.06, y: nucleus.y - r * 0.06, width: r * 0.12, height: r * 0.12)),
                     with: .color(.black.opacity(0.45)))

        // Contractile vacuole: fills slowly, then empties with a pop.
        let cycle = (amoeba.phase * 0.25).truncatingRemainder(dividingBy: 1)
        let vr = r * 0.13 * CGFloat(cycle < 0.9 ? cycle / 0.9 : (1 - cycle) * 10)
        let vc = CGPoint(x: p.x + cos(amoeba.heading + 2.4) * r * 0.5, y: p.y + sin(amoeba.heading + 2.4) * r * 0.5)
        let cv = Path(ellipseIn: CGRect(x: vc.x - vr, y: vc.y - vr, width: vr * 2, height: vr * 2))
        context.fill(cv, with: .color(.white.opacity(0.55)))
        context.stroke(cv, with: .color(.black.opacity(0.3)), lineWidth: 0.8)
    }

    private func drawParticle(_ particle: Particle, at p: CGPoint, in context: GraphicsContext, time: Double) {
        let outline = Color.black.opacity(0.55)
        let r = particle.radius
        switch particle.kind {
        case .tailedPhage:
            // Icosahedral head, tail and splayed tail fibres.
            let angle = particle.phase + sin(time + particle.phase) * 0.3
            var head = Path()
            for k in 0..<6 {
                let a = angle + Double(k) * .pi / 3
                let v = CGPoint(x: p.x + cos(a) * r * 0.7, y: p.y + sin(a) * r * 0.7)
                if k == 0 { head.move(to: v) } else { head.addLine(to: v) }
            }
            head.closeSubpath()
            context.fill(head, with: .color(Color(red: 0.55, green: 0.45, blue: 0.70).opacity(0.5)))
            context.stroke(head, with: .color(outline), lineWidth: 1)
            let tailEnd = CGPoint(x: p.x + cos(angle + .pi / 2) * r * 1.6, y: p.y + sin(angle + .pi / 2) * r * 1.6)
            var tail = Path()
            tail.move(to: CGPoint(x: p.x + cos(angle + .pi / 2) * r * 0.7, y: p.y + sin(angle + .pi / 2) * r * 0.7))
            tail.addLine(to: tailEnd)
            for side in [-0.7, 0.7] {
                tail.move(to: tailEnd)
                tail.addLine(to: CGPoint(x: tailEnd.x + cos(angle + .pi / 2 + side) * r * 0.7, y: tailEnd.y + sin(angle + .pi / 2 + side) * r * 0.7))
            }
            context.stroke(tail, with: .color(outline), lineWidth: 1)
        case .filamentousPhage:
            var thread = Path()
            for k in 0...12 {
                let s = CGFloat(k) / 12 * 2 - 1
                let point = CGPoint(x: p.x + cos(particle.phase) * s * r * 1.6 + sin(time * 2 + Double(k)) * 1.5,
                                    y: p.y + sin(particle.phase) * s * r * 1.6 + cos(time * 2 + Double(k)) * 1.5)
                if k == 0 { thread.move(to: point) } else { thread.addLine(to: point) }
            }
            context.stroke(thread, with: .color(Color(red: 0.45, green: 0.35, blue: 0.60).opacity(0.8)), lineWidth: 2)
        case .envelopedVirus:
            var spikes = Path()
            for k in 0..<10 {
                let a = particle.phase + Double(k) * .pi / 5 + time * 0.3
                spikes.move(to: CGPoint(x: p.x + cos(a) * r * 0.8, y: p.y + sin(a) * r * 0.8))
                spikes.addLine(to: CGPoint(x: p.x + cos(a) * r * 1.25, y: p.y + sin(a) * r * 1.25))
            }
            context.stroke(spikes, with: .color(outline), lineWidth: 1.2)
            let body = Path(ellipseIn: CGRect(x: p.x - r * 0.8, y: p.y - r * 0.8, width: r * 1.6, height: r * 1.6))
            context.fill(body, with: .color(Color(red: 0.75, green: 0.50, blue: 0.55).opacity(0.5)))
            context.stroke(body, with: .color(outline), lineWidth: 1)
        case .roundSpore, .ovalSpore:
            let w = particle.kind == .ovalSpore ? r * 2.4 : r * 2
            let h = particle.kind == .ovalSpore ? r * 1.4 : r * 2
            let shape = Path(ellipseIn: CGRect(x: p.x - w / 2, y: p.y - h / 2, width: w, height: h))
                .applying(CGAffineTransform(translationX: -p.x, y: -p.y)
                    .concatenating(CGAffineTransform(rotationAngle: particle.phase))
                    .concatenating(CGAffineTransform(translationX: p.x, y: p.y)))
            context.fill(shape, with: .color(Color(red: 0.62, green: 0.48, blue: 0.28).opacity(particle.germinated ? 0.35 : 0.6)))
            context.stroke(shape, with: .color(Color(red: 0.30, green: 0.20, blue: 0.10).opacity(0.8)), lineWidth: 2.2)
        case .poison:
            var crystal = Path()
            for k in 0..<7 {
                let a = particle.phase + Double(k) / 7 * 2 * .pi
                let rr = r * CGFloat(0.7 + 0.5 * cellHash(Int(particle.phase * 1000) + k, 3))
                let v = CGPoint(x: p.x + cos(a) * rr, y: p.y + sin(a) * rr)
                if k == 0 { crystal.move(to: v) } else { crystal.addLine(to: v) }
            }
            crystal.closeSubpath()
            context.fill(Path(ellipseIn: CGRect(x: p.x - r * 1.8, y: p.y - r * 1.8, width: r * 3.6, height: r * 3.6)),
                         with: .color(Color(red: 0.7, green: 0.3, blue: 0.1).opacity(0.12)))
            context.fill(crystal, with: .color(Color(red: 0.25, green: 0.18, blue: 0.12).opacity(0.85)))
        case .detritus:
            let shard = Path(roundedRect: CGRect(x: p.x - r, y: p.y - r * 0.5, width: r * 2, height: r), cornerRadius: 2)
                .applying(CGAffineTransform(translationX: -p.x, y: -p.y)
                    .concatenating(CGAffineTransform(rotationAngle: particle.phase + time * 0.2))
                    .concatenating(CGAffineTransform(translationX: p.x, y: p.y)))
            context.fill(shard, with: .color(Color(red: 0.90, green: 0.62, blue: 0.20).opacity(0.65)))
            context.stroke(shard, with: .color(outline), lineWidth: 0.8)
        case .nutrient:
            let fade = max(0, 1 - particle.age / 3)
            context.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)),
                         with: .color(Color(red: 0.3, green: 0.85, blue: 0.95).opacity(0.8 * fade)))
        case .diatom, .desmid, .heliozoan, .testateAmoeba:
            drawHaeckel(particle, at: p, in: context, time: time)
        case .coccus, .flagellate, .ciliate:
            drawPrey(particle, at: p, in: context, time: time)
        }
    }

    // MARK: Prey

    private func drawPrey(_ particle: Particle, at p: CGPoint, in context: GraphicsContext, time: Double) {
        let r = particle.radius
        let toScreen = CGAffineTransform(rotationAngle: particle.heading)
            .concatenating(CGAffineTransform(translationX: p.x, y: p.y))
        switch particle.kind {
        case .coccus:
            // A pair of tiny round bacteria (diplococcus).
            for side in [-0.85, 0.85] {
                let c = CGPoint(x: side * Double(r), y: 0).applying(toScreen)
                let cell = Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
                context.fill(cell, with: .color(Color(red: 0.55, green: 0.52, blue: 0.70).opacity(0.6)))
                context.stroke(cell, with: .color(ink.opacity(0.6)), lineWidth: 0.6)
            }

        case .flagellate:
            // Green flagellate (after Chlamydomonas): cup-shaped chloroplast,
            // red eyespot and two beating flagella at the front.
            let body = Path(ellipseIn: CGRect(x: -r, y: -r * 0.8, width: r * 2, height: r * 1.6)).applying(toScreen)
            context.fill(body, with: .color(Color(red: 0.80, green: 0.88, blue: 0.70).opacity(0.6)))
            let chloroplast = Path(ellipseIn: CGRect(x: -r * 0.9, y: -r * 0.65, width: r * 1.4, height: r * 1.3)).applying(toScreen)
            context.fill(chloroplast, with: .color(Color(red: 0.30, green: 0.62, blue: 0.25).opacity(0.65)))
            context.stroke(body, with: .color(ink.opacity(0.7)), lineWidth: 0.7)
            let eye = CGPoint(x: r * 0.45, y: -r * 0.45).applying(toScreen)
            context.fill(Path(ellipseIn: CGRect(x: eye.x - 1.3, y: eye.y - 1.3, width: 2.6, height: 2.6)), with: .color(.red.opacity(0.8)))
            let beat = sin(time * 14 + particle.phase)
            var flagella = Path()
            for side in [-1.0, 1.0] {
                flagella.move(to: CGPoint(x: r, y: 0))
                flagella.addQuadCurve(to: CGPoint(x: r * 1.6, y: side * r * (1.6 + 0.6 * beat)),
                                      control: CGPoint(x: r * 2.4, y: side * r * 0.4))
            }
            context.stroke(flagella.applying(toScreen), with: .color(ink.opacity(0.55)), lineWidth: 0.6)

        case .ciliate:
            // Slipper-shaped ciliate (after Paramecium): rows of beating cilia
            // around the edge and an oral groove.
            let length = r * 2.6, width = r
            let outlinePoints = (0..<40).map { k -> CGPoint in
                let a = Double(k) / 40 * 2 * .pi
                let blunt = 1 + 0.2 * cos(a)
                return CGPoint(x: cos(a) * length / 2, y: sin(a) * width / 2 * blunt)
            }
            let body = Path { path in
                path.addLines(outlinePoints)
                path.closeSubpath()
            }.applying(toScreen)
            context.fill(body, with: .color(Color(red: 0.78, green: 0.82, blue: 0.86).opacity(0.55)))
            var cilia = Path()
            for (k, point) in outlinePoints.enumerated() {
                let a = Double(k) / 40 * 2 * .pi
                let len = 2 + 1.5 * sin(time * 12 - a * 6)
                let normal = CGVector(dx: cos(a) * width / 2, dy: sin(a) * length / 2)
                let n = max(hypot(normal.dx, normal.dy), 0.001)
                cilia.move(to: point)
                cilia.addLine(to: CGPoint(x: point.x + normal.dx / n * len, y: point.y + normal.dy / n * len))
            }
            context.stroke(cilia.applying(toScreen), with: .color(ink.opacity(0.45)), lineWidth: 0.5)
            context.stroke(body, with: .color(ink.opacity(0.75)), lineWidth: 0.9)
            var groove = Path()
            groove.move(to: CGPoint(x: length * 0.35, y: -width * 0.1))
            groove.addQuadCurve(to: CGPoint(x: -length * 0.02, y: width * 0.12), control: CGPoint(x: length * 0.15, y: width * 0.35))
            context.stroke(groove.applying(toScreen), with: .color(ink.opacity(0.5)), lineWidth: 0.8)
            let nucleus = Path(ellipseIn: CGRect(x: -length * 0.18, y: -width * 0.18, width: length * 0.3, height: width * 0.36)).applying(toScreen)
            context.fill(nucleus, with: .color(Color(red: 0.55, green: 0.55, blue: 0.65).opacity(0.45)))

        default:
            break
        }
    }

    /// Visible meals: oil droplets in diatoms, starch grains in desmids, food
    /// vacuoles with green prey in the hunters.
    private func drawMeals(_ particle: Particle, at p: CGPoint, radius r: CGFloat, in context: GraphicsContext) {
        for k in 0..<particle.meals {
            let a = particle.phase * 3 + Double(k) * 2.4
            let d = r * (0.32 + 0.14 * CGFloat(k % 3))
            let c = CGPoint(x: p.x + cos(a) * d, y: p.y + sin(a) * d)
            switch particle.kind {
            case .diatom:
                let s = r * 0.09
                let drop = Path(ellipseIn: CGRect(x: c.x - s, y: c.y - s, width: s * 2, height: s * 2))
                context.fill(drop, with: .color(Color(red: 0.98, green: 0.82, blue: 0.30).opacity(0.85)))
                context.stroke(drop, with: .color(ink.opacity(0.5)), lineWidth: 0.5)
            case .desmid:
                let s = r * 0.07
                let grain = Path(ellipseIn: CGRect(x: c.x - s, y: c.y - s, width: s * 2, height: s * 2))
                context.fill(grain, with: .color(.white.opacity(0.85)))
                context.stroke(grain, with: .color(ink.opacity(0.5)), lineWidth: 0.5)
            default:
                let s = r * 0.13
                let vacuole = Path(ellipseIn: CGRect(x: c.x - s, y: c.y - s, width: s * 2, height: s * 2))
                context.fill(vacuole, with: .color(Color(red: 0.95, green: 0.95, blue: 0.88).opacity(0.8)))
                context.stroke(vacuole, with: .color(ink.opacity(0.5)), lineWidth: 0.5)
                context.fill(Path(ellipseIn: CGRect(x: c.x - s * 0.5, y: c.y - s * 0.4, width: s, height: s * 0.8)),
                             with: .color(Color(red: 0.35, green: 0.60, blue: 0.30).opacity(0.7)))
            }
        }
    }

    // MARK: Haeckel-style creatures

    /// Sepia engraving ink.
    private var ink: Color { Color(red: 0.24, green: 0.16, blue: 0.10) }

    private func rotated(_ path: Path, around p: CGPoint, by angle: Double) -> Path {
        path.applying(CGAffineTransform(translationX: -p.x, y: -p.y)
            .concatenating(CGAffineTransform(rotationAngle: angle))
            .concatenating(CGAffineTransform(translationX: p.x, y: p.y)))
    }

    /// Closed outline through `count` samples of a polar radius function.
    private func polarPath(at p: CGPoint, count: Int, radius: (Double) -> CGFloat) -> Path {
        Path { path in
            for k in 0...count {
                let a = Double(k) / Double(count) * 2 * .pi
                let r = radius(a)
                let q = CGPoint(x: p.x + cos(a) * r, y: p.y + sin(a) * r)
                if k == 0 { path.move(to: q) } else { path.addLine(to: q) }
            }
            path.closeSubpath()
        }
    }

    private func drawHaeckel(_ particle: Particle, at p: CGPoint, in context: GraphicsContext, time: Double) {
        // Well-fed creatures swell a little.
        let r = particle.radius * (1 + 0.03 * CGFloat(particle.meals))
        defer { drawMeals(particle, at: p, radius: r, in: context) }
        switch particle.kind {
        case .diatom:
            // Centric diatom (after Arachnoidiscus): a glass disc with radial
            // ribs, concentric rings of pores and a central rosette.
            let spin = particle.phase + time * 0.05
            let disc = Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2))
            context.fill(disc, with: .color(Color(red: 0.86, green: 0.76, blue: 0.48).opacity(0.45)))
            context.stroke(disc, with: .color(ink.opacity(0.85)), lineWidth: 1.4)
            context.stroke(Path(ellipseIn: CGRect(x: p.x - r * 0.9, y: p.y - r * 0.9, width: r * 1.8, height: r * 1.8)),
                           with: .color(ink.opacity(0.5)), lineWidth: 0.6)
            var ribs = Path()
            for k in 0..<24 {
                let a = spin + Double(k) / 24 * 2 * .pi
                ribs.move(to: CGPoint(x: p.x + cos(a) * r * 0.28, y: p.y + sin(a) * r * 0.28))
                ribs.addLine(to: CGPoint(x: p.x + cos(a) * r * 0.9, y: p.y + sin(a) * r * 0.9))
            }
            context.stroke(ribs, with: .color(ink.opacity(0.55)), lineWidth: 0.6)
            for ring in [0.45, 0.62, 0.78] {
                for k in 0..<24 {
                    let a = spin + (Double(k) + 0.5) / 24 * 2 * .pi
                    let d = r * CGFloat(ring)
                    let q = CGPoint(x: p.x + cos(a) * d, y: p.y + sin(a) * d)
                    let s = r * CGFloat(0.035 + 0.02 * ring)
                    context.fill(Path(ellipseIn: CGRect(x: q.x - s, y: q.y - s, width: s * 2, height: s * 2)), with: .color(ink.opacity(0.6)))
                }
            }
            let rosette = polarPath(at: p, count: 60) { a in r * 0.26 * CGFloat(0.75 + 0.25 * abs(cos(4 * (a - spin)))) }
            context.fill(rosette, with: .color(Color(red: 0.72, green: 0.56, blue: 0.30).opacity(0.5)))
            context.stroke(rosette, with: .color(ink.opacity(0.8)), lineWidth: 0.8)

        case .desmid:
            // Micrasterias: two mirror-image, deeply lobed halves joined at a
            // narrow waist, with a bright green chloroplast.
            let tilt = particle.phase + sin(time * 0.3 + particle.phase) * 0.15
            let outline = polarPath(at: p, count: 180) { a in
                // Five lobes per half, tiny teeth at the lobe tips, notches at the waist.
                // Broad, flat-topped lobes separated by narrow, deep incisions.
                let lobes = pow(abs(cos(5 * a)), 0.3)
                let teeth = 0.035 * abs(sin(40 * a))
                var rr = 0.45 + 0.5 * lobes + teeth
                for waist in [Double.pi / 2, 3 * Double.pi / 2] {
                    var delta = a - waist
                    while delta > .pi { delta -= 2 * .pi }
                    while delta < -.pi { delta += 2 * .pi }
                    rr *= 1 - 0.75 * exp(-delta * delta / 0.012)
                }
                return r * CGFloat(rr)
            }
            let body = rotated(outline, around: p, by: tilt)
            context.fill(body, with: .color(Color(red: 0.45, green: 0.68, blue: 0.32).opacity(0.5)))
            let inner = rotated(polarPath(at: p, count: 90) { a in
                r * 0.5 * CGFloat(0.8 + 0.2 * abs(cos(5 * a))) * CGFloat(1 - 0.7 * exp(-pow(abs(sin(a)) - 1, 2) / 0.01))
            }, around: p, by: tilt)
            context.fill(inner, with: .color(Color(red: 0.28, green: 0.55, blue: 0.22).opacity(0.45)))
            context.stroke(body, with: .color(ink.opacity(0.85)), lineWidth: 1.1)
            var isthmus = Path()
            isthmus.move(to: CGPoint(x: p.x - r * 0.95, y: p.y))
            isthmus.addLine(to: CGPoint(x: p.x + r * 0.95, y: p.y))
            context.stroke(rotated(isthmus, around: p, by: tilt + .pi / 2), with: .color(ink.opacity(0.4)), lineWidth: 0.6)

        case .heliozoan:
            // Sun animalcule: a foamy sphere with long, beaded axopods.
            let spin = particle.phase + time * 0.04
            var axopods = Path()
            for k in 0..<36 {
                let a = spin + Double(k) / 36 * 2 * .pi
                let len = r * CGFloat(2.1 + 0.25 * cellHash(Int(particle.phase * 100) + k, 5))
                axopods.move(to: CGPoint(x: p.x + cos(a) * r * 0.9, y: p.y + sin(a) * r * 0.9))
                axopods.addLine(to: CGPoint(x: p.x + cos(a) * len, y: p.y + sin(a) * len))
                // Tiny granules travelling along the arms.
                let bead = r * CGFloat(1.1 + 0.9 * ((time * 0.15 + Double(k) * 0.37).truncatingRemainder(dividingBy: 1)))
                let q = CGPoint(x: p.x + cos(a) * bead, y: p.y + sin(a) * bead)
                context.fill(Path(ellipseIn: CGRect(x: q.x - 1.1, y: q.y - 1.1, width: 2.2, height: 2.2)), with: .color(ink.opacity(0.6)))
            }
            context.stroke(axopods, with: .color(ink.opacity(0.5)), lineWidth: 0.6)
            let sphere = Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2))
            context.fill(sphere, with: .color(Color(red: 0.93, green: 0.90, blue: 0.80).opacity(0.7)))
            // Foamy, vacuolated outer layer.
            for k in 0..<18 {
                let a = spin + Double(k) / 18 * 2 * .pi
                let q = CGPoint(x: p.x + cos(a) * r * 0.74, y: p.y + sin(a) * r * 0.74)
                context.stroke(Path(ellipseIn: CGRect(x: q.x - r * 0.15, y: q.y - r * 0.15, width: r * 0.3, height: r * 0.3)),
                               with: .color(ink.opacity(0.4)), lineWidth: 0.6)
            }
            context.stroke(sphere, with: .color(ink.opacity(0.8)), lineWidth: 1)
            let nucleus = Path(ellipseIn: CGRect(x: p.x - r * 0.28, y: p.y - r * 0.28, width: r * 0.56, height: r * 0.56))
            context.fill(nucleus, with: .color(Color(red: 0.70, green: 0.62, blue: 0.50).opacity(0.6)))
            context.stroke(nucleus, with: .color(ink.opacity(0.7)), lineWidth: 0.8)

        case .testateAmoeba:
            // Arcella seen from above: an amber dome with a honeycomb of
            // hexagonal facets and a round aperture where pseudopods peek out.
            let spin = particle.phase
            let shell = Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2))
            context.fill(shell, with: .color(Color(red: 0.78, green: 0.55, blue: 0.25).opacity(0.55)))
            context.drawLayer { comb in
                comb.clip(to: shell)
                let s = r * 0.16
                var hexes = Path()
                for row in -7...7 {
                    for col in -7...7 {
                        let cx = p.x + CGFloat(col) * s * 1.73 + (row % 2 == 0 ? 0 : s * 0.87)
                        let cy = p.y + CGFloat(row) * s * 1.5
                        guard hypot(cx - p.x, cy - p.y) < r * 0.95 else { continue }
                        for k in 0...6 {
                            let a = Double(k) / 6 * 2 * .pi + .pi / 6
                            let q = CGPoint(x: cx + cos(a) * s * 0.95, y: cy + sin(a) * s * 0.95)
                            if k == 0 { hexes.move(to: q) } else { hexes.addLine(to: q) }
                        }
                    }
                }
                comb.stroke(rotated(hexes, around: p, by: spin), with: .color(ink.opacity(0.35)), lineWidth: 0.5)
            }
            context.stroke(shell, with: .color(ink.opacity(0.9)), lineWidth: 1.6)
            context.stroke(Path(ellipseIn: CGRect(x: p.x - r * 0.82, y: p.y - r * 0.82, width: r * 1.64, height: r * 1.64)),
                           with: .color(ink.opacity(0.45)), lineWidth: 0.7)
            let aperture = Path(ellipseIn: CGRect(x: p.x - r * 0.3, y: p.y - r * 0.3, width: r * 0.6, height: r * 0.6))
            context.fill(aperture, with: .color(Color(red: 0.92, green: 0.90, blue: 0.82).opacity(0.85)))
            context.stroke(aperture, with: .color(ink.opacity(0.8)), lineWidth: 1)
            var pods = Path()
            for k in 0..<3 {
                let a = spin + Double(k) * 2.1 + sin(time * 0.5 + Double(k)) * 0.4
                let len = r * CGFloat(0.12 + 0.12 * (0.5 + 0.5 * sin(time * 0.7 + Double(k) * 1.7)))
                pods.move(to: CGPoint(x: p.x + cos(a) * r * 0.05, y: p.y + sin(a) * r * 0.05))
                pods.addQuadCurve(to: CGPoint(x: p.x + cos(a) * (r * 0.18 + len), y: p.y + sin(a) * (r * 0.18 + len)),
                                  control: CGPoint(x: p.x + cos(a + 0.4) * r * 0.15, y: p.y + sin(a + 0.4) * r * 0.15))
            }
            context.stroke(pods, with: .color(Color(red: 0.55, green: 0.58, blue: 0.50).opacity(0.8)),
                           style: StrokeStyle(lineWidth: 3, lineCap: .round))

        default:
            break
        }
    }

    private func drawCell(in context: GraphicsContext, time: Double) {
        let p = screen(world.cellPosition)
        let length = MicrobeWorld.cellLength, width = MicrobeWorld.cellWidth
        let rotation = CGAffineTransform(translationX: -p.x, y: -p.y)
            .concatenating(CGAffineTransform(rotationAngle: world.heading))
            .concatenating(CGAffineTransform(translationX: p.x, y: p.y))

        // Flagellum: a travelling wave behind the rod.
        var flagellum = Path()
        let wave = time * 18
        for k in 0...20 {
            let s = CGFloat(k) * 2.2
            let point = CGPoint(x: p.x - length / 2 - s, y: p.y + sin(wave - Double(k) * 0.6) * 4 * Double(k) / 20)
            if k == 0 { flagellum.move(to: point) } else { flagellum.addLine(to: point) }
        }
        context.stroke(flagellum.applying(rotation), with: .color(.black.opacity(0.5)), lineWidth: 1.2)

        let body = Path(roundedRect: CGRect(x: p.x - length / 2, y: p.y - width / 2, width: length, height: width),
                        cornerRadius: width / 2).applying(rotation)
        let healthTint = world.health
        context.fill(body, with: .color(Color(red: 0.55 - 0.2 * healthTint, green: 0.70, blue: 0.45).opacity(0.6)))
        context.stroke(body, with: .color(.black.opacity(0.75)), lineWidth: 1.6)
        // Granules inside the cell.
        for k in 0..<3 {
            let g = Path(ellipseIn: CGRect(x: p.x - 9 + CGFloat(k) * 8, y: p.y - 2 + CGFloat(k % 2) * 2, width: 4, height: 4)).applying(rotation)
            context.fill(g, with: .color(.black.opacity(0.25)))
        }
    }
}
