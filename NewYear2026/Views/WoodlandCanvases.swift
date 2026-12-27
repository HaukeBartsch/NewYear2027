//
//  WoodlandCanvases.swift
//  NewYear2026
//
//  Three ways to look at the volumetric woods, drawn as pencil sketches washed
//  with watercolour (see Watercolor.metal):
//  • Volume  – all eight strata as an exploded, tilted stack of slices.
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
                         cellSize cs: CGFloat, time: Double, point: (SIMD2<Float>) -> CGPoint) {
    for cell in 0..<Terrain.cellCount where terrain.kinds[cell] != .river {
        let center = point(Terrain.center(of: cell))
        let h = cellHash(cell, 1)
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
            if h < 0.5 && v(.shelter) > 0.2 {
                var branch = Path()
                let angle = h * 12
                branch.move(to: CGPoint(x: center.x - cs * 0.5 * cos(angle), y: center.y - cs * 0.5 * sin(angle)))
                branch.addQuadCurve(to: CGPoint(x: center.x + cs * 0.5 * cos(angle), y: center.y + cs * 0.5 * sin(angle)),
                                    control: CGPoint(x: center.x + cs * 0.15, y: center.y - cs * 0.1))
                context.stroke(branch, with: .color(Color(red: 0.36, green: 0.27, blue: 0.18)), lineWidth: cs * 0.1)
                context.sketch(branch, seed: h, width: 0.6)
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

// MARK: - Layer (top-down) view

struct LayerCanvas: View {
    let model: GameModel
    let stratum: Stratum

    /// Pan offset from dragging (when not positioning by touch).
    @State private var pan: CGSize = .zero
    @State private var panAtDragStart: CGSize?

    private static let zoom: CGFloat = 1.3
    /// How many strata above and below the active one are drawn.
    private static let depthRange = 2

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
            TimelineView(.animation(minimumInterval: 1 / 20)) { timeline in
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
                            let limit = proxy.size.width * 0.35
                            pan = CGSize(width: min(max(start.width + value.translation.width, -limit), limit),
                                         height: min(max(start.height + value.translation.height, -limit), limit))
                        }
                    }
                    .onEnded { _ in panAtDragStart = nil }
            )
        }
        .clipped()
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
        return Camera(center: center, focus: focus, scale: fit * Self.zoom, shift: shift, sway: sway)
    }

    private func drawStrata(in context: GraphicsContext, size: CGSize, camera: Camera, time: Double) {
        context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(paperColor))
        guard let terrain = model.terrain else { return }
        let active = stratum.rawValue
        let groundDepth = Stratum.ground.rawValue - active

        // Deeper strata first: they shine through gaps in the active one, out of focus.
        for depth in stride(from: Self.depthRange, through: 1, by: -1) {
            guard let below = Stratum(rawValue: active + depth) else { continue }
            context.drawLayer { layer in
                layer.addFilter(.blur(radius: CGFloat(depth) * 3.5))
                layer.opacity = depth == 1 ? 0.95 : 0.8
                // Filters and opacity apply per drawing operation, so composite the stratum first.
                layer.drawLayer { content in
                    drawStratum(below, depth: depth, in: content, terrain: terrain, camera: camera, time: time)
                }
            }
        }

        // The active stratum, sharp, with a pencil border.
        drawStratum(stratum, depth: 0, in: context, terrain: terrain, camera: camera, time: time)
        context.sketch(Path(camera.mapRect(depth: 0)), seed: 0.3, width: 1.2, opacity: 0.7)
        if abs(groundDepth) > Self.depthRange {
            drawAnimals(in: context, camera: camera, depth: 0, time: time, opacity: 0.3)
        }

        // Strata above float over it as misty, blurred veils.
        for depth in stride(from: -1, through: -Self.depthRange, by: -1) {
            guard let above = Stratum(rawValue: active + depth) else { continue }
            context.drawLayer { layer in
                layer.addFilter(.blur(radius: CGFloat(-depth) * 4))
                layer.opacity = depth == -1 ? 0.28 : 0.13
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
        drawSprites(for: stratum, in: context, field: model.field, terrain: terrain, cellSize: cs, time: time) {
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
            context.drawEmoji(animal.species.emoji, at: p, size: animal.resident ? 26 : 20, opacity: opacity * (animal.resident ? 1 : 0.75))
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

// MARK: - Volume (exploded stack) view

struct VolumeCanvas: View {
    let model: GameModel
    let onSelect: (Stratum) -> Void

    /// Horizontal pan from dragging; upper slices move further (parallax).
    @State private var pan: CGFloat = 0
    @State private var panAtDragStart: CGFloat?

    private struct Layout {
        let width: CGFloat
        let origin: CGPoint
        let gap: CGFloat
        let squash: CGFloat = 0.42
        let shear: CGFloat = 0.45
        /// Camera offset; each slice moves by `shift × parallax(stratum)`.
        var shift: CGFloat = 0

        /// Air (nearest the viewer above) moves most, deep soil the opposite way.
        func parallax(for stratum: Stratum) -> CGFloat {
            0.6 - 1.2 * CGFloat(stratum.rawValue) / CGFloat(Stratum.allCases.count - 1)
        }

        func left(of stratum: Stratum) -> CGFloat { origin.x + shift * parallax(for: stratum) }

        func top(of stratum: Stratum) -> CGFloat {
            // A little extra space between the ground and the underground strata.
            origin.y + CGFloat(stratum.rawValue) * gap + (stratum.isUnderground ? gap * 0.35 : 0)
        }

        func transform(for stratum: Stratum) -> CGAffineTransform {
            CGAffineTransform(a: width, b: 0, c: width * shear, d: width * squash, tx: left(of: stratum), ty: top(of: stratum))
        }

        func point(_ p: SIMD2<Float>, in stratum: Stratum) -> CGPoint {
            CGPoint(x: CGFloat(p.x), y: CGFloat(p.y)).applying(transform(for: stratum))
        }

        /// Map coordinate under a screen point on the given slice, if inside it.
        func mapPoint(_ screen: CGPoint, in stratum: Stratum) -> SIMD2<Float>? {
            let p = screen.applying(transform(for: stratum).inverted())
            guard p.x >= 0, p.x <= 1, p.y >= 0, p.y <= CGFloat(Terrain.mapHeight) else { return nil }
            return SIMD2(Float(p.x), Float(p.y))
        }

        func shifted(by amount: CGFloat) -> Layout {
            var copy = self
            copy.shift = amount
            return copy
        }
    }

    private func layout(for size: CGSize) -> Layout {
        let h = CGFloat(Terrain.mapHeight)
        let shear: CGFloat = 0.45, squash: CGFloat = 0.42, gapRatio: CGFloat = 0.15
        let totalWidthRatio = 1 + h * shear
        let totalHeightRatio = gapRatio * 7.35 + h * squash
        let width = min(size.width * 0.85 / totalWidthRatio, size.height * 0.94 / totalHeightRatio)
        let origin = CGPoint(x: (size.width - width * totalWidthRatio) / 2 + 30,
                             y: (size.height - width * totalHeightRatio) / 2)
        return Layout(width: width, origin: origin, gap: width * gapRatio)
    }

    var body: some View {
        GeometryReader { proxy in
            let base = layout(for: proxy.size)
            TimelineView(.animation(minimumInterval: 1 / 15)) { timeline in
                let time = timeline.date.timeIntervalSinceReferenceDate
                let layout = base.shifted(by: pan + CGFloat(sin(time * 0.2)) * 10)
                ZStack {
                    Canvas { context, size in
                        drawSlices(in: context, size: size, layout: layout, time: time)
                    }
                    .watercolorWash(time: time)
                    Canvas { context, _ in
                        drawAnnotations(in: context, layout: layout)
                    }
                }
            }
            .contentShape(Rectangle())
            .gesture(SpatialTapGesture().onEnded { value in
                // Upper slices sit in front, so test from the top down.
                let layout = base.shifted(by: pan)
                if let hit = Stratum.allCases.first(where: { layout.mapPoint(value.location, in: $0) != nil }) {
                    onSelect(hit)
                }
            })
            .simultaneousGesture(
                DragGesture(minimumDistance: 8)
                    .onChanged { value in
                        let start = panAtDragStart ?? pan
                        panAtDragStart = start
                        pan = min(max(start + value.translation.width, -120), 120)
                    }
                    .onEnded { _ in panAtDragStart = nil }
            )
        }
    }

    private func drawSlices(in context: GraphicsContext, size: CGSize, layout: Layout, time: Double) {
        context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(paperColor))
        let selected = model.stratum
        let mapRect = CGRect(x: 0, y: 0, width: 1, height: CGFloat(Terrain.mapHeight))

        // Back to front: deep soil first, air last. Slices further from the
        // selected one are out of focus.
        for stratum in Stratum.allCases.reversed() {
            let transform = layout.transform(for: stratum)
            let distance = abs(stratum.rawValue - selected.rawValue)
            context.drawLayer { layer in
                if distance > 0 {
                    layer.addFilter(.blur(radius: min(CGFloat(distance) * 1.2, 5)))
                }
                layer.opacity = stratum == selected ? 1 : 0.9
                // Filters and opacity apply per drawing operation, so composite the slice first.
                layer.drawLayer { slice in
                    drawSlice(stratum, in: slice, transform: transform, mapRect: mapRect, layout: layout,
                              selected: stratum == selected, time: time)
                }
            }
        }
    }

    private func drawSlice(_ stratum: Stratum, in slice: GraphicsContext, transform: CGAffineTransform, mapRect: CGRect,
                           layout: Layout, selected: Bool, time: Double) {
        // A soft shadow on the paper beneath each slice.
        let outline = Path(mapRect).applying(transform)
        slice.fill(outline.applying(CGAffineTransform(translationX: 4, y: 5)), with: .color(graphite.opacity(0.08)))
        if let image = model.stratumImages[stratum] {
            var inner = slice
            inner.concatenate(transform)
            inner.draw(Image(decorative: image, scale: 1).interpolation(.high), in: mapRect)
        }
        slice.sketch(outline, seed: Double(stratum.rawValue) / 8, width: selected ? 2 : 0.9, opacity: selected ? 0.9 : 0.5)
        if selected {
            slice.stroke(outline, with: .color(highlightInk), lineWidth: 2)
        }

        // Devices working on this stratum.
        for player in model.players where player.stratum == stratum {
            guard let position = player.position, let aspect = player.aspect else { continue }
            let r = Ecosystem.influenceRadius * stratum.radiusFactor
            let disc = Path(ellipseIn: CGRect(x: CGFloat(position.x - r), y: CGFloat(position.y - r),
                                              width: CGFloat(r * 2), height: CGFloat(r * 2))).applying(transform)
            slice.fill(disc, with: .color(aspect.color.opacity(0.3)))
            slice.stroke(disc, with: .color(aspect.color), lineWidth: player.id == model.localID ? 2.5 : 1.2)
        }

        if stratum == .ground {
            for animal in model.animals where animal.status != .absent {
                let p = layout.point(animalPosition(animal, time: time), in: .ground)
                slice.drawEmoji(animal.species.emoji, at: CGPoint(x: p.x, y: p.y - 8), size: animal.resident ? 20 : 15,
                                opacity: animal.resident ? 1 : 0.7)
            }
        }
    }

    /// Labels, device pillars and markers, kept crisp above the painting.
    private func drawAnnotations(in context: GraphicsContext, layout: Layout) {
        let selected = model.stratum
        for stratum in Stratum.allCases {
            let labelPoint = CGPoint(x: layout.left(of: stratum) - 6, y: layout.top(of: stratum) + 6)
            context.draw(Text(stratum.title).font(.caption2.weight(stratum == selected ? .heavy : .medium))
                            .foregroundStyle(stratum == selected ? highlightInk : graphite),
                         at: labelPoint, anchor: .trailing)
        }

        // Vertical "pillars" show where each device sits through all strata.
        for player in model.players {
            guard let position = player.position, let aspect = player.aspect else { continue }
            let top = layout.point(position, in: .air)
            let bottom = layout.point(position, in: .deepSoil)
            var pillar = Path()
            pillar.move(to: top)
            pillar.addLine(to: bottom)
            context.stroke(pillar, with: .color(aspect.color.opacity(0.8)), style: StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
            let marker = layout.point(position, in: player.stratum)
            let disc = Path(ellipseIn: CGRect(x: marker.x - 11, y: marker.y - 11, width: 22, height: 22))
            context.fill(disc, with: .color(aspect.color))
            context.stroke(disc, with: .color(graphite), lineWidth: 1)
            context.drawSymbol(aspect.symbol, at: marker, size: 11, color: .white)
            context.draw(Text(player.name).font(.caption2.bold()).foregroundStyle(graphite),
                         at: CGPoint(x: top.x, y: top.y - 10))
        }
    }
}

// MARK: - Section (vertical cut) view

struct SectionCanvas: View {
    let model: GameModel

    /// Relative heights of the strata bands, top to bottom.
    private static let bandHeights: [Stratum: CGFloat] = [
        .air: 0.13, .treetops: 0.15, .branches: 0.12, .stems: 0.13,
        .ground: 0.07, .topsoil: 0.13, .roots: 0.14, .deepSoil: 0.13,
    ]

    private typealias Bands = [Stratum: (y: CGFloat, h: CGFloat)]

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 15)) { timeline in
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
