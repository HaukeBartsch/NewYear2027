//
//  StratumPalette.swift
//  NewYear2026
//
//  Colours each map cell for each stratum and bakes the result into a small
//  CGImage per stratum, which the views draw smoothly scaled (top-down) or
//  skewed into the volumetric stack.
//

import CoreGraphics
import Foundation

nonisolated enum StratumPalette {
    typealias RGB = SIMD3<Float>

    static func mix(_ a: RGB, _ b: RGB, _ t: Float) -> RGB { a + (b - a) * clamp(t) }

    static func color(for stratum: Stratum, cell: Int, field: EcoField, terrain: Terrain) -> RGB {
        func v(_ layer: Layer) -> Float { field[layer, cell] }
        let kind = terrain.kinds[cell]
        let water = RGB(0.20, 0.45, 0.78)

        switch stratum {
        case .air:
            if kind == .river { return RGB(0.55, 0.75, 0.95) }
            var c = mix(RGB(0.62, 0.80, 0.97), RGB(0.93, 0.95, 0.98), v(.moisture) * 0.6)
            c = mix(c, RGB(0.98, 0.88, 0.60), v(.moths) * 0.6)
            return c

        case .treetops:
            if kind == .river { return water }
            // Healthy crowns are deep green; ailing ones yellow-brown.
            let crown = mix(RGB(0.62, 0.55, 0.22), RGB(0.12, 0.42, 0.16), v(.rootHealth) * 1.3)
            var c = mix(RGB(0.42, 0.36, 0.24), crown, v(.canopy) * 1.2)
            c = mix(c, RGB(0.72, 0.80, 0.66), v(.lichen) * 0.35)
            return c

        case .branches:
            if kind == .river { return water }
            var c = mix(RGB(0.48, 0.42, 0.34), RGB(0.30, 0.26, 0.20), v(.shelter))
            c = mix(c, RGB(0.28, 0.45, 0.22), v(.canopy) * 0.4)
            c = mix(c, RGB(0.75, 0.75, 0.78), v(.spiders) * 0.55)
            c = mix(c, RGB(0.72, 0.80, 0.62), v(.lichen) * 0.4)
            return c

        case .stems:
            if kind == .river { return water }
            var c = mix(RGB(0.55, 0.48, 0.36), RGB(0.35, 0.25, 0.16), v(.canopy))
            c = mix(c, RGB(0.42, 0.62, 0.22), v(.moss) * 0.5)
            c = mix(c, RGB(0.66, 0.48, 0.30), v(.deadwood) * 0.5)
            c = mix(c, RGB(0.28, 0.35, 0.62), v(.beetles) * 0.5)
            return c

        case .ground:
            if kind == .river { return water }
            let base: RGB = kind == .clearing ? RGB(0.58, 0.64, 0.32) : (kind == .bank ? RGB(0.42, 0.40, 0.28) : RGB(0.36, 0.30, 0.19))
            var c = mix(base, RGB(0.70, 0.66, 0.38), max(0, 0.3 - v(.moisture)) * 2)
            c = mix(c, RGB(0.32, 0.58, 0.20), v(.moss) * 0.8)
            c = mix(c, RGB(0.14, 0.44, 0.20), v(.ferns) * 0.7)
            c = mix(c, RGB(0.88, 0.55, 0.72), v(.flowers) * 0.45)
            c = mix(c, RGB(0.30, 0.38, 0.48), smoothstep(0.8, 1, v(.moisture)) * 0.6)
            return c

        case .topsoil:
            if kind == .river { return RGB(0.24, 0.26, 0.30) }
            var c = mix(RGB(0.52, 0.42, 0.30), RGB(0.24, 0.16, 0.10), v(.soil))
            c = mix(c, RGB(0.80, 0.50, 0.22), v(.bacteria) * 0.35)
            c = mix(c, RGB(0.48, 0.30, 0.26), v(.moles) * 0.4)
            c = c * (1 - 0.2 * v(.moisture))
            return c

        case .roots:
            if kind == .river { return RGB(0.22, 0.24, 0.30) }
            var c = mix(RGB(0.30, 0.26, 0.24), RGB(0.82, 0.68, 0.42), v(.rootHealth))
            c = mix(c, RGB(0.92, 0.90, 0.84), v(.fungi) * 0.45)
            return c

        case .deepSoil:
            if kind == .river { return RGB(0.14, 0.30, 0.60) }
            return mix(RGB(0.50, 0.44, 0.38), RGB(0.18, 0.36, 0.70), v(.waterTable))
        }
    }

    /// Watercolour paper tone that the washes are thinned towards.
    static let paper = RGB(0.96, 0.93, 0.86)

    /// How much of the layers below shine through: the airy strata are thin
    /// washes, canopy gaps let you look down, soil is opaque.
    static func opacity(for stratum: Stratum, cell: Int, field: EcoField) -> Float {
        switch stratum {
        case .air: 0.18 + 0.35 * field[.moisture, cell] * 0.6 + 0.3 * field[.moths, cell]
        case .treetops: 0.15 + 0.8 * field[.canopy, cell]
        case .branches: 0.25 + 0.55 * field[.shelter, cell]
        case .stems: 0.3 + 0.5 * field[.canopy, cell]
        default: 1
        }
    }

    /// A columns × rows RGBA image of one stratum (premultiplied alpha).
    static func image(for stratum: Stratum, field: EcoField, terrain: Terrain) -> CGImage? {
        let width = Terrain.columns, height = Terrain.rows
        var pixels = [UInt8](repeating: 255, count: width * height * 4)
        for cell in 0..<Terrain.cellCount {
            // Thin the pigment a little towards the paper, like a transparent wash.
            let c = mix(color(for: stratum, cell: cell, field: field, terrain: terrain), paper, 0.18)
            let a = clamp(opacity(for: stratum, cell: cell, field: field))
            let i = cell * 4
            pixels[i] = UInt8(clamp(c.x) * a * 255)
            pixels[i + 1] = UInt8(clamp(c.y) * a * 255)
            pixels[i + 2] = UInt8(clamp(c.z) * a * 255)
            pixels[i + 3] = UInt8(a * 255)
        }
        guard let provider = CGDataProvider(data: Data(pixels) as CFData) else { return nil }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                       space: CGColorSpaceCreateDeviceRGB(),
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
}
