//
//  Ecosystem.swift
//  NewYear2026
//
//  The volumetric woodland food web.
//
//  Players apply their aspect at one stratum (air … deep soil). That nudges
//  environment layers (moisture, light, canopy, groundwater, soil, …) and
//  organisms directly. The key feedback loop runs vertically:
//
//    groundwater + fungi + soil + moles  →  root health
//    root health  →  canopy  →  shade, shelter, light on the ground
//    shade + moisture  →  moss, ferns   ·   light + flowers  →  moths, mice
//    deadwood + moisture  →  bacteria, fungi, beetles  →  soil, spiders, moles
//
//  The abundance and diversity of all of this decides whether the large
//  omnivores move in permanently.
//

import Foundation
import simd

/// One device's aspect acting at a map position and stratum.
nonisolated struct Influence: Sendable {
    let aspect: Aspect
    let stratum: Stratum
    let position: SIMD2<Float>
}

/// Per-cell values for every layer, stored layer-major.
nonisolated struct EcoField: Sendable {
    var values: [Float]

    init() {
        values = [Float](repeating: 0, count: Layer.allCases.count * Terrain.cellCount)
    }

    subscript(layer: Layer, cell: Int) -> Float {
        get { values[layer.rawValue * Terrain.cellCount + cell] }
        set { values[layer.rawValue * Terrain.cellCount + cell] = newValue }
    }

    /// Mean of a layer over all non-river cells (forest cells only if requested).
    func landMean(_ layer: Layer, terrain: Terrain, forestOnly: Bool = false) -> Float {
        var sum: Float = 0
        var count: Float = 0
        for cell in 0..<Terrain.cellCount {
            let kind = terrain.kinds[cell]
            guard kind != .river, !forestOnly || kind == .forest else { continue }
            sum += self[layer, cell]
            count += 1
        }
        return count > 0 ? sum / count : 0
    }

    /// Mean of a layer within `radius` of a point.
    func mean(_ layer: Layer, near point: SIMD2<Float>, radius: Float, terrain: Terrain) -> Float {
        var sum: Float = 0
        var count: Float = 0
        for cell in 0..<Terrain.cellCount where terrain.kinds[cell] != .river {
            guard simd_distance(Terrain.center(of: cell), point) < radius else { continue }
            sum += self[layer, cell]
            count += 1
        }
        return count > 0 ? sum / count : 0
    }

    /// 8-bit quantised form for compact network transfer.
    func quantized() -> Data {
        Data(values.map { UInt8(min(max($0, 0), 1) * 255 + 0.5) })
    }

    init?(quantized data: Data) {
        guard data.count == Layer.allCases.count * Terrain.cellCount else { return nil }
        values = data.map { Float($0) / 255 }
    }
}

nonisolated struct Ecosystem: Sendable {
    /// Radius (map units) over which a device's aspect acts.
    static let influenceRadius: Float = 0.17
    /// Number of permanent residents needed to win.
    static let residentsToWin = Omnivore.allCases.count

    let terrain: Terrain
    var field: EcoField
    var animals: [AnimalState]
    var elapsed: Double = 0
    var won = false
    var log: [String] = []

    init(terrain: Terrain) {
        self.terrain = terrain
        field = EcoField()
        animals = Omnivore.allCases.map { AnimalState(species: $0) }
        for cell in 0..<Terrain.cellCount {
            field[.moisture, cell] = terrain.baseMoisture[cell]
            field[.waterTable, cell] = terrain.baseWater[cell]
            guard terrain.kinds[cell] != .river else { continue }
            // The woods start out ailing: damaged roots and thinned crowns.
            field[.rootHealth, cell] = 0.22
            field[.canopy, cell] = terrain.baseCanopy[cell] * 0.5
            field[.light, cell] = 0.95 - 0.75 * field[.canopy, cell]
            field[.shelter, cell] = terrain.baseShelter[cell] * 0.6
            field[.deadwood, cell] = terrain.kinds[cell] == .forest ? 0.1 : 0.04
            field[.soil, cell] = 0.15
            field[.flowers, cell] = terrain.kinds[cell] == .clearing ? 0.1 : 0.02
            for organism in Layer.organisms {
                field[organism, cell] = 0.02
            }
        }
    }

    init(terrain: Terrain, field: EcoField, animals: [AnimalState], elapsed: Double, won: Bool, log: [String]) {
        self.terrain = terrain
        self.field = field
        self.animals = animals
        self.elapsed = elapsed
        self.won = won
        self.log = log
    }

    // MARK: Simulation step

    /// Advances the simulation by `dt` seconds under the given device influences.
    mutating func step(dt: Float, influences: [Influence]) {
        elapsed += Double(dt)
        let n = Terrain.cellCount
        let boost = boostMaps(influences)
        let old = field

        func B(_ layer: Layer, _ cell: Int) -> Float { boost[layer.rawValue * n + cell] }

        for cell in 0..<n {
            let kind = terrain.kinds[cell]
            if kind == .river {
                field[.moisture, cell] = 1
                field[.waterTable, cell] = 1
                field[.light, cell] = 0.95
                continue
            }

            let m = old[.moisture, cell], l = old[.light, cell], dw = old[.deadwood, cell]
            let so = old[.soil, cell], fl = old[.flowers, cell], sh = old[.shelter, cell]
            let can = old[.canopy, cell], wt = old[.waterTable, cell], rh = old[.rootHealth, cell]
            let bac = old[.bacteria, cell], fun = old[.fungi, cell], moss = old[.moss, cell]
            let lich = old[.lichen, cell], fern = old[.ferns, cell], beet = old[.beetles, cell]
            let moth = old[.moths, cell], spid = old[.spiders, cell], mice = old[.mice, cell], mole = old[.moles, cell]

            let wet = smoothstep(0.15, 0.55, m)
            let waterlog = smoothstep(0.80, 0.97, m)

            // --- Deep soil & roots ------------------------------------------
            let wtTarget = clamp(terrain.baseWater[cell] + B(.waterTable, cell) + 0.1 * (m - 0.4))
            // Drought-stressed roots need groundwater; away from the river
            // that only comes from players' rain reaching the deep layers.
            let waterForRoots = smoothstep(0.3, 0.7, 0.7 * wt + 0.3 * m)
            let rhTarget = clamp((0.2 + 0.4 * fun + 0.3 * so + 0.2 * mole) * waterForRoots * (1 - 0.7 * waterlog) * 1.25
                                 + B(.rootHealth, cell))
            field[.waterTable, cell] = relax(wt, wtTarget, 0.05, dt)
            field[.rootHealth, cell] = relax(rh, rhTarget, 0.04, dt)

            // --- Trees: healthy roots grow full crowns -----------------------
            let canTarget = clamp(terrain.baseCanopy[cell] * (0.25 + 0.75 * rh) + B(.canopy, cell))
            field[.canopy, cell] = relax(can, canTarget, 0.05, dt)
            let lTarget = clamp(0.95 - 0.75 * can + B(.light, cell))
            field[.light, cell] = relax(l, lTarget, 0.15, dt)
            let shTarget = clamp(terrain.baseShelter[cell] * 0.5 + 0.45 * can * (0.3 + 0.7 * rh) + B(.shelter, cell))
            field[.shelter, cell] = relax(sh, shTarget, 0.04, dt)

            // --- Ground & topsoil environment --------------------------------
            // Moss holds water; strong light dries the floor.
            let mTarget = clamp(terrain.baseMoisture[cell] + B(.moisture, cell) + 0.12 * moss
                                + 0.15 * (wt - 0.4) - 0.3 * max(0, l - 0.55))
            field[.moisture, cell] = relax(m, mTarget, 0.15, dt)
            let openness: Float = kind == .clearing ? 1 : (kind == .bank ? 0.5 : 0.15)
            let flTarget = clamp((0.15 * openness + B(.flowers, cell)) * bell(l, 0.75, 0.45) * (1 - waterlog) * (0.4 + 0.6 * wet)
                                 + 0.25 * moth * l)
            field[.flowers, cell] = relax(fl, flTarget, 0.08, dt)
            // Ailing trees shed branches; bacteria and fungi break wood down.
            field[.deadwood, cell] = clamp(dw + dt * (0.08 * B(.deadwood, cell) + 0.003 * (1 - rh) * can
                                                      - 0.035 * (bac + 0.7 * fun) * dw - 0.001 * dw))
            field[.soil, cell] = clamp(so + dt * (0.045 * B(.soil, cell) + 0.012 * (bac + 0.5 * fun) * dw + 0.003 * mole
                                                  + 0.002 * moss - 0.004 * so - 0.012 * waterlog * so))

            // --- Organisms: habitat suitability (0...1) ----------------------
            let hBacteria = clamp((0.1 + 0.6 * dw + 0.4 * so) * wet + B(.bacteria, cell))
            let hFungi = clamp((0.15 + 0.35 * rh + 0.3 * dw + 0.25 * so) * wet * (1 - 0.5 * waterlog) * 1.2 + B(.fungi, cell))
            let hMoss = clamp(wet * (1 - 0.75 * l) * (0.4 + 0.35 * bac + 0.35 * dw) * (1 - 0.4 * waterlog) * 1.3 + B(.moss, cell))
            let hLichen = clamp((0.2 + 0.5 * sh + 0.3 * can) * (0.35 + 0.65 * l) * (1 - 0.8 * waterlog) * (0.6 + 0.4 * wet)
                                + B(.lichen, cell))
            let hFerns = clamp(wet * (0.3 + 0.8 * so) * bell(l, 0.45, 0.32) * (1 - 0.6 * waterlog) + B(.ferns, cell))
            let hBeetles = clamp((0.6 * dw + 0.3 * bac + 0.25 * moss) * (0.5 + 0.5 * wet) * (1 - 0.5 * waterlog) * 1.5
                                 + B(.beetles, cell))
            let hMoths = clamp((0.5 * fl + 0.3 * lich + 0.2 * fern + 0.15 * can) * (0.4 + 0.6 * l) * 1.5 + B(.moths, cell))
            let hSpiders = clamp((0.55 * beet + 0.55 * moth) * (0.35 + 0.3 * fern + 0.25 * sh + 0.2 * can) * 1.6
                                 + B(.spiders, cell))
            let hMice = clamp((0.45 * fl + 0.3 * beet + 0.4 * fern) * (0.5 + 0.25 * moss + 0.35 * sh) * (1 - 0.7 * waterlog) * 1.5
                              + B(.mice, cell))
            let hMoles = clamp(so * (0.4 + 0.7 * bac) * (1 - waterlog) * (0.5 + 0.5 * wet) * 1.8 + B(.moles, cell))

            // Logistic-style growth towards the habitat value, spreading from
            // neighbouring cells, and predation.
            field[.bacteria, cell] = grow(bac, hBacteria, 0.25, dt, spread: neighborMean(old, .bacteria, cell), mobility: 0.05)
            field[.fungi, cell] = grow(fun, hFungi, 0.08, dt, spread: neighborMean(old, .fungi, cell), mobility: 0.05)
            field[.moss, cell] = grow(moss, hMoss, 0.12, dt, spread: neighborMean(old, .moss, cell), mobility: 0.04)
            field[.lichen, cell] = grow(lich, hLichen, 0.06, dt, spread: neighborMean(old, .lichen, cell), mobility: 0.02)
            field[.ferns, cell] = grow(fern, hFerns, 0.10, dt, spread: neighborMean(old, .ferns, cell), mobility: 0.04)
            field[.beetles, cell] = clamp(grow(beet, hBeetles, 0.15, dt, spread: neighborMean(old, .beetles, cell), mobility: 0.10)
                                          - dt * 0.03 * beet * (spid + 0.6 * mice + 0.4 * mole))
            field[.moths, cell] = clamp(grow(moth, hMoths, 0.18, dt, spread: neighborMean(old, .moths, cell), mobility: 0.20)
                                        - dt * 0.03 * moth * spid)
            field[.spiders, cell] = grow(spid, hSpiders, 0.12, dt, spread: neighborMean(old, .spiders, cell), mobility: 0.08)
            field[.mice, cell] = grow(mice, hMice, 0.12, dt, spread: neighborMean(old, .mice, cell), mobility: 0.12)
            field[.moles, cell] = grow(mole, hMoles, 0.10, dt, spread: neighborMean(old, .moles, cell), mobility: 0.06)
        }

        updateAnimals(dt: dt)
    }

    /// Result of a Microbe Dive: cleaner, nutrient-rich water lets bacteria and
    /// fungi flourish around each point, which also feeds the soil and roots.
    mutating func applyMicrobeBoost(at points: [SIMD2<Float>], strength: Float, by player: String) {
        let radius: Float = 0.12
        for point in points {
            for cell in 0..<Terrain.cellCount where terrain.kinds[cell] != .river {
                let d = simd_distance(Terrain.center(of: cell), point)
                guard d < radius else { continue }
                let falloff = (1 - d / radius) * strength
                field[.bacteria, cell] = clamp(field[.bacteria, cell] + 0.4 * falloff)
                field[.fungi, cell] = clamp(field[.fungi, cell] + 0.3 * falloff)
                field[.soil, cell] = clamp(field[.soil, cell] + 0.15 * falloff)
                field[.rootHealth, cell] = clamp(field[.rootHealth, cell] + 0.1 * falloff)
            }
        }
        appendLog("🦠 \(player)'s microbe dive enriched the soil in \(points.count) places.")
    }

    /// Sum of all aspect effects per layer and cell, weighted by distance falloff.
    private func boostMaps(_ influences: [Influence]) -> [Float] {
        let n = Terrain.cellCount
        var maps = [Float](repeating: 0, count: Layer.allCases.count * n)
        for influence in influences {
            let effects = influence.stratum.effects(of: influence.aspect)
            let radius = Ecosystem.influenceRadius * influence.stratum.radiusFactor
            let r2 = radius * radius
            for cell in 0..<n {
                let d2 = simd_distance_squared(Terrain.center(of: cell), influence.position)
                guard d2 < r2 else { continue }
                let strength = 1 - d2 / r2
                for (layer, amount) in effects {
                    maps[layer.rawValue * n + cell] += amount * strength
                }
            }
        }
        return maps
    }

    private func neighborMean(_ f: EcoField, _ layer: Layer, _ cell: Int) -> Float {
        let c = Terrain.column(of: cell), r = Terrain.row(of: cell)
        var sum: Float = 0, count: Float = 0
        for (dc, dr) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
            let nc = c + dc, nr = r + dr
            guard nc >= 0, nc < Terrain.columns, nr >= 0, nr < Terrain.rows else { continue }
            let neighbor = nr * Terrain.columns + nc
            guard terrain.kinds[neighbor] != .river else { continue }
            sum += f[layer, neighbor]
            count += 1
        }
        return count > 0 ? sum / count : f[layer, cell]
    }

    // MARK: Large omnivores

    /// Fraction of the organism groups that are well established in a cell.
    func diversity(at cell: Int) -> Float {
        var present: Float = 0
        for organism in Layer.organisms {
            present += min(field[organism, cell] / 0.3, 1)
        }
        return present / Float(Layer.organisms.count)
    }

    /// Habitat quality of one cell for an omnivore: needs must all be met, and
    /// diverse surroundings are a strong bonus.
    func suitability(of species: Omnivore, at cell: Int) -> Float {
        guard terrain.kinds[cell] != .river else { return 0 }
        let values = species.needs.map { field[$0, cell] }
        let mean = values.reduce(0, +) / Float(values.count)
        let minimum = values.min() ?? 0
        return (0.4 * mean + 0.6 * minimum) * (0.5 + 0.5 * diversity(at: cell))
    }

    private mutating func updateAnimals(dt: Float) {
        for index in animals.indices {
            var animal = animals[index]
            let previousStatus = animal.status

            // Home range: the best 6 % of cells.
            var scored: [(cell: Int, value: Float)] = []
            scored.reserveCapacity(Terrain.cellCount)
            for cell in 0..<Terrain.cellCount where terrain.kinds[cell] != .river {
                scored.append((cell, suitability(of: animal.species, at: cell)))
            }
            scored.sort { $0.value > $1.value }
            let top = scored.prefix(max(1, scored.count * 6 / 100))
            animal.score = top.reduce(0) { $0 + $1.value } / Float(top.count)
            var centroid = SIMD2<Float>(0, 0)
            var weight: Float = 0
            for entry in top {
                let w = entry.value + 0.001
                centroid += Terrain.center(of: entry.cell) * w
                weight += w
            }
            animal.home = centroid / weight

            let threshold = animal.species.attractionThreshold
            if animal.score >= threshold {
                animal.progress = min(1, animal.progress + dt * 0.008 * (1 + (animal.score - threshold) * 5))
            } else if animal.score < threshold * 0.75 {
                // Residents are loyal and leave much more slowly.
                animal.progress = max(0, animal.progress - dt * (animal.resident ? 0.003 : 0.01))
            }
            if animal.progress >= 1 { animal.resident = true }
            if animal.resident && animal.progress < 0.5 { animal.resident = false }

            let status = animal.status
            if status != previousStatus {
                appendLog(message(for: animal.species, from: previousStatus, to: status))
            }
            animals[index] = animal
        }
        let residents = animals.filter(\.resident).count
        if residents >= Ecosystem.residentsToWin && !won {
            won = true
            appendLog("🌳 The woods are thriving – every large omnivore lives here now!")
        }
    }

    private func message(for species: Omnivore, from old: AnimalState.Status, to new: AnimalState.Status) -> String {
        let name = species.title.lowercased()
        return switch new {
        case .visiting where old == .absent: "\(species.emoji) A \(name) came to explore the woods."
        case .visiting: "\(species.emoji) The \(name) is getting restless…"
        case .settling: "\(species.emoji) The \(name) is building a home."
        case .resident: "\(species.emoji) The \(name) now lives here permanently!"
        case .absent: "\(species.emoji) The \(name) left the woods."
        }
    }

    private mutating func appendLog(_ text: String) {
        log.append(text)
        if log.count > 6 { log.removeFirst(log.count - 6) }
    }
}

// MARK: - Math helpers

nonisolated func clamp(_ x: Float) -> Float { min(max(x, 0), 1) }

nonisolated func smoothstep(_ a: Float, _ b: Float, _ x: Float) -> Float {
    let t = clamp((x - a) / (b - a))
    return t * t * (3 - 2 * t)
}

/// A bell curve peaking at `center` with the given half `width`.
nonisolated func bell(_ x: Float, _ center: Float, _ width: Float) -> Float {
    let d = (x - center) / width
    return max(0, 1 - d * d)
}

nonisolated func relax(_ x: Float, _ target: Float, _ rate: Float, _ dt: Float) -> Float {
    clamp(x + (target - x) * min(1, rate * dt))
}

/// Growth towards habitat value `h`, seeded so species can colonise empty
/// cells, plus diffusion from neighbours.
nonisolated func grow(_ x: Float, _ h: Float, _ rate: Float, _ dt: Float, spread: Float, mobility: Float) -> Float {
    let growth = rate * (x + 0.02) * (h - x)
    let diffusion = mobility * (spread - x)
    return clamp(x + dt * (growth + diffusion))
}
