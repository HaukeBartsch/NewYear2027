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

    /// Top-left of the visible window in world coordinates (camera follows the cell).
    private var origin: CGPoint {
        CGPoint(x: world.cellPosition.x - size.width / 2, y: world.cellPosition.y - size.height / 2)
    }

    private func screen(_ p: CGPoint, parallax: CGFloat = 1) -> CGPoint {
        CGPoint(x: (p.x - world.cellPosition.x) * parallax + size.width / 2,
                y: (p.y - world.cellPosition.y) * parallax + size.height / 2)
    }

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

        drawHyphae(in: context)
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
        let spacing: CGFloat = 260
        let o = CGPoint(x: world.cellPosition.x * parallax, y: world.cellPosition.y * parallax)
        let startX = Int((o.x - size.width) / spacing) - 1, endX = Int((o.x + size.width) / spacing) + 1
        let startY = Int((o.y - size.height) / spacing) - 1, endY = Int((o.y + size.height) / spacing) + 1
        for gx in startX...endX {
            for gy in startY...endY {
                let h = cellHash(gx * 977 + gy, salt)
                guard h < 0.55 else { continue }
                let wx = CGFloat(gx) * spacing + CGFloat(cellHash(gx, gy + salt)) * spacing
                let wy = CGFloat(gy) * spacing + CGFloat(cellHash(gy, gx + salt * 7)) * spacing
                let p = CGPoint(x: wx - o.x + size.width / 2, y: wy - o.y + size.height / 2)
                let r = CGFloat(40 + 60 * h) * scale
                context.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r * 0.8, width: r * 2, height: r * 1.6)), with: .color(color))
            }
        }
    }

    private func drawHyphae(in context: GraphicsContext) {
        for hypha in world.hyphae where hypha.points.count > 1 {
            var path = Path()
            path.move(to: screen(hypha.points[0]))
            for point in hypha.points.dropFirst() { path.addLine(to: screen(point)) }
            guard visible(path.boundingRect.origin, margin: path.boundingRect.width + path.boundingRect.height + 60) else { continue }
            context.stroke(path, with: .color(Color(red: 0.30, green: 0.32, blue: 0.36).opacity(0.45)),
                           style: StrokeStyle(lineWidth: 7, lineCap: .round, lineJoin: .round))
            context.stroke(path, with: .color(Color(red: 0.95, green: 0.96, blue: 0.92).opacity(0.75)),
                           style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
            // Septa: cross-walls every few segments.
            for (index, point) in hypha.points.enumerated() where index % 4 == 2 {
                let p = screen(point)
                context.fill(Path(ellipseIn: CGRect(x: p.x - 1.5, y: p.y - 1.5, width: 3, height: 3)), with: .color(.black.opacity(0.35)))
            }
        }
        if world.onHighway {
            let p = screen(world.cellPosition)
            context.stroke(Path(ellipseIn: CGRect(x: p.x - 30, y: p.y - 30, width: 60, height: 60)),
                           with: .color(.white.opacity(0.5)), style: StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
        }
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
