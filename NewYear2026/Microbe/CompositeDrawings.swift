//
//  CompositeDrawings.swift
//  NewYear2026
//
//  Draws a species described by an `Anatomy` (see Anatomy.swift) in the same
//  style as the hand-drawn organisms: a translucent, tinted body with a dark
//  outline, organelles inside, and appendages that beat, step and sweep.
//

import SwiftUI

extension Anatomy.Appendage.Kind {
    /// Drawn underneath the body, so the body covers where they attach.
    nonisolated var isUnderBody: Bool {
        switch self {
        case .leg, .antenna, .spine, .toes, .tentacle, .pseudopods, .filopodia, .lobe: true
        case .flagellum, .cilia, .cirri, .corona, .bristles: false
        }
    }
}

extension MicroscopeRenderer {
    /// The angle the drawing of `particle` is turned by: animals that roam face
    /// where they are going; everything else is turned by its phase.
    static func compositeOrientation(of particle: Particle) -> Double {
        (particle.kind.species?.movesByHeading ?? false) ? particle.heading : particle.phase
    }

    func drawComposite(_ particle: Particle, anatomy a: Anatomy, at p: CGPoint, radius r: CGFloat,
                       in context: GraphicsContext, time: Double) {
        let motion = a.motion
        let rock = motion.rocking * .pi / 180 * sin(time * 2 * .pi * motion.frequency * 0.5 + particle.phase)
        let t = CGAffineTransform(scaleX: r, y: r)
            .concatenating(localTransform(p, angle: Self.compositeOrientation(of: particle) + rock))
        let frame = BodyFrame(a, time: time, phase: particle.phase)
        let body = Path(frame.outline).applying(t)
        let tint = Color(a.tint)

        for (index, appendage) in a.appendages.enumerated() where appendage.kind.isUnderBody {
            drawAppendage(appendage, index: index, frame: frame, anatomy: a, transform: t, radius: r,
                          phase: particle.phase, time: time, in: context)
        }
        // With a cuticle, the organs sit in a coloured cavity inside a glassy skin.
        let thickness = a.cuticleThickness
        let cavity = thickness > 0 ? Path(frame.outline(inset: thickness)).applying(t) : body
        if thickness > 0 {
            context.fill(body, with: .color(Self.glassy(a.tint).opacity(0.6)))
            context.fill(cavity, with: .color(tint.opacity(a.fillOpacity)))
        } else {
            context.fill(body, with: .color(tint.opacity(a.fillOpacity)))
        }
        if let texture = a.texture {
            var inside = context
            inside.clip(to: body)
            drawTexture(texture, frame: frame, anatomy: a, transform: t, phase: particle.phase, time: time, in: inside)
        }
        // Organelles stay inside the body (or its cavity), however it bends and squeezes.
        var inside = context
        inside.clip(to: cavity)
        if thickness > 0 {
            // A darker rim inside the cavity wall gives the body depth.
            inside.stroke(cavity, with: .color(ink.opacity(0.18)), lineWidth: max(2, thickness * r * 1.2))
        }
        for organelle in a.organelles {
            drawOrganelle(organelle, frame: frame, transform: t, radius: r, particle: particle, time: time, in: inside)
        }
        if thickness > 0 {
            context.stroke(cavity, with: .color(ink.opacity(0.3)), lineWidth: 0.6)
        }
        context.stroke(body, with: .color(ink.opacity(0.8)), lineWidth: 1.1 * a.outlineWeight)
        for (index, appendage) in a.appendages.enumerated() where !appendage.kind.isUnderBody {
            drawAppendage(appendage, index: index, frame: frame, anatomy: a, transform: t, radius: r,
                          phase: particle.phase, time: time, in: context)
        }
    }

    /// The pale, glassy colour of cuticle (and of lobe legs) over a body of colour `tint`.
    static func glassy(_ tint: RGB) -> Color {
        Color(red: 0.95 - 0.15 * (1 - tint.r), green: 0.94 - 0.15 * (1 - tint.g), blue: 0.86 - 0.15 * (1 - tint.b))
    }

    /// Hooked claws at the tip of a leg, pointing along `direction`, curling to `side`.
    private func drawClaws(_ count: Int, at tip: CGPoint, direction d: CGVector, length: CGFloat, side: Double,
                           transform t: CGAffineTransform, in context: GraphicsContext) {
        guard count > 0 else { return }
        func turned(_ v: CGVector, _ angle: Double) -> CGVector {
            CGVector(dx: v.dx * cos(angle) - v.dy * sin(angle), dy: v.dx * sin(angle) + v.dy * cos(angle))
        }
        var hooks = Path()
        for j in 0..<count {
            let spread = (Double(j) - Double(count - 1) / 2) * 0.5
            let out = turned(d, spread)
            // Alternate long and short branches, like a water bear's double claws.
            let l = length * (j % 2 == 0 ? 1 : 0.65)
            let end = CGPoint(x: tip.x + out.dx * l, y: tip.y + out.dy * l)
            let bend = turned(out, 1.1 * (side >= 0 ? 1 : -1))
            hooks.move(to: tip)
            hooks.addQuadCurve(to: CGPoint(x: end.x + bend.dx * l * 0.35, y: end.y + bend.dy * l * 0.35),
                               control: end)
        }
        context.stroke(hooks.applying(t), with: .color(ink.opacity(0.8)),
                       style: StrokeStyle(lineWidth: 0.9, lineCap: .round))
    }

    // MARK: Texture

    private func drawTexture(_ texture: Anatomy.Texture, frame: BodyFrame, anatomy a: Anatomy, transform t: CGAffineTransform,
                             phase: Double, time: Double, in context: GraphicsContext) {
        let count = max(1, texture.count)
        let accent = Color(a.accent ?? a.tint)
        switch texture.kind {
        case .striae, .plates:
            var lines = Path()
            for k in 0..<count {
                let u = -1 + 2 * (Double(k) + 0.5) / Double(count)
                lines.move(to: frame.point(at: u, across: -1.2))
                lines.addLine(to: frame.point(at: u, across: 1.2))
            }
            if texture.kind == .plates {
                // Columns of plates, like the armour of Coleps.
                for v in stride(from: -0.75, through: 0.75, by: 0.5) {
                    for k in 0...24 {
                        let q = frame.point(at: -1 + 2 * Double(k) / 24, across: v)
                        if k == 0 { lines.move(to: q) } else { lines.addLine(to: q) }
                    }
                }
            }
            context.stroke(lines.applying(t), with: .color(ink.opacity(texture.kind == .plates ? 0.4 : 0.25)), lineWidth: 0.5)
        case .ribs:
            // Lines running along (or spiralling round) the body; only the near side shows.
            var lines = Path()
            for k in 0..<count {
                let start = Double(k) / Double(count) * 2 * .pi
                var drawing = false
                for step in 0...40 {
                    let u = -1 + 2 * Double(step) / 40
                    let angle = start + texture.twist * .pi * (u + 1)
                    guard sin(angle) > 0 else {
                        drawing = false
                        continue
                    }
                    let q = frame.point(at: u, across: cos(angle))
                    if drawing { lines.addLine(to: q) } else { lines.move(to: q) }
                    drawing = true
                }
            }
            if let band = a.accent {
                // With an accent colour the ribs are bands of pigment, like
                // Spirogyra's spiral ribbon chloroplasts.
                let width = 0.18 * frame.width(at: 0) * t.a.magnitude(with: t.b)
                context.stroke(lines.applying(t), with: .color(Color(band).opacity(0.75)),
                               style: StrokeStyle(lineWidth: max(1.5, width), lineCap: .round))
                context.stroke(lines.applying(t), with: .color(ink.opacity(0.3)), lineWidth: 0.5)
            } else {
                context.stroke(lines.applying(t), with: .color(ink.opacity(0.28)), lineWidth: 0.5)
            }
        case .grains, .dots:
            let seed = Int(phase * 1000)
            for k in 0..<count {
                let u = -0.95 + 1.9 * cellHash(seed + k, 11)
                let v = -0.9 + 1.8 * cellHash(seed + k, 23)
                let c = frame.point(at: u, across: v).applying(t)
                let s = (texture.kind == .grains ? 0.06 + 0.05 * cellHash(seed + k, 37) : 0.035) * t.a.magnitude(with: t.b)
                let dot = Path(ellipseIn: CGRect(x: c.x - s, y: c.y - s * 0.8, width: s * 2, height: s * 1.6))
                context.fill(dot, with: .color(accent.opacity(texture.kind == .grains ? 0.45 : 0.7)))
                context.stroke(dot, with: .color(ink.opacity(0.35)), lineWidth: 0.5)
            }
        case .radial:
            // Drawn round the pattern's centre in body units; the body clips it.
            let c = frame.point(at: texture.at, across: 0)
            let r = frame.width(at: texture.at) * CGFloat(texture.size)
            var rays = Path(), rings = Path()
            for k in 0..<count {
                let a = Double(k) / Double(count) * 2 * .pi + phase
                // Rays start at the central area; every other one stops short, as in Cyclotella.
                let inner = r * (k % 2 == 0 ? 0.28 : 0.5)
                rays.move(to: CGPoint(x: c.x + cos(a) * inner, y: c.y + sin(a) * inner))
                rays.addLine(to: CGPoint(x: c.x + cos(a) * r * 1.05, y: c.y + sin(a) * r * 1.05))
            }
            for f: CGFloat in [0.26, 0.86] {
                rings.addEllipse(in: CGRect(x: c.x - r * f, y: c.y - r * f, width: 2 * r * f, height: 2 * r * f))
            }
            context.stroke(rays.applying(t), with: .color(ink.opacity(0.3)), lineWidth: 0.5)
            context.stroke(rings.applying(t), with: .color(ink.opacity(0.35)), lineWidth: 0.7)
            // A few pores (fultoportulae) in the central area.
            var pores = Path()
            for k in 0..<5 {
                let a = Double(k) * 2.4 + phase
                let p = CGPoint(x: c.x + cos(a) * r * 0.13, y: c.y + sin(a) * r * 0.13).applying(t)
                pores.addEllipse(in: CGRect(x: p.x - 0.8, y: p.y - 0.8, width: 1.6, height: 1.6))
            }
            context.fill(pores, with: .color(ink.opacity(0.4)))
        case .spiral:
            // A logarithmic coil: the suture winds out `twist` whorls to the rim,
            // and chamber walls run from each point of it to the whorl outside.
            let c = frame.point(at: texture.at, across: 0)
            let r = frame.width(at: texture.at) * CGFloat(texture.size)
            let whorls = max(0.5, texture.twist == 0 ? 2.5 : texture.twist)
            let total = whorls * 2 * .pi
            let growth = log(12.0) / total
            func radius(_ theta: Double) -> CGFloat { r * CGFloat(exp(growth * (theta - total))) }
            func point(_ theta: Double, _ rr: CGFloat) -> CGPoint {
                CGPoint(x: c.x + cos(theta) * rr, y: c.y + sin(theta) * rr)
            }
            var suture = Path()
            for k in 0...120 {
                let theta = total * Double(k) / 120
                let q = point(theta, radius(theta))
                if k == 0 { suture.move(to: q) } else { suture.addLine(to: q) }
            }
            var walls = Path()
            if texture.count > 1 {
                // Septa spaced evenly in angle along the last whorls, curving slightly backwards.
                for k in 1..<count {
                    let theta = total * Double(k) / Double(count)
                    guard theta > 2 * .pi * 0.5 else { continue }
                    let a = point(theta, radius(theta)), b = point(theta + 2 * .pi, radius(theta + 2 * .pi) * 0.98)
                    let mid = point(theta + 0.25, (radius(theta) + radius(theta + 2 * .pi)) / 2)
                    walls.move(to: a)
                    walls.addQuadCurve(to: b, control: mid)
                }
            }
            context.stroke(suture.applying(t), with: .color(ink.opacity(0.5)), lineWidth: 0.9)
            context.stroke(walls.applying(t), with: .color(ink.opacity(0.3)), lineWidth: 0.6)
        }
    }

    // MARK: Organelles

    /// Where the `k`-th of an organelle's copies sits, in body units: streaming
    /// round a loop if it drifts, otherwise spread out along the body.
    private func organellePosition(_ o: Anatomy.Organelle, _ k: Int, of count: Int, frame: BodyFrame,
                                   phase: Double, time: Double) -> (u: Double, v: Double) {
        if count > 12 {
            // Many small bodies (symbiotic algae, granules) fill the cell rather
            // than lining up; with drift they wobble slowly where they are.
            let a = 2 * .pi * cellHash(k, 53) + phase
            let wobble = o.drift * 0.06
            return (o.at + max(o.span, 0.2) * (2 * cellHash(k, 41) - 1) + wobble * cos(o.drift * time + a),
                    o.offset + 0.65 * (2 * cellHash(k, 47) - 1) + wobble * sin(o.drift * time * 1.3 + a))
        }
        if o.drift > 0 {
            let s = (Double(k) / Double(count) + o.drift * time / 10 + phase / (2 * .pi)).truncatingRemainder(dividingBy: 1)
            return (o.at + max(o.span, 0.2) * cos(2 * .pi * s), o.offset + 0.55 * sin(2 * .pi * s))
        }
        guard count > 1 else { return (o.at, o.offset) }
        let u = o.at - o.span + 2 * o.span * Double(k) / Double(count - 1)
        // Zigzag across the body when many are spread out; two or three stay in line.
        let v = o.offset + (o.span > 0 && count >= 4 ? (k % 2 == 0 ? 0.3 : -0.3) : 0)
        return (u, v)
    }

    private func drawOrganelle(_ o: Anatomy.Organelle, frame: BodyFrame, transform t: CGAffineTransform, radius r: CGFloat,
                               particle: Particle, time: Double, in context: GraphicsContext) {
        let size = CGFloat(o.size) * r
        let phase = particle.phase
        func at(_ u: Double, _ v: Double) -> CGPoint { frame.point(at: u, across: v).applying(t) }
        /// Direction of the body's axis on screen at `u`.
        func axisAngle(_ u: Double) -> Double {
            let a = frame.centre(at: u - 0.02).applying(t), b = frame.centre(at: u + 0.02).applying(t)
            return atan2(b.y - a.y, b.x - a.x)
        }
        func ellipse(_ c: CGPoint, _ rx: CGFloat, _ ry: CGFloat, angle: Double) -> Path {
            Path(ellipseIn: CGRect(x: -rx, y: -ry, width: rx * 2, height: ry * 2)).applying(localTransform(c, angle: angle))
        }

        switch o.kind {
        case .nucleus:
            for k in 0..<o.count {
                let (u, v) = organellePosition(o, k, of: o.count, frame: frame, phase: phase, time: time)
                drawNucleus(at: at(u, v), radius: size, in: context)
            }
        case .macronucleus:
            let c = at(o.at, o.offset)
            let shape = ellipse(c, size * 1.3, size * 0.6, angle: axisAngle(o.at))
            context.fill(shape, with: .color((o.color.map(Color.init) ?? Color(red: 0.62, green: 0.56, blue: 0.80)).opacity(0.6)))
            context.stroke(shape, with: .color(ink.opacity(0.6)), lineWidth: 0.7)
        case .beadedMacronucleus:
            let n = max(2, o.count)
            let points = (0..<n).map { k in at(o.at - o.span + 2 * o.span * Double(k) / Double(n - 1), o.offset) }
            var strand = Path()
            strand.addLines(points)
            context.stroke(strand, with: .color(ink.opacity(0.4)), lineWidth: 0.6)
            for q in points {
                let bead = Path(ellipseIn: CGRect(x: q.x - size, y: q.y - size, width: size * 2, height: size * 2))
                context.fill(bead, with: .color((o.color.map(Color.init) ?? Color(red: 0.62, green: 0.56, blue: 0.80)).opacity(0.65)))
                context.stroke(bead, with: .color(ink.opacity(0.55)), lineWidth: 0.6)
            }
        case .contractileVacuole:
            for k in 0..<o.count {
                let (u, v) = organellePosition(o, k, of: o.count, frame: frame, phase: phase, time: time)
                drawContractileVacuole(at: at(u, v), radius: size, phase: phase + Double(k) * 0.5, time: time,
                                       canals: o.size >= 0.08, in: context)
            }
        case .foodVacuoles:
            // The resting set, plus one for every recent meal.
            let n = o.count + particle.meals
            for k in 0..<n {
                let (u, v) = organellePosition(o, k, of: n, frame: frame, phase: phase, time: time)
                let c = at(u, v)
                let fresh = k >= o.count
                let vacuole = Path(ellipseIn: CGRect(x: c.x - size, y: c.y - size, width: size * 2, height: size * 2))
                context.fill(vacuole, with: .color(Color(red: 0.95, green: 0.95, blue: 0.88).opacity(0.75)))
                context.stroke(vacuole, with: .color(ink.opacity(0.45)), lineWidth: 0.6)
                context.fill(Path(ellipseIn: CGRect(x: c.x - size * 0.5, y: c.y - size * 0.5, width: size, height: size)),
                             with: .color((fresh ? Color(red: 0.35, green: 0.55, blue: 0.35) : Color(red: 0.62, green: 0.45, blue: 0.28)).opacity(0.8)))
            }
        case .chloroplasts:
            let green = o.color.map(Color.init) ?? Color(red: 0.30, green: 0.62, blue: 0.25)
            for k in 0..<o.count {
                let (u, v) = organellePosition(o, k, of: o.count, frame: frame, phase: phase, time: time)
                let disc = ellipse(at(u, v), size, size * 0.62, angle: axisAngle(u) + cellHash(k, 41) * 1.2)
                context.fill(disc, with: .color(green.opacity(0.65)))
                context.stroke(disc, with: .color(Color(red: 0.15, green: 0.40, blue: 0.12).opacity(0.5)), lineWidth: 0.5)
            }
        case .ribbonChloroplast:
            var band = Path()
            for k in 0...30 {
                let q = at(o.at - o.span + 2 * o.span * Double(k) / 30, o.offset)
                if k == 0 { band.move(to: q) } else { band.addLine(to: q) }
            }
            let green = o.color.map(Color.init) ?? Color(red: 0.30, green: 0.62, blue: 0.25)
            context.stroke(band, with: .color(green.opacity(0.55)), style: StrokeStyle(lineWidth: size * 2, lineCap: .round))
            context.stroke(band, with: .color(Color(red: 0.15, green: 0.40, blue: 0.12).opacity(0.4)), lineWidth: 0.6)
        case .pyrenoids:
            for k in 0..<o.count {
                let (u, v) = organellePosition(o, k, of: o.count, frame: frame, phase: phase, time: time)
                let c = at(u, v)
                let disc = Path(ellipseIn: CGRect(x: c.x - size, y: c.y - size, width: size * 2, height: size * 2))
                context.fill(disc, with: .color(Color(red: 0.85, green: 0.92, blue: 0.75).opacity(0.85)))
                context.stroke(disc, with: .color(ink.opacity(0.35)), lineWidth: 0.5)
            }
        case .eyespot:
            let c = at(o.at, o.offset)
            let s = max(1.3, size)
            context.fill(Path(ellipseIn: CGRect(x: c.x - s, y: c.y - s, width: s * 2, height: s * 2)),
                         with: .color((o.color.map(Color.init) ?? .red).opacity(0.85)))
        case .mitochondria:
            for k in 0..<o.count {
                let (u, v) = organellePosition(o, k, of: o.count, frame: frame, phase: phase, time: time)
                drawMitochondrion(at: at(u, v), length: size, angle: axisAngle(u),
                                  activity: particle.meals > 0 ? 0.5 + 0.5 * sin(time * 3 + Double(k)) : 0, time: time, in: context)
            }
        case .granules:
            var dots = Path()
            let s = max(0.7, size)
            for k in 0..<o.count {
                let (u, v) = organellePosition(o, k, of: o.count, frame: frame, phase: phase, time: time)
                let c = at(u, v)
                dots.addEllipse(in: CGRect(x: c.x - s, y: c.y - s, width: s * 2, height: s * 2))
            }
            context.fill(dots, with: .color((o.color.map(Color.init) ?? ink).opacity(0.5)))
        case .crystals:
            // A clear vacuole near each end with tiny crystals jiggling inside.
            for k in 0..<max(1, o.count) {
                let u = o.count > 1 ? (k % 2 == 0 ? o.at : -o.at) : o.at
                let c = at(u, o.offset)
                context.fill(Path(ellipseIn: CGRect(x: c.x - size, y: c.y - size, width: size * 2, height: size * 2)),
                             with: .color(.white.opacity(0.55)))
                context.stroke(Path(ellipseIn: CGRect(x: c.x - size, y: c.y - size, width: size * 2, height: size * 2)),
                               with: .color(ink.opacity(0.3)), lineWidth: 0.5)
                var crystals = Path()
                for j in 0..<6 {
                    let jx = CGFloat(sin(time * 9 + Double(j) * 2.3 + phase)) * size * 0.45
                    let jy = CGFloat(cos(time * 7.3 + Double(j) * 1.7 + phase)) * size * 0.45
                    crystals.addEllipse(in: CGRect(x: c.x + jx - 0.8, y: c.y + jy - 0.8, width: 1.6, height: 1.6))
                }
                context.fill(crystals, with: .color(ink.opacity(0.7)))
            }
        case .gut:
            // Peristalsis: a constriction runs from the mouth towards the hind end.
            let color = (o.color.map(Color.init) ?? Color(red: 0.55, green: 0.45, blue: 0.30))
                .opacity(0.32 + 0.07 * Double(min(particle.meals, 6)))
            let n = 16
            for k in 0..<n {
                let u0 = o.at + o.span - 2 * o.span * Double(k) / Double(n)
                let u1 = o.at + o.span - 2 * o.span * Double(k + 1) / Double(n)
                var piece = Path()
                piece.move(to: at(u0, o.offset))
                piece.addLine(to: at(u1, o.offset))
                let squeeze = 0.8 + 0.3 * sin(Double(k) * 0.9 - time * 3)
                context.stroke(piece, with: .color(color), style: StrokeStyle(lineWidth: size * 2 * CGFloat(squeeze), lineCap: .round))
            }
        case .mastax:
            // Grinding jaws in a muscular bulb, opening and closing as it chews.
            let c = at(o.at, o.offset)
            let angle = axisAngle(o.at)
            let bulb = ellipse(c, size, size * 0.8, angle: angle)
            context.fill(bulb, with: .color(Color(red: 0.88, green: 0.84, blue: 0.74).opacity(0.8)))
            context.stroke(bulb, with: .color(ink.opacity(0.5)), lineWidth: 0.6)
            let open = 0.25 + 0.3 * max(0, sin(time * 6 + phase))
            var jaws = Path()
            for side in [-1.0, 1.0] {
                let a = angle + .pi + side * open
                jaws.move(to: CGPoint(x: c.x - cos(angle) * size * 0.5, y: c.y - sin(angle) * size * 0.5))
                jaws.addLine(to: CGPoint(x: c.x + cos(a) * -size * 0.6, y: c.y + sin(a) * -size * 0.6))
            }
            context.stroke(jaws, with: .color(ink.opacity(0.75)), style: StrokeStyle(lineWidth: 1.2, lineCap: .round))
        case .eyes:
            let sides: [Double] = o.offset == 0 ? [0] : [-o.offset, o.offset]
            for v in sides {
                let c = at(o.at, v)
                let s = max(1.2, size)
                context.fill(Path(ellipseIn: CGRect(x: c.x - s, y: c.y - s, width: s * 2, height: s * 2)),
                             with: .color((o.color.map(Color.init) ?? ink).opacity(0.85)))
            }
        case .eggs:
            for k in 0..<o.count {
                let (u, v) = organellePosition(o, k, of: o.count, frame: frame, phase: phase, time: time)
                let egg = ellipse(at(u, v), size * 1.25, size, angle: axisAngle(u))
                context.fill(egg, with: .color(Color(red: 0.93, green: 0.90, blue: 0.78).opacity(0.8)))
                context.stroke(egg, with: .color(ink.opacity(0.5)), lineWidth: 0.7)
            }
        case .oil:
            let amber = o.color.map(Color.init) ?? Color(red: 0.95, green: 0.75, blue: 0.30)
            for k in 0..<o.count {
                let (u, v) = organellePosition(o, k, of: o.count, frame: frame, phase: phase, time: time)
                let c = at(u, v)
                let s = size * CGFloat(0.7 + 0.5 * cellHash(k, 53))
                context.fill(Path(ellipseIn: CGRect(x: c.x - s, y: c.y - s, width: s * 2, height: s * 2)), with: .color(amber.opacity(0.7)))
                context.fill(Path(ellipseIn: CGRect(x: c.x - s * 0.5, y: c.y - s * 0.6, width: s * 0.5, height: s * 0.5)),
                             with: .color(.white.opacity(0.6)))
            }
        case .colonies:
            // Daughter colonies: small green balls of cells, slowly turning.
            let green = o.color.map(Color.init) ?? Color(red: 0.30, green: 0.62, blue: 0.25)
            for k in 0..<o.count {
                let (u, v) = organellePosition(o, k, of: o.count, frame: frame, phase: phase, time: time)
                let c = at(u, v)
                let ball = Path(ellipseIn: CGRect(x: c.x - size, y: c.y - size, width: size * 2, height: size * 2))
                context.fill(ball, with: .color(green.opacity(0.35)))
                context.stroke(ball, with: .color(ink.opacity(0.5)), lineWidth: 0.6)
                var cells = Path()
                let spin = time * 0.4 + Double(k)
                for j in 0..<10 {
                    let a = spin + Double(j) / 10 * 2 * .pi
                    let q = CGPoint(x: c.x + cos(a) * size * 0.7, y: c.y + sin(a) * size * 0.7)
                    cells.addEllipse(in: CGRect(x: q.x - size * 0.12, y: q.y - size * 0.12, width: size * 0.24, height: size * 0.24))
                }
                context.fill(cells, with: .color(green.opacity(0.85)))
            }
        case .storageCells:
            // Bubbly cells crowding the body cavity, jostled as the body moves.
            let color = o.color.map(Color.init) ?? Color(red: 0.86, green: 0.66, blue: 0.36)
            let span = max(o.span, 0.2)
            var cells = Path(), highlights = Path()
            for k in 0..<o.count {
                let u = o.at + span * (2 * cellHash(k, 61) - 1) + 0.015 * sin(time * 0.8 + Double(k))
                let v = o.offset + 0.8 * (2 * cellHash(k, 67) - 1) + 0.03 * cos(time * 0.6 + Double(k) * 1.7)
                let c = at(u, v)
                let s = size * CGFloat(0.7 + 0.6 * cellHash(k, 71))
                cells.addEllipse(in: CGRect(x: c.x - s, y: c.y - s, width: s * 2, height: s * 2))
                highlights.addEllipse(in: CGRect(x: c.x - s * 0.55, y: c.y - s * 0.6, width: s * 0.45, height: s * 0.45))
            }
            context.fill(cells, with: .color(color.opacity(0.4)))
            context.stroke(cells, with: .color(ink.opacity(0.28)), lineWidth: 0.5)
            context.fill(highlights, with: .color(.white.opacity(0.45)))
        }
    }

    // MARK: Appendages

    /// Where each copy of an appendage attaches, in body units, and the unit
    /// direction it points (before beating).
    private func appendageBases(_ app: Anatomy.Appendage, frame: BodyFrame,
                                anatomy: Anatomy) -> [(point: CGPoint, direction: CGVector, side: Double, k: Int)] {
        let tilt = app.angle * .pi / 180
        func rotate(_ v: CGVector, _ a: Double) -> CGVector {
            CGVector(dx: v.dx * cos(a) - v.dy * sin(a), dy: v.dx * sin(a) + v.dy * cos(a))
        }
        if app.side == .axial {
            let head = app.at >= 0
            let end = frame.endCircle(head: head, anatomy: anatomy)
            let tangent = frame.tangent(at: end.u), n = frame.normal(at: end.u)
            let out = head ? tangent : CGVector(dx: -tangent.dx, dy: -tangent.dy)
            return (0..<app.count).map { k in
                // Several at one end sit round the rounded end (an ellipse when the
                // end is flattened), up to 60° either side of the tip, and are
                // splayed apart by `angle`.
                let spread = app.count > 1 ? -1 + 2 * Double(k) / Double(app.count - 1) : 0
                // Toes sit close together on the foot; other parts fan out round the end.
                let around = spread * (app.kind == .toes ? .pi / 12 : .pi / 3)
                let along = CGFloat(cos(around)) * end.along * 0.97, across = CGFloat(sin(around)) * end.across * 0.97
                let base = CGPoint(x: end.centre.x + out.dx * along + n.dx * across, y: end.centre.y + out.dy * along + n.dy * across)
                return (base, rotate(out, tilt * spread * (head ? 1 : -1)), spread, k)
            }
        }
        let sides: [Double] = switch app.side {
        case .left: [-1]
        case .right: [1]
        default: [-1, 1]
        }
        var bases: [(CGPoint, CGVector, Double, Int)] = []
        for side in sides {
            for k in 0..<app.count {
                let u = app.count > 1 ? app.at - app.span + 2 * app.span * Double(k) / Double(app.count - 1) : app.at
                let n = frame.normal(at: u), tangent = frame.tangent(at: u)
                let out = CGVector(dx: n.dx * CGFloat(side), dy: n.dy * CGFloat(side))
                // Stand out square to the outline, not to the axis: where the body
                // narrows towards an end, hairs lean that way (on a ball they radiate).
                let h = 0.02, a = frame.centre(at: u - h), b = frame.centre(at: u + h)
                let slope = Double(frame.width(at: u + h) - frame.width(at: u - h)) / max(Double(hypot(b.x - a.x, b.y - a.y)), 1e-6)
                // Positive tilt leans towards the head on both sides.
                let lean = tilt - atan(slope)
                let direction = CGVector(dx: out.dx * cos(lean) + tangent.dx * sin(lean), dy: out.dy * cos(lean) + tangent.dy * sin(lean))
                bases.append((frame.point(at: u, across: side * 0.97), direction, side, k))
            }
        }
        return bases
    }

    private func drawAppendage(_ app: Anatomy.Appendage, index: Int, frame: BodyFrame, anatomy a: Anatomy,
                               transform t: CGAffineTransform, radius r: CGFloat, phase: Double, time: Double,
                               in context: GraphicsContext) {
        let length = CGFloat(app.length) * (1 - frame.contraction * 0.6)
        let sweep = app.sweep * .pi / 180
        let omega = 2 * .pi * app.beat
        let tint = Color(a.tint)
        func turned(_ v: CGVector, _ angle: Double) -> CGVector {
            CGVector(dx: v.dx * cos(angle) - v.dy * sin(angle), dy: v.dx * sin(angle) + v.dy * cos(angle))
        }
        func step(_ q: CGPoint, _ v: CGVector, _ d: CGFloat) -> CGPoint { CGPoint(x: q.x + v.dx * d, y: q.y + v.dy * d) }
        let seed = Double(index) * 1.7 + phase

        switch app.kind {
        case .flagellum:
            var whips = Path()
            for base in appendageBases(app, frame: frame, anatomy: a) {
                let d = base.direction, n = CGVector(dx: -d.dy, dy: d.dx)
                for j in 0...20 {
                    let s = CGFloat(j) / 20
                    let wave = CGFloat(sin(2 * .pi * 1.5 * Double(s) - omega * time + seed + Double(base.k))) * length * 0.12 * s
                    let q = CGPoint(x: base.point.x + d.dx * length * s + n.dx * wave, y: base.point.y + d.dy * length * s + n.dy * wave)
                    if j == 0 { whips.move(to: q) } else { whips.addLine(to: q) }
                }
            }
            context.stroke(whips.applying(t), with: .color(ink.opacity(0.55)), lineWidth: app.width)

        case .cilia, .bristles:
            var hairs = Path()
            for base in appendageBases(app, frame: frame, anatomy: a) {
                // Cilia beat in a metachronal wave; bristles only quiver.
                let angle = app.kind == .cilia
                    ? sweep * sin(omega * time - Double(base.k) * 0.7 + seed) * base.side
                    : sweep * 0.2 * sin(time * 1.3 + Double(base.k) + seed) * base.side
                hairs.move(to: base.point)
                hairs.addLine(to: step(base.point, turned(base.direction, angle), length))
            }
            context.stroke(hairs.applying(t), with: .color(ink.opacity(app.kind == .cilia ? 0.45 : 0.5)), lineWidth: app.width)

        case .cirri:
            for base in appendageBases(app, frame: frame, anatomy: a) {
                // Stepping: each cirrus swings with its own timing.
                let angle = sweep * sin(omega * time + Double(base.k) * 1.3 + seed) * base.side
                var cirrus = Path()
                cirrus.move(to: base.point)
                cirrus.addLine(to: step(base.point, turned(base.direction, angle), length))
                context.stroke(cirrus.applying(t), with: .color(ink.opacity(0.55)),
                               style: StrokeStyle(lineWidth: app.width * 2, lineCap: .round))
            }

        case .spine, .toes:
            for base in appendageBases(app, frame: frame, anatomy: a) {
                let angle = sweep * 0.25 * sin(time * 0.9 + Double(base.k) + seed)
                let d = turned(base.direction, angle), n = CGVector(dx: -d.dy, dy: d.dx)
                // Long toes (Lecane) stay slender rather than widening into wedges.
                let half = max(0.015, app.kind == .toes ? min(length * 0.14, 0.04 * CGFloat(app.width)) : length * 0.07)
                let tip = step(base.point, d, length)
                let cone = Path { path in
                    path.move(to: step(base.point, n, half))
                    path.addLine(to: tip)
                    path.addLine(to: step(base.point, n, -half))
                    path.closeSubpath()
                }.applying(t)
                context.fill(cone, with: .color(app.kind == .toes ? tint.opacity(a.fillOpacity) : ink.opacity(0.55)))
                context.stroke(cone, with: .color(ink.opacity(0.7)), lineWidth: 0.7)
            }

        case .leg, .antenna:
            let joints = max(1, app.joints)
            let segment = length / CGFloat(joints)
            for base in appendageBases(app, frame: frame, anatomy: a) {
                // Legs step in alternation (neighbours and opposite sides out of
                // step); antennae sweep slowly. Each joint bends a little further
                // back (legs) or forward (antennae).
                let swing = app.kind == .leg
                    ? sweep * sin(omega * time + Double(base.k) * .pi * 0.8 + (base.side > 0 ? .pi : 0) + seed)
                    : sweep * sin(omega * time * 0.5 + seed + Double(base.k))
                let bendPerJoint = (app.kind == .leg ? 0.45 : -0.25) * base.side
                var direction = turned(base.direction, swing * base.side)
                var points = [base.point]
                for _ in 0..<joints {
                    points.append(step(points[points.count - 1], direction, segment))
                    direction = turned(direction, bendPerJoint)
                }
                var limb = Path()
                limb.addLines(points)
                let screen = limb.applying(t)
                context.stroke(screen, with: .color(ink.opacity(0.7)), style: StrokeStyle(lineWidth: app.width * 2 + 1, lineCap: .round, lineJoin: .round))
                context.stroke(screen, with: .color(tint.opacity(0.9)), style: StrokeStyle(lineWidth: app.width * 2 - 0.4, lineCap: .round, lineJoin: .round))
                var knuckles = Path()
                for q in points.dropFirst().dropLast() {
                    let s = q.applying(t)
                    knuckles.addEllipse(in: CGRect(x: s.x - 0.8, y: s.y - 0.8, width: 1.6, height: 1.6))
                }
                context.fill(knuckles, with: .color(ink.opacity(0.6)))
                if app.claws > 0, points.count >= 2 {
                    let p = points[points.count - 2], q = points[points.count - 1]
                    let len = max(hypot(q.x - p.x, q.y - p.y), 0.0001)
                    drawClaws(app.claws, at: q, direction: CGVector(dx: (q.x - p.x) / len, dy: (q.y - p.y) / len),
                              length: max(segment * 0.6, 0.05), side: -base.side, transform: t, in: context)
                }
            }

        case .lobe:
            // Stubby legs that step in a slow wave from the rear forwards; each
            // bulges a little as it swings forward.
            for base in appendageBases(app, frame: frame, anatomy: a) {
                let cycle = omega * time - Double(base.k) * 1.2 + (base.side > 0 ? .pi : 0) + seed
                let swing = sweep * sin(cycle)
                let lift = CGFloat(max(0, cos(cycle)))
                let d = turned(base.direction, swing * base.side), n = CGVector(dx: -d.dy, dy: d.dx)
                let reach = length * (1 + 0.1 * lift)
                let root = length * 0.3 * CGFloat(app.width / 0.7) * (1 + 0.15 * lift)
                let tip = root * 0.5
                let end = step(base.point, d, reach)
                let lobe = Path { path in
                    path.move(to: step(base.point, n, root))
                    path.addQuadCurve(to: step(end, n, tip), control: step(step(base.point, d, reach * 0.5), n, root * 1.1))
                    path.addQuadCurve(to: step(end, n, -tip), control: step(end, d, tip * 1.6))
                    path.addQuadCurve(to: step(base.point, n, -root), control: step(step(base.point, d, reach * 0.5), n, -root * 1.1))
                    path.closeSubpath()
                }.applying(t)
                context.fill(lobe, with: .color(Self.glassy(a.tint).opacity(0.85)))
                context.fill(lobe, with: .color(tint.opacity(a.fillOpacity * 0.35)))
                context.stroke(lobe, with: .color(ink.opacity(0.7)), lineWidth: 0.9)
                drawClaws(app.claws, at: step(end, d, tip * 0.8), direction: d, length: length * 0.6,
                          side: -base.side, transform: t, in: context)
            }

        case .corona:
            // Two discs fringed with cilia; a wave running round the fringe makes
            // them look like turning wheels. Pulled in while the body contracts.
            let open = max(0, 1 - frame.contraction * 2)
            guard open > 0.05 else { return }
            // The discs sit side by side on the rounded head end.
            let end = frame.endCircle(head: true, anatomy: a)
            let tangent = frame.tangent(at: end.u), n = frame.normal(at: end.u)
            let head = CGPoint(x: end.centre.x + tangent.dx * end.along, y: end.centre.y + tangent.dy * end.along)
            let w = end.across
            let discRadius = CGFloat(app.length) * 0.5 * open
            for side in [-1.0, 1.0] {
                let c = CGPoint(x: head.x + tangent.dx * discRadius * 0.3 + n.dx * w * 0.55 * CGFloat(side),
                                y: head.y + tangent.dy * discRadius * 0.3 + n.dy * w * 0.55 * CGFloat(side))
                let disc = Path(ellipseIn: CGRect(x: c.x - discRadius, y: c.y - discRadius, width: discRadius * 2, height: discRadius * 2)).applying(t)
                context.fill(disc, with: .color(tint.opacity(a.fillOpacity * 0.8)))
                context.stroke(disc, with: .color(ink.opacity(0.6)), lineWidth: 0.7)
                var cilia = Path()
                let count = max(8, app.count)
                for k in 0..<count {
                    let a = Double(k) / Double(count) * 2 * .pi
                    // Only the outward-facing fringe carries cilia.
                    let out = CGVector(dx: cos(a), dy: sin(a))
                    guard out.dx * tangent.dx + out.dy * tangent.dy > -0.2 else { continue }
                    let wave = 0.6 + 0.4 * sin(a * 3 - omega * time * side + seed)
                    let from = CGPoint(x: c.x + out.dx * discRadius, y: c.y + out.dy * discRadius)
                    cilia.move(to: from)
                    cilia.addLine(to: step(from, out, discRadius * 0.45 * CGFloat(wave)))
                }
                context.stroke(cilia.applying(t), with: .color(ink.opacity(0.5)), lineWidth: app.width)
            }

        case .pseudopods:
            for base in appendageBases(app, frame: frame, anatomy: a) {
                // Each lobe flows out and back at its own pace.
                let reach = length * CGFloat(0.35 + 0.65 * (0.5 + 0.5 * sin(time * 0.6 + Double(base.k) * 1.9 + seed)))
                let wander = 0.4 * sin(time * 0.3 + Double(base.k))
                var lobe = Path()
                lobe.move(to: base.point)
                lobe.addQuadCurve(to: step(base.point, turned(base.direction, wander), reach),
                                  control: step(base.point, turned(base.direction, -wander * 0.5), reach * 0.5))
                let thickness = max(2, CGFloat(app.width) * r * 0.08)
                context.stroke(lobe.applying(t), with: .color(ink.opacity(0.45)),
                               style: StrokeStyle(lineWidth: thickness + 1.4, lineCap: .round))
                context.stroke(lobe.applying(t), with: .color(tint.opacity(0.85)),
                               style: StrokeStyle(lineWidth: thickness, lineCap: .round))
            }

        case .filopodia, .tentacle:
            var rays = Path()
            var knobs = Path()
            for base in appendageBases(app, frame: frame, anatomy: a) {
                let angle = sweep * 0.3 * sin(time * 0.8 + Double(base.k) * 1.3 + seed)
                let tip = step(base.point, turned(base.direction, angle), length)
                rays.move(to: base.point)
                rays.addLine(to: tip)
                let q = tip.applying(t)
                if app.kind == .tentacle {
                    knobs.addEllipse(in: CGRect(x: q.x - 2, y: q.y - 2, width: 4, height: 4))
                } else {
                    // A granule travelling out along the ray.
                    let s = CGFloat((time * 0.2 + Double(base.k) * 0.37).truncatingRemainder(dividingBy: 1))
                    let g = step(base.point, turned(base.direction, angle), length * s).applying(t)
                    knobs.addEllipse(in: CGRect(x: g.x - 1, y: g.y - 1, width: 2, height: 2))
                }
            }
            context.stroke(rays.applying(t), with: .color(ink.opacity(0.5)), lineWidth: app.width)
            context.fill(knobs, with: .color(ink.opacity(0.6)))
        }
    }
}

#Preview("Species from data") {
    SpeciesSheet(species: Species.fromData)
}

/// The newest data species – for checking a new batch.
#Preview("Newest species from data") {
    SpeciesSheet(species: Array(Species.fromData.suffix(17)))
}

/// Animals drawn with a cuticle over a body cavity (the water-bear level of detail).
#Preview("Detailed animals from data") {
    SpeciesSheet(species: Species.fromData.filter { ($0.anatomy?.cuticle ?? 0) > 0 })
}

/// A labelled grid of data species, each scaled to fill its cell, facing right.
private struct SpeciesSheet: View {
    let species: [Species]

    var body: some View {
        let columns = 4
        let rows = max(1, (species.count + columns - 1) / columns)
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(red: 0.90, green: 0.90, blue: 0.84)))
            let renderer = MicroscopeRenderer(world: MicrobeWorld(), size: size)
            let cell = CGSize(width: size.width / CGFloat(columns), height: size.height / CGFloat(rows))
            for (index, s) in species.enumerated() {
                guard let anatomy = s.anatomy else { continue }
                let centre = CGPoint(x: cell.width * (CGFloat(index % columns) + 0.5), y: cell.height * (CGFloat(index / columns) + 0.45))
                let reach = anatomy.reach
                let radius = min(cell.width * 0.42 / CGFloat(reach.along), cell.height * 0.36 / CGFloat(reach.across + anatomy.motion.undulation))
                var particle = Particle(kind: .organism(s), position: centre, radius: radius, phase: 0.0001)
                particle.heading = 0
                particle.meals = 1
                renderer.drawSpecimen(particle, in: context, time: 1.3)
                context.draw(Text("\(s.title) · \(s.plate.latin)").font(.caption).italic().foregroundStyle(.black),
                             at: CGPoint(x: centre.x, y: cell.height * (CGFloat(index / columns) + 0.92)))
            }
        }
        .frame(width: 1200, height: 260 * CGFloat(rows))
    }
}

extension CGFloat {
    /// Length of the vector (self, other): the scale of an affine transform's column.
    fileprivate func magnitude(with other: CGFloat) -> CGFloat { hypot(self, other) }
}
