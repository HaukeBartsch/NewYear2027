//
//  MesofaunaDrawings.swift
//  NewYear2026
//
//  Soil mesofauna under the microscope – a box mite, a springtail, a proturan
//  and a pauropod – plus what they live on and leave behind: fragments of
//  decaying leaves and roots, faecal pellets, and the open channels they make
//  as they eat their way through the soil.
//
//  Every animal is drawn in its own frame: x points forwards (towards the
//  head), lengths are in units of the radius. The static geometry helpers are
//  shared with the field album, so its arrows land on the right body parts.
//

import SwiftUI

extension MicroscopeRenderer {

    // MARK: Shared geometry

    /// Box mite leg `k` (0 = front pair) on `side` (±1): hip, knee and foot.
    /// Front legs reach forwards, hind legs backwards; `fold` pulls them in.
    static func oribatidLeg(_ k: Int, side: Double, time: Double, phase: Double, fold: Double) -> (base: CGPoint, knee: CGPoint, foot: CGPoint) {
        let xs: [CGFloat] = [0.38, 0.18, -0.12, -0.36]
        let s = CGFloat(side)
        // Alternating tetrapod gait: legs 1 and 3 of one side step with 2 and 4 of the other.
        let swing = CGFloat(sin(time * 3 + phase + Double(k) * .pi + (side > 0 ? .pi : 0))) * 0.08 * CGFloat(1 - fold)
        let dir: CGFloat = k < 2 ? 1 : -1
        let reach: CGFloat = k == 0 ? 1.2 : 1
        let base = CGPoint(x: xs[k], y: s * 0.32)
        let knee = CGPoint(x: base.x + (0.1 * dir + swing) * reach, y: s * 0.64)
        let foot = CGPoint(x: knee.x + (0.17 * dir + swing * 0.6) * reach, y: s * 0.78)
        let keep = CGFloat(1 - 0.85 * fold)
        func pull(_ q: CGPoint) -> CGPoint { CGPoint(x: base.x + (q.x - base.x) * keep, y: base.y + (q.y - base.y) * keep) }
        return (base, pull(knee), pull(foot))
    }

    /// Springtail furcula: where it is hinged and where its two prongs end.
    /// At rest (`jump` 0) it lies folded forwards under the belly; as it fires
    /// it swings down and back past the tail.
    static func springtailFurcula(jump: Double) -> (base: CGPoint, tip: CGPoint) {
        let base = CGPoint(x: -0.76, y: 0)
        let a = Double.pi * jump
        return (base, CGPoint(x: base.x + CGFloat(cos(a)) * 0.62, y: 0.07))
    }

    /// Proturan front leg on `side`: shoulder, knee and the sensory tip, held up and waving.
    static func proturanFeeler(side: Double, time: Double, phase: Double) -> (base: CGPoint, knee: CGPoint, tip: CGPoint) {
        let s = CGFloat(side)
        let wave = CGFloat(sin(time * 1.4 + phase + side * 1.3)) * 0.07
        return (CGPoint(x: 0.56, y: s * 0.13), CGPoint(x: 0.86, y: s * (0.29 + wave * 0.4)),
                CGPoint(x: 1.27, y: s * (0.24 + wave)))
    }

    /// Pauropod antenna on `side`: end of the stalk, the upper branch (with a
    /// long flagellum) and the lower branch (ending in the globulus).
    static func pauropodAntenna(side: Double, time: Double, phase: Double) -> (stalk: CGPoint, upper: CGPoint, lower: CGPoint, flagellum: CGPoint) {
        let s = CGFloat(side)
        let wave = CGFloat(sin(time * 2.2 + phase + side)) * 0.04
        let stalk = CGPoint(x: 1.0, y: s * (0.17 + wave))
        return (stalk, CGPoint(x: 1.13, y: s * (0.13 + wave)), CGPoint(x: 1.07, y: s * (0.3 + wave)),
                CGPoint(x: 1.45, y: s * (0.1 + wave * 2)))
    }

    // MARK: Box mite

    /// Steganacarus, an oribatid "box mite": a glossy, chestnut armoured back
    /// (notogaster), a hinged head shield (prodorsum) with two club-shaped
    /// sense hairs, pincer-like chelicerae and four pairs of short, bristly legs.
    /// When threatened (`contraction` → 1) it folds the shield down and tucks its legs in.
    func drawOribatidMite(_ particle: Particle, at p: CGPoint, radius r: CGFloat, in context: GraphicsContext, time: Double) {
        let fold = CGFloat(particle.contraction)
        let t = localTransform(p, angle: particle.heading)
        func q(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * r, y: y * r) }
        let legColour = Color(red: 0.50, green: 0.30, blue: 0.13)

        // Legs, drawn first: the armour hides their hips.
        var legs = Path(), bristles = Path()
        for k in 0..<4 {
            for side in [-1.0, 1.0] {
                let leg = Self.oribatidLeg(k, side: side, time: time, phase: particle.phase, fold: Double(fold))
                legs.move(to: q(leg.base.x, leg.base.y))
                legs.addLine(to: q(leg.knee.x, leg.knee.y))
                legs.addLine(to: q(leg.foot.x, leg.foot.y))
                for (a, b) in [(leg.knee, leg.foot), (leg.base, leg.knee)] {
                    let mid = CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
                    bristles.move(to: q(mid.x, mid.y))
                    bristles.addLine(to: q(mid.x + (b.x - a.x) * 0.3 + 0.05, mid.y + CGFloat(side) * 0.08))
                }
                // A long sensory hair on the tip of the front legs.
                if k == 0 {
                    bristles.move(to: q(leg.foot.x, leg.foot.y))
                    bristles.addLine(to: q(leg.foot.x + 0.18 * (1 - fold), leg.foot.y + CGFloat(side) * 0.04))
                }
            }
        }
        context.stroke(legs.applying(t), with: .color(legColour.opacity(0.85)),
                       style: StrokeStyle(lineWidth: r * 0.08, lineCap: .round, lineJoin: .round))
        context.stroke(bristles.applying(t), with: .color(ink.opacity(0.5)), lineWidth: 0.6)

        // Prodorsum: the hinged head shield, shortening as it folds down under the back.
        let hinge: CGFloat = 0.3
        let length = 0.66 * (1 - 0.75 * fold), half = 0.3 * (1 - 0.3 * fold)
        let shield = Path { path in
            path.move(to: q(hinge, -half))
            path.addQuadCurve(to: q(hinge + length, 0), control: q(hinge + length * 0.85, -half * 1.05))
            path.addQuadCurve(to: q(hinge, half), control: q(hinge + length * 0.85, half * 1.05))
            path.closeSubpath()
        }.applying(t)
        // Chelicerae: a pair of pincers at the front.
        if fold < 0.6 {
            var jaws = Path()
            for side in [-1.0, 1.0] {
                let s = CGFloat(side)
                jaws.move(to: q(hinge + length - 0.06, s * 0.04))
                jaws.addQuadCurve(to: q(hinge + length + 0.07, s * 0.015), control: q(hinge + length + 0.04, s * 0.07))
            }
            context.stroke(jaws.applying(t), with: .color(ink.opacity(0.8 * Double(1 - fold))), lineWidth: r * 0.025)
        }
        context.fill(shield, with: .linearGradient(Gradient(colors: [Color(red: 0.70, green: 0.42, blue: 0.18), Color(red: 0.48, green: 0.25, blue: 0.10)]),
                                                   startPoint: q(hinge + length, 0).applying(t), endPoint: q(hinge, 0).applying(t)))
        context.stroke(shield, with: .color(ink.opacity(0.85)), lineWidth: 1)
        // Sensilli: club-shaped sense hairs rising from the shield.
        if fold < 0.8 {
            var stalks = Path(), clubs = Path()
            for side in [-1.0, 1.0] {
                let s = CGFloat(side)
                stalks.move(to: q(0.44, s * 0.16))
                stalks.addQuadCurve(to: q(0.58, s * 0.42), control: q(0.44, s * 0.34))
                clubs.addEllipse(in: CGRect(x: (0.58 - 0.04) * r, y: (s * 0.42 - 0.035) * r, width: 0.08 * r, height: 0.07 * r))
            }
            let fade = Double(1 - fold / 0.8)
            context.stroke(stalks.applying(t), with: .color(ink.opacity(0.7 * fade)), lineWidth: 0.8)
            context.fill(clubs.applying(t), with: .color(Color(red: 0.55, green: 0.35, blue: 0.15).opacity(0.9 * fade)))
        }

        // Notogaster: the big glossy dome of the back, sliding forwards over the folded shield.
        let cx = -0.2 + 0.1 * fold
        let dome = Path(ellipseIn: CGRect(x: (cx - 0.62) * r, y: -0.55 * r, width: 1.24 * r, height: 1.1 * r)).applying(t)
        context.fill(dome, with: .radialGradient(Gradient(colors: [Color(red: 0.66, green: 0.34, blue: 0.12),
                                                                   Color(red: 0.42, green: 0.18, blue: 0.06),
                                                                   Color(red: 0.24, green: 0.10, blue: 0.04)]),
                                                 center: q(cx - 0.15, -0.15).applying(t), startRadius: 0, endRadius: r * 0.75))
        // Fine pits and short bristles in the cuticle.
        var pits = Path(), hairs = Path()
        let seed = Int(particle.phase * 1000)
        for k in 0..<34 {
            let a = cellHash(seed + k, 81) * 2 * .pi, d = CGFloat(sqrt(cellHash(seed + k, 82))) * 0.52
            let c = q(cx + CGFloat(cos(a)) * d * 1.08, CGFloat(sin(a)) * d)
            pits.addEllipse(in: CGRect(x: c.x - 0.9, y: c.y - 0.9, width: 1.8, height: 1.8))
        }
        for k in 0..<12 {
            let a = Double(k) / 12 * 2 * .pi + 0.26
            let edge = CGPoint(x: cx + CGFloat(cos(a)) * 0.6, y: CGFloat(sin(a)) * 0.53)
            hairs.move(to: q(edge.x, edge.y))
            hairs.addLine(to: q(edge.x + CGFloat(cos(a)) * 0.08 - 0.04, edge.y + CGFloat(sin(a)) * 0.08))
        }
        context.fill(pits.applying(t), with: .color(.black.opacity(0.3)))
        context.stroke(hairs.applying(t), with: .color(ink.opacity(0.6)), lineWidth: 0.7)
        // A glint of light on the polished armour.
        let glint = Path(ellipseIn: CGRect(x: (cx - 0.38) * r, y: -0.38 * r, width: 0.36 * r, height: 0.16 * r))
            .applying(localTransform(.zero, angle: -0.35)).applying(t)
        context.fill(glint, with: .color(.white.opacity(0.4)))
        context.stroke(dome, with: .color(ink.opacity(0.9)), lineWidth: 1.3)
    }

    // MARK: Springtail

    /// Folsomia candida: a pure white, eyeless springtail with four-segmented
    /// antennae, three pairs of legs, a ventral tube (collophore) and the
    /// furcula folded under its belly. The gut shows the fungi it has grazed.
    func drawSpringtail(_ particle: Particle, at p: CGPoint, radius r: CGFloat, in context: GraphicsContext, time: Double) {
        let jump = Double(particle.contraction)
        let t = localTransform(p, angle: particle.heading)
        func q(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * r, y: y * r) }
        let body = Color(red: 0.95, green: 0.95, blue: 0.96)
        let edge = Color(red: 0.36, green: 0.38, blue: 0.42)
        let gait = time * 5 + particle.phase

        // Legs: three pairs on the thorax.
        var legs = Path()
        for (k, x) in [0.58, 0.45, 0.32].enumerated() {
            for side in [-1.0, 1.0] {
                let s = CGFloat(side)
                let swing = CGFloat(sin(gait + Double(k) * 2.1 + (side > 0 ? .pi : 0))) * 0.07 * CGFloat(1 - jump)
                let knee = CGPoint(x: CGFloat(x) + 0.05 + swing, y: s * 0.33)
                legs.move(to: q(CGFloat(x), s * 0.15))
                legs.addLine(to: q(knee.x, knee.y))
                legs.addLine(to: q(knee.x - 0.06 + swing * 0.5, s * 0.43))
            }
        }
        context.stroke(legs.applying(t), with: .color(edge.opacity(0.7)), style: StrokeStyle(lineWidth: r * 0.035, lineCap: .round, lineJoin: .round))

        // Antennae: four segments each, gently feeling about.
        var antennae = Path(), joints = Path()
        for side in [-1.0, 1.0] {
            let s = CGFloat(side)
            var point = CGPoint(x: 0.97, y: s * 0.07)
            var angle = 0.45 + sin(time * 1.7 + particle.phase + side) * 0.15
            antennae.move(to: q(point.x, point.y))
            for _ in 0..<4 {
                point = CGPoint(x: point.x + CGFloat(cos(angle)) * 0.14, y: point.y + s * CGFloat(sin(angle)) * 0.14)
                antennae.addLine(to: q(point.x, point.y))
                joints.addEllipse(in: CGRect(x: point.x * r - 1.2, y: point.y * r - 1.2, width: 2.4, height: 2.4))
                angle -= 0.12
            }
        }
        context.stroke(antennae.applying(t), with: .color(edge.opacity(0.75)), style: StrokeStyle(lineWidth: r * 0.035, lineCap: .round, lineJoin: .round))
        context.fill(joints.applying(t), with: .color(edge.opacity(0.6)))

        // The spring, once fired, sticks out behind the body.
        let furcula = Self.springtailFurcula(jump: jump)
        var spring = Path()
        for side in [-1.0, 1.0] {
            spring.move(to: q(furcula.base.x, CGFloat(side) * 0.03))
            spring.addLine(to: q(furcula.tip.x, CGFloat(side) * furcula.tip.y))
            // Mucro: the little hooked tip of each prong.
            spring.addLine(to: q(furcula.tip.x + (furcula.tip.x > furcula.base.x ? -0.04 : 0.04), CGFloat(side) * (furcula.tip.y + 0.03)))
        }
        let springOut = jump > 0.5
        if springOut {
            context.stroke(spring.applying(t), with: .color(edge.opacity(0.8)), style: StrokeStyle(lineWidth: r * 0.04, lineCap: .round))
        }

        // Body: head, three thorax segments and six abdominal segments.
        let segments: [(x: CGFloat, length: CGFloat, half: CGFloat)] = [
            (0.62, 0.13, 0.17), (0.5, 0.13, 0.2), (0.38, 0.13, 0.21),
            (0.25, 0.2, 0.22), (0.05, 0.2, 0.23), (-0.15, 0.2, 0.23), (-0.35, 0.2, 0.22), (-0.55, 0.2, 0.19), (-0.75, 0.2, 0.14),
        ]
        var outline = Path()
        for seg in segments {
            outline.addRoundedRect(in: CGRect(x: (seg.x - seg.length) * r, y: -seg.half * r, width: seg.length * 1.15 * r, height: seg.half * 2 * r),
                                   cornerSize: CGSize(width: seg.half * 0.7 * r, height: seg.half * 0.7 * r))
        }
        let head = Path(ellipseIn: CGRect(x: 0.6 * r, y: -0.17 * r, width: 0.4 * r, height: 0.34 * r))
        context.fill(outline.applying(t), with: .color(body.opacity(0.8)))
        context.fill(head.applying(t), with: .color(body.opacity(0.85)))
        // Gut, darker after a meal of fungi.
        var gut = Path()
        gut.move(to: q(0.55, 0))
        gut.addCurve(to: q(-0.82, 0), control1: q(0.1, -0.06), control2: q(-0.4, 0.06))
        context.stroke(gut.applying(t), with: .color(Color(red: 0.45, green: 0.40, blue: 0.32).opacity(0.18 + 0.07 * Double(particle.meals))),
                       style: StrokeStyle(lineWidth: r * 0.11, lineCap: .round))
        // Collophore (ventral tube) and the folded spring, seen through the pale body.
        let tube = Path(ellipseIn: CGRect(x: 0.23 * r, y: -0.05 * r, width: 0.1 * r, height: 0.1 * r))
        context.stroke(tube.applying(t), with: .color(edge.opacity(0.55)), lineWidth: 0.8)
        if !springOut {
            context.stroke(spring.applying(t), with: .color(edge.opacity(0.45)), style: StrokeStyle(lineWidth: r * 0.03, lineCap: .round, dash: [3, 2]))
        }
        context.stroke(outline.applying(t), with: .color(edge.opacity(0.55)), lineWidth: 0.8)
        context.stroke(head.applying(t), with: .color(edge.opacity(0.7)), lineWidth: 0.9)
        // Fine bristles all over.
        var bristles = Path()
        for seg in segments {
            for side in [-1.0, 1.0] {
                let s = CGFloat(side)
                bristles.move(to: q(seg.x - seg.length * 0.5, s * seg.half))
                bristles.addLine(to: q(seg.x - seg.length * 0.5 - 0.07, s * (seg.half + 0.07)))
            }
        }
        context.stroke(bristles.applying(t), with: .color(edge.opacity(0.45)), lineWidth: 0.5)
    }

    // MARK: Proturan

    /// Acerentomon: a slender, pale proturan with a cone-shaped head, no eyes
    /// and no antennae. It walks on four legs and holds its front legs up like
    /// feelers. Twelve abdominal segments taper to the tail.
    func drawProturan(_ particle: Particle, at p: CGPoint, radius r: CGFloat, in context: GraphicsContext, time: Double) {
        let t = localTransform(p, angle: particle.heading + 0.03 * sin(time * 0.9 + particle.phase))
        func q(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * r, y: y * r) }
        let body = Color(red: 0.96, green: 0.91, blue: 0.74)
        let edge = Color(red: 0.52, green: 0.40, blue: 0.20)
        let gait = time * 3 + particle.phase

        // Walking legs: two pairs.
        var legs = Path()
        for (k, x) in [0.45, 0.33].enumerated() {
            for side in [-1.0, 1.0] {
                let s = CGFloat(side)
                let swing = CGFloat(sin(gait + Double(k) * .pi + (side > 0 ? .pi : 0))) * 0.06
                legs.move(to: q(CGFloat(x), s * 0.13))
                legs.addLine(to: q(CGFloat(x) + 0.04 + swing, s * 0.3))
                legs.addLine(to: q(CGFloat(x) - 0.02 + swing * 1.4, s * 0.39))
            }
        }
        context.stroke(legs.applying(t), with: .color(edge.opacity(0.7)), style: StrokeStyle(lineWidth: r * 0.03, lineCap: .round, lineJoin: .round))

        // Front legs held up and forwards as feelers, with sense hairs at the tips.
        var feelers = Path(), senses = Path()
        for side in [-1.0, 1.0] {
            let leg = Self.proturanFeeler(side: side, time: time, phase: particle.phase)
            feelers.move(to: q(leg.base.x, leg.base.y))
            feelers.addQuadCurve(to: q(leg.knee.x, leg.knee.y), control: q(0.72, leg.knee.y * 1.1))
            feelers.addLine(to: q(leg.tip.x, leg.tip.y))
            for k in 0..<5 {
                let a = Double(k - 2) * 0.35
                senses.move(to: q(leg.tip.x, leg.tip.y))
                senses.addLine(to: q(leg.tip.x + CGFloat(cos(a)) * 0.08, leg.tip.y + CGFloat(sin(a)) * 0.08))
            }
        }
        context.stroke(feelers.applying(t), with: .color(edge.opacity(0.75)), style: StrokeStyle(lineWidth: r * 0.035, lineCap: .round, lineJoin: .round))
        context.stroke(senses.applying(t), with: .color(edge.opacity(0.5)), lineWidth: 0.5)

        // Body: cone-shaped head, three thorax segments and twelve abdominal segments.
        var segments = Path()
        for (x, len, half) in [(0.6, 0.12, 0.16), (0.48, 0.12, 0.18), (0.36, 0.12, 0.18)] as [(CGFloat, CGFloat, CGFloat)] {
            segments.addRoundedRect(in: CGRect(x: (x - len) * r, y: -half * r, width: len * 1.15 * r, height: half * 2 * r),
                                    cornerSize: CGSize(width: half * 0.6 * r, height: half * 0.6 * r))
        }
        for k in 0..<12 {
            let u = CGFloat(k) / 11
            let x = 0.24 - CGFloat(k) * 0.105
            let half = 0.17 * (1 - 0.62 * pow(u, 1.5))
            segments.addRoundedRect(in: CGRect(x: (x - 0.105) * r, y: -half * r, width: 0.12 * r, height: half * 2 * r),
                                    cornerSize: CGSize(width: half * 0.5 * r, height: half * 0.5 * r))
        }
        let head = Path { path in
            path.move(to: q(0.6, -0.15))
            path.addQuadCurve(to: q(1.0, 0), control: q(0.88, -0.12))
            path.addQuadCurve(to: q(0.6, 0.15), control: q(0.88, 0.12))
            path.closeSubpath()
        }
        context.fill(segments.applying(t), with: .color(body.opacity(0.8)))
        context.fill(head.applying(t), with: .color(body.opacity(0.85)))
        // Gut with sucked-up fungal sap.
        var gut = Path()
        gut.move(to: q(0.55, 0))
        gut.addLine(to: q(-0.9, 0))
        context.stroke(gut.applying(t), with: .color(Color(red: 0.70, green: 0.55, blue: 0.30).opacity(0.2 + 0.06 * Double(particle.meals))),
                       style: StrokeStyle(lineWidth: r * 0.08, lineCap: .round))
        context.stroke(segments.applying(t), with: .color(edge.opacity(0.55)), lineWidth: 0.8)
        context.stroke(head.applying(t), with: .color(edge.opacity(0.75)), lineWidth: 0.9)
        // Pseudoculi: sense organs in place of eyes; piercing stylets at the tip.
        var organs = Path()
        for side in [-1.0, 1.0] {
            organs.addEllipse(in: CGRect(x: 0.72 * r, y: (CGFloat(side) * 0.075 - 0.025) * r, width: 0.06 * r, height: 0.05 * r))
        }
        context.stroke(organs.applying(t), with: .color(edge.opacity(0.8)), lineWidth: 0.8)
        var stylets = Path()
        stylets.move(to: q(0.9, 0))
        stylets.addLine(to: q(1.05, 0))
        context.stroke(stylets.applying(t), with: .color(edge.opacity(0.8)), lineWidth: 0.8)
    }

    // MARK: Pauropod

    /// Pauropus: a tiny, soft, white myriapod with six back plates (tergites),
    /// nine pairs of legs, long sensory hairs (trichobothria) and branched
    /// antennae, one branch ending in a round sense organ (the globulus).
    func drawPauropod(_ particle: Particle, at p: CGPoint, radius r: CGFloat, in context: GraphicsContext, time: Double) {
        let t = localTransform(p, angle: particle.heading)
        func q(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * r, y: y * r) }
        let body = Color(red: 0.97, green: 0.96, blue: 0.93)
        let edge = Color(red: 0.42, green: 0.40, blue: 0.36)

        // Nine pairs of legs, with a fast wave running from back to front.
        var legs = Path()
        for k in 0..<9 {
            let x = 0.5 - CGFloat(k) * 0.14
            for side in [-1.0, 1.0] {
                let s = CGFloat(side)
                let swing = CGFloat(sin(time * 7 + particle.phase + Double(k) * 0.7 + (side > 0 ? .pi : 0))) * 0.05
                legs.move(to: q(x, s * 0.14))
                legs.addLine(to: q(x + swing, s * 0.3))
                legs.addLine(to: q(x - 0.03 + swing * 1.5, s * 0.38))
            }
        }
        context.stroke(legs.applying(t), with: .color(edge.opacity(0.65)), style: StrokeStyle(lineWidth: r * 0.03, lineCap: .round, lineJoin: .round))

        // Trichobothria: five pairs of long, fine hairs sensing the slightest air movement.
        var hairs = Path(), sockets = Path()
        for k in 0..<5 {
            let x = 0.38 - CGFloat(k) * 0.26
            for side in [-1.0, 1.0] {
                let s = CGFloat(side)
                let sway = CGFloat(sin(time * 0.8 + Double(k) + side + particle.phase)) * 0.05
                let root = CGPoint(x: x, y: s * 0.2)
                hairs.move(to: q(root.x, root.y))
                hairs.addQuadCurve(to: q(root.x - 0.2 + sway, s * 0.78), control: q(root.x + 0.02, s * 0.52))
                sockets.addEllipse(in: CGRect(x: (root.x - 0.02) * r, y: (root.y - 0.02) * r, width: 0.04 * r, height: 0.04 * r))
            }
        }
        context.stroke(hairs.applying(t), with: .color(edge.opacity(0.55)), lineWidth: 0.6)

        // Branched antennae.
        var antennae = Path(), flagella = Path(), globuli = Path()
        for side in [-1.0, 1.0] {
            let a = Self.pauropodAntenna(side: side, time: time, phase: particle.phase)
            let s = CGFloat(side)
            antennae.move(to: q(0.84, s * 0.06))
            antennae.addLine(to: q(a.stalk.x, a.stalk.y))
            antennae.move(to: q(a.stalk.x, a.stalk.y))
            antennae.addLine(to: q(a.upper.x, a.upper.y))
            antennae.move(to: q(a.stalk.x, a.stalk.y))
            antennae.addLine(to: q(a.lower.x, a.lower.y))
            flagella.move(to: q(a.upper.x, a.upper.y))
            flagella.addLine(to: q(a.flagellum.x, a.flagellum.y))
            flagella.move(to: q(a.upper.x, a.upper.y))
            flagella.addLine(to: q(a.flagellum.x - 0.1, a.flagellum.y + s * 0.12))
            flagella.move(to: q(a.lower.x, a.lower.y))
            flagella.addLine(to: q(a.lower.x + 0.28, a.lower.y + s * 0.12))
            globuli.addEllipse(in: CGRect(x: (a.lower.x - 0.035) * r, y: (a.lower.y - 0.035) * r, width: 0.07 * r, height: 0.07 * r))
        }
        context.stroke(antennae.applying(t), with: .color(edge.opacity(0.75)), style: StrokeStyle(lineWidth: r * 0.035, lineCap: .round))
        context.stroke(flagella.applying(t), with: .color(edge.opacity(0.5)), lineWidth: 0.6)

        // Body: small head and six tergites.
        var plates = Path()
        for k in 0..<6 {
            let x = 0.62 - CGFloat(k) * 0.24
            let half = 0.21 * (1 - 0.25 * abs(CGFloat(k) - 2) / 3)
            plates.addRoundedRect(in: CGRect(x: (x - 0.26) * r, y: -half * r, width: 0.27 * r, height: half * 2 * r),
                                  cornerSize: CGSize(width: half * 0.8 * r, height: half * 0.8 * r))
        }
        let head = Path(ellipseIn: CGRect(x: 0.6 * r, y: -0.12 * r, width: 0.28 * r, height: 0.24 * r))
        context.fill(plates.applying(t), with: .color(body.opacity(0.8)))
        context.fill(head.applying(t), with: .color(body.opacity(0.85)))
        var gut = Path()
        gut.move(to: q(0.6, 0))
        gut.addLine(to: q(-0.8, 0))
        context.stroke(gut.applying(t), with: .color(Color(red: 0.50, green: 0.46, blue: 0.36).opacity(0.15 + 0.06 * Double(particle.meals))),
                       style: StrokeStyle(lineWidth: r * 0.1, lineCap: .round))
        context.stroke(plates.applying(t), with: .color(edge.opacity(0.55)), lineWidth: 0.8)
        context.stroke(head.applying(t), with: .color(edge.opacity(0.7)), lineWidth: 0.8)
        context.stroke(sockets.applying(t), with: .color(edge.opacity(0.6)), lineWidth: 0.6)
        context.fill(globuli.applying(t), with: .color(Color(red: 0.85, green: 0.84, blue: 0.80)))
        context.stroke(globuli.applying(t), with: .color(edge.opacity(0.8)), lineWidth: 0.7)
    }

    // MARK: Litter, droppings and channels

    /// A fragment of decaying leaf (veins, brown blotches, white fungal threads),
    /// or of a dead root (a tube of cortex cells). The more it has been eaten
    /// (`contraction`), the more bites and holes – leaves are skeletonised down to their veins.
    func drawLitter(_ particle: Particle, at p: CGPoint, in context: GraphicsContext) {
        let r = particle.radius
        let eaten = CGFloat(min(1, particle.contraction))
        let t = localTransform(p, angle: particle.phase)
        let seed = Int(particle.phase * 1000)
        func q(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * r, y: y * r) }

        if particle.germinated {
            // Dead root: eaten from the front end backwards.
            let front = 1 - 1.6 * eaten
            let half: CGFloat = 0.2
            let outline = Path(roundedRect: CGRect(x: -r, y: -half * r, width: (front + 1) * r, height: half * 2 * r),
                               cornerRadius: half * r).applying(t)
            // Bite marks cut into the eaten end.
            var tube = Path(roundedRect: CGRect(x: -r, y: -half * r, width: (front + 1) * r, height: half * 2 * r), cornerRadius: half * r)
            for k in 0..<3 where eaten > 0.02 {
                tube.addEllipse(in: CGRect(x: (front - 0.07) * r, y: (CGFloat(k) - 1) * 0.13 * r - 0.07 * r, width: 0.14 * r, height: 0.14 * r))
            }
            let shape = tube.applying(t)
            var root = context
            root.clip(to: outline)
            root.fill(shape, with: .color(Color(red: 0.58, green: 0.42, blue: 0.24).opacity(0.6)), style: FillStyle(eoFill: true))
            // Cortex cells and the central vascular strand.
            var cells = Path()
            var x: CGFloat = -0.95
            while x < front - 0.05 {
                cells.move(to: q(x, -half))
                cells.addLine(to: q(x, half))
                x += 0.11
            }
            for y in [-0.1, 0.1] as [CGFloat] {
                cells.move(to: q(-0.98, y))
                cells.addLine(to: q(front - 0.02, y))
            }
            root.clip(to: shape, style: FillStyle(eoFill: true))
            root.stroke(cells.applying(t), with: .color(ink.opacity(0.3)), lineWidth: 0.6)
            var strand = Path()
            strand.move(to: q(-0.98, 0))
            strand.addLine(to: q(front - 0.02, 0))
            root.stroke(strand.applying(t), with: .color(Color(red: 0.35, green: 0.22, blue: 0.10).opacity(0.6)), lineWidth: r * 0.05)
            var rim = context
            rim.clip(to: outline)
            rim.stroke(shape, with: .color(ink.opacity(0.75)), lineWidth: 1.4)
            return
        }

        // Leaf fragment: a torn outline that shrinks into scallops as it is chewed.
        let n = 48
        var leaf = Path()
        for k in 0...n {
            let a = Double(k) / Double(n) * 2 * .pi
            let torn = 1 + 0.12 * (cellHash(seed + k % n, 83) - 0.5)
            let bites = 1 - Double(eaten) * 0.45 * (0.5 + 0.5 * sin(a * 7 + Double(seed % 10)))
            let rr = CGFloat(torn * bites)
            let point = q(CGFloat(cos(a)) * rr, CGFloat(sin(a)) * rr * 0.62)
            if k == 0 { leaf.move(to: point) } else { leaf.addLine(to: point) }
        }
        leaf.closeSubpath()
        // Holes between the veins: skeletonised by grazing animals.
        let holes = Int(eaten * 9)
        for k in 0..<holes {
            let hx = (CGFloat(cellHash(seed + k, 84)) - 0.5) * 1.2
            let hy = (CGFloat(cellHash(seed + k, 85)) - 0.5) * 0.6
            let s = 0.06 + 0.08 * CGFloat(cellHash(seed + k, 86))
            leaf.addEllipse(in: CGRect(x: (hx - s) * r, y: (hy - s * 0.7) * r, width: s * 2 * r, height: s * 1.4 * r))
        }
        let shape = leaf.applying(t)
        context.fill(shape, with: .linearGradient(Gradient(colors: [Color(red: 0.70, green: 0.48, blue: 0.20).opacity(0.65),
                                                                    Color(red: 0.48, green: 0.32, blue: 0.14).opacity(0.7)]),
                                                  startPoint: q(-1, -0.6).applying(t), endPoint: q(1, 0.6).applying(t)),
                     style: FillStyle(eoFill: true))
        context.drawLayer { inside in
            inside.clip(to: shape, style: FillStyle(eoFill: true))
            // Dark blotches where fungi are rotting it.
            var blotches = Path()
            for k in 0..<5 {
                let c = q((CGFloat(cellHash(seed + k, 87)) - 0.5) * 1.4, (CGFloat(cellHash(seed + k, 88)) - 0.5) * 0.7)
                let s = r * (0.1 + 0.12 * CGFloat(cellHash(seed + k, 89)))
                blotches.addEllipse(in: CGRect(x: c.x - s, y: c.y - s * 0.8, width: s * 2, height: s * 1.6))
            }
            inside.fill(blotches.applying(t), with: .color(Color(red: 0.25, green: 0.15, blue: 0.06).opacity(0.25)))
            // Midrib and side veins.
            var veins = Path()
            veins.move(to: q(-1.1, 0.02))
            veins.addLine(to: q(1.1, -0.02))
            for k in 0..<7 {
                let x = -0.8 + CGFloat(k) * 0.26
                for side in [-1.0, 1.0] {
                    veins.move(to: q(x, 0))
                    veins.addQuadCurve(to: q(x + 0.3, CGFloat(side) * 0.6), control: q(x + 0.05, CGFloat(side) * 0.35))
                }
            }
            inside.stroke(veins.applying(t), with: .color(Color(red: 0.38, green: 0.24, blue: 0.10).opacity(0.6)), lineWidth: 1.1)
            // White fungal threads creeping over the surface.
            var threads = Path()
            for k in 0..<4 {
                var point = q((CGFloat(cellHash(seed + k, 90)) - 0.5) * 1.6, (CGFloat(cellHash(seed + k, 91)) - 0.5) * 0.8)
                var heading = cellHash(seed + k, 92) * 2 * .pi
                threads.move(to: point)
                for j in 0..<8 {
                    heading += (cellHash(seed + k * 9 + j, 93) - 0.5) * 1.2
                    point = CGPoint(x: point.x + CGFloat(cos(heading)) * r * 0.09, y: point.y + CGFloat(sin(heading)) * r * 0.09)
                    threads.addLine(to: point)
                }
            }
            inside.stroke(threads.applying(t), with: .color(.white.opacity(0.55)), lineWidth: 0.8)
        }
        context.stroke(shape, with: .color(ink.opacity(0.7)), lineWidth: 1)
    }

    /// A faecal pellet: a dark little ovoid of chewed plant fragments, crumbling
    /// as bacteria break it down (`contraction`).
    func drawPellet(_ particle: Particle, at p: CGPoint, in context: GraphicsContext) {
        let r = particle.radius * CGFloat(1 - 0.4 * particle.contraction)
        let fade = 1 - 0.5 * particle.contraction
        let t = localTransform(p, angle: particle.phase)
        let pellet = Path(ellipseIn: CGRect(x: -r, y: -r * 0.68, width: r * 2, height: r * 1.36)).applying(t)
        context.fill(pellet, with: .color(Color(red: 0.28, green: 0.18, blue: 0.10).opacity(0.85 * fade)))
        var flecks = Path()
        let seed = Int(particle.phase * 1000)
        for k in 0..<5 {
            let c = CGPoint(x: (CGFloat(cellHash(seed + k, 94)) - 0.5) * r * 1.3, y: (CGFloat(cellHash(seed + k, 95)) - 0.5) * r * 0.8)
            flecks.addEllipse(in: CGRect(x: c.x - 0.9, y: c.y - 0.7, width: 1.8, height: 1.4))
        }
        context.fill(flecks.applying(t), with: .color(Color(red: 0.75, green: 0.58, blue: 0.30).opacity(0.8 * fade)))
        context.stroke(pellet, with: .color(.black.opacity(0.5 * fade)), lineWidth: 0.7)
    }

    /// Open channels left by the mesofauna: clearer water with darker,
    /// compacted walls, fading as they silt up again.
    func drawBurrows(in context: GraphicsContext) {
        let bounds = CGRect(origin: .zero, size: size).insetBy(dx: -60, dy: -60)
        var walls = Path(), lumen = Path()
        for burrow in world.burrows where burrow.points.count > 1 {
            // Points are stored unwrapped: draw relative to the nearest image of the base.
            let base = burrow.points[0], baseOnScreen = screen(base)
            var path = Path()
            path.move(to: baseOnScreen)
            for point in burrow.points.dropFirst() {
                path.addLine(to: CGPoint(x: baseOnScreen.x + point.x - base.x, y: baseOnScreen.y + point.y - base.y))
            }
            guard path.boundingRect.intersects(bounds) else { continue }
            walls.addPath(path)
            lumen.addPath(path)
        }
        context.stroke(walls, with: .color(Color(red: 0.30, green: 0.22, blue: 0.12).opacity(0.16)),
                       style: StrokeStyle(lineWidth: 44, lineCap: .round, lineJoin: .round))
        context.stroke(lumen, with: .color(.white.opacity(0.14)),
                       style: StrokeStyle(lineWidth: 34, lineCap: .round, lineJoin: .round))
    }
}

/// The four animals at rest (top) and defending themselves (bottom: box mite
/// folded, springtail jumping), leaf and root litter fresh and half-eaten, and
/// droppings crumbling away.
#Preview("Mesofauna and litter") {
    let world = MicrobeWorld(stratum: .topsoil)
    Canvas { context, size in
        context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(red: 0.88, green: 0.80, blue: 0.66)))
        let renderer = MicroscopeRenderer(world: world, size: size)
        let animals = Species.creatures.filter(\.isLitterFeeder)
        for (row, state) in [0.0, 1.0].enumerated() {
            for (k, species) in animals.enumerated() {
                var p = Particle(kind: .organism(species), position: CGPoint(x: 150 + CGFloat(k) * 290, y: 140 + CGFloat(row) * 260),
                                 radius: 105, phase: 0.4)
                p.heading = -0.15
                // Only the box mite (folds shut) and springtail (jumps) have a defence pose.
                let defends = species.litterFeeder.map { $0.defence == .foldShut || $0.defence == .jump } ?? false
                p.contraction = defends ? state : 0
                p.meals = 3
                renderer.drawSpecimen(p, in: context, time: 1.1 + Double(row))
            }
        }
        for (k, (root, eaten)) in [(false, 0.0), (false, 0.6), (true, 0.0), (true, 0.5)].enumerated() {
            var litter = Particle(kind: .litter, position: CGPoint(x: 150 + CGFloat(k) * 290, y: 650), radius: 110, phase: 0.3 + Double(k))
            litter.germinated = root
            litter.contraction = eaten
            renderer.drawSpecimen(litter, in: context, time: 0)
        }
        for k in 0..<5 {
            var pellet = Particle(kind: .pellet, position: CGPoint(x: 120 + CGFloat(k) * 40, y: 800), radius: 14, phase: Double(k))
            pellet.contraction = Double(k) * 0.2
            renderer.drawSpecimen(pellet, in: context, time: 0)
        }
    }
    .frame(width: 1200, height: 860)
}
