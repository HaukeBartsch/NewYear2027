//
//  Terrain.swift
//  NewYear2026
//
//  Deterministic generation of the woodland map: a meandering river and
//  four randomly placed open clearings inside the forest.
//

import Foundation
import simd

/// SplitMix64 – a tiny deterministic generator so every device can rebuild
/// the identical map from the shared seed.
nonisolated struct SeededRandom: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    mutating func float(in range: ClosedRange<Float>) -> Float {
        Float.random(in: range, using: &self)
    }
}

nonisolated enum CellKind: UInt8, Sendable {
    case forest, river, bank, clearing
}

nonisolated struct Clearing: Sendable {
    let center: SIMD2<Float>
    let radius: Float
}

/// The static landscape. Map coordinates: x in 0...1, y in 0...mapHeight.
nonisolated struct Terrain: Sendable {
    static let columns = 40
    static let rows = 28
    static let cellCount = columns * rows
    static let cellSize: Float = 1 / Float(columns)
    static let mapHeight: Float = Float(rows) / Float(columns)
    static let mapCenter = SIMD2<Float>(0.5, mapHeight / 2)

    let seed: UInt64
    let kinds: [CellKind]
    let riverDistance: [Float]
    let riverPoints: [SIMD2<Float>]
    let riverHalfWidth: Float
    let clearings: [Clearing]
    /// Baselines that the dynamic layers relax towards.
    let baseMoisture: [Float]
    let baseShelter: [Float]
    /// Leaf cover of fully healthy trees.
    let baseCanopy: [Float]
    /// Natural groundwater level, highest near the river.
    let baseWater: [Float]

    init(seed: UInt64) {
        self.seed = seed
        var rng = SeededRandom(seed: seed)
        let h = Terrain.mapHeight

        // River: a sum of two sine waves crossing the map from left to right.
        let y0 = rng.float(in: h * 0.3 ... h * 0.7)
        let a1 = rng.float(in: 0.04 ... 0.09), f1 = rng.float(in: 0.8 ... 1.6), p1 = rng.float(in: 0 ... 6.28)
        let a2 = rng.float(in: 0.01 ... 0.03), f2 = rng.float(in: 2.5 ... 4.0), p2 = rng.float(in: 0 ... 6.28)
        var points: [SIMD2<Float>] = []
        for i in 0...60 {
            let x = Float(i) / 60
            let y = y0 + a1 * sin(2 * .pi * f1 * x + p1) + a2 * sin(2 * .pi * f2 * x + p2)
            points.append(SIMD2(x, min(max(y, 0.06), h - 0.06)))
        }
        riverPoints = points
        riverHalfWidth = 0.022

        // Distance of every cell center to the river polyline.
        var distances = [Float](repeating: 1, count: Terrain.cellCount)
        for cell in 0..<Terrain.cellCount {
            let p = Terrain.center(of: cell)
            var best: Float = .greatestFiniteMagnitude
            for i in 0..<(points.count - 1) {
                best = min(best, Terrain.distance(from: p, toSegment: points[i], points[i + 1]))
            }
            distances[cell] = best
        }
        riverDistance = distances

        // Four clearings that neither touch the river nor each other.
        var found: [Clearing] = []
        var attempts = 0
        while found.count < 4 && attempts < 2000 {
            attempts += 1
            let r = rng.float(in: 0.06 ... 0.09)
            let c = SIMD2(rng.float(in: r + 0.03 ... 1 - r - 0.03), rng.float(in: r + 0.03 ... h - r - 0.03))
            let riverClear = points.allSatisfy { simd_distance($0, c) > r + 0.05 }
            let apart = found.allSatisfy { simd_distance($0.center, c) > $0.radius + r + 0.06 }
            if riverClear && apart || attempts > 1500 && riverClear {
                found.append(Clearing(center: c, radius: r))
            }
        }
        clearings = found

        var kinds = [CellKind](repeating: .forest, count: Terrain.cellCount)
        var moisture = [Float](repeating: 0, count: Terrain.cellCount)
        var shelter = [Float](repeating: 0, count: Terrain.cellCount)
        var canopy = [Float](repeating: 0, count: Terrain.cellCount)
        var water = [Float](repeating: 0, count: Terrain.cellCount)
        for cell in 0..<Terrain.cellCount {
            let p = Terrain.center(of: cell)
            let d = distances[cell]
            if d < riverHalfWidth + Terrain.cellSize * 0.35 {
                kinds[cell] = .river
            } else if d < riverHalfWidth + 0.04 {
                kinds[cell] = .bank
            } else if found.contains(where: { simd_distance($0.center, p) < $0.radius }) {
                kinds[cell] = .clearing
            }
            moisture[cell] = 0.18 + 0.5 * max(0, 1 - d / 0.25)
            water[cell] = 0.12 + 0.6 * max(0, 1 - d / 0.2)
            switch kinds[cell] {
            case .river: shelter[cell] = 0; canopy[cell] = 0; moisture[cell] = 1; water[cell] = 1
            case .bank: shelter[cell] = 0.15; canopy[cell] = 0.4
            case .clearing: shelter[cell] = 0.05; canopy[cell] = 0.05
            case .forest: shelter[cell] = 0.3; canopy[cell] = 0.85
            }
        }
        self.kinds = kinds
        baseMoisture = moisture
        baseShelter = shelter
        baseCanopy = canopy
        baseWater = water
    }

    // MARK: Geometry helpers

    static func column(of cell: Int) -> Int { cell % columns }
    static func row(of cell: Int) -> Int { cell / columns }

    static func center(of cell: Int) -> SIMD2<Float> {
        SIMD2((Float(column(of: cell)) + 0.5) * cellSize, (Float(row(of: cell)) + 0.5) * cellSize)
    }

    static func cell(at p: SIMD2<Float>) -> Int {
        let c = min(max(Int(p.x / cellSize), 0), columns - 1)
        let r = min(max(Int(p.y / cellSize), 0), rows - 1)
        return r * columns + c
    }

    static func distance(from p: SIMD2<Float>, toSegment a: SIMD2<Float>, _ b: SIMD2<Float>) -> Float {
        let ab = b - a
        let t = min(max(simd_dot(p - a, ab) / max(simd_length_squared(ab), 1e-9), 0), 1)
        return simd_distance(p, a + t * ab)
    }

    static func clampToMap(_ p: SIMD2<Float>) -> SIMD2<Float> {
        SIMD2(min(max(p.x, 0.03), 0.97), min(max(p.y, 0.03), mapHeight - 0.03))
    }
}
