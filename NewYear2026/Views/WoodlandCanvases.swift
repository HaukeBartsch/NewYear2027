//
//  WoodlandCanvases.swift
//  NewYear2026
//
//  Three ways to look at the volumetric woods, drawn as pencil sketches washed
//  with watercolour (see Watercolor.metal):
//  • Volume  – a top-down view of the active stratum, with only the strata
//              directly above and below as faint, blurred veils (like a
//              microscope's focal plane).
//  • Layer   – a top-down view of one stratum, with the strata above and
//              below drifting past out of focus (parallax + depth blur).
//  • Section – a vertical cut through the woods at your device's position.
//

import SwiftUI

enum MapMode: String, CaseIterable, Identifiable {
    case volume = "Volume"
    case layer = "Layer"
    case section = "Section"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .volume: "square.stack.3d.up.fill"
        case .layer: "map.fill"
        case .section: "rectangle.split.1x2.fill"
        }
    }
}

// MARK: - Shared drawing helpers

/// Watercolour paper and pencil inks.
let paperColor = Color(red: 0.96, green: 0.93, blue: 0.86)
let graphite = Color(red: 0.24, green: 0.22, blue: 0.20)
let highlightInk = Color(red: 0.80, green: 0.36, blue: 0.06)

/// Deterministic pseudo-random number in 0..<1 for a cell, so sprites don't flicker.
func cellHash(_ cell: Int, _ salt: Int) -> Double {
    var x = UInt64(truncatingIfNeeded: cell &* 73_856_093 ^ salt &* 19_349_663) &+ 0x9E37_79B9_7F4A_7C15
    x = (x ^ (x >> 30)) &* 0xBF58_476D_1CE4_E5B9
    x = (x ^ (x >> 27)) &* 0x94D0_49BB_1331_11EB
    x ^= x >> 31
    return Double(x % 10_000) / 10_000
}

func swiftUIColor(_ rgb: SIMD3<Float>, opacity: Double = 1) -> Color {
    Color(red: Double(rgb.x), green: Double(rgb.y), blue: Double(rgb.z)).opacity(opacity)
}

/// Gentle wandering around the animal's home range.
func animalPosition(_ animal: AnimalState, time: Double) -> SIMD2<Float> {
    let phase = Double(animal.species.rawValue) * 1.7
    let wander = SIMD2<Float>(Float(sin(time * 0.31 + phase)), Float(cos(time * 0.23 + phase * 1.3))) * 0.03
    return Terrain.clampToMap(animal.home + wander)
}

extension GraphicsContext {
    func drawEmoji(_ emoji: String, at point: CGPoint, size: CGFloat, opacity: Double = 1) {
        var context = self
        context.opacity = opacity
        context.draw(Text(emoji).font(.system(size: size)), at: point)
    }

    func drawSymbol(_ name: String, at point: CGPoint, size: CGFloat, color: Color) {
        draw(Text(Image(systemName: name)).font(.system(size: size, weight: .bold)).foregroundStyle(color), at: point)
    }

    /// Two slightly offset graphite strokes, like a quick pencil outline.
    func sketch(_ path: Path, seed: Double, width: CGFloat = 0.8, opacity: Double = 0.55) {
        let dx = CGFloat(seed - 0.5) * 1.8
        stroke(path, with: .color(graphite.opacity(opacity)), lineWidth: width)
        stroke(path.applying(CGAffineTransform(translationX: dx, y: -dx * 0.7)),
               with: .color(graphite.opacity(opacity * 0.45)), lineWidth: width * 0.7)
    }
}

extension View {
    /// Pencil-and-watercolour look: bleeding washes, wet edges, paper grain,
    /// graphite hatching and contours.
    func watercolorWash(time: Double, strength: Double = 1) -> some View {
        // Keep the time small so it survives conversion to a 32-bit float.
        let t = Float(time.truncatingRemainder(dividingBy: 1000))
        return layerEffect(ShaderLibrary.watercolor(.float(t), .float(Float(strength))),
                           maxSampleOffset: CGSize(width: 8, height: 8))
    }
}

/// Decorative sprites for one stratum: moths, crowns, webs, trunks, logs,
/// flowers, mice, mole tunnels, roots and fungal threads, groundwater ripples.
private func drawSprites(for stratum: Stratum, in context: GraphicsContext, field: EcoField, terrain: Terrain,
                         cellSize cs: CGFloat, viewport: CGRect, time: Double, point: (SIMD2<Float>) -> CGPoint) {
    // Level of detail from the on-screen cell size: 0 overview, 1 close, 2 very close.
    let detail = cs >= 90 ? 2 : (cs >= 45 ? 1 : 0)
    // Branches, roots and threads reach into neighbouring cells.
    let visibleArea = viewport.insetBy(dx: -cs * 2.5, dy: -cs * 2.5)
    for cell in 0..<Terrain.cellCount where terrain.kinds[cell] != .river {
        let center = point(Terrain.center(of: cell))
        guard visibleArea.contains(center) else { continue }
        let h = cellHash(cell, 1)
        defer {
            if detail > 0 {
                drawFineDetail(for: stratum, in: context, cell: cell, center: center, field: field,
                               cellSize: cs, detail: detail, time: time)
            }
        }
        func v(_ layer: Layer) -> CGFloat { CGFloat(field[layer, cell]) }
        switch stratum {
        case .air:
            if Double(v(.moths)) > h * 0.9 + 0.1 {
                let flutter = sin(time * 9 + h * 40)
                let p = CGPoint(x: center.x + CGFloat(sin(time * 0.8 + h * 20)) * cs * 0.4,
                                y: center.y + CGFloat(cos(time * 0.7 + h * 13)) * cs * 0.4)
                let w = cs * 0.22 * CGFloat(0.5 + 0.5 * abs(flutter))
                let wings = Path { path in
                    path.addEllipse(in: CGRect(x: p.x - w, y: p.y - cs * 0.08, width: w, height: cs * 0.16))
                    path.addEllipse(in: CGRect(x: p.x, y: p.y - cs * 0.08, width: w, height: cs * 0.16))
                }
                context.fill(wings, with: .color(Color(red: 0.98, green: 0.92, blue: 0.75)))
                context.stroke(wings, with: .color(graphite.opacity(0.6)), lineWidth: 0.5)
            }
        case .treetops:
            if h < 0.6 && v(.canopy) > 0.12 {
                let r = cs * (0.45 + v(.canopy) * 0.55)
                let health = Float(v(.rootHealth))
                let crown = StratumPalette.mix(SIMD3(0.70, 0.62, 0.25), SIMD3(0.10, 0.45, 0.14), health * 1.3)
                // A lumpy, hand-drawn crown rather than a perfect circle.
                let outline = Path { path in
                    let lobes = 9
                    for k in 0...lobes {
                        let a = Double(k) / Double(lobes) * 2 * .pi
                        let rr = r * CGFloat(0.85 + 0.2 * cellHash(cell, 40 + k % lobes))
                        let q = CGPoint(x: center.x + rr * cos(a), y: center.y + rr * sin(a))
                        if k == 0 { path.move(to: q) } else {
                            let mid = a - .pi / Double(lobes)
                            path.addQuadCurve(to: q, control: CGPoint(x: center.x + rr * 1.25 * cos(mid), y: center.y + rr * 1.25 * sin(mid)))
                        }
                    }
                    path.closeSubpath()
                }
                context.fill(outline, with: .color(swiftUIColor(crown, opacity: 0.8)))
                context.sketch(outline, seed: h)
                if v(.lichen) > 0.25 {
                    context.fill(Path(ellipseIn: CGRect(x: center.x - r * 0.3, y: center.y - r * 0.5, width: cs * 0.15, height: cs * 0.15)),
                                 with: .color(Layer.lichen.color))
                }
            }
        case .branches:
            // Same trees as in the stems stratum, so limbs grow out of the trunks below.
            if h < 0.4 && v(.canopy) > 0.25 {
                drawBranchCrown(in: context, cell: cell, center: center, cellSize: cs,
                                reach: 0.75 + v(.canopy) * 0.55 + v(.shelter) * 0.3,
                                health: Float(v(.rootHealth)), detail: detail, time: time)
            }
            if v(.spiders) > 0.2 && cellHash(cell, 2) < Double(v(.spiders)) {
                let r = cs * 0.3
                var web = Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2))
                for k in 0..<4 {
                    let a = Double(k) * .pi / 4
                    web.move(to: CGPoint(x: center.x - r * cos(a), y: center.y - r * sin(a)))
                    web.addLine(to: CGPoint(x: center.x + r * cos(a), y: center.y + r * sin(a)))
                }
                context.stroke(web, with: .color(.white.opacity(0.8)), lineWidth: 0.6)
            }
        case .stems:
            if h < 0.4 && v(.canopy) > 0.25 {
                let r = cs * (0.18 + v(.shelter) * 0.2)
                let trunk = Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2))
                context.fill(trunk, with: .color(Color(red: 0.42, green: 0.30, blue: 0.18)))
                context.sketch(trunk, seed: h)
                if v(.moss) > 0.3 {
                    context.stroke(trunk, with: .color(Layer.moss.color), lineWidth: 1.5)
                }
            }
            if Double(v(.beetles)) > cellHash(cell, 3) * 0.8 + 0.15 {
                let p = CGPoint(x: center.x + CGFloat(sin(time * 0.6 + h * 30)) * cs * 0.3, y: center.y + cs * 0.25)
                context.fill(Path(ellipseIn: CGRect(x: p.x - 2, y: p.y - 1.5, width: 4, height: 3)), with: .color(Layer.beetles.color))
            }
        case .ground:
            if Double(v(.deadwood)) > h * 0.7 + 0.12 {
                var log = Path(roundedRect: CGRect(x: -cs * 0.35, y: -cs * 0.08, width: cs * 0.7, height: cs * 0.16), cornerRadius: cs * 0.08)
                log = log.applying(CGAffineTransform(rotationAngle: h * 6).concatenating(CGAffineTransform(translationX: center.x, y: center.y)))
                context.fill(log, with: .color(Color(red: 0.58, green: 0.40, blue: 0.24)))
                context.sketch(log, seed: h)
            }
            // The same trees as in the stems stratum, cut where they meet the ground.
            if h < 0.4 && v(.canopy) > 0.25 {
                drawStump(in: context, cell: cell, center: center,
                          radius: cs * (0.18 + v(.shelter) * 0.2) * 1.25, moss: v(.moss), detail: detail)
            }
            let flowers = Int(v(.flowers) * 5)
            for k in 0..<flowers {
                let fx = center.x + CGFloat(cellHash(cell, 10 + k) - 0.5) * cs
                let fy = center.y + CGFloat(cellHash(cell, 20 + k) - 0.5) * cs
                let hue = cellHash(cell, 30 + k)
                context.fill(Path(ellipseIn: CGRect(x: fx - 1.5, y: fy - 1.5, width: 3, height: 3)),
                             with: .color(Color(hue: hue < 0.5 ? 0.85 : 0.13, saturation: 0.55, brightness: 1)))
            }
            if Double(v(.mice)) > cellHash(cell, 4) * 0.8 + 0.2 {
                let p = CGPoint(x: center.x + CGFloat(sin(time * 1.3 + h * 50)) * cs * 0.35, y: center.y + CGFloat(cos(time * 1.1 + h * 21)) * cs * 0.3)
                context.fill(Path(ellipseIn: CGRect(x: p.x - 3, y: p.y - 2, width: 6, height: 4)), with: .color(Layer.mice.color))
            }
        case .topsoil:
            if Double(v(.moles)) > h * 0.7 + 0.15 {
                var tunnel = Path()
                tunnel.move(to: CGPoint(x: center.x - cs * 0.5, y: center.y))
                tunnel.addQuadCurve(to: CGPoint(x: center.x + cs * 0.5, y: center.y + cs * 0.2),
                                    control: CGPoint(x: center.x, y: center.y - cs * 0.5 * CGFloat(h)))
                context.stroke(tunnel, with: .color(Color(red: 0.24, green: 0.15, blue: 0.10)), lineWidth: cs * 0.12)
            }
            if Double(v(.bacteria)) > cellHash(cell, 5) {
                context.fill(Path(ellipseIn: CGRect(x: center.x - 1, y: center.y - 1, width: 2, height: 2)), with: .color(Layer.bacteria.color))
            }
        case .roots:
            if h < 0.4 && v(.canopy) > 0.2 {
                let health = v(.rootHealth)
                let color = health > 0.45 ? Color(red: 0.88, green: 0.74, blue: 0.48) : Color(red: 0.45, green: 0.42, blue: 0.40)
                var roots = Path()
                for k in 0..<5 {
                    let a = Double(k) * 1.26 + h * 5
                    let len = cs * (0.3 + health * 0.9)
                    roots.move(to: center)
                    roots.addQuadCurve(to: CGPoint(x: center.x + len * cos(a), y: center.y + len * sin(a)),
                                       control: CGPoint(x: center.x + len * 0.5 * cos(a + 0.4), y: center.y + len * 0.5 * sin(a + 0.4)))
                }
                context.stroke(roots, with: .color(color), lineWidth: 1 + health * 1.5)
                context.sketch(roots, seed: h, width: 0.5, opacity: 0.4)
            }
            if v(.fungi) > 0.3 && cellHash(cell, 6) < Double(v(.fungi)) {
                // Mycorrhizal threads linking neighbouring root systems.
                let east = point(Terrain.center(of: cell) + SIMD2(Terrain.cellSize, 0))
                var thread = Path()
                thread.move(to: center)
                thread.addQuadCurve(to: east, control: CGPoint(x: (center.x + east.x) / 2, y: center.y - cs * 0.3))
                context.stroke(thread, with: .color(.white.opacity(0.85)), style: StrokeStyle(lineWidth: 0.7, dash: [2, 1.5]))
            }
        case .deepSoil:
            if h < 0.25 && v(.waterTable) > 0.4 {
                let phase = CGFloat(sin(time * 1.2 + h * 30)) * cs * 0.1
                var ripple = Path()
                ripple.move(to: CGPoint(x: center.x - cs * 0.4, y: center.y + phase))
                ripple.addQuadCurve(to: CGPoint(x: center.x + cs * 0.4, y: center.y - phase), control: CGPoint(x: center.x, y: center.y - cs * 0.2))
                context.stroke(ripple, with: .color(.white.opacity(Double(v(.waterTable)) * 0.7)), lineWidth: 1)
            }
        }
    }
}

/// Extra detail drawn on top of a cell's sprites when zoomed in. `detail` is 1
/// when close and 2 when very close; everything is deterministic per cell so
/// nothing flickers while zooming.
private func drawFineDetail(for stratum: Stratum, in context: GraphicsContext, cell: Int, center: CGPoint,
                            field: EcoField, cellSize cs: CGFloat, detail: Int, time: Double) {
    func v(_ layer: Layer) -> CGFloat { CGFloat(field[layer, cell]) }
    func rnd(_ salt: Int) -> CGFloat { CGFloat(cellHash(cell, salt)) }
    /// A deterministic spot inside the cell.
    func spot(_ salt: Int) -> CGPoint {
        CGPoint(x: center.x + (rnd(salt) - 0.5) * cs * 0.9, y: center.y + (rnd(salt + 1) - 0.5) * cs * 0.9)
    }
    let h = cellHash(cell, 1)
    let fine = detail >= 2

    switch stratum {
    case .air:
        // Drifting seeds and pollen with fluffy pappus.
        let motes = Int(v(.flowers) * 3 + v(.moths) * 2) + (fine ? 2 : 0)
        var fluff = Path(), dots = Path()
        for k in 0..<motes {
            var p = spot(800 + k * 2)
            p.x += CGFloat(sin(time * 0.3 + Double(k) + h * 10)) * cs * 0.1
            p.y += CGFloat(cos(time * 0.25 + Double(k) * 1.3)) * cs * 0.1
            dots.addEllipse(in: CGRect(x: p.x - 1, y: p.y - 1, width: 2, height: 2))
            if fine {
                for j in 0..<6 {
                    let a = Double(j) / 6 * 2 * .pi
                    fluff.move(to: p)
                    fluff.addLine(to: CGPoint(x: p.x + cs * 0.035 * cos(a), y: p.y + cs * 0.035 * sin(a)))
                }
            }
        }
        context.fill(dots, with: .color(Color(red: 0.95, green: 0.85, blue: 0.45)))
        context.stroke(fluff, with: .color(.white.opacity(0.8)), lineWidth: 0.4)
        // Moth bodies and feathery antennae (same motion as the base moth sprite).
        if Double(v(.moths)) > h * 0.9 + 0.1 {
            let p = CGPoint(x: center.x + CGFloat(sin(time * 0.8 + h * 20)) * cs * 0.4,
                            y: center.y + CGFloat(cos(time * 0.7 + h * 13)) * cs * 0.4)
            context.fill(Path(roundedRect: CGRect(x: p.x - cs * 0.02, y: p.y - cs * 0.07, width: cs * 0.04, height: cs * 0.14),
                              cornerRadius: cs * 0.02), with: .color(Color(red: 0.45, green: 0.36, blue: 0.26)))
            var antennae = Path()
            for side in [-1.0, 1.0] {
                antennae.move(to: CGPoint(x: p.x, y: p.y - cs * 0.07))
                antennae.addQuadCurve(to: CGPoint(x: p.x + side * cs * 0.06, y: p.y - cs * 0.14),
                                      control: CGPoint(x: p.x + side * cs * 0.01, y: p.y - cs * 0.13))
            }
            context.stroke(antennae, with: .color(graphite.opacity(0.7)), lineWidth: 0.5)
            if fine {
                // Eye spots on the wings.
                let flutter = CGFloat(0.5 + 0.5 * abs(sin(time * 9 + h * 40)))
                for side in [-1.0, 1.0] {
                    let e = CGPoint(x: p.x + side * cs * 0.11 * flutter, y: p.y)
                    context.stroke(Path(ellipseIn: CGRect(x: e.x - cs * 0.025, y: e.y - cs * 0.025, width: cs * 0.05, height: cs * 0.05)),
                                   with: .color(graphite.opacity(0.5)), lineWidth: 0.5)
                }
            }
        }

    case .treetops:
        guard h < 0.6 && v(.canopy) > 0.12 else { return }
        let r = cs * (0.45 + v(.canopy) * 0.55)
        let health = Float(v(.rootHealth))
        let dark = StratumPalette.mix(SIMD3(0.55, 0.48, 0.18), SIMD3(0.06, 0.32, 0.10), health * 1.3)
        let light = StratumPalette.mix(SIMD3(0.85, 0.78, 0.40), SIMD3(0.40, 0.66, 0.30), health * 1.3)
        // Clumps of foliage: shaded undersides and sunlit tops.
        let clumps = fine ? 22 : 10
        var shade = Path(), sun = Path()
        for k in 0..<clumps {
            let a = rnd(900 + k) * 2 * .pi, d = r * 0.8 * sqrt(rnd(950 + k))
            let c = CGPoint(x: center.x + d * cos(a), y: center.y + d * sin(a))
            let s = r * (fine ? 0.14 : 0.22) * (0.7 + 0.6 * rnd(990 + k))
            shade.addEllipse(in: CGRect(x: c.x - s, y: c.y - s * 0.8, width: s * 2, height: s * 1.6))
            sun.addEllipse(in: CGRect(x: c.x - s * 0.75, y: c.y - s * 0.95, width: s * 1.3, height: s * 1.0))
        }
        context.fill(shade, with: .color(swiftUIColor(dark, opacity: 0.45)))
        context.fill(sun, with: .color(swiftUIColor(light, opacity: 0.5)))
        if fine {
            context.stroke(shade, with: .color(graphite.opacity(0.18)), lineWidth: 0.4)
            // Lichen rosettes on exposed twigs.
            if v(.lichen) > 0.15 {
                for k in 0..<Int(v(.lichen) * 6) {
                    let p = spot(1050 + k * 2)
                    context.fill(Path(ellipseIn: CGRect(x: p.x - 2, y: p.y - 2, width: 4, height: 4)), with: .color(Layer.lichen.color.opacity(0.85)))
                }
            }
        }

    case .branches:
        guard v(.spiders) > 0.2 && cellHash(cell, 2) < Double(v(.spiders)) else { return }
        // Orb-web spiral and, very close, the spider at its hub.
        let r = cs * 0.3
        var spiral = Path()
        let turns = fine ? 7.0 : 4.0
        for k in 0...Int(turns * 16) {
            let t = Double(k) / 16
            let rr = r * CGFloat(t / turns)
            let q = CGPoint(x: center.x + rr * cos(t * 2 * .pi), y: center.y + rr * sin(t * 2 * .pi))
            if k == 0 { spiral.move(to: q) } else { spiral.addLine(to: q) }
        }
        context.stroke(spiral, with: .color(.white.opacity(0.7)), lineWidth: 0.4)
        if fine {
            var legs = Path()
            for k in 0..<8 {
                let a = Double(k) / 8 * 2 * .pi + 0.2
                legs.move(to: center)
                legs.addQuadCurve(to: CGPoint(x: center.x + cs * 0.06 * cos(a), y: center.y + cs * 0.06 * sin(a)),
                                  control: CGPoint(x: center.x + cs * 0.045 * cos(a + 0.4), y: center.y + cs * 0.045 * sin(a + 0.4)))
            }
            context.stroke(legs, with: .color(graphite), lineWidth: 0.5)
            context.fill(Path(ellipseIn: CGRect(x: center.x - cs * 0.02, y: center.y - cs * 0.025, width: cs * 0.04, height: cs * 0.05)),
                         with: .color(Layer.spiders.color))
        }

    case .stems:
        if h < 0.4 && v(.canopy) > 0.25 {
            // Bark furrows on the trunk.
            let r = cs * (0.18 + v(.shelter) * 0.2)
            var furrows = Path()
            for k in 0..<(fine ? 16 : 8) {
                let a = Double(k) / (fine ? 16 : 8) * 2 * .pi + h
                furrows.move(to: CGPoint(x: center.x + r * 0.55 * cos(a), y: center.y + r * 0.55 * sin(a)))
                furrows.addLine(to: CGPoint(x: center.x + r * 0.95 * cos(a + 0.08), y: center.y + r * 0.95 * sin(a + 0.08)))
            }
            context.stroke(furrows, with: .color(graphite.opacity(0.45)), lineWidth: 0.5)
            if fine && v(.lichen) > 0.15 {
                for k in 0..<4 {
                    let a = rnd(1100 + k) * 2 * .pi
                    let p = CGPoint(x: center.x + r * 0.8 * cos(a), y: center.y + r * 0.8 * sin(a))
                    context.fill(Path(ellipseIn: CGRect(x: p.x - 1.5, y: p.y - 1.5, width: 3, height: 3)), with: .color(Layer.lichen.color))
                }
            }
        }
        if Double(v(.beetles)) > cellHash(cell, 3) * 0.8 + 0.15 {
            // A beetle with wing cases and legs, scaled to the zoom.
            let p = CGPoint(x: center.x + CGFloat(sin(time * 0.6 + h * 30)) * cs * 0.3, y: center.y + cs * 0.25)
            let s = cs * 0.035
            var legs = Path()
            for k in -1...1 {
                for side in [-1.0, 1.0] {
                    legs.move(to: CGPoint(x: p.x + CGFloat(k) * s * 0.6, y: p.y))
                    legs.addLine(to: CGPoint(x: p.x + CGFloat(k) * s * 0.9, y: p.y + side * s * 1.2))
                }
            }
            context.stroke(legs, with: .color(graphite), lineWidth: 0.4)
            let shell = Path(ellipseIn: CGRect(x: p.x - s, y: p.y - s * 0.7, width: s * 2, height: s * 1.4))
            context.fill(shell, with: .color(Layer.beetles.color))
            var seam = Path()
            seam.move(to: CGPoint(x: p.x - s * 0.4, y: p.y))
            seam.addLine(to: CGPoint(x: p.x + s, y: p.y))
            context.stroke(seam, with: .color(graphite.opacity(0.7)), lineWidth: 0.4)
        }

    case .ground:
        // Grass tufts and leaf litter.
        var blades = Path()
        for k in 0..<(fine ? 6 : 3) {
            let p = spot(1200 + k * 2)
            for j in -2...2 {
                blades.move(to: p)
                blades.addQuadCurve(to: CGPoint(x: p.x + CGFloat(j) * cs * 0.025, y: p.y - cs * 0.07),
                                    control: CGPoint(x: p.x + CGFloat(j) * cs * 0.01, y: p.y - cs * 0.05))
            }
        }
        context.stroke(blades, with: .color(Layer.ferns.color.opacity(0.7)), lineWidth: 0.5)
        if fine {
            var litter = Path()
            for k in 0..<Int(3 + v(.deadwood) * 6) {
                let p = spot(1250 + k * 2)
                let leaf = Path(ellipseIn: CGRect(x: -cs * 0.03, y: -cs * 0.012, width: cs * 0.06, height: cs * 0.024))
                litter.addPath(leaf.applying(CGAffineTransform(rotationAngle: rnd(1300 + k) * 6).concatenating(CGAffineTransform(translationX: p.x, y: p.y))))
            }
            context.fill(litter, with: .color(Color(red: 0.70, green: 0.48, blue: 0.22).opacity(0.7)))
            context.stroke(litter, with: .color(graphite.opacity(0.3)), lineWidth: 0.3)
        }
        // Flowers get petals.
        let flowers = Int(v(.flowers) * 5)
        for k in 0..<flowers {
            let fx = center.x + CGFloat(cellHash(cell, 10 + k) - 0.5) * cs
            let fy = center.y + CGFloat(cellHash(cell, 20 + k) - 0.5) * cs
            let hue = cellHash(cell, 30 + k)
            var petals = Path()
            let pr = cs * (fine ? 0.022 : 0.018)
            for j in 0..<5 {
                let a = Double(j) / 5 * 2 * .pi
                petals.addEllipse(in: CGRect(x: fx + pr * 1.1 * cos(a) - pr, y: fy + pr * 1.1 * sin(a) - pr, width: pr * 2, height: pr * 2))
            }
            context.fill(petals, with: .color(Color(hue: hue < 0.5 ? 0.85 : 0.13, saturation: 0.5, brightness: 1)))
            context.fill(Path(ellipseIn: CGRect(x: fx - pr * 0.6, y: fy - pr * 0.6, width: pr * 1.2, height: pr * 1.2)), with: .color(.yellow))
        }
        // Mice with ears and tail (same motion as the base sprite).
        if Double(v(.mice)) > cellHash(cell, 4) * 0.8 + 0.2 {
            let p = CGPoint(x: center.x + CGFloat(sin(time * 1.3 + h * 50)) * cs * 0.35, y: center.y + CGFloat(cos(time * 1.1 + h * 21)) * cs * 0.3)
            let s = max(3, cs * 0.05)
            context.fill(Path(ellipseIn: CGRect(x: p.x - s, y: p.y - s * 0.65, width: s * 2, height: s * 1.3)), with: .color(Layer.mice.color))
            for side in [-1.0, 1.0] {
                context.fill(Path(ellipseIn: CGRect(x: p.x + s * 0.55 - s * 0.25, y: p.y + side * s * 0.5 - s * 0.25, width: s * 0.5, height: s * 0.5)),
                             with: .color(Color(red: 0.85, green: 0.65, blue: 0.60)))
            }
            var tail = Path()
            tail.move(to: CGPoint(x: p.x - s, y: p.y))
            tail.addQuadCurve(to: CGPoint(x: p.x - s * 2.6, y: p.y + s * 0.4), control: CGPoint(x: p.x - s * 1.8, y: p.y - s * 0.8))
            context.stroke(tail, with: .color(graphite.opacity(0.6)), lineWidth: 0.5)
        }

    case .topsoil:
        // Pebbles and earthworms.
        var pebbles = Path()
        for k in 0..<(fine ? 5 : 2) {
            let p = spot(1400 + k * 2), s = cs * 0.03 * (0.6 + rnd(1450 + k))
            pebbles.addEllipse(in: CGRect(x: p.x - s, y: p.y - s * 0.8, width: s * 2, height: s * 1.6))
        }
        context.fill(pebbles, with: .color(Color(red: 0.62, green: 0.58, blue: 0.52)))
        context.stroke(pebbles, with: .color(graphite.opacity(0.4)), lineWidth: 0.4)
        if v(.soil) > 0.3 && rnd(1500) < Double(v(.soil)) {
            let p = spot(1510)
            var worm = Path()
            for k in 0...12 {
                let t = CGFloat(k) / 12
                let q = CGPoint(x: p.x + (t - 0.5) * cs * 0.3, y: p.y + CGFloat(sin(Double(t) * 9 + time * 1.5 + h * 10)) * cs * 0.025)
                if k == 0 { worm.move(to: q) } else { worm.addLine(to: q) }
            }
            context.stroke(worm, with: .color(Color(red: 0.80, green: 0.50, blue: 0.48)), style: StrokeStyle(lineWidth: max(1, cs * 0.02), lineCap: .round))
        }
        if fine && Double(v(.bacteria)) > cellHash(cell, 5) {
            var colony = Path()
            for k in 0..<12 {
                let a = rnd(1600 + k) * 2 * .pi, d = cs * 0.05 * rnd(1650 + k)
                colony.addEllipse(in: CGRect(x: center.x + d * cos(a) - 0.8, y: center.y + d * sin(a) - 0.8, width: 1.6, height: 1.6))
            }
            context.fill(colony, with: .color(Layer.bacteria.color))
        }

    case .roots:
        guard h < 0.4 && v(.canopy) > 0.2 else { return }
        // Fine feeder roots branching off each main root, with root hairs very close.
        let health = v(.rootHealth)
        let len = cs * (0.3 + health * 0.9)
        var feeders = Path(), hairs = Path()
        for k in 0..<5 {
            let a = Double(k) * 1.26 + h * 5
            for j in 1...(fine ? 4 : 2) {
                let t = CGFloat(j) / CGFloat(fine ? 5 : 3)
                let base = CGPoint(x: center.x + len * t * cos(a + 0.2 * Double(t)), y: center.y + len * t * sin(a + 0.2 * Double(t)))
                let side = j % 2 == 0 ? 0.9 : -0.9
                let tip = CGPoint(x: base.x + len * 0.25 * cos(a + side), y: base.y + len * 0.25 * sin(a + side))
                feeders.move(to: base)
                feeders.addLine(to: tip)
                if fine {
                    for m in 1...3 {
                        let u = CGFloat(m) / 4
                        let q = CGPoint(x: base.x + (tip.x - base.x) * u, y: base.y + (tip.y - base.y) * u)
                        hairs.move(to: q)
                        hairs.addLine(to: CGPoint(x: q.x + cs * 0.02 * cos(a + side + 1.5), y: q.y + cs * 0.02 * sin(a + side + 1.5)))
                    }
                }
            }
        }
        let color = health > 0.45 ? Color(red: 0.88, green: 0.74, blue: 0.48) : Color(red: 0.45, green: 0.42, blue: 0.40)
        context.stroke(feeders, with: .color(color), lineWidth: 0.8)
        context.stroke(hairs, with: .color(color.opacity(0.7)), lineWidth: 0.3)
        // Fungal mantle around the root tips when mycorrhiza is strong.
        if fine && v(.fungi) > 0.3 {
            var mesh = Path()
            for k in 0..<10 {
                let p = spot(1700 + k * 2), q = spot(1750 + k * 2)
                mesh.move(to: p)
                mesh.addLine(to: q)
            }
            context.stroke(mesh, with: .color(.white.opacity(0.5)), lineWidth: 0.3)
        }

    case .deepSoil:
        // Stones and, very close, water-filled pores.
        var stones = Path()
        for k in 0..<(fine ? 4 : 2) {
            let p = spot(1800 + k * 2), s = cs * 0.05 * (0.6 + rnd(1850 + k))
            let stone = Path { path in
                for j in 0...6 {
                    let a = Double(j) / 6 * 2 * .pi
                    let rr = s * (0.75 + 0.35 * rnd(1900 + k * 7 + j % 6))
                    let q = CGPoint(x: p.x + rr * cos(a), y: p.y + rr * sin(a))
                    if j == 0 { path.move(to: q) } else { path.addLine(to: q) }
                }
                path.closeSubpath()
            }
            stones.addPath(stone)
        }
        context.fill(stones, with: .color(Color(red: 0.50, green: 0.46, blue: 0.44)))
        context.stroke(stones, with: .color(graphite.opacity(0.5)), lineWidth: 0.5)
        if fine && v(.waterTable) > 0.3 {
            var pores = Path()
            for k in 0..<Int(v(.waterTable) * 10) {
                let p = spot(2000 + k * 2)
                pores.addEllipse(in: CGRect(x: p.x - 1.5, y: p.y - 1.5, width: 3, height: 3))
            }
            context.fill(pores, with: .color(Color(red: 0.55, green: 0.75, blue: 0.95).opacity(0.8)))
        }
    }
}

/// A tree's branch system seen from above: main limbs radiate from the trunk,
/// fork repeatedly into thinner branches and twigs, and end in leaf tufts.
/// Each generation is collected into one path so it is stroked in one go.
private func drawBranchCrown(in context: GraphicsContext, cell: Int, center: CGPoint, cellSize cs: CGFloat,
                             reach: CGFloat, health: Float, detail: Int, time: Double) {
    // Zoomed in, the branches fork further down into fine twigs.
    let generations = 4 + detail
    var paths = [Path](repeating: Path(), count: generations)
    var tips: [CGPoint] = []
    // Every branch gets its own deterministic random stream.
    var salt = 100

    func grow(from start: CGPoint, angle: Double, length: CGFloat, generation: Int) {
        salt += 1
        let r1 = cellHash(cell, salt), r2 = cellHash(cell, salt + 500)
        // Branches wander a little rather than running dead straight.
        let bend = (r1 - 0.5) * 0.6
        let end = CGPoint(x: start.x + length * cos(angle + bend), y: start.y + length * sin(angle + bend))
        let control = CGPoint(x: start.x + length * 0.55 * cos(angle - bend * 0.8),
                              y: start.y + length * 0.55 * sin(angle - bend * 0.8))
        paths[generation].move(to: start)
        paths[generation].addQuadCurve(to: end, control: control)

        guard generation + 1 < generations else {
            tips.append(end)
            return
        }
        // Two or three children, fanning out around the parent's direction.
        let children = r2 < 0.35 ? 3 : 2
        let spread = 0.45 + r1 * 0.35
        for k in 0..<children {
            let offset = children == 3 ? Double(k - 1) * spread : (k == 0 ? -spread : spread) * 0.8
            // Side shoots leave partway along the parent, the leader from its end.
            let along = k == children / 2 || children == 2 ? 1.0 : 0.55 + r2 * 0.3
            let origin = CGPoint(x: start.x + (end.x - start.x) * along, y: start.y + (end.y - start.y) * along)
            grow(from: origin, angle: angle + bend + offset, length: length * (0.58 + cellHash(cell, salt + 900) * 0.15),
                 generation: generation + 1)
        }
    }

    let limbs = 5 + Int(cellHash(cell, 60) * 3)
    let firstLength = cs * reach * 0.42
    for k in 0..<limbs {
        let angle = Double(k) / Double(limbs) * 2 * .pi + cellHash(cell, 70 + k) * 0.7
        grow(from: center, angle: angle, length: firstLength * (0.8 + cellHash(cell, 80 + k) * 0.4), generation: 0)
    }

    // Thick limbs first, twigs last, tapering in width and tone.
    let bark = Color(red: 0.36, green: 0.26, blue: 0.17)
    for generation in 0..<generations {
        let taper = CGFloat(generations - generation) / CGFloat(generations)
        context.stroke(paths[generation], with: .color(bark.opacity(0.55 + 0.45 * Double(taper))),
                       style: StrokeStyle(lineWidth: max(0.5, cs * 0.11 * taper * taper), lineCap: .round))
    }
    context.sketch(paths[0], seed: cellHash(cell, 1), width: 0.6, opacity: 0.45)

    // Leaf tufts at the twig tips, browner where the roots are struggling.
    let leaf = StratumPalette.mix(SIMD3(0.66, 0.55, 0.24), SIMD3(0.24, 0.52, 0.20), health * 1.3)
    let sway = CGFloat(sin(time * 0.9 + cellHash(cell, 3) * 20)) * cs * 0.02
    var leaves = Path()
    var veins = Path()
    // Smaller leaves on the finer twigs, so the canopy keeps its density.
    let leafScale = pow(0.7, CGFloat(detail))
    for (i, tip) in tips.enumerated() where cellHash(cell, 300 + i) < 0.75 {
        let s = cs * CGFloat(0.06 + cellHash(cell, 400 + i) * 0.05) * leafScale
        if detail >= 2 {
            // Individual pointed leaves with a midrib.
            let a = cellHash(cell, 450 + i) * 2 * .pi
            let length = s * 2.4, width = s * 0.9
            let leafShape = Path { path in
                path.move(to: CGPoint(x: -length / 2, y: 0))
                path.addQuadCurve(to: CGPoint(x: length / 2, y: 0), control: CGPoint(x: 0, y: -width))
                path.addQuadCurve(to: CGPoint(x: -length / 2, y: 0), control: CGPoint(x: 0, y: width))
            }
            let placed = CGAffineTransform(rotationAngle: a).concatenating(CGAffineTransform(translationX: tip.x + sway, y: tip.y))
            leaves.addPath(leafShape.applying(placed))
            var rib = Path()
            rib.move(to: CGPoint(x: -length / 2, y: 0))
            rib.addLine(to: CGPoint(x: length / 2, y: 0))
            veins.addPath(rib.applying(placed))
        } else {
            leaves.addEllipse(in: CGRect(x: tip.x - s + sway, y: tip.y - s * 0.7, width: s * 2, height: s * 1.4))
        }
    }
    context.fill(leaves, with: .color(swiftUIColor(leaf, opacity: 0.75)))
    if detail >= 2 {
        context.stroke(leaves, with: .color(graphite.opacity(0.35)), lineWidth: 0.4)
        context.stroke(veins, with: .color(graphite.opacity(0.3)), lineWidth: 0.35)
    }
}

/// A tree's base seen from above: root flares spreading into the soil, a ring
/// of bark and the pale cut wood with its growth rings.
private func drawStump(in context: GraphicsContext, cell: Int, center: CGPoint, radius r: CGFloat, moss: CGFloat, detail: Int = 0) {
    let bark = Color(red: 0.40, green: 0.28, blue: 0.17)

    // Buttress roots: tapered wedges reaching out beyond the trunk.
    let flares = 4 + Int(cellHash(cell, 600) * 3)
    var roots = Path()
    for k in 0..<flares {
        let a = Double(k) / Double(flares) * 2 * .pi + cellHash(cell, 610 + k) * 0.8
        let len = r * CGFloat(1.5 + cellHash(cell, 620 + k) * 0.7)
        let side = 0.35
        roots.move(to: CGPoint(x: center.x + r * 0.8 * cos(a - side), y: center.y + r * 0.8 * sin(a - side)))
        roots.addQuadCurve(to: CGPoint(x: center.x + len * cos(a), y: center.y + len * sin(a)),
                           control: CGPoint(x: center.x + r * 1.15 * cos(a - side * 0.4), y: center.y + r * 1.15 * sin(a - side * 0.4)))
        roots.addQuadCurve(to: CGPoint(x: center.x + r * 0.8 * cos(a + side), y: center.y + r * 0.8 * sin(a + side)),
                           control: CGPoint(x: center.x + r * 1.15 * cos(a + side * 0.4), y: center.y + r * 1.15 * sin(a + side * 0.4)))
        roots.closeSubpath()
    }
    context.fill(roots, with: .color(bark))
    context.sketch(roots, seed: cellHash(cell, 1), width: 0.5, opacity: 0.4)

    // Slightly irregular bark outline.
    let outline = Path { path in
        let steps = 12
        for k in 0...steps {
            let a = Double(k) / Double(steps) * 2 * .pi
            let rr = r * CGFloat(0.93 + 0.12 * cellHash(cell, 640 + k % steps))
            let q = CGPoint(x: center.x + rr * cos(a), y: center.y + rr * sin(a))
            if k == 0 { path.move(to: q) } else { path.addLine(to: q) }
        }
        path.closeSubpath()
    }
    context.fill(outline, with: .color(bark))

    // Cut wood with growth rings around a slightly off-centre heart.
    let wood = r * 0.78
    context.fill(Path(ellipseIn: CGRect(x: center.x - wood, y: center.y - wood, width: wood * 2, height: wood * 2)),
                 with: .color(Color(red: 0.86, green: 0.72, blue: 0.50)))
    let heart = CGPoint(x: center.x + wood * CGFloat(cellHash(cell, 650) - 0.5) * 0.25,
                        y: center.y + wood * CGFloat(cellHash(cell, 651) - 0.5) * 0.25)
    var rings = Path()
    let ringCount = 3 + detail * 4
    for k in 1...ringCount {
        let rr = wood * CGFloat(k) / CGFloat(ringCount + 1)
        rings.addEllipse(in: CGRect(x: heart.x - rr, y: heart.y - rr, width: rr * 2, height: rr * 2))
    }
    context.stroke(rings, with: .color(Color(red: 0.55, green: 0.38, blue: 0.22).opacity(0.7)), lineWidth: 0.5)
    if detail > 0 {
        // Drying cracks running out from the heart.
        var cracks = Path()
        for k in 0..<(2 + detail * 2) {
            let a = cellHash(cell, 660 + k) * 2 * .pi
            cracks.move(to: heart)
            cracks.addLine(to: CGPoint(x: heart.x + wood * 0.9 * cos(a), y: heart.y + wood * 0.9 * sin(a)))
        }
        context.stroke(cracks, with: .color(graphite.opacity(0.4)), lineWidth: 0.5)
    }
    context.sketch(outline, seed: cellHash(cell, 2), width: 0.7, opacity: 0.6)

    if moss > 0.3 {
        context.stroke(outline, with: .color(Layer.moss.color.opacity(Double(moss))), lineWidth: 1.5)
    }
}

// MARK: - Layer (top-down) view

struct LayerCanvas: View {
    let model: GameModel
    let stratum: Stratum
    /// How many strata above and below the active one are drawn.
    var depthRange = 2
    /// Like a microscope's focal plane: the neighbouring strata are only
    /// faint, strongly blurred veils around the sharp active stratum.
    var faintNeighbours = false
    /// Zoom the view starts at, so the first look already shows some detail.
    var initialZoom: CGFloat = 1
    /// Stops redrawing while the view is covered (e.g. during a microbe dive).
    var paused = false

    /// Pan offset from dragging (when not positioning by touch).
    @State private var pan: CGSize = .zero
    @State private var panAtDragStart: CGSize?
    /// Pinch / button zoom on top of the base framing; more detail appears as it grows.
    @State private var userZoom: CGFloat = 1
    @State private var zoomAtGestureStart: CGFloat?

    private static let zoom: CGFloat = 1.3
    private static let zoomRange: ClosedRange<CGFloat> = 1...6

    /// Projects map coordinates onto the screen for a stratum `depth` steps
    /// below (positive) or above (negative) the active one. Nearer strata are
    /// larger and move faster when panning – classic parallax.
    private struct Camera {
        let center: CGPoint
        let focus: SIMD2<Float>
        let scale: CGFloat
        let shift: CGSize
        /// Ambient sway that only moves the strata above and below, so the
        /// active one stays put under the player's finger.
        var sway: CGSize = .zero

        func scale(at depth: Int) -> CGFloat { scale * (1 - 0.08 * CGFloat(depth)) }

        func point(_ p: SIMD2<Float>, depth: Int = 0) -> CGPoint {
            let s = scale(at: depth), parallax = 1 - 0.25 * CGFloat(depth)
            return CGPoint(x: center.x + CGFloat(p.x - focus.x) * s + shift.width * parallax + sway.width * (parallax - 1),
                           y: center.y + CGFloat(p.y - focus.y) * s + shift.height * parallax + sway.height * (parallax - 1))
        }

        func mapRect(depth: Int) -> CGRect {
            let origin = point(.zero, depth: depth)
            let s = scale(at: depth)
            return CGRect(x: origin.x, y: origin.y, width: s, height: s * CGFloat(Terrain.mapHeight))
        }

        /// Map coordinate under a screen point on the active stratum.
        func mapPoint(_ screen: CGPoint) -> SIMD2<Float> {
            SIMD2(Float((screen.x - center.x - shift.width) / scale) + focus.x,
                  Float((screen.y - center.y - shift.height) / scale) + focus.y)
        }
    }

    var body: some View {
        GeometryReader { proxy in
            TimelineView(.animation(minimumInterval: 1 / 20, paused: paused)) { timeline in
                let time = timeline.date.timeIntervalSinceReferenceDate
                let camera = camera(in: proxy.size, time: time)
                ZStack {
                    Canvas { context, size in
                        drawStrata(in: context, size: size, camera: camera, time: time)
                    }
                    .watercolorWash(time: time)
                    // Devices stay crisp on top of the painting.
                    Canvas { context, _ in
                        drawDevices(in: context, camera: camera, time: time)
                    }
                }
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: model.manualPositioning ? 0 : 4)
                    .onChanged { value in
                        if model.manualPositioning {
                            model.moveManually(to: camera(in: proxy.size, time: nil).mapPoint(value.location))
                        } else {
                            let start = panAtDragStart ?? pan
                            panAtDragStart = start
                            pan = clampedPan(CGSize(width: start.width + value.translation.width,
                                                    height: start.height + value.translation.height), in: proxy.size)
                        }
                    }
                    .onEnded { _ in panAtDragStart = nil }
            )
            .simultaneousGesture(
                MagnifyGesture()
                    .onChanged { value in
                        guard !model.manualPositioning else { return }
                        let start = zoomAtGestureStart ?? userZoom
                        zoomAtGestureStart = start
                        setZoom(start * value.magnification, in: proxy.size)
                    }
                    .onEnded { _ in zoomAtGestureStart = nil }
            )
            .overlay(alignment: .bottomLeading) {
                if !model.manualPositioning {
                    zoomControls(in: proxy.size)
                }
            }
            .onAppear { setZoom(initialZoom, in: proxy.size) }
        }
        .clipped()
    }

    private func zoomControls(in size: CGSize) -> some View {
        HStack(spacing: 6) {
            Button {
                withAnimation(.easeInOut(duration: 0.25)) { setZoom(userZoom / 1.5, in: size) }
            } label: {
                Image(systemName: "minus.magnifyingglass")
            }
            .disabled(userZoom <= Self.zoomRange.lowerBound)
            .accessibilityLabel("Zoom out")
            Text("\(userZoom, format: .number.precision(.fractionLength(1)))×")
                .font(.caption.monospacedDigit())
                .frame(minWidth: 34)
            Button {
                withAnimation(.easeInOut(duration: 0.25)) { setZoom(userZoom * 1.5, in: size) }
            } label: {
                Image(systemName: "plus.magnifyingglass")
            }
            .disabled(userZoom >= Self.zoomRange.upperBound)
            .accessibilityLabel("Zoom in")
        }
        .buttonStyle(.bordered)
        .padding(6)
        .background(.regularMaterial, in: .capsule)
        .padding(8)
    }

    /// Zooms about the view centre, keeping the point there in place.
    private func setZoom(_ zoom: CGFloat, in size: CGSize) {
        let new = min(max(zoom, Self.zoomRange.lowerBound), Self.zoomRange.upperBound)
        let ratio = new / userZoom
        userZoom = new
        pan = clampedPan(CGSize(width: pan.width * ratio, height: pan.height * ratio), in: size)
    }

    /// Lets the user pan far enough to reach every edge of the map at the current zoom.
    private func clampedPan(_ pan: CGSize, in size: CGSize) -> CGSize {
        let fit = min(size.width, size.height / CGFloat(Terrain.mapHeight))
        let mapWidth = fit * Self.zoom * userZoom
        let limitX = max(size.width * 0.35, mapWidth / 2)
        let limitY = max(size.width * 0.35, mapWidth * CGFloat(Terrain.mapHeight) / 2)
        return CGSize(width: min(max(pan.width, -limitX), limitX), height: min(max(pan.height, -limitY), limitY))
    }

    private func camera(in size: CGSize, time: Double?) -> Camera {
        let fit = min(size.width, size.height / CGFloat(Terrain.mapHeight))
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        let sway = time.map { CGSize(width: sin($0 * 0.37) * 60, height: cos($0 * 0.29) * 40) } ?? .zero
        if model.manualPositioning {
            // Show the whole map with a still active layer, so a finger maps
            // steadily onto it; only the neighbouring strata sway.
            return Camera(center: center, focus: Terrain.mapCenter, scale: fit, shift: .zero, sway: sway)
        }
        // Follow the local device, with a slow ambient drift of the camera.
        let device = model.me?.position ?? Terrain.mapCenter
        let focus = Terrain.mapCenter + (device - Terrain.mapCenter) * 0.7
        var shift = pan
        if let time {
            shift.width += CGFloat(sin(time * 0.13)) * 14
            shift.height += CGFloat(cos(time * 0.10)) * 9
        }
        return Camera(center: center, focus: focus, scale: fit * Self.zoom * userZoom, shift: shift, sway: sway)
    }

    private func drawStrata(in context: GraphicsContext, size: CGSize, camera: Camera, time: Double) {
        context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(paperColor))
        guard let terrain = model.terrain else { return }
        let active = stratum.rawValue
        let groundDepth = Stratum.ground.rawValue - active

        // Deeper strata first: they shine through gaps in the active one, out of focus.
        for depth in stride(from: depthRange, through: 1, by: -1) {
            guard let below = Stratum(rawValue: active + depth) else { continue }
            context.drawLayer { layer in
                layer.addFilter(.blur(radius: CGFloat(depth) * (faintNeighbours ? 7 : 3.5)))
                layer.opacity = faintNeighbours ? 0.35 : (depth == 1 ? 0.95 : 0.8)
                // Filters and opacity apply per drawing operation, so composite the stratum first.
                layer.drawLayer { content in
                    drawStratum(below, depth: depth, in: content, terrain: terrain, camera: camera, time: time)
                }
            }
        }

        // The active stratum, sharp, with a pencil border.
        drawStratum(stratum, depth: 0, in: context, terrain: terrain, camera: camera, time: time)
        context.sketch(Path(camera.mapRect(depth: 0)), seed: 0.3, width: 1.2, opacity: 0.7)
        if abs(groundDepth) > depthRange {
            drawAnimals(in: context, camera: camera, depth: 0, time: time, opacity: 0.3)
        }

        // Strata above float over it as misty, blurred veils.
        for depth in stride(from: -1, through: -depthRange, by: -1) {
            guard let above = Stratum(rawValue: active + depth) else { continue }
            context.drawLayer { layer in
                layer.addFilter(.blur(radius: CGFloat(-depth) * (faintNeighbours ? 9 : 4)))
                layer.opacity = faintNeighbours ? 0.18 : (depth == -1 ? 0.28 : 0.13)
                layer.drawLayer { content in
                    drawStratum(above, depth: depth, in: content, terrain: terrain, camera: camera, time: time)
                }
            }
        }
    }

    private func drawStratum(_ stratum: Stratum, depth: Int, in context: GraphicsContext, terrain: Terrain,
                             camera: Camera, time: Double) {
        if let image = model.stratumImages[stratum] {
            context.draw(Image(decorative: image, scale: 1).interpolation(.high), in: camera.mapRect(depth: depth))
        }
        let cs = camera.scale(at: depth) * CGFloat(Terrain.cellSize)
        let viewport = CGRect(x: 0, y: 0, width: camera.center.x * 2, height: camera.center.y * 2)
        drawSprites(for: stratum, in: context, field: model.field, terrain: terrain, cellSize: cs,
                    viewport: viewport, time: time) {
            camera.point($0, depth: depth)
        }
        if stratum == .ground {
            drawAnimals(in: context, camera: camera, depth: depth, time: time, opacity: depth == 0 ? 1 : 0.8)
        }
    }

    /// Large omnivores live on the ground stratum.
    private func drawAnimals(in context: GraphicsContext, camera: Camera, depth: Int, time: Double, opacity: Double) {
        for animal in model.animals where animal.status != .absent {
            let p = camera.point(animalPosition(animal, time: time), depth: depth)
            if animal.resident {
                context.stroke(Path(ellipseIn: CGRect(x: p.x - 17, y: p.y - 17, width: 34, height: 34)),
                               with: .color(highlightInk.opacity(opacity)), lineWidth: 2)
            }
            let grow = sqrt(userZoom)
            context.drawEmoji(animal.species.emoji, at: p, size: (animal.resident ? 26 : 20) * grow, opacity: opacity * (animal.resident ? 1 : 0.75))
        }
    }

    private func drawDevices(in context: GraphicsContext, camera: Camera, time: Double) {
        for player in model.players {
            guard let position = player.position, let aspect = player.aspect else { continue }
            let center = camera.point(position)
            let onThisLayer = player.stratum == stratum
            let r = CGFloat(Ecosystem.influenceRadius * player.stratum.radiusFactor) * camera.scale
            let isMe = player.id == model.localID
            let circle = Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2))
            if onThisLayer {
                context.fill(circle, with: .color(aspect.color.opacity(0.12)))
                context.stroke(circle, with: .color(aspect.color.opacity(0.9)), lineWidth: isMe ? 3 : 1.5)
            } else {
                context.stroke(circle, with: .color(aspect.color.opacity(0.45)), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
            }
            let pulse = isMe ? 1 + 0.08 * sin(time * 4) : 1
            let badge = 26 * pulse
            let disc = Path(ellipseIn: CGRect(x: center.x - badge / 2, y: center.y - badge / 2, width: badge, height: badge))
            context.fill(disc, with: .color(aspect.color))
            context.stroke(disc, with: .color(graphite), lineWidth: 1)
            context.drawSymbol(aspect.symbol, at: center, size: 13, color: .white)
            let label = "\(player.name)\(player.locating ? " (locating…)" : "") · \(player.stratum.title)"
            context.draw(Text(label).font(.caption2.bold()).foregroundStyle(graphite), at: CGPoint(x: center.x, y: center.y + 22))
        }
    }
}

// MARK: - Section (vertical cut) view

struct SectionCanvas: View {
    let model: GameModel
    /// Stops redrawing while the view is covered (e.g. during a microbe dive).
    var paused = false

    /// Relative heights of the strata bands, top to bottom.
    private static let bandHeights: [Stratum: CGFloat] = [
        .air: 0.13, .treetops: 0.15, .branches: 0.12, .stems: 0.13,
        .ground: 0.07, .topsoil: 0.13, .roots: 0.14, .deepSoil: 0.13,
    ]

    private typealias Bands = [Stratum: (y: CGFloat, h: CGFloat)]

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 15, paused: paused)) { timeline in
            let time = timeline.date.timeIntervalSinceReferenceDate
            ZStack {
                Canvas { context, size in
                    drawFocused(in: context, size: size, time: time)
                }
                .watercolorWash(time: time)
                Canvas { context, size in
                    drawAnnotations(in: context, size: size, time: time)
                }
            }
        }
    }

    private func bands(height: CGFloat, top: CGFloat) -> Bands {
        var result: Bands = [:]
        var y = top
        for stratum in Stratum.allCases {
            let h = (SectionCanvas.bandHeights[stratum] ?? 0.12) * height
            result[stratum] = (y, h)
            y += h
        }
        return result
    }

    private var row: Int {
        let rowY = model.me?.position?.y ?? Terrain.mapCenter.y
        return min(max(Int(rowY / Terrain.cellSize), 0), Terrain.rows - 1)
    }

    private static let left: CGFloat = 70

    /// Draws the section once per band, clipped to that band and blurred by
    /// its distance from your active stratum.
    private func drawFocused(in context: GraphicsContext, size: CGSize, time: Double) {
        context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(paperColor))
        guard model.terrain != nil else { return }
        let bands = bands(height: size.height - 20, top: 10)
        let active = model.stratum.rawValue
        for stratum in Stratum.allCases {
            guard let band = bands[stratum] else { continue }
            let distance = abs(stratum.rawValue - active)
            context.drawLayer { layer in
                layer.clip(to: Path(CGRect(x: 0, y: band.y, width: size.width, height: band.h + 0.5)))
                if distance > 0 {
                    layer.addFilter(.blur(radius: CGFloat(min(distance, 3)) * 1.4))
                }
                // Filters apply per drawing operation, so composite the band first.
                layer.drawLayer { band in
                    drawSection(in: band, size: size, bands: bands, time: time)
                }
            }
        }
    }

    private func drawSection(in context: GraphicsContext, size: CGSize, bands: Bands, time: Double) {
        guard let terrain = model.terrain else { return }
        let field = model.field
        let row = row
        let left = Self.left
        let width = size.width - left - 10
        let colW = width / CGFloat(Terrain.columns)

        for stratum in Stratum.allCases {
            guard let band = bands[stratum] else { continue }
            for column in 0..<Terrain.columns {
                let cell = row * Terrain.columns + column
                // Seen from the side, the space above the river is open sky.
                let shown = terrain.kinds[cell] == .river && stratum.rawValue < Stratum.ground.rawValue ? .air : stratum
                let rgb = StratumPalette.mix(StratumPalette.color(for: shown, cell: cell, field: field, terrain: terrain),
                                             StratumPalette.paper, 0.2)
                // Overlap neighbouring columns so no paper seams show through.
                context.fill(Path(CGRect(x: left + CGFloat(column) * colW - 1, y: band.y, width: colW + 2, height: band.h)),
                             with: .color(swiftUIColor(rgb)))
            }
            var divider = Path()
            divider.move(to: CGPoint(x: left, y: band.y))
            divider.addLine(to: CGPoint(x: left + width, y: band.y))
            context.stroke(divider, with: .color(graphite.opacity(stratum == .topsoil ? 0.6 : 0.15)), lineWidth: stratum == .topsoil ? 2 : 0.5)
        }

        guard let air = bands[.air], let tops = bands[.treetops], let branches = bands[.branches], let stems = bands[.stems],
              let ground = bands[.ground], let topsoil = bands[.topsoil], let roots = bands[.roots], let deep = bands[.deepSoil]
        else { return }

        // Parallax backdrop: a misty, blurred row of trees further back in the
        // woods, drifting more slowly than the cut in front.
        let backRow = max(row - 4, 0)
        let drift = CGFloat(sin(time * 0.12)) * colW * 0.6
        context.drawLayer { back in
            back.addFilter(.blur(radius: 2.5))
            back.opacity = 0.35
            back.drawLayer { trees in
                for column in 0..<Terrain.columns {
                    let cell = backRow * Terrain.columns + column
                    let canopy = CGFloat(field[.canopy, cell])
                    guard terrain.kinds[cell] != .river, canopy > 0.15, cellHash(cell, 9) < 0.6 else { continue }
                    let x = left + (CGFloat(column) + 0.5) * colW + drift
                    let health = Float(field[.rootHealth, cell])
                    let crown = StratumPalette.mix(SIMD3(0.72, 0.62, 0.24), SIMD3(0.18, 0.42, 0.24), health * 1.3)
                    trees.fill(Path(CGRect(x: x - colW * 0.12, y: tops.y + tops.h * 0.6, width: colW * 0.24, height: ground.y - tops.y - tops.h * 0.6)),
                               with: .color(Color(red: 0.45, green: 0.36, blue: 0.28)))
                    let crownW = colW * (1.0 + canopy * 1.4), crownH = tops.h * (0.5 + canopy * 0.7)
                    trees.fill(Path(ellipseIn: CGRect(x: x - crownW / 2, y: tops.y + tops.h * 0.9 - crownH, width: crownW, height: crownH)),
                               with: .color(swiftUIColor(crown)))
                }
            }
        }

        for column in 0..<Terrain.columns {
            let cell = row * Terrain.columns + column
            let x = left + (CGFloat(column) + 0.5) * colW
            func v(_ layer: Layer) -> CGFloat { CGFloat(field[layer, cell]) }
            let h = cellHash(cell, 1)

            if terrain.kinds[cell] == .river {
                let water = Path(CGRect(x: x - colW / 2, y: ground.y, width: colW + 0.5, height: ground.h + topsoil.h * 0.6))
                context.fill(water, with: .color(Color(red: 0.32, green: 0.55, blue: 0.82)))
                continue
            }

            // Groundwater level in the deep band.
            let level = deep.h * v(.waterTable)
            context.fill(Path(CGRect(x: x - colW / 2, y: deep.y + deep.h - level, width: colW + 0.5, height: level)),
                         with: .color(Color(red: 0.30, green: 0.50, blue: 0.84).opacity(0.7)))

            // Trees: trunk through stems and branches, crown in the treetops, roots below.
            if v(.canopy) > 0.15 && h < 0.55 {
                let health = v(.rootHealth)
                let trunkW = colW * (0.25 + v(.shelter) * 0.3)
                let trunk = Path(CGRect(x: x - trunkW / 2, y: branches.y, width: trunkW, height: ground.y + ground.h * 0.5 - branches.y))
                context.fill(trunk, with: .color(Color(red: 0.42, green: 0.30, blue: 0.18)))
                context.sketch(trunk, seed: h, width: 0.6)
                var limbs = Path()
                for k in 0..<3 {
                    let y = branches.y + branches.h * (0.25 + 0.3 * CGFloat(k))
                    let dir: CGFloat = k % 2 == 0 ? 1 : -1
                    limbs.move(to: CGPoint(x: x, y: y + branches.h * 0.15))
                    limbs.addLine(to: CGPoint(x: x + dir * colW * 1.1, y: y))
                }
                context.stroke(limbs, with: .color(Color(red: 0.36, green: 0.26, blue: 0.16)), lineWidth: 1.5)
                let crownColor = StratumPalette.mix(SIMD3(0.72, 0.62, 0.24), SIMD3(0.10, 0.45, 0.14), Float(health) * 1.3)
                let crownW = colW * (1.2 + v(.canopy) * 1.6)
                let crownH = tops.h * (0.4 + v(.canopy) * 0.6)
                let crown = Path(ellipseIn: CGRect(x: x - crownW / 2, y: tops.y + tops.h - crownH, width: crownW, height: crownH))
                context.fill(crown, with: .color(swiftUIColor(crownColor, opacity: 0.85)))
                context.sketch(crown, seed: h)
                if v(.lichen) > 0.25 {
                    context.fill(Path(ellipseIn: CGRect(x: x + trunkW / 2 - 1, y: stems.y + stems.h * 0.3, width: 3, height: 5)),
                                 with: .color(Layer.lichen.color))
                }
                // Root system: longer and paler-gold when healthy, short and grey when damaged.
                let rootColor = health > 0.45 ? Color(red: 0.88, green: 0.74, blue: 0.48) : Color(red: 0.45, green: 0.42, blue: 0.40)
                let depth = (topsoil.h + roots.h * health) * 0.95
                var rootPath = Path()
                for k in -2...2 {
                    rootPath.move(to: CGPoint(x: x, y: ground.y + ground.h))
                    rootPath.addQuadCurve(to: CGPoint(x: x + CGFloat(k) * colW * 0.9, y: ground.y + ground.h + depth * (1 - 0.15 * CGFloat(abs(k)))),
                                          control: CGPoint(x: x + CGFloat(k) * colW * 0.2, y: ground.y + ground.h + depth * 0.6))
                }
                context.stroke(rootPath, with: .color(rootColor), lineWidth: 1 + health * 1.5)
            }

            // Fungal threads in the root zone.
            if v(.fungi) > 0.25 {
                var thread = Path()
                let y = roots.y + roots.h * CGFloat(0.3 + 0.4 * h)
                thread.move(to: CGPoint(x: x - colW / 2, y: y))
                thread.addLine(to: CGPoint(x: x + colW / 2, y: y + 2))
                context.stroke(thread, with: .color(.white.opacity(Double(v(.fungi)))), style: StrokeStyle(lineWidth: 0.8, dash: [2, 1]))
            }
            // Moles in the topsoil.
            if Double(v(.moles)) > cellHash(cell, 4) * 0.8 + 0.15 {
                let p = CGPoint(x: x + CGFloat(sin(time * 0.5 + h * 9)) * colW * 0.3, y: topsoil.y + topsoil.h * 0.5)
                context.fill(Path(ellipseIn: CGRect(x: p.x - 4, y: p.y - 2.5, width: 8, height: 5)), with: .color(Color(white: 0.15)))
            }
            // Ground life.
            if v(.ferns) > 0.2 {
                var fern = Path()
                fern.move(to: CGPoint(x: x - 3, y: ground.y + ground.h))
                fern.addQuadCurve(to: CGPoint(x: x + 3, y: ground.y - ground.h * v(.ferns)), control: CGPoint(x: x - 4, y: ground.y))
                context.stroke(fern, with: .color(Layer.ferns.color), lineWidth: 1.5)
            }
            if v(.moss) > 0.2 {
                context.fill(Path(CGRect(x: x - colW / 2, y: ground.y + ground.h - 3, width: colW, height: 3)),
                             with: .color(Layer.moss.color.opacity(Double(v(.moss)))))
            }
            if Double(v(.mice)) > cellHash(cell, 5) * 0.8 + 0.2 {
                let p = CGPoint(x: x + CGFloat(sin(time * 1.4 + h * 20)) * colW * 0.4, y: ground.y + ground.h * 0.6)
                context.fill(Path(ellipseIn: CGRect(x: p.x - 3, y: p.y - 2, width: 6, height: 4)), with: .color(Layer.mice.color))
            }
            if Double(v(.beetles)) > cellHash(cell, 6) * 0.8 + 0.15 {
                let p = CGPoint(x: x + 2, y: stems.y + stems.h * CGFloat(0.5 + 0.4 * sin(time * 0.4 + h * 10)))
                context.fill(Path(ellipseIn: CGRect(x: p.x - 1.5, y: p.y - 2, width: 3, height: 4)), with: .color(Layer.beetles.color))
            }
            if Double(v(.spiders)) > cellHash(cell, 7) * 0.8 + 0.2 {
                let c = CGPoint(x: x, y: branches.y + branches.h * 0.5)
                context.stroke(Path(ellipseIn: CGRect(x: c.x - 5, y: c.y - 5, width: 10, height: 10)), with: .color(.white.opacity(0.7)), lineWidth: 0.6)
            }
            if Double(v(.moths)) > cellHash(cell, 8) * 0.8 + 0.15 {
                let p = CGPoint(x: x + CGFloat(sin(time * 2 + h * 30)) * colW, y: air.y + air.h * CGFloat(0.5 + 0.35 * cos(time * 1.5 + h * 17)))
                context.fill(Path(ellipseIn: CGRect(x: p.x - 3, y: p.y - 1.5, width: 6, height: 3)), with: .color(Layer.moths.color))
            }
        }

        // Animals near this cut, standing on the ground band.
        let rowY = model.me?.position?.y ?? Terrain.mapCenter.y
        for animal in model.animals where animal.status != .absent {
            let p = animalPosition(animal, time: time)
            let nearness = max(0, 1 - Double(abs(p.y - rowY)) / 0.2)
            context.drawEmoji(animal.species.emoji,
                              at: CGPoint(x: left + CGFloat(p.x) * width, y: ground.y - 4),
                              size: animal.resident ? 24 : 18, opacity: 0.3 + 0.7 * nearness)
        }
    }

    /// Stratum labels and device markers, crisp above the painting.
    private func drawAnnotations(in context: GraphicsContext, size: CGSize, time: Double) {
        guard model.terrain != nil else { return }
        let bands = bands(height: size.height - 20, top: 10)
        let left = Self.left
        let width = size.width - left - 10
        let rowY = model.me?.position?.y ?? Terrain.mapCenter.y

        for stratum in Stratum.allCases {
            guard let band = bands[stratum] else { continue }
            let isMine = stratum == model.stratum
            context.draw(Text(stratum.title).font(.caption2.weight(isMine ? .heavy : .medium)).foregroundStyle(isMine ? highlightInk : graphite),
                         at: CGPoint(x: left - 6, y: band.y + band.h / 2), anchor: .trailing)
        }

        for player in model.players {
            guard let position = player.position, let aspect = player.aspect, let band = bands[player.stratum] else { continue }
            let nearness = max(0.25, 1 - Double(abs(position.y - rowY)) / 0.2)
            let center = CGPoint(x: left + CGFloat(position.x) * width, y: band.y + band.h / 2)
            var marker = context
            marker.opacity = nearness
            let disc = Path(ellipseIn: CGRect(x: center.x - 12, y: center.y - 12, width: 24, height: 24))
            marker.fill(disc, with: .color(aspect.color))
            marker.stroke(disc, with: .color(graphite), lineWidth: 1)
            marker.drawSymbol(aspect.symbol, at: center, size: 12, color: .white)
            if player.id == model.localID {
                marker.stroke(Path(ellipseIn: CGRect(x: center.x - 15, y: center.y - 15, width: 30, height: 30)), with: .color(highlightInk), lineWidth: 2)
            }
        }
    }
}
