//
//  AlgaeDrawings.swift
//  NewYear2026
//
//  Filamentous algae and cyanobacteria, drawn after the public-domain plates in
//  Gomont, "Monographie des Oscillariées" (1892), Bornet & Flahault, "Révision
//  des Nostocacées hétérocystées" (1886–88), Cooke, "British Fresh-water Algae"
//  (1882–84) and G. S. West, "A Treatise on the British Freshwater Algae" (1904):
//
//  * trichome – a row of cells along a thread whose front end sways
//    (Oscillatoria) or a green thread with band-shaped chloroplasts (Klebsormidium);
//  * beaded filament – a necklace of round cells with pale heterocysts, coiled
//    inside a ball of jelly (Nostoc);
//  * branched filament – thick-walled, barrel-shaped cells full of orange oil,
//    with side branches ending in round sporangia (Trentepohlia).
//
//  Geometry is in static functions so the album plates can point at the parts.
//

import SwiftUI

extension MicroscopeRenderer {
    // MARK: Trichome

    /// Centre line of a trichome, in units of the radius along x (−1…1).
    /// The front end (x > 0) sways back and forth by `sway`.
    static func trichomePoint(_ u: Double, time: Double, phase: Double, sway: CGFloat) -> CGPoint {
        let tip = pow(max(0, (u - 0.6) / 0.4), 2)
        let y = sin(u * 3 + phase * 2) * 0.08 + sin(time * 1.3 + phase) * 0.35 * tip
        return CGPoint(x: CGFloat(-1 + 2 * u), y: CGFloat(y) * sway)
    }

    func drawTrichome(_ particle: Particle, at p: CGPoint, radius r: CGFloat, in context: GraphicsContext, time: Double) {
        let look = particle.look
        let t = localTransform(p, angle: particle.phase)
        let cells = max(4, look.count ?? 26)
        let w = r * 0.13 / look.elongation
        let samples = cells * 3
        let spine = (0...samples).map { k -> CGPoint in
            let q = Self.trichomePoint(Double(k) / Double(samples), time: time, phase: particle.phase, sway: look.depth)
            return CGPoint(x: q.x * r, y: q.y * r)
        }
        var thread = Path()
        thread.addLines(spine)
        let body = thread.applying(t)
        let fill = look.tintColor(default: Color(red: 0.36, green: 0.56, blue: 0.50))
        // Outline, then the cells, as one rounded tube.
        context.stroke(body, with: .color(ink.opacity(0.75)), style: StrokeStyle(lineWidth: w + 2.4, lineCap: .round, lineJoin: .round))
        context.stroke(body, with: .color(fill.opacity(0.9)), style: StrokeStyle(lineWidth: w, lineCap: .round, lineJoin: .round))

        func normal(_ k: Int) -> CGVector {
            let a = spine[max(0, k - 1)], b = spine[min(samples, k + 1)]
            let len = max(hypot(b.x - a.x, b.y - a.y), 0.001)
            return CGVector(dx: -(b.y - a.y) / len, dy: (b.x - a.x) / len)
        }
        if let accent = look.accent {
            // Green algae: one band-shaped chloroplast along one side of each cell.
            for c in 0..<cells {
                var band = Path()
                for k in (c * 3 + 1)...(c * 3 + 2) {
                    let n = normal(k)
                    let q = CGPoint(x: spine[k].x + n.dx * w * 0.16, y: spine[k].y + n.dy * w * 0.16)
                    if k == c * 3 + 1 { band.move(to: q) } else { band.addLine(to: q) }
                }
                context.stroke(band.applying(t), with: .color(Color(accent).opacity(0.85)),
                               style: StrokeStyle(lineWidth: w * 0.45, lineCap: .round))
            }
        } else {
            // Cyanobacteria: photosynthetic membranes all through the cell, and
            // granules of stored nitrogen (cyanophycin) beside each cross-wall.
            context.stroke(body, with: .color(Color(red: 0.18, green: 0.36, blue: 0.32).opacity(0.25)),
                           style: StrokeStyle(lineWidth: w * 0.45, lineCap: .round))
            var granules = Path()
            for c in 1..<cells {
                let k = c * 3, n = normal(k)
                for side in [-1.0, 1.0] {
                    let q = CGPoint(x: spine[k].x + n.dx * w * 0.25 * side, y: spine[k].y + n.dy * w * 0.25 * side)
                    granules.addEllipse(in: CGRect(x: q.x - 1.1, y: q.y - 1.1, width: 2.2, height: 2.2))
                }
            }
            context.fill(granules.applying(t), with: .color(ink.opacity(0.5)))
        }
        // Cross-walls between the cells.
        var walls = Path()
        for c in 1..<cells {
            let k = c * 3, n = normal(k)
            walls.move(to: CGPoint(x: spine[k].x + n.dx * w * 0.46, y: spine[k].y + n.dy * w * 0.46))
            walls.addLine(to: CGPoint(x: spine[k].x - n.dx * w * 0.46, y: spine[k].y - n.dy * w * 0.46))
        }
        context.stroke(walls.applying(t), with: .color(ink.opacity(0.55)), lineWidth: 0.7)
    }

    // MARK: Beaded filament

    /// One bead of a Nostoc filament, in units of the radius.
    struct Bead {
        var centre: CGPoint
        var radius: CGFloat
        /// Heterocyst: a larger, pale, thick-walled cell that fixes nitrogen.
        var heterocyst: Bool
        /// Direction of the filament here (for the heterocyst's polar nodules).
        var angle: Double
    }

    /// The beads of a Nostoc filament coiled inside its jelly, spaced evenly
    /// along a meandering path.
    static func nostocBeads(time: Double, phase: Double, look: Look) -> [Bead] {
        let count = max(6, look.count ?? 30), interval = max(0, look.spines ?? 9)
        let breathe = 1 + 0.04 * sin(time * 0.2 + phase)
        func path(_ u: Double) -> CGPoint {
            let x = 0.82 * (2 * u - 1)
            let room = sqrt(max(0, 1 - x * x / 0.8))
            let y = 0.42 * room * sin(u * 2 * .pi * 1.6 + phase * 3) * breathe
            return CGPoint(x: x, y: y)
        }
        // Arc length along the path, then one bead per equal stretch.
        let n = 240
        let points = (0...n).map { path(Double($0) / Double(n)) }
        var lengths: [CGFloat] = [0]
        for k in 1...n { lengths.append(lengths[k - 1] + hypot(points[k].x - points[k - 1].x, points[k].y - points[k - 1].y)) }
        let total = lengths[n], spacing = total / CGFloat(count)
        var beads: [Bead] = []
        var k = 0
        for i in 0..<count {
            let target = (CGFloat(i) + 0.5) * spacing
            while k < n && lengths[k + 1] < target { k += 1 }
            let a = points[k], b = points[min(n, k + 1)]
            let f = (target - lengths[k]) / max(lengths[min(n, k + 1)] - lengths[k], 0.0001)
            let heterocyst = interval > 0 && i % interval == interval / 2
            beads.append(Bead(centre: CGPoint(x: a.x + (b.x - a.x) * f, y: a.y + (b.y - a.y) * f),
                              radius: spacing * (heterocyst ? 0.6 : 0.5),
                              heterocyst: heterocyst, angle: atan2(Double(b.y - a.y), Double(b.x - a.x))))
        }
        return beads
    }

    func drawBeadedFilament(_ particle: Particle, at p: CGPoint, radius r: CGFloat, in context: GraphicsContext, time: Double) {
        let look = particle.look
        let t = localTransform(p, angle: particle.phase)
        // The colony's tough jelly, a little lumpy.
        let jelly = Path { path in
            for k in 0...72 {
                let a = Double(k) / 72 * 2 * .pi
                let rr = 1 / sqrt(pow(cos(a), 2) + pow(sin(a) / 0.62, 2)) * (1 + 0.05 * sin(4 * a + particle.phase * 7))
                let q = CGPoint(x: CGFloat(cos(a) * rr) * r, y: CGFloat(sin(a) * rr) * r)
                if k == 0 { path.move(to: q) } else { path.addLine(to: q) }
            }
            path.closeSubpath()
        }.applying(t)
        context.fill(jelly, with: .color(look.accentColor(default: Color(red: 0.80, green: 0.74, blue: 0.48)).opacity(0.35)))
        context.stroke(jelly, with: .color(ink.opacity(0.4)), lineWidth: 0.9)
        let cell = look.tintColor(default: Color(red: 0.30, green: 0.52, blue: 0.42))
        for bead in Self.nostocBeads(time: time, phase: particle.phase, look: look) {
            let c = CGPoint(x: bead.centre.x * r, y: bead.centre.y * r).applying(t)
            let s = bead.radius * r
            let circle = Path(ellipseIn: CGRect(x: c.x - s, y: c.y - s, width: s * 2, height: s * 2))
            if bead.heterocyst {
                context.fill(circle, with: .color(Color(red: 0.92, green: 0.88, blue: 0.60).opacity(0.9)))
                context.stroke(circle, with: .color(ink.opacity(0.7)), lineWidth: 1.4)
                // Polar nodules where it joins its neighbours.
                let a = bead.angle + particle.phase
                for side in [-1.0, 1.0] {
                    let q = CGPoint(x: c.x + CGFloat(cos(a) * side) * s * 0.75, y: c.y + CGFloat(sin(a) * side) * s * 0.75)
                    context.fill(Path(ellipseIn: CGRect(x: q.x - s * 0.18, y: q.y - s * 0.18, width: s * 0.36, height: s * 0.36)),
                                 with: .color(ink.opacity(0.6)))
                }
            } else {
                context.fill(circle, with: .color(cell.opacity(0.85)))
                context.stroke(circle, with: .color(ink.opacity(0.45)), lineWidth: 0.6)
            }
        }
    }

    // MARK: Branched filament

    /// One cell of a Trentepohlia thread, in units of the radius.
    struct FilamentCell {
        var centre: CGPoint
        var angle: Double
        var length: CGFloat
        var width: CGFloat
        /// A round sporangium at the tip of a branch.
        var sporangium: Bool
    }

    /// The main axis of barrel-shaped cells and its side branches.
    static func trentepohliaCells(phase: Double, look: Look) -> [FilamentCell] {
        let count = max(3, look.count ?? 8), branches = max(0, look.spines ?? 2)
        let length = 2 / CGFloat(count), width = length * 0.78
        var cells: [FilamentCell] = []
        var axis: [(CGPoint, Double)] = []
        // The main axis bends gently, cell by cell.
        var point = CGPoint(x: -1 + length / 2, y: 0)
        var angle = 0.0
        for k in 0..<count {
            angle = 0.12 * sin(Double(k) * 1.3 + phase * 4)
            cells.append(FilamentCell(centre: point, angle: angle, length: length, width: width, sporangium: false))
            axis.append((point, angle))
            point = CGPoint(x: point.x + cos(angle) * length, y: point.y + sin(angle) * length)
        }
        // Side branches from evenly spaced cells, on alternate sides.
        for b in 0..<branches {
            let index = min(count - 1, 1 + (b + 1) * (count - 1) / (branches + 1))
            let side: Double = b % 2 == 0 ? -1 : 1
            var (q, a) = axis[index]
            a += side * 0.95
            q = CGPoint(x: q.x + cos(a) * length * 0.85, y: q.y + sin(a) * length * 0.85)
            for j in 0..<3 {
                let tip = j == 2
                let size = length * (tip ? 0.72 : 0.9)
                cells.append(FilamentCell(centre: q, angle: a, length: size, width: tip ? size : width * 0.92, sporangium: tip))
                q = CGPoint(x: q.x + cos(a) * size * (tip ? 1 : 0.95), y: q.y + sin(a) * size * (tip ? 1 : 0.95))
                a -= side * 0.15
            }
        }
        return cells
    }

    func drawBranchedFilament(_ particle: Particle, at p: CGPoint, radius r: CGFloat, in context: GraphicsContext, time: Double) {
        let look = particle.look
        let t = localTransform(p, angle: particle.phase)
        let fill = look.tintColor(default: Color(red: 0.93, green: 0.58, blue: 0.22))
        let oil = look.accentColor(default: Color(red: 0.84, green: 0.34, blue: 0.12))
        let seed = Int(particle.phase * 1000)
        for (k, cell) in Self.trentepohliaCells(phase: particle.phase, look: look).enumerated() {
            let local = CGAffineTransform(rotationAngle: cell.angle)
                .concatenating(CGAffineTransform(translationX: cell.centre.x * r, y: cell.centre.y * r))
                .concatenating(t)
            let l = cell.length * r, w = cell.width * r
            let shape = cell.sporangium
                ? Path(ellipseIn: CGRect(x: -l / 2, y: -l / 2, width: l, height: l))
                : Path(roundedRect: CGRect(x: -l / 2 + 0.8, y: -w / 2, width: l - 1.6, height: w), cornerRadius: w * 0.35)
            let outline = shape.applying(local)
            context.fill(outline, with: .color(fill.opacity(cell.sporangium ? 0.7 : 0.8)))
            // Orange-red oil droplets (carotenoids) packed in the cell.
            var drops = Path()
            for j in 0..<(cell.sporangium ? 5 : 3) {
                let dx = (CGFloat(cellHash(seed + k * 7 + j, 81)) - 0.5) * l * 0.55
                let dy = (CGFloat(cellHash(seed + k * 7 + j, 82)) - 0.5) * w * 0.5
                let s = w * CGFloat(0.12 + 0.08 * cellHash(seed + k * 7 + j, 83))
                drops.addEllipse(in: CGRect(x: dx - s, y: dy - s, width: s * 2, height: s * 2))
            }
            context.fill(drops.applying(local), with: .color(oil.opacity(0.8)))
            // Thick, layered walls.
            context.stroke(outline, with: .color(ink.opacity(0.75)), lineWidth: cell.sporangium ? 1.8 : 1.3)
        }
    }
}
