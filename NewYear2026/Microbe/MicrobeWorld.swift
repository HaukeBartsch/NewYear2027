//
//  MicrobeWorld.swift
//  NewYear2026
//
//  "Microbe Dive": the player becomes a soil bacterium swimming through a
//  water film between soil grains, seen under a light microscope. The cell
//  discovers viruses, fungal spores and mycelium, filters out poison
//  particles (bioremediation) and releases nutrients to improve the water.
//  Good water lets spores germinate into new mycelium.
//
//  The water film is a torus: whatever leaves one edge comes back in at the
//  opposite one, and all distances are measured the short way round.
//

import Foundation
import Observation
import SwiftUI

/// Things the player can find and log in the field journal.
enum MicrobeDiscovery: String, CaseIterable, Identifiable {
    case tailedPhage, filamentousPhage, envelopedVirus, roundSpore, ovalSpore, mycelium, amoeba
    // Creatures in the style of Ernst Haeckel's "Kunstformen der Natur" (1904).
    case diatom, desmid, heliozoan, testateAmoeba

    var id: String { rawValue }

    var title: String {
        switch self {
        case .tailedPhage: "Tailed phage"
        case .filamentousPhage: "Filamentous phage"
        case .envelopedVirus: "Spiky virus"
        case .roundSpore: "Round fungal spore"
        case .ovalSpore: "Oval fungal spore"
        case .mycelium: "Mycelium"
        case .amoeba: "Amoeba"
        case .diatom: "Diatom"
        case .desmid: "Desmid"
        case .heliozoan: "Sun animalcule"
        case .testateAmoeba: "Shelled amoeba"
        }
    }

    var fact: String {
        switch self {
        case .tailedPhage: "Bacteriophages inject their DNA into bacteria. Keep your distance – they hunt cells like you!"
        case .filamentousPhage: "Long, thread-like phages slip out of bacteria without bursting them."
        case .envelopedVirus: "Many viruses wear a spiky coat. Soil holds billions of viruses in every gram."
        case .roundSpore: "Fungal spores wait for good water. Add nutrients and they will germinate."
        case .ovalSpore: "Thick-walled spores survive drought for years."
        case .mycelium: "Fungal threads are bacterial highways – swim along them to travel faster. They also feed tree roots."
        case .amoeba: "Amoebae crawl on pseudopods and swallow bacteria whole. Digesting them releases nitrogen that tree roots can take up – the 'microbial loop'. Don't get caught!"
        case .diatom: "Diatoms build glass shells of silica, patterned with rows of tiny pores. Ernst Haeckel drew dozens of them in 'Art Forms in Nature' (1904)."
        case .desmid: "Desmids are green algae made of two mirror-image halves joined at a narrow waist. They only thrive in clean water – a sign of a healthy wetland."
        case .heliozoan: "'Sun animalcules' radiate stiff, needle-like arms that catch passing food. Haeckel loved their star-like symmetry."
        case .testateAmoeba: "This amoeba lives in a shell it builds itself. Soil scientists count shelled amoebae to judge how moist and healthy a soil is."
        }
    }
}

/// Stages of cleaning the water, reached by raising the water quality.
/// Each one is celebrated once per dive and pays out a reward.
enum WaterMilestone: Int, CaseIterable, Identifiable {
    case firstClearing, sporesStir, algaeReturn, clearWater, pristine

    var id: Int { rawValue }

    /// Water quality (0…1) needed to reach this milestone.
    var threshold: Double {
        switch self {
        case .firstClearing: 0.40
        case .sporesStir: 0.50
        case .algaeReturn: 0.62
        case .clearWater: 0.74
        case .pristine: 0.86
        }
    }

    var title: String {
        switch self {
        case .firstClearing: "First clearing"
        case .sporesStir: "Spores stir"
        case .algaeReturn: "Algae return"
        case .clearWater: "Clear water"
        case .pristine: "Pristine wetland"
        }
    }

    var symbol: String {
        switch self {
        case .firstClearing: "drop"
        case .sporesStir: "circle.dotted"
        case .algaeReturn: "leaf"
        case .clearWater: "drop.fill"
        case .pristine: "sparkles"
        }
    }

    /// What happened, and the reward the player gets.
    var detail: String {
        switch self {
        case .firstClearing: "The amber haze thins. Your cell feeds on the cleaner water: +energy."
        case .sporesStir: "Fungal spores sense good water and start to germinate into new mycelium."
        case .algaeReturn: "Diatoms and desmids drift back in – only clean water lets them thrive."
        case .clearWater: "Light reaches deep into the film. New fungal highways sprout and your cell is fully healed."
        case .pristine: "A healthy wetland again! Pollution now seeps in only half as fast."
        }
    }
}

/// A large, slow, shape-shifting amoeba that crawls on pseudopods, grazes on
/// detritus and viruses, and hunts bacteria.
struct Amoeba {
    var position: CGPoint
    var radius: CGFloat
    var heading: Double
    var phase: Double
    /// Pseudopod directions (radians); they swing towards where the amoeba is going.
    var pods: [Double]
    /// Food vacuoles, as offsets in units of the radius.
    var vacuoles: [CGPoint] = []
}

enum ParticleKind: Hashable {
    case tailedPhage, filamentousPhage, envelopedVirus
    case roundSpore, ovalSpore
    case poison, detritus, nutrient
    case diatom, desmid, heliozoan, testateAmoeba
    /// Food for the Haeckel creatures, from small and slow to large and fast.
    case coccus, flagellate, ciliate

    static let haeckelKinds: [ParticleKind] = [.diatom, .desmid, .heliozoan, .testateAmoeba]
    static let preyKinds: [ParticleKind] = [.coccus, .flagellate, .ciliate]

    /// Boid parameters for prey: how far an individual sees its own kind and
    /// how many neighbours it needs before it joins a swarm.
    var flocking: (radius: CGFloat, minimum: Int) {
        switch self {
        case .coccus: (110, 3)
        case .flagellate: (150, 3)
        default: (220, 2)
        }
    }

    var swarmName: String {
        switch self {
        case .coccus: "bacteria"
        case .flagellate: "green flagellates"
        default: "slipper ciliates"
        }
    }

    var isPrey: Bool {
        switch self {
        case .coccus, .flagellate, .ciliate: true
        default: false
        }
    }

    /// Base swimming speed of prey, in points per second.
    var swimSpeed: Double {
        switch self {
        case .coccus: 22
        case .flagellate: 50
        case .ciliate: 80
        default: 0
        }
    }

    var isVirus: Bool { self == .tailedPhage || self == .filamentousPhage || self == .envelopedVirus }
    /// Harmless drifters, drawn in Ernst Haeckel's ornamental style.
    var isHaeckel: Bool {
        switch self {
        case .diatom, .desmid, .heliozoan, .testateAmoeba: true
        default: false
        }
    }
    var isSpore: Bool { self == .roundSpore || self == .ovalSpore }

    var discovery: MicrobeDiscovery? {
        switch self {
        case .tailedPhage: .tailedPhage
        case .filamentousPhage: .filamentousPhage
        case .envelopedVirus: .envelopedVirus
        case .roundSpore: .roundSpore
        case .ovalSpore: .ovalSpore
        case .diatom: .diatom
        case .desmid: .desmid
        case .heliozoan: .heliozoan
        case .testateAmoeba: .testateAmoeba
        default: nil
        }
    }
}

struct Particle {
    var kind: ParticleKind
    var position: CGPoint
    var velocity: CGVector = .zero
    var radius: CGFloat
    var phase: Double
    var age: Double = 0
    var germinated = false
    /// Swimming direction of prey.
    var heading: Double = 0
    /// Prey caught by a sun animalcule is reeled in towards `target`.
    var caught = false
    var target: CGPoint = .zero
    /// Food eaten by a Haeckel creature and still being digested.
    var meals = 0
    var digest = 0.0
    /// Boid state of prey: in a swarm, for how long, and a cool-down after
    /// breaking away during which it ignores its mates.
    var swarming = false
    var swarmTime = 0.0
    var restless = 0.0
}

/// Buckets particle indices on a coarse grid over the torus, so neighbours
/// within one cell size can be found by looking at the 3 × 3 surrounding buckets.
private struct SpatialGrid {
    let cellSize: CGFloat
    let columns: Int
    let positions: [CGPoint]
    private var buckets: [[Int]]

    init(particles: [Particle], minimumCellSize: CGFloat) {
        columns = max(3, Int(MicrobeWorld.size.width / minimumCellSize))
        cellSize = MicrobeWorld.size.width / CGFloat(columns)
        positions = particles.map(\.position)
        buckets = Array(repeating: [], count: columns * columns)
        for (i, p) in positions.enumerated() {
            buckets[bucket(p)].append(i)
        }
    }

    private func wrapIndex(_ i: Int) -> Int { ((i % columns) + columns) % columns }

    private func bucket(_ p: CGPoint) -> Int {
        wrapIndex(Int(p.y / cellSize)) * columns + wrapIndex(Int(p.x / cellSize))
    }

    /// Calls `body` with index, offset (shortest way round) and distance of
    /// every particle within `radius` (at most one cell size) of `p`.
    func forEach(near p: CGPoint, radius: CGFloat, _ body: (Int, CGVector, CGFloat) -> Void) {
        let cx = Int(p.x / cellSize), cy = Int(p.y / cellSize)
        for dy in -1...1 {
            for dx in -1...1 {
                for j in buckets[wrapIndex(cy + dy) * columns + wrapIndex(cx + dx)] {
                    let offset = MicrobeWorld.delta(from: p, to: positions[j])
                    guard abs(offset.dx) < radius, abs(offset.dy) < radius else { continue }
                    let d = hypot(offset.dx, offset.dy)
                    if d < radius { body(j, offset, d) }
                }
            }
        }
    }
}

/// A growing fungal thread.
struct Hypha {
    var points: [CGPoint]
    var heading: Double
    var maxLength: Int
    var growthCarry: Double = 0
}

@Observable
final class MicrobeWorld {
    static let size = CGSize(width: 4800, height: 4800)
    /// Populations scale with the area of the water film (relative to a 2400 × 2400 film).
    static let areaScale = 4
    static let cellLength: CGFloat = 36
    static let cellWidth: CGFloat = 14
    /// How many of each prey species the water film holds.
    static let preyTargets = (coccus: 70 * areaScale, flagellate: 35 * areaScale, ciliate: 12 * areaScale)
    static let maxHyphae = 60 * areaScale

    // Rendered every frame by the TimelineView; not observed.
    @ObservationIgnored private(set) var particles: [Particle] = []
    @ObservationIgnored private(set) var hyphae: [Hypha] = []
    @ObservationIgnored private(set) var amoebas: [Amoeba] = []
    @ObservationIgnored private(set) var cellPosition = CGPoint(x: 2400, y: 2400)
    @ObservationIgnored private(set) var heading = 0.0
    @ObservationIgnored private(set) var speed: CGFloat = 0
    @ObservationIgnored private(set) var onHighway = false
    @ObservationIgnored private(set) var time = 0.0
    @ObservationIgnored var steering: CGVector?
    @ObservationIgnored private var messageTime = 0.0
    @ObservationIgnored private var milestoneTime = 0.0
    /// Kinds whose swarming the player has already been told about.
    @ObservationIgnored private var announcedSwarms: Set<ParticleKind> = []
    @ObservationIgnored private var announcedLysis = false
    /// Multiplier on how fast pollution seeps in; halved in a pristine wetland.
    @ObservationIgnored private var seepage = 1.0

    // HUD state.
    private(set) var energy = 0.7
    private(set) var health = 1.0
    private(set) var toxicity = 0.65
    private(set) var nutrients = 0.15
    private(set) var discovered: Set<MicrobeDiscovery> = []
    private(set) var latestDiscovery: MicrobeDiscovery?
    private(set) var message: String?
    private(set) var poisonsFiltered = 0
    private(set) var milestonesReached: Set<WaterMilestone> = []
    /// Shown as a banner for a few seconds after it is reached.
    private(set) var latestMilestone: WaterMilestone?
    let startQuality: Double

    /// 0…1: clean water rich in nutrients.
    var waterQuality: Double { (1 - toxicity) * 0.6 + nutrients * 0.4 }

    /// The next milestone still to reach, if any.
    var nextMilestone: WaterMilestone? { WaterMilestone.allCases.first { !milestonesReached.contains($0) } }

    init() {
        startQuality = (1 - 0.65) * 0.6 + 0.15 * 0.4
        let n = Self.areaScale
        for _ in 0..<6 * n { spawnHypha(at: randomPoint(), length: Int.random(in: 30...60), grown: true) }
        for kind in [ParticleKind.roundSpore, .ovalSpore] {
            for _ in 0..<14 * n { spawn(kind) }
        }
        for kind in [ParticleKind.tailedPhage, .filamentousPhage, .envelopedVirus] {
            for _ in 0..<5 * n { spawn(kind) }
        }
        for _ in 0..<30 * n { spawn(.poison) }
        for _ in 0..<25 * n { spawn(.detritus) }
        for _ in 0..<4 * n { spawnAmoeba() }
        for kind in ParticleKind.haeckelKinds {
            for _ in 0..<5 * n { spawn(kind) }
        }
        for _ in 0..<Self.preyTargets.coccus { spawn(.coccus) }
        for _ in 0..<Self.preyTargets.flagellate { spawn(.flagellate) }
        for _ in 0..<Self.preyTargets.ciliate { spawn(.ciliate) }
    }

    // MARK: Player actions

    /// Spend energy to release nitrogen-rich compounds into the water.
    func releaseNutrients() {
        guard energy >= 0.15 else {
            say("Not enough energy – eat some amber detritus first.")
            return
        }
        energy -= 0.15
        nutrients = min(1, nutrients + 0.07)
        for k in 0..<12 {
            let angle = Double(k) / 12 * 2 * .pi
            var bubble = Particle(kind: .nutrient, position: cellPosition, radius: 4, phase: angle)
            bubble.velocity = CGVector(dx: cos(angle) * 60, dy: sin(angle) * 60)
            particles.append(bubble)
        }
        say("Nutrients released – the water gets richer.")
    }

    // MARK: Simulation

    func step(dt rawDt: Double) {
        let dt = min(rawDt, 1.0 / 20)
        time += dt
        moveCell(dt: dt)
        updateParticles(dt: dt)
        updateFoodWeb(dt: dt)
        updateAmoebas(dt: dt)
        growHyphae(dt: dt)
        updateWater(dt: dt)
        checkMilestones()
        replenish()
    }

    private func moveCell(dt: Double) {
        onHighway = hyphae.contains { hypha in
            // Hypha points are stored unwrapped; compare against the image of
            // the cell nearest to the hypha's base.
            guard let base = hypha.points.first else { return false }
            let d = Self.delta(from: base, to: cellPosition)
            let cell = CGPoint(x: base.x + d.dx, y: base.y + d.dy)
            return zip(hypha.points, hypha.points.dropFirst()).contains { distance(cell, toSegment: $0, $1) < 16 }
        }
        if onHighway && !discovered.contains(.mycelium) { discover(.mycelium) }

        var targetSpeed: CGFloat = 15
        if let steering, hypot(steering.dx, steering.dy) > 8 {
            let desired = atan2(steering.dy, steering.dx)
            var delta = desired - heading
            while delta > .pi { delta -= 2 * .pi }
            while delta < -.pi { delta += 2 * .pi }
            heading += max(-4 * dt, min(4 * dt, delta))
            targetSpeed = energy > 0.02 ? 120 : 35
            energy = max(0, energy - 0.012 * dt)
        }
        if onHighway { targetSpeed *= 1.8 }
        speed += (targetSpeed - speed) * min(1, 3 * dt)
        cellPosition.x += cos(heading) * speed * dt
        cellPosition.y += sin(heading) * speed * dt
        cellPosition = Self.wrap(cellPosition)

        // Healthy, well-fed cells repair themselves.
        if energy > 0.3 { health = min(1, health + 0.02 * dt) }
        if health <= 0 {
            health = 1
            energy = 0.5
            say("Your cell burst – a daughter cell carries on the mission.")
        }
    }

    private func updateParticles(dt: Double) {
        var removed = IndexSet()
        for i in particles.indices {
            var p = particles[i]
            p.age += dt
            // Brownian motion of everything in the water film.
            // Prey swim on their own (see updateFoodWeb).
            let jitter = p.kind == .nutrient || p.kind.isPrey ? 0 : 14.0
            p.velocity.dx += (Double.random(in: -1...1) * jitter - p.velocity.dx * 0.8) * dt * 3
            p.velocity.dy += (Double.random(in: -1...1) * jitter - p.velocity.dy * 0.8) * dt * 3
            let toCell = Self.delta(from: p.position, to: cellPosition)
            let d = hypot(toCell.dx, toCell.dy)
            // Phages drift towards a host they sense nearby.
            if p.kind.isVirus && d < 260 && d > 1 {
                p.position.x += toCell.dx / d * 22 * dt
                p.position.y += toCell.dy / d * 22 * dt
            }
            p.position.x += p.velocity.dx * dt
            p.position.y += p.velocity.dy * dt
            p.position = Self.wrap(p.position)

            if p.kind == .nutrient && p.age > 3 { removed.insert(i) }

            if d < p.radius + MicrobeWorld.cellLength / 2 {
                switch p.kind {
                case .tailedPhage, .filamentousPhage, .envelopedVirus:
                    if let discovery = p.kind.discovery { discover(discovery) }
                    health -= 0.22
                    say("A virus latched on! Swim away and eat to recover.")
                    removed.insert(i)
                case .roundSpore, .ovalSpore, .diatom, .desmid, .heliozoan, .testateAmoeba:
                    if let discovery = p.kind.discovery, !discovered.contains(discovery) { discover(discovery) }
                    // Gently nudge it aside.
                    if d > 0 {
                        p.position.x -= toCell.dx / d * 2
                        p.position.y -= toCell.dy / d * 2
                    }
                case .poison:
                    toxicity = max(0, toxicity - 0.022)
                    energy = max(0, energy - 0.035)
                    poisonsFiltered += 1
                    if poisonsFiltered == 1 || poisonsFiltered % 10 == 0 {
                        say("Poison broken down (\(poisonsFiltered) so far) – the water is cleaner.")
                    }
                    removed.insert(i)
                case .detritus:
                    energy = min(1, energy + 0.12)
                    removed.insert(i)
                case .nutrient, .coccus, .flagellate, .ciliate:
                    break
                }
            }

            // Spores germinate into new mycelium once the water is good enough.
            if p.kind.isSpore && !p.germinated && p.age > 6 && waterQuality > 0.5 && Double.random(in: 0...1) < 0.05 * dt {
                p.germinated = true
                spawnHypha(at: p.position, length: Int.random(in: 25...45), grown: false)
                say("A spore germinated – new mycelium is growing!")
            }
            particles[i] = p
        }
        particles.remove(atOffsets: removed)
    }

    /// Prey swim and, where they are dense enough, gather into short-lived
    /// boid swarms; they flee predators and poison, ciliates hunt bacteria,
    /// flagellates follow nutrient trails and phages burst bacteria. Sun
    /// animalcules ambush prey, shelled amoebae chase it, and the algae
    /// (diatoms, desmids) glide and take up dissolved nutrients.
    private func updateFoodWeb(dt: Double) {
        var removed = IndexSet()
        var newborn: [Particle] = []
        let grid = SpatialGrid(particles: particles, minimumCellSize: 220)

        // Phages infect bacteria (cocci): the cell bursts and releases new phages.
        var virusCount = particles.reduce(0) { $0 + ($1.kind.isVirus ? 1 : 0) }
        for v in particles.indices where particles[v].kind.isVirus {
            let virus = particles[v]
            grid.forEach(near: virus.position, radius: virus.radius + 6) { j, _, _ in
                guard particles[j].kind == .coccus, !particles[j].caught, !removed.contains(j) else { return }
                removed.insert(j)
                nutrients = min(1, nutrients + 0.002)
                var burst = Particle(kind: .nutrient, position: particles[j].position, radius: 3, phase: 0)
                burst.velocity = CGVector(dx: .random(in: -30...30), dy: .random(in: -30...30))
                newborn.append(burst)
                if virusCount < 20 * Self.areaScale {
                    for _ in 0..<2 {
                        var phage = Particle(kind: virus.kind, position: particles[j].position, radius: virus.radius,
                                             phase: .random(in: 0...(2 * .pi)))
                        phage.velocity = CGVector(dx: .random(in: -25...25), dy: .random(in: -25...25))
                        newborn.append(phage)
                        virusCount += 1
                    }
                }
                if !announcedLysis && Self.distance(particles[j].position, cellPosition) < 600 {
                    announcedLysis = true
                    say("A phage burst a bacterium – new viruses spill out!")
                }
            }
        }

        // Prey: swim (alone or in a swarm), or get reeled in by a sun animalcule.
        for i in particles.indices where particles[i].kind.isPrey && !removed.contains(i) {
            var p = particles[i]
            if p.caught {
                let toTarget = Self.delta(from: p.position, to: p.target)
                let dx = toTarget.dx, dy = toTarget.dy
                let d = hypot(dx, dy)
                if d < 4 {
                    removed.insert(i)
                    // Credit the sun animalcule that pulled it in.
                    if let j = particles.indices.first(where: {
                        particles[$0].kind == .heliozoan
                            && Self.distance(particles[$0].position, p.target) < particles[$0].radius * 2
                    }) {
                        particles[j].meals += 1
                    }
                } else {
                    p.position.x += dx / d * 35 * dt
                    p.position.y += dy / d * 35 * dt
                    p.position = Self.wrap(p.position)
                }
            } else {
                // Each individual swims at its own pace.
                let individual = 0.7 + 0.6 * (p.phase / (2 * .pi))
                let steer = steerPrey(&p, index: i, grid: grid, removed: &removed, dt: dt)
                // Swarm members mostly follow the group instead of wandering.
                let wander = p.swarming ? 0.25 : 1.0
                switch p.kind {
                case .coccus:
                    // Run and tumble: straight runs, then a random new direction.
                    if !p.swarming && steer.fleeing == false && Double.random(in: 0...1) < 1.2 * dt {
                        p.heading = .random(in: 0...(2 * .pi))
                    }
                case .flagellate:
                    p.heading += (Double.random(in: -3...3) * dt + sin(p.age * 5 + p.phase) * 1.5 * dt) * wander
                default:
                    p.heading += sin(p.age * 0.4 + p.phase) * 0.5 * dt * wander
                }
                let boost = steer.fleeing ? 1.6 : (p.swarming ? 1.15 : 1)
                let speed = p.kind.swimSpeed * individual * boost
                p.position.x += cos(p.heading) * speed * dt
                p.position.y += sin(p.heading) * speed * dt
                p.position = Self.wrap(p.position)
            }
            particles[i] = p
        }

        particles.remove(atOffsets: removed)
        removed = IndexSet()
        particles.append(contentsOf: newborn)

        // Collect who can be eaten once, so each predator scans only its food.
        var preyIndices: [Int] = [], smallPreyIndices: [Int] = [], nutrientIndices: [Int] = []
        for i in particles.indices {
            switch particles[i].kind {
            case .coccus, .flagellate:
                preyIndices.append(i)
                smallPreyIndices.append(i)
            case .ciliate: preyIndices.append(i)
            case .nutrient: nutrientIndices.append(i)
            default: break
            }
        }

        // Predators and algae.
        for j in particles.indices where particles[j].kind.isHaeckel {
            var h = particles[j]
            switch h.kind {
            case .heliozoan:
                // Ambush: anything swimming into the axopods sticks and is reeled in.
                let reach = h.radius * 2.2
                for i in preyIndices where !particles[i].caught && !removed.contains(i) {
                    let offset = Self.delta(from: h.position, to: particles[i].position)
                    if abs(offset.dx) < reach, abs(offset.dy) < reach, hypot(offset.dx, offset.dy) < reach {
                        particles[i].caught = true
                        particles[i].target = h.position
                    }
                }
            case .testateAmoeba:
                // Slowly creeps after the nearest small prey and engulfs it.
                var best: (index: Int, distance: CGFloat)?
                for i in smallPreyIndices where !particles[i].caught && !removed.contains(i) {
                    let offset = Self.delta(from: h.position, to: particles[i].position)
                    guard abs(offset.dx) < 280, abs(offset.dy) < 280 else { continue }
                    let d = hypot(offset.dx, offset.dy)
                    if d < 280 && d < (best?.distance ?? .infinity) { best = (i, d) }
                }
                if let best {
                    let toPrey = Self.delta(from: h.position, to: particles[best.index].position)
                    if best.distance < h.radius {
                        removed.insert(best.index)
                        h.meals += 1
                    } else {
                        h.position.x += toPrey.dx / best.distance * 18 * dt
                        h.position.y += toPrey.dy / best.distance * 18 * dt
                    }
                }
            default:
                // Diatoms glide back and forth; desmids creep slowly. Both soak
                // up nutrient bubbles and dissolved nutrients.
                let glide = (h.kind == .diatom ? 10.0 : 3.0) * sin(h.age * 0.25 + h.phase)
                h.position.x += cos(h.phase) * glide * dt
                h.position.y += sin(h.phase) * glide * dt
                for i in nutrientIndices where !removed.contains(i) {
                    if Self.distance(particles[i].position, h.position) < h.radius * 1.6 {
                        removed.insert(i)
                        h.meals += 1
                    }
                }
                if Double.random(in: 0...1) < nutrients * 0.25 * dt { h.meals += 1 }
            }
            // Digest slowly.
            if h.meals > 0 {
                h.digest += dt
                if h.digest > 15 {
                    h.digest = 0
                    h.meals -= 1
                }
            }
            h.meals = min(h.meals, 6)
            h.position = Self.wrap(h.position)
            particles[j] = h
        }
        particles.remove(atOffsets: removed)
    }

    /// Boid rules plus reactions to other organisms for one free-swimming prey.
    /// Turns `p` towards the combined desire; may eat neighbours (added to `removed`).
    private func steerPrey(_ p: inout Particle, index i: Int, grid: SpatialGrid,
                           removed: inout IndexSet, dt: Double) -> (fleeing: Bool, mates: Int) {
        let flock = p.kind.flocking
        var align = CGVector.zero, cohesion = CGVector.zero, separation = CGVector.zero
        var avoid = CGVector.zero, attract = CGVector.zero
        var mates = 0
        let personal = p.radius * 4 + 6
        let kind = p.kind, radius = p.radius

        func push(_ v: inout CGVector, _ offset: CGVector, _ d: CGFloat, range: CGFloat, sign: CGFloat) {
            let w = sign * (1 - d / range) / max(d, 1)
            v.dx += offset.dx * w
            v.dy += offset.dy * w
        }

        grid.forEach(near: p.position, radius: 220) { j, offset, d in
            guard j != i, !removed.contains(j) else { return }
            let other = particles[j]
            if other.kind == kind && !other.caught {
                guard d < flock.radius else { return }
                mates += 1
                align.dx += cos(other.heading)
                align.dy += sin(other.heading)
                cohesion.dx += offset.dx
                cohesion.dy += offset.dy
                if d < personal { push(&separation, offset, d, range: personal, sign: -1) }
                return
            }
            switch (kind, other.kind) {
            case (_, .testateAmoeba) where d < 140:
                push(&avoid, offset, d, range: 140, sign: -1)
            case (_, .heliozoan) where d < other.radius * 3.4:
                push(&avoid, offset, d, range: other.radius * 3.4, sign: -1)
            case (_, .poison) where d < 45:
                push(&avoid, offset, d, range: 45, sign: -1)
            case (.coccus, .ciliate) where d < 110:
                // Bacteria scatter from grazing ciliates.
                push(&avoid, offset, d, range: 110, sign: -1)
            case (.ciliate, .coccus) where d < 160 && !other.caught:
                // Ciliates sweep bacteria into their oral groove.
                if d < radius + other.radius + 2 {
                    removed.insert(j)
                } else {
                    push(&attract, offset, d, range: 160, sign: 1)
                }
            case (.flagellate, .nutrient) where d < 200:
                // Chemotaxis: follow nutrient trails and take them up.
                if d < radius + 4 {
                    removed.insert(j)
                } else {
                    push(&attract, offset, d, range: 200, sign: 1)
                }
            default:
                break
            }
        }
        // Large amoebae are few; check them directly.
        for a in amoebas {
            let offset = Self.delta(from: p.position, to: a.position)
            let range = a.radius + 90
            guard abs(offset.dx) < range, abs(offset.dy) < range else { continue }
            let d = hypot(offset.dx, offset.dy)
            if d < range { push(&avoid, offset, d, range: range, sign: -1) }
        }

        // Swarm membership: join when dense enough, stay while a few mates
        // remain, and break away after a while so swarms are temporary.
        if p.restless > 0 {
            p.restless -= dt
            p.swarming = false
        } else {
            p.swarming = mates >= (p.swarming ? max(1, flock.minimum - 1) : flock.minimum)
        }
        if p.swarming {
            p.swarmTime += dt
            let lifetime = 12 + 12 * p.phase / (2 * .pi)
            if p.swarmTime > lifetime {
                p.swarming = false
                p.swarmTime = 0
                p.restless = .random(in: 6...12)
                p.heading = .random(in: 0...(2 * .pi))
            }
            if !announcedSwarms.contains(kind) && mates >= flock.minimum + 3
                && Self.distance(p.position, cellPosition) < 700 {
                announcedSwarms.insert(kind)
                say("A swarm of \(kind.swarmName) has formed – it will scatter again soon.")
            }
        } else {
            p.swarmTime = max(0, p.swarmTime - dt * 0.5)
        }

        var desire = CGVector(dx: separation.dx * 2.5 + avoid.dx * 4 + attract.dx * 1.5,
                              dy: separation.dy * 2.5 + avoid.dy * 4 + attract.dy * 1.5)
        if p.swarming && mates > 0 {
            let n = CGFloat(mates)
            let alignLength = max(hypot(align.dx, align.dy), 0.001)
            desire.dx += align.dx / alignLength + cohesion.dx / n / flock.radius * 1.4
            desire.dy += align.dy / alignLength + cohesion.dy / n / flock.radius * 1.4
        }
        let fleeing = hypot(avoid.dx, avoid.dy) > 0.01
        let strength = hypot(desire.dx, desire.dy)
        if strength > 0.02 {
            var delta = atan2(desire.dy, desire.dx) - p.heading
            while delta > .pi { delta -= 2 * .pi }
            while delta < -.pi { delta += 2 * .pi }
            let rate = (fleeing ? 5.0 : 3.0) * min(1, Double(strength))
            p.heading += max(-rate * dt, min(rate * dt, delta))
        }
        return (fleeing, mates)
    }

    private func updateAmoebas(dt: Double) {
        var eaten = IndexSet()
        // Amoebae graze on detritus, viruses and free-swimming prey.
        let food = particles.indices.filter { i in
            let kind = particles[i].kind
            return kind == .detritus || kind.isVirus || (kind.isPrey && !particles[i].caught)
        }
        for i in amoebas.indices {
            var a = amoebas[i]
            a.phase += dt
            let toCell = Self.delta(from: a.position, to: cellPosition)
            let d = hypot(toCell.dx, toCell.dy)

            // Wander, but turn towards a bacterium it can sense nearby.
            var desired = a.heading + sin(a.phase * 0.3 + Double(i) * 2) * 0.6
            let hunting = d < a.radius + 280
            if hunting { desired = atan2(toCell.dy, toCell.dx) }
            var delta = desired - a.heading
            while delta > .pi { delta -= 2 * .pi }
            while delta < -.pi { delta += 2 * .pi }
            a.heading += max(-0.5 * dt, min(0.5 * dt, delta))

            // Crawl in surges as pseudopods extend and the body flows after them.
            let surge = 0.5 + 0.5 * sin(a.phase * 0.9)
            let speed = (hunting ? 30.0 : 16.0) * (0.4 + 0.8 * surge)
            a.position.x += cos(a.heading) * speed * dt
            a.position.y += sin(a.heading) * speed * dt
            a.position = Self.wrap(a.position)
            for k in a.pods.indices {
                var podDelta = a.heading + Double(k - 1) * 0.9 - a.pods[k]
                while podDelta > .pi { podDelta -= 2 * .pi }
                while podDelta < -.pi { podDelta += 2 * .pi }
                a.pods[k] += podDelta * min(1, 0.6 * dt)
            }

            // Engulf the player's bacterium.
            if d < a.radius + 70 && !discovered.contains(.amoeba) { discover(.amoeba) }
            if d < a.radius * 0.85 {
                health -= 0.3 * dt
                if message == nil { say("An amoeba is engulfing you – swim away fast!") }
            }

            // Graze on detritus and viruses; digestion releases nutrients.
            for j in food where !eaten.contains(j) {
                let offset = Self.delta(from: a.position, to: particles[j].position)
                // Cheap box test before the exact distance.
                let reach = a.radius * 0.8
                guard abs(offset.dx) < reach, abs(offset.dy) < reach, hypot(offset.dx, offset.dy) < reach else { continue }
                eaten.insert(j)
                nutrients = min(1, nutrients + 0.006)
                a.vacuoles.append(CGPoint(x: .random(in: -0.45...0.45), y: .random(in: -0.45...0.45)))
                if a.vacuoles.count > 6 { a.vacuoles.removeFirst() }
            }
            // Slowly digest what it swallowed.
            if !a.vacuoles.isEmpty && Double.random(in: 0...1) < 0.08 * dt { a.vacuoles.removeFirst() }
            amoebas[i] = a
        }
        particles.remove(atOffsets: eaten)
    }

    private func growHyphae(dt: Double) {
        for i in hyphae.indices where hyphae[i].points.count < hyphae[i].maxLength {
            hyphae[i].growthCarry += dt * 4
            while hyphae[i].growthCarry >= 1 && hyphae[i].points.count < hyphae[i].maxLength {
                hyphae[i].growthCarry -= 1
                hyphae[i].heading += Double.random(in: -0.35...0.35)
                if let last = hyphae[i].points.last {
                    hyphae[i].points.append(CGPoint(x: last.x + cos(hyphae[i].heading) * 12, y: last.y + sin(hyphae[i].heading) * 12))
                }
                // Occasional branching.
                if hyphae.count < Self.maxHyphae, Double.random(in: 0...1) < 0.04, let last = hyphae[i].points.last {
                    hyphae.append(Hypha(points: [last], heading: hyphae[i].heading + (Bool.random() ? 0.9 : -0.9),
                                        maxLength: hyphae[i].maxLength / 2))
                }
            }
        }
    }

    private func updateWater(dt: Double) {
        // Pollution keeps seeping in and nutrients get used up.
        toxicity = min(1, toxicity + 0.003 * seepage * dt)
        nutrients = max(0, nutrients - 0.002 * dt)
        if message != nil && time - messageTime > 4 { message = nil }
        if latestMilestone != nil && time - milestoneTime > 6 { latestMilestone = nil }
    }

    /// Celebrates each water-quality milestone the first time it is reached
    /// and hands out its reward.
    private func checkMilestones() {
        guard let milestone = nextMilestone, waterQuality >= milestone.threshold else { return }
        milestonesReached.insert(milestone)
        latestMilestone = milestone
        milestoneTime = time
        switch milestone {
        case .firstClearing:
            energy = min(1, energy + 0.3)
        case .sporesStir:
            // Wake a few spores straight away.
            var woken = 0
            for i in particles.indices where particles[i].kind.isSpore && !particles[i].germinated && woken < 3 * Self.areaScale {
                particles[i].germinated = true
                spawnHypha(at: particles[i].position, length: Int.random(in: 25...45), grown: false)
                woken += 1
            }
        case .algaeReturn:
            for _ in 0..<3 * Self.areaScale {
                spawn(.diatom)
                spawn(.desmid)
            }
        case .clearWater:
            health = 1
            energy = 1
            for _ in 0..<2 * Self.areaScale {
                spawnHypha(at: randomPoint(), length: Int.random(in: 30...60), grown: false)
            }
        case .pristine:
            seepage = 0.5
        }
    }

    private func say(_ text: String) {
        message = text
        messageTime = time
    }

    private func replenish() {
        let n = Self.areaScale
        let poisonTarget = Int((8 + 35 * toxicity) * Double(n))
        if count(.poison) < poisonTarget { spawn(.poison) }
        if count(.detritus) < 20 * n { spawn(.detritus) }
        if count(.coccus) < Self.preyTargets.coccus { spawn(.coccus) }
        if count(.flagellate) < Self.preyTargets.flagellate { spawn(.flagellate) }
        if count(.ciliate) < Self.preyTargets.ciliate { spawn(.ciliate) }
        if particles.filter(\.kind.isVirus).count < 12 * n {
            spawn([ParticleKind.tailedPhage, .filamentousPhage, .envelopedVirus].randomElement() ?? .tailedPhage)
        }
    }

    // MARK: Torus geometry

    /// Wraps a point back into the water film (periodic boundaries).
    static func wrap(_ p: CGPoint) -> CGPoint {
        func w(_ v: CGFloat, _ l: CGFloat) -> CGFloat {
            let r = v.truncatingRemainder(dividingBy: l)
            return r < 0 ? r + l : r
        }
        return CGPoint(x: w(p.x, size.width), y: w(p.y, size.height))
    }

    /// Shortest vector from `a` to `b` on the torus.
    static func delta(from a: CGPoint, to b: CGPoint) -> CGVector {
        func d(_ v: CGFloat, _ l: CGFloat) -> CGFloat { v - l * (v / l).rounded() }
        return CGVector(dx: d(b.x - a.x, size.width), dy: d(b.y - a.y, size.height))
    }

    static func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat {
        let v = delta(from: a, to: b)
        return hypot(v.dx, v.dy)
    }

    // MARK: Helpers

    private func discover(_ discovery: MicrobeDiscovery) {
        guard !discovered.contains(discovery) else { return }
        discovered.insert(discovery)
        latestDiscovery = discovery
    }

    func dismissDiscovery() { latestDiscovery = nil }

    private func count(_ kind: ParticleKind) -> Int { particles.reduce(0) { $0 + ($1.kind == kind ? 1 : 0) } }

    private func randomPoint(awayFromCell: Bool = false) -> CGPoint {
        var p = CGPoint.zero
        for _ in 0..<100 {
            p = CGPoint(x: .random(in: 0..<MicrobeWorld.size.width), y: .random(in: 0..<MicrobeWorld.size.height))
            if !awayFromCell || Self.distance(p, cellPosition) > 450 { break }
        }
        return p
    }

    private func spawn(_ kind: ParticleKind) {
        let radius: CGFloat = switch kind {
        case .tailedPhage: 9
        case .filamentousPhage: 12
        case .envelopedVirus: 8
        case .roundSpore: 10
        case .ovalSpore: 11
        case .poison: 9
        case .detritus: 8
        case .nutrient: 4
        case .diatom: 42
        case .desmid: 48
        case .heliozoan: 30
        case .testateAmoeba: 36
        // Prey come in a range of sizes.
        case .coccus: .random(in: 2.5...4)
        case .flagellate: .random(in: 5...8)
        case .ciliate: .random(in: 13...20)
        }
        var particle = Particle(kind: kind, position: randomPoint(awayFromCell: true), radius: radius, phase: .random(in: 0...(2 * .pi)))
        particle.heading = .random(in: 0...(2 * .pi))
        particles.append(particle)
    }

    private func spawnAmoeba() {
        let heading = Double.random(in: 0...(2 * .pi))
        amoebas.append(Amoeba(position: randomPoint(awayFromCell: true), radius: .random(in: 120...175),
                              heading: heading, phase: .random(in: 0...100),
                              pods: [heading - 0.9, heading, heading + 0.9]))
    }

    private func spawnHypha(at point: CGPoint, length: Int, grown: Bool) {
        var hypha = Hypha(points: [point], heading: .random(in: 0...(2 * .pi)), maxLength: length)
        if grown {
            for _ in 0..<length {
                hypha.heading += Double.random(in: -0.3...0.3)
                let last = hypha.points[hypha.points.count - 1]
                hypha.points.append(CGPoint(x: last.x + cos(hypha.heading) * 12, y: last.y + sin(hypha.heading) * 12))
            }
        }
        hyphae.append(hypha)
    }

    private func distance(_ p: CGPoint, toSegment a: CGPoint, _ b: CGPoint) -> CGFloat {
        let abx = b.x - a.x, aby = b.y - a.y
        let t = max(0, min(1, ((p.x - a.x) * abx + (p.y - a.y) * aby) / max(abx * abx + aby * aby, 0.001)))
        return hypot(p.x - (a.x + t * abx), p.y - (a.y + t * aby))
    }
}
