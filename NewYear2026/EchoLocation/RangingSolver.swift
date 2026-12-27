//
//  RangingSolver.swift
//  NewYear2026
//
//  Turns chirp arrival times into pairwise distances (two-way acoustic
//  ranging) and pairwise distances into 2D positions (multilateration via
//  classical multidimensional scaling plus least-squares refinement).
//

import Foundation
import simd

nonisolated struct DevicePair: Hashable, Sendable {
    let a: String
    let b: String

    init(_ x: String, _ y: String) {
        (a, b) = x < y ? (x, y) : (y, x)
    }
}

nonisolated struct RangingSolver: Sendable {
    static let speedOfSound = 343.0
    /// Approximate speaker-to-microphone distance inside one device (metres).
    static let selfPathLength = 0.06
    static let historyLength = 5

    private var history: [DevicePair: [Double]] = [:]

    /// Two-way ranging (as in "BeepBeep"): device A hears its own chirp at
    /// T_A(A) and B's at T_A(B); device B likewise. Clock offsets cancel:
    ///   d = c/2 · [(T_A(B) − T_A(A)) − (T_B(B) − T_B(A))] + (d_AA + d_BB)/2
    mutating func ingest(reports: [String: [String: Double]]) {
        let ids = Array(reports.keys)
        for i in 0..<ids.count {
            for j in (i + 1)..<ids.count {
                let a = ids[i], b = ids[j]
                guard let aa = reports[a]?[a], let ab = reports[a]?[b],
                      let bb = reports[b]?[b], let ba = reports[b]?[a] else { continue }
                let distance = RangingSolver.speedOfSound / 2 * ((ab - aa) - (bb - ba)) + RangingSolver.selfPathLength
                guard distance > 0.01, distance < 5 else { continue }
                var values = history[DevicePair(a, b), default: []]
                values.append(distance)
                if values.count > RangingSolver.historyLength { values.removeFirst() }
                history[DevicePair(a, b)] = values
            }
        }
    }

    /// Forgets measurements involving devices that left.
    mutating func retain(only ids: Set<String>) {
        history = history.filter { ids.contains($0.key.a) && ids.contains($0.key.b) }
    }

    /// Median-filtered distance per pair, robust against single bad chirps.
    var distances: [DevicePair: Double] {
        history.compactMapValues { values in
            guard !values.isEmpty else { return nil }
            let sorted = values.sorted()
            return sorted[sorted.count / 2]
        }
    }
}

nonisolated enum Trilateration {
    /// Computes 2D positions (metres) for `ids` that best match the measured
    /// distances, aligned (rotation/reflection/translation) to the previous
    /// solution so the layout doesn't spin around between rounds.
    static func solve(ids: [String], distances: [DevicePair: Double], previous: [String: SIMD2<Double>]) -> [String: SIMD2<Double>] {
        let n = ids.count
        guard n > 0 else { return [:] }
        if n == 1 { return [ids[0]: previous[ids[0]] ?? .zero] }

        // Distance matrix; unknown pairs get the average known distance.
        let known = distances.filter { ids.contains($0.key.a) && ids.contains($0.key.b) }
        let fallback = known.isEmpty ? 0.3 : known.values.reduce(0, +) / Double(known.count)
        var d = [[Double]](repeating: [Double](repeating: 0, count: n), count: n)
        for i in 0..<n {
            for j in 0..<n where i != j {
                d[i][j] = known[DevicePair(ids[i], ids[j])] ?? fallback
            }
        }

        var points = classicalMDS(d)
        refine(&points, d: d, known: { i, j in known[DevicePair(ids[i], ids[j])] != nil })
        var result: [String: SIMD2<Double>] = [:]
        for (i, id) in ids.enumerated() { result[id] = points[i] }
        return align(result, to: previous)
    }

    /// Classical MDS: double-centre the squared distances and take the two
    /// leading eigenvectors (found by power iteration with deflation).
    private static func classicalMDS(_ d: [[Double]]) -> [SIMD2<Double>] {
        let n = d.count
        var b = [[Double]](repeating: [Double](repeating: 0, count: n), count: n)
        var rowMean = [Double](repeating: 0, count: n)
        var total = 0.0
        for i in 0..<n {
            for j in 0..<n {
                let sq = d[i][j] * d[i][j]
                rowMean[i] += sq / Double(n)
                total += sq / Double(n * n)
            }
        }
        for i in 0..<n {
            for j in 0..<n {
                b[i][j] = -0.5 * (d[i][j] * d[i][j] - rowMean[i] - rowMean[j] + total)
            }
        }

        var coordinates = [[Double]](repeating: [Double](repeating: 0, count: n), count: 2)
        for k in 0..<2 {
            var v = (0..<n).map { Double($0 + 1) * (k == 0 ? 1 : -1) + 0.37 * Double(k) }
            var lambda = 0.0
            for _ in 0..<200 {
                var w = [Double](repeating: 0, count: n)
                for i in 0..<n { for j in 0..<n { w[i] += b[i][j] * v[j] } }
                let norm = sqrt(w.reduce(0) { $0 + $1 * $1 })
                guard norm > 1e-12 else { break }
                lambda = norm
                v = w.map { $0 / norm }
            }
            let scale = sqrt(max(lambda, 0))
            coordinates[k] = v.map { $0 * scale }
            // Deflate so the next iteration finds the second eigenvector.
            for i in 0..<n { for j in 0..<n { b[i][j] -= lambda * v[i] * v[j] } }
        }
        return (0..<n).map { SIMD2(coordinates[0][$0], coordinates[1][$0]) }
    }

    /// Gradient descent on the stress of the measured (known) distances.
    private static func refine(_ points: inout [SIMD2<Double>], d: [[Double]], known: (Int, Int) -> Bool) {
        let n = points.count
        for _ in 0..<300 {
            var gradient = [SIMD2<Double>](repeating: .zero, count: n)
            for i in 0..<n {
                for j in 0..<n where i != j {
                    let weight = known(i, j) ? 1.0 : 0.1
                    let delta = points[i] - points[j]
                    let current = max(simd_length(delta), 1e-6)
                    gradient[i] += weight * (current - d[i][j]) * delta / current
                }
            }
            for i in 0..<n { points[i] -= 0.1 * gradient[i] }
        }
    }

    /// Procrustes alignment (with optional reflection) onto shared devices of the previous layout.
    private static func align(_ new: [String: SIMD2<Double>], to old: [String: SIMD2<Double>]) -> [String: SIMD2<Double>] {
        let common = new.keys.filter { old[$0] != nil }
        guard !common.isEmpty else { return new }
        let newCentroid = common.reduce(SIMD2<Double>.zero) { $0 + new[$1]! } / Double(common.count)
        let oldCentroid = common.reduce(SIMD2<Double>.zero) { $0 + old[$1]! } / Double(common.count)
        guard common.count >= 2 else {
            return new.mapValues { $0 - newCentroid + oldCentroid }
        }

        func bestRotation(reflect: Bool) -> (angle: Double, error: Double) {
            var dot = 0.0, cross = 0.0
            for id in common {
                var p = new[id]! - newCentroid
                if reflect { p.x = -p.x }
                let q = old[id]! - oldCentroid
                dot += p.x * q.x + p.y * q.y
                cross += p.x * q.y - p.y * q.x
            }
            let angle = atan2(cross, dot)
            var error = 0.0
            for id in common {
                var p = new[id]! - newCentroid
                if reflect { p.x = -p.x }
                let rotated = SIMD2(p.x * cos(angle) - p.y * sin(angle), p.x * sin(angle) + p.y * cos(angle))
                error += simd_length_squared(rotated - (old[id]! - oldCentroid))
            }
            return (angle, error)
        }

        let plain = bestRotation(reflect: false)
        let mirrored = bestRotation(reflect: true)
        let reflect = mirrored.error < plain.error
        let angle = reflect ? mirrored.angle : plain.angle
        return new.mapValues { value in
            var p = value - newCentroid
            if reflect { p.x = -p.x }
            return SIMD2(p.x * cos(angle) - p.y * sin(angle), p.x * sin(angle) + p.y * cos(angle)) + oldCentroid
        }
    }
}
