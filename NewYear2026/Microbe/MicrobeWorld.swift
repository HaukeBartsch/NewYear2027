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

nonisolated enum ParticleKind: Hashable, Sendable {
    case poison, detritus, nutrient
    /// A fragment of decaying leaf (or, if `germinated`, of a dead root).
    case litter
    /// A faecal pellet of chewed-up litter, broken down further by bacteria.
    case pellet
    /// Food for the larger organisms, from small and slow to large and fast.
    case coccus, flagellate, ciliate
    /// Any organism from the species catalogue: viruses, spores, pollen and
    /// the creatures drawn in Ernst Haeckel's ornamental style.
    case organism(Species)

    var species: Species? { if case .organism(let species) = self { species } else { nil } }

    /// Fragments of decaying leaves and roots in a 2400 × 2400 patch of `stratum`.
    static func litterAmount(in stratum: Stratum) -> Int {
        switch stratum {
        case .ground: 6
        case .topsoil: 5
        case .roots: 4
        case .stems, .branches, .treetops: 2
        case .air, .deepSoil: 1
        }
    }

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

    var isVirus: Bool { species?.isPhage ?? false }
    /// Organisms that live and move in the water film, drawn in Ernst Haeckel's ornamental style.
    var isHaeckel: Bool { species?.isCreature ?? false }
    var isSpore: Bool { species?.isSpore ?? false }
    var isMesofauna: Bool { species?.isLitterFeeder ?? false }
    var isAnchored: Bool { species?.isAnchored ?? false }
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
    /// Prey: running from a predator or poison (as of its last look around).
    var fleeing = false
    var swarmTime = 0.0
    var restless = 0.0
    /// Vorticella: 1 = stalk fully coiled up, relaxing back to 0. Water bear: tun.
    /// Box mite: folded shut. Springtail: spring released. Litter and pellets:
    /// how much has been eaten or broken down.
    var contraction = 0.0
    /// Unique number, e.g. to find the channel an animal is digging.
    var serial = 0
    /// Mesofauna: time spent chewing the current mouthful; litter: cool-down
    /// between nibbles by your cell.
    var chew = 0.0
    /// Mesofauna: distance walked since the last point of its channel.
    var trail: CGFloat = 0
    /// Mesofauna: food it is heading for, whether that is a fungal thread
    /// (rather than litter), and when to look around again.
    var foodTarget: CGPoint?
    var foodIsHypha = false
    var retarget = 0.0

    /// Vorticella: where the bell sits at the end of its stalk (unwrapped).
    var bellPosition: CGPoint {
        let length = radius * 3 * CGFloat(1 - 0.75 * contraction)
        return CGPoint(x: position.x + cos(phase) * length, y: position.y + sin(phase) * length)
    }
}

/// Something your bacterium is working on, illustrated inside the cell.
struct CellProcess: Identifiable {
    enum Kind {
        /// Detritus: digested outside by enzymes, sugar taken in, glycolysis,
        /// then respiration in the membrane makes ATP.
        case food
        /// Poison: pulled in, broken into harmless pieces (costs ATP), pushed out.
        case toxin
        /// Nitrogen-rich compounds pumped out into the water.
        case export
    }

    let id = UUID()
    let kind: Kind
    /// Where it touched the cell, as an angle in the cell's own frame (0 = front).
    let angle: Double
    var progress = 0.0

    var duration: Double {
        switch kind {
        case .food, .toxin: 4
        case .export: 1.4
        }
    }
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
        let width = MicrobeWorld.size.width, half = width / 2
        /// Shortest way round the torus (both points lie within the world, give or take a little).
        @inline(__always) func wrapped(_ v: CGFloat) -> CGFloat {
            if v > half { return v > half + width ? v - width * (v / width).rounded() : v - width }
            if v < -half { return v < -half - width ? v - width * (v / width).rounded() : v + width }
            return v
        }
        // Only the buckets the search square overlaps (at most 3 × 3).
        let x0 = Int(((p.x - radius) / cellSize).rounded(.down)), x1 = Int(((p.x + radius) / cellSize).rounded(.down))
        let y0 = Int(((p.y - radius) / cellSize).rounded(.down)), y1 = Int(((p.y + radius) / cellSize).rounded(.down))
        let r2 = radius * radius
        for by in y0...y1 {
            let row = wrapIndex(by) * columns
            for bx in x0...x1 {
                for j in buckets[row + wrapIndex(bx)] {
                    let dx = wrapped(positions[j].x - p.x)
                    guard abs(dx) < radius else { continue }
                    let dy = wrapped(positions[j].y - p.y)
                    guard abs(dy) < radius else { continue }
                    let d2 = dx * dx + dy * dy
                    if d2 < r2 { body(j, CGVector(dx: dx, dy: dy), d2.squareRoot()) }
                }
            }
        }
    }
}

/// A small, fast pseudo-random generator (xorshift64*) for the simulation's noise.
private struct FastRandom {
    private var state: UInt64 = 0x9E37_79B9_7F4A_7C15 ^ UInt64(UInt32.random(in: 1...UInt32.max))

    /// A uniform number in 0..<1.
    mutating func unit() -> Double {
        state ^= state >> 12
        state ^= state << 25
        state ^= state >> 27
        return Double((state &* 0x2545_F491_4F6C_DD1D) >> 11) * 0x1p-53
    }
}

/// A growing fungal thread.
struct Hypha {
    var points: [CGPoint]
    var heading: Double
    var maxLength: Int
    var growthCarry: Double = 0
}

/// A drainage and aeration channel opened by a soil animal as it eats its way
/// through the soil. Its walls are lined with the animal's droppings.
struct Burrow {
    /// `Particle.serial` of the animal digging it.
    var owner: Int
    /// Stored unwrapped (continuous across the torus edges), like hypha points.
    var points: [CGPoint] = []
    /// World time each point was laid down; old stretches silt up again.
    var times: [Double] = []
}

/// A microbial mat: a slimy sheet of bacteria spread over a grain or leaf,
/// layered like a cake – green cyanobacteria on top where the light falls,
/// purple sulfur bacteria below them, and a dark core of sulfate reducers
/// where no oxygen reaches.
struct MicrobialMat {
    var center: CGPoint
    var radius: CGFloat
    var seed: Double
    /// Gliding cyanobacterial threads: direction from the centre, distance
    /// out (as a fraction of the radius), length in points and drift phase.
    var filaments: [(angle: Double, distance: Double, length: CGFloat, phase: Double)]

    /// Lobed outline radius in direction `angle`; `salt` gives each layer its own wobble.
    func edge(_ angle: Double, salt: Double = 0) -> CGFloat {
        let s = seed + salt
        let wobble = 0.16 * sin(3 * angle + s) + 0.09 * sin(5 * angle + 2 * s) + 0.05 * sin(9 * angle + 3 * s)
        return radius * CGFloat(1 + wobble)
    }

    /// How many mats a dive holds (before scaling by the film's area): wet
    /// surfaces grow most, bark and leaves a few, open air none.
    static func count(in stratum: Stratum) -> Int {
        switch stratum {
        case .ground, .stems: 5
        case .topsoil: 4
        case .roots, .branches, .treetops: 3
        case .deepSoil: 1
        case .air: 0
        }
    }
}

@Observable
final class MicrobeWorld {
    static let size = CGSize(width: 4800, height: 4800)
    /// Populations scale with the area of the water film (relative to a 2400 × 2400 film).
    static let areaScale = 4
    static let cellLength: CGFloat = 80
    static let cellWidth: CGFloat = 32
    /// How many of each prey species the water film holds.
    static let preyTargets = (coccus: 70 * areaScale, flagellate: 35 * areaScale, ciliate: 12 * areaScale)
    static let maxHyphae = 60 * areaScale
    /// Viruses, and grains your cell can eat (pollen), from the catalogue.
    static let phages = Species.catalog.filter(\.isPhage)
    static let foodGrains = Species.catalog.filter { if case .food = $0.behaviour { true } else { false } }
    /// Algae that drift back in when the water gets clean.
    static let cleanWaterAlgae = Species.catalog.filter(\.thrivesInCleanWater)

    // Rendered every frame by the TimelineView; not observed.
    @ObservationIgnored private(set) var particles: [Particle] = []
    @ObservationIgnored private(set) var hyphae: [Hypha] = []
    @ObservationIgnored private(set) var amoebas: [Amoeba] = []
    /// Channels opened by the mesofauna.
    @ObservationIgnored private(set) var burrows: [Burrow] = []
    /// Microbial mats on the surfaces of this layer; they don't move.
    @ObservationIgnored private(set) var mats: [MicrobialMat] = []
    /// Your cell is gliding over a microbial mat.
    @ObservationIgnored private(set) var onMat = false
    @ObservationIgnored private var announcedMat = false
    @ObservationIgnored private var nextSerial = 1
    /// Your cell is swimming along an open channel.
    @ObservationIgnored private(set) var inChannel = false
    @ObservationIgnored private var announcedChannel = false
    @ObservationIgnored private var announcedPellet = false
    @ObservationIgnored private var announcedLitter = false
    @ObservationIgnored private var announcedLitterGone = false
    @ObservationIgnored private var announcedJump = false
    @ObservationIgnored private var announcedBoxMite = false
    @ObservationIgnored private var announcedDroppings = false
    /// How long a stretch of channel stays open, and how many points it keeps.
    static let channelLifetime = 150.0, channelPoints = 80
    /// What is going on inside the player's cell right now.
    @ObservationIgnored private(set) var processes: [CellProcess] = []
    @ObservationIgnored private(set) var cellPosition = CGPoint(x: 2400, y: 2400)
    @ObservationIgnored private(set) var heading = 0.0
    @ObservationIgnored private(set) var speed: CGFloat = 0
    @ObservationIgnored private(set) var onHighway = false
    @ObservationIgnored private(set) var time = 0.0
    /// Simulation steps so far; staggers work that is done only every few frames.
    @ObservationIgnored private var frame = 0
    /// Beyond this distance (in x or y) from your cell, out of sight, some work is done less often.
    static let nearbyRange: CGFloat = 900
    @ObservationIgnored var steering: CGVector?
    @ObservationIgnored private var messageTime = 0.0
    @ObservationIgnored private var milestoneTime = 0.0
    /// Kinds whose swarming the player has already been told about.
    @ObservationIgnored private var announcedSwarms: Set<ParticleKind> = []
    @ObservationIgnored private var announcedLysis = false
    @ObservationIgnored private var announcedIron = false
    @ObservationIgnored private var announcedNitrogen = false
    @ObservationIgnored private var announcedTun = false
    @ObservationIgnored private var announcedWaking = false
    /// Sounds made since the soundscape last collected them, and when each cue last played.
    @ObservationIgnored private var soundEvents: [SoundEvent] = []
    @ObservationIgnored private var lastSound: [SoundCue: Double] = [:]
    /// Water quality below which water bears curl up into a tun, and above which they wake.
    static let tunQuality = 0.32, wakeQuality = 0.40
    /// Multiplier on how fast pollution seeps in; halved in a pristine wetland.
    @ObservationIgnored private var seepage = 1.0

    // HUD state.
    private(set) var energy = 0.7
    private(set) var health = 1.0
    private(set) var toxicity = 0.65
    private(set) var nutrients = 0.15
    /// Species touched during this dive.
    private(set) var discovered: Set<Species> = []
    private(set) var latestDiscovery: Species?
    /// Whether `latestDiscovery` is new to the journal or was already in it.
    private(set) var latestNews = DiscoveryNews.new
    /// Everything in the journal: the field album as it was when the dive
    /// began, plus what was found during the dive.
    private(set) var journal: Set<Species> = []
    /// Who had already found each species (by `Species.id`) when the dive
    /// began, first finder first.
    private let albumFinders: [String: [String]]
    /// The player diving, to tell their own earlier finds from a team mate's.
    let playerName: String
    /// Field-album sketches: each specimen as it looked the moment you touched it.
    private(set) var sketches: [SpecimenSketch] = []
    private(set) var message: String?
    private(set) var poisonsFiltered = 0
    /// One line describing the main process inside your cell.
    private(set) var cellActivity = "Swimming through the soil water."
    private(set) var milestonesReached: Set<WaterMilestone> = []
    /// Shown as a banner for a few seconds after it is reached.
    private(set) var latestMilestone: WaterMilestone?
    let startQuality: Double

    /// 0…1: clean water rich in nutrients.
    var waterQuality: Double { (1 - toxicity) * 0.6 + nutrients * 0.4 }

    /// The next milestone still to reach, if any.
    var nextMilestone: WaterMilestone? { WaterMilestone.allCases.first { !milestonesReached.contains($0) } }

    /// The woodland layer this dive takes place in; it sets the colour of clean water.
    let stratum: Stratum
    /// How many of each of `foodGrains` are kept drifting in this layer.
    private let grainTargets: [Int]

    /// - Parameters:
    ///   - album: the field album's pages when the dive begins; those species
    ///     start out in the journal.
    ///   - playerName: the player diving.
    init(stratum: Stratum = .ground, album: [SpecimenSketch] = [], playerName: String = "") {
        self.stratum = stratum
        self.playerName = playerName
        albumFinders = Dictionary(album.map { ($0.discoveryID, [$0.finder] + $0.alsoFoundBy) },
                                  uniquingKeysWith: { first, _ in first })
        journal = Set(album.compactMap { Species.named($0.discoveryID) })
        startQuality = (1 - 0.65) * 0.6 + 0.15 * 0.4
        let n = Self.areaScale
        // Food grains are topped up to four fifths of their starting number in
        // this layer (a grain that does not occur here is not topped up at all).
        grainTargets = Self.foodGrains.map { $0.abundance(stratum) * 4 / 5 * n }
        for _ in 0..<MicrobialMat.count(in: stratum) * n { spawnMat() }
        for _ in 0..<6 * n { spawnHypha(at: randomPoint(), length: Int.random(in: 30...60), grown: true) }
        func populate(_ species: [Species]) {
            for s in species {
                for _ in 0..<s.abundance(stratum) * n { spawn(.organism(s)) }
            }
        }
        populate(Species.catalog.filter(\.isSpore))
        populate(Self.phages)
        for _ in 0..<30 * n { spawn(.poison) }
        for _ in 0..<25 * n { spawn(.detritus) }
        populate(Self.foodGrains)
        for _ in 0..<ParticleKind.litterAmount(in: stratum) * n { spawn(.litter) }
        for _ in 0..<4 * n { spawnAmoeba() }
        populate(Species.creatures.filter { $0.anatomy == nil })
        populate(Self.diveSelection(in: stratum))
        for _ in 0..<Self.preyTargets.coccus { spawn(.coccus) }
        for _ in 0..<Self.preyTargets.flagellate { spawn(.flagellate) }
        for _ in 0..<Self.preyTargets.ciliate { spawn(.ciliate) }
    }

    /// How many of the species described as data live in one dive.
    static let speciesPerDive = 14

    /// A different handful of the data species for every dive: those that live
    /// in `stratum`, drawn without replacement with chances set by their
    /// rarity (weighted sampling: the largest keys u^(1/weight) win).
    static func diveSelection(in stratum: Stratum, count: Int = speciesPerDive) -> [Species] {
        let candidates = Species.creatures.filter { $0.anatomy != nil && $0.abundance(stratum) > 0 }
        return candidates
            .map { ($0, pow(Double.random(in: Double.ulpOfOne...1), 1 / $0.rarity.weight)) }
            .sorted { $0.1 > $1.1 }
            .prefix(count)
            .map(\.0)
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
        emit(.bubbles, at: cellPosition, size: 8, spacing: 0)
        for k in 0..<6 { startProcess(.export, angle: Double(k) / 6 * 2 * .pi) }
        for k in 0..<12 {
            let angle = Double(k) / 12 * 2 * .pi
            var bubble = Particle(kind: .nutrient, position: cellPosition, radius: 4, phase: angle)
            // A quick push out of the cell; viscosity stops it within a few body lengths.
            bubble.velocity = CGVector(dx: cos(angle) * 180, dy: sin(angle) * 180)
            particles.append(bubble)
        }
        say("Nutrients released – the water gets richer.")
    }

    // MARK: Simulation

    func step(dt rawDt: Double) {
        // A step backwards (or a broken clock) would turn sqrt(dt) into NaN
        // and poison every position; skip it.
        guard rawDt.isFinite, rawDt > 0 else { return }
        let dt = min(rawDt, 1.0 / 20)
        time += dt
        frame &+= 1
        moveCell(dt: dt)
        updateParticles(dt: dt)
        updateFoodWeb(dt: dt)
        updateAmoebas(dt: dt)
        growHyphae(dt: dt)
        updateBurrows(dt: dt)
        updateWater(dt: dt)
        updateProcesses(dt: dt)
        checkMilestones()
        replenish()
    }

    private func moveCell(dt: Double) {
        onHighway = hyphae.contains { hypha in
            // Hypha points are stored unwrapped; compare against the image of
            // the cell nearest to the hypha's base.
            guard let base = hypha.points.first else { return false }
            let d = Self.delta(from: base, to: cellPosition)
            // A thread grows 12 points per segment, so it can't reach a cell further away than that.
            let reach = CGFloat(hypha.maxLength) * 12 + 16
            guard abs(d.dx) < reach, abs(d.dy) < reach else { return false }
            let cell = CGPoint(x: base.x + d.dx, y: base.y + d.dy)
            return zip(hypha.points, hypha.points.dropFirst()).contains { distance(cell, toSegment: $0, $1) < 16 }
        }
        if onHighway && !discovered.contains(.mycelium) {
            // Sketch the threads around you, relative to your cell.
            var sketch = makeSketch(.mycelium)
            sketch.threads = hyphae.compactMap { hypha -> [CGPoint]? in
                let points = hypha.points.map { point -> CGPoint in
                    let d = Self.delta(from: cellPosition, to: point)
                    return CGPoint(x: d.dx, y: d.dy)
                }
                return points.contains { hypot($0.x, $0.y) < 500 } ? points : nil
            }
            .prefix(6).map { $0 }
            discover(.mycelium, sketch: sketch)
        }

        // Open channels left by the mesofauna: water drains through them and
        // they are free of grains, so swimming is easier.
        inChannel = burrows.contains { burrow in
            guard let base = burrow.points.first else { return false }
            let d = Self.delta(from: base, to: cellPosition)
            let cell = CGPoint(x: base.x + d.dx, y: base.y + d.dy)
            return zip(burrow.points, burrow.points.dropFirst()).contains { distance(cell, toSegment: $0, $1) < 20 }
        }
        if inChannel && !announcedChannel {
            announcedChannel = true
            say("You're in a channel opened by soil animals. Water drains and air flows through it – swimming is easier here.")
        }

        // Microbial mats: their slime is sticky, but the cyanobacteria on top
        // leak sugars and oxygen that feed your cell.
        onMat = mats.contains { mat in
            let d = Self.delta(from: mat.center, to: cellPosition)
            guard abs(d.dx) < mat.radius * 1.4, abs(d.dy) < mat.radius * 1.4 else { return false }
            return hypot(d.dx, d.dy) < mat.edge(atan2(d.dy, d.dx))
        }
        if onMat {
            energy = min(1, energy + 0.01 * dt)
            nutrients = min(1, nutrients + 0.002 * dt)
            if !announcedMat {
                announcedMat = true
                say("A microbial mat! Green cyanobacteria on top, purple sulfur bacteria below, a dark oxygen-free core. Its slime is sticky but full of food.")
            }
        }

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
        if onHighway {
            targetSpeed *= 1.8
        } else if inChannel {
            targetSpeed *= 1.35
        } else if onMat {
            targetSpeed *= 0.75
        }
        // At this scale water is as thick as honey (Reynolds number ≈ 0.0001):
        // there is no momentum, so speed follows the flagellar thrust almost
        // instantly – stop pushing and the cell stops dead.
        speed += (targetSpeed - speed) * min(1, 25 * dt)
        // Brownian motion knocks the cell off course unless you keep steering,
        // and jostles it sideways a little.
        if steering == nil { heading += Self.gaussian() * sqrt(dt) * 0.12 }
        let jostle = Self.brownianStep(radius: Self.cellLength / 2, dt: dt)
        cellPosition.x += cos(heading) * speed * dt + jostle.dx
        cellPosition.y += sin(heading) * speed * dt + jostle.dy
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
        var crumbs: [Particle] = []
        for i in particles.indices {
            var p = particles[i]
            p.age += dt
            // Viscosity: any velocity (e.g. a burst of released nutrients) dies
            // away within a fraction of a second – nothing coasts.
            let decay = exp(-8 * dt)
            p.velocity.dx *= decay
            p.velocity.dy *= decay
            // Brownian motion shakes small things far more than large ones.
            // Stalked organisms are anchored; caught prey is held fast.
            // Multicellular animals are far too big to be noticeably jostled.
            let toCell = Self.delta(from: p.position, to: cellPosition)
            // Out of sight, the jostling is done every 4th frame (staggered) with a longer step.
            let far = abs(toCell.dx) > Self.nearbyRange || abs(toCell.dy) > Self.nearbyRange
            if !p.kind.isAnchored && !p.caught && p.radius < 30 && (!far || (frame &+ p.serial) % 4 == 0) {
                let jostle = Self.brownianStep(radius: p.radius, dt: far ? dt * 4 : dt)
                p.position.x += jostle.dx
                p.position.y += jostle.dy
            }
            let d = hypot(toCell.dx, toCell.dy)
            // Phages drift towards a host they sense nearby.
            if p.kind.isVirus && d < 260 && d > 1 {
                p.position.x += toCell.dx / d * 22 * dt
                p.position.y += toCell.dy / d * 22 * dt
            }
            p.position.x += p.velocity.dx * dt
            p.position.y += p.velocity.dy * dt
            // Your swimming cell drags the thick water along with it; drifting
            // particles nearby are carried too (Stokes flow, falling off as 1/distance).
            if !p.kind.isPrey && !p.kind.isHaeckel && p.kind != .litter && d > Self.cellLength / 2 && d < 260 {
                let carry = min(0.45, 28 / d)
                p.position.x += cos(heading) * speed * carry * dt
                p.position.y += sin(heading) * speed * carry * dt
            }
            p.position = Self.wrap(p.position)

            if p.kind == .nutrient && p.age > 3 { removed.insert(i) }
            if p.chew > 0 && !p.kind.isMesofauna { p.chew -= dt }
            // Droppings slowly crumble (faster where bacteria crowd onto them),
            // releasing nutrients into the water.
            if p.kind == .pellet {
                p.contraction += dt / 90
                nutrients = min(1, nutrients + 0.00003 * dt)
                if p.contraction >= 1 {
                    removed.insert(i)
                    var burst = Particle(kind: .nutrient, position: p.position, radius: 3, phase: 0)
                    burst.velocity = CGVector(dx: .random(in: -25...25), dy: .random(in: -25...25))
                    crumbs.append(burst)
                }
            }

            if d < p.radius + MicrobeWorld.cellLength / 2 {
                switch p.kind {
                case .organism(let species):
                    if !discovered.contains(species) { discover(species, sketch: makeSketch(species, from: p)) }
                    switch species.behaviour {
                    case .phage:
                        health -= 0.22
                        say("A virus latched on! Swim away and eat to recover.")
                        emit(.hurt, at: p.position, size: p.radius, spacing: 0.4)
                        removed.insert(i)
                    case .food:
                        absorb(.food, at: toCell)
                        emit(.plop, at: p.position, size: p.radius)
                        removed.insert(i)
                    default:
                        // Gently nudge it aside (unless it is anchored by a stalk).
                        if d > 0 && !species.isAnchored {
                            p.position.x -= toCell.dx / d * 2
                            p.position.y -= toCell.dy / d * 2
                        }
                    }
                case .poison:
                    toxicity = max(0, toxicity - 0.022)
                    // Breaking it down costs ATP; see updateProcesses.
                    absorb(.toxin, at: toCell)
                    emit(.ping, at: p.position, size: p.radius)
                    poisonsFiltered += 1
                    if poisonsFiltered == 1 || poisonsFiltered % 10 == 0 {
                        say("Poison broken down (\(poisonsFiltered) so far) – the water is cleaner.")
                    }
                    removed.insert(i)
                case .detritus:
                    // The energy arrives as it is digested; see updateProcesses.
                    absorb(.food, at: toCell)
                    emit(.plop, at: p.position, size: p.radius)
                    removed.insert(i)
                case .litter:
                    // Far too big to swallow: your enzymes nibble at its surface.
                    if p.chew <= 0 {
                        p.chew = 2.5
                        p.contraction = min(1, p.contraction + 0.02)
                        absorb(.food, at: toCell)
                        emit(.crunch, at: cellPosition, size: 10)
                        if !announcedLitter {
                            announcedLitter = true
                            say(p.germinated
                                ? "A piece of dead root. Your enzymes nibble at it – but soil animals do most of the chewing."
                                : "A piece of rotting leaf. Your enzymes nibble at it – but soil animals do most of the chewing.")
                        }
                    }
                case .pellet:
                    // Droppings are chewed-up litter: easy food for a bacterium.
                    absorb(.food, at: toCell)
                    emit(.plop, at: p.position, size: p.radius)
                    removed.insert(i)
                    if !announcedPellet {
                        announcedPellet = true
                        say("A soil animal's dropping – chewed-up leaf, easy for bacteria like you to break down!")
                    }
                case .nutrient, .coccus, .flagellate, .ciliate:
                    break
                }
            }

            // Spores germinate into new mycelium once the water is good enough.
            if p.kind.isSpore && !p.germinated && p.age > 6 && waterQuality > 0.5 && Double.random(in: 0...1) < 0.05 * dt {
                p.germinated = true
                spawnHypha(at: p.position, length: Int.random(in: 25...45), grown: false)
                say("A spore germinated – new mycelium is growing!")
                emit(.bubbles, at: p.position, size: 30)
            }
            particles[i] = p
        }
        particles.remove(atOffsets: removed)
        particles.append(contentsOf: crumbs)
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
                emit(.pop, at: particles[j].position, size: particles[j].radius)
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
                    // Credit the ambush predator (sun animalcule) that pulled it in.
                    if let j = particles.indices.first(where: {
                        Self.isAmbusher(particles[$0].kind)
                            && Self.distance(particles[$0].position, p.target) < particles[$0].radius * 2
                    }) {
                        particles[j].meals += 1
                        emit(.gulp, at: particles[j].position, size: particles[j].radius)
                    }
                } else {
                    p.position.x += dx / d * 35 * dt
                    p.position.y += dy / d * 35 * dt
                    p.position = Self.wrap(p.position)
                }
            } else {
                // Each individual swims at its own pace.
                let individual = 0.7 + 0.6 * (p.phase / (2 * .pi))
                // Out of sight, prey look around only every few frames (staggered),
                // making up for it with a longer time step.
                let toCell = Self.delta(from: p.position, to: cellPosition)
                let interval = abs(toCell.dx) > Self.nearbyRange || abs(toCell.dy) > Self.nearbyRange ? 4 : 1
                if (frame &+ p.serial) % interval == 0 {
                    p.fleeing = steerPrey(&p, index: i, grid: grid, removed: &removed, dt: dt * Double(interval)).fleeing
                }
                // Swarm members mostly follow the group instead of wandering.
                let wander = p.swarming ? 0.25 : 1.0
                switch p.kind {
                case .coccus:
                    // Run and tumble: straight runs, then a random new direction.
                    if !p.swarming && !p.fleeing && Double.random(in: 0...1) < 0.35 * dt {
                        p.heading = .random(in: 0...(2 * .pi))
                    }
                case .flagellate:
                    // Flagellates swim in gentle helical arcs rather than jittering.
                    p.heading += (sin(p.age * 0.7 + p.phase) * 0.6 + sin(p.age * 2.1 + p.phase * 1.7) * 0.4) * dt * wander
                default:
                    p.heading += sin(p.age * 0.4 + p.phase) * 0.5 * dt * wander
                }
                // Ciliates digest the bacteria in their food vacuoles.
                if p.meals > 0 {
                    p.digest += dt
                    if p.digest > 8 {
                        p.digest = 0
                        p.meals -= 1
                    }
                }
                let boost = p.fleeing ? 1.6 : (p.swarming ? 1.15 : 1)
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

        // Neighbour lookups for the larger organisms (reach up to 300 points).
        let near = SpatialGrid(particles: particles, minimumCellSize: 300)
        func edible(_ i: Int, _ kinds: Set<ParticleKind>) -> Bool {
            kinds.contains(particles[i].kind) && !particles[i].caught && !removed.contains(i)
        }

        // Litter fragments, for the mesofauna to find; their droppings.
        let litter = particles.indices.filter { particles[$0].kind == .litter }
        var droppings: [Particle] = []
        var pelletCount = count(.pellet)

        // Predators, grazers and algae.
        for j in particles.indices where particles[j].kind.isHaeckel {
            // Out of sight, organisms live in steps twice as long, on alternate frames.
            let away = Self.delta(from: particles[j].position, to: cellPosition)
            let interval = abs(away.dx) > Self.nearbyRange || abs(away.dy) > Self.nearbyRange ? 2 : 1
            guard (frame &+ particles[j].serial) % interval == 0 else { continue }
            let dt = dt * Double(interval)
            var h = particles[j]
            guard let species = h.kind.species else { continue }
            switch species.behaviour {
            case .litterFeeder(let feeder):
                updateMesofauna(&h, feeder: feeder, litter: litter, removed: &removed, dt: dt)
            case .ambush:
                // Anything swimming into the axopods sticks and is reeled in.
                near.forEach(near: h.position, radius: h.radius * 2.2) { i, _, _ in
                    guard particles[i].kind.isPrey, !particles[i].caught, !removed.contains(i) else { return }
                    particles[i].caught = true
                    particles[i].target = h.position
                    emit(.snag, at: h.position, size: h.radius)
                }
            case .creeper(let pace):
                // Shelled amoebae creep after the nearest small prey and engulf it.
                var best: (index: Int, offset: CGVector, distance: CGFloat)?
                near.forEach(near: h.position, radius: 280) { i, offset, d in
                    guard edible(i, [.coccus, .flagellate]), d < (best?.distance ?? .infinity) else { return }
                    best = (i, offset, d)
                }
                if let best {
                    if best.distance < h.radius {
                        removed.insert(best.index)
                        h.meals += 1
                        emit(.gulp, at: h.position, size: h.radius)
                    } else {
                        h.position.x += best.offset.dx / best.distance * pace * dt
                        h.position.y += best.offset.dy / best.distance * pace * dt
                    }
                }
            case .grazer(let grazer):
                updateGrazer(&h, species: species, grazer: grazer, near: near, removed: &removed, dt: dt)
            case .bellOnStalk:
                // Coils up when something large comes close, then slowly stretches out
                // again; while open, its cilia whirl bacteria into the bell.
                if Self.distance(h.position, cellPosition) < h.radius * 4.5 {
                    // The stalk coils up like a spring.
                    if h.contraction < 0.5 { emit(.zip, at: h.position, size: h.radius, spacing: 0.05) }
                    h.contraction = 1
                } else {
                    h.contraction = max(0, h.contraction - 0.5 * dt)
                }
                if h.contraction < 0.3 {
                    near.forEach(near: Self.wrap(h.bellPosition), radius: h.radius * 2.5) { i, offset, d in
                        guard edible(i, [.coccus]) else { return }
                        if d < h.radius * 0.6 {
                            removed.insert(i)
                            h.meals += 1
                            emit(.gulp, at: h.position, size: h.radius)
                        } else {
                            particles[i].position.x -= offset.dx / d * 30 * dt
                            particles[i].position.y -= offset.dy / d * 30 * dt
                            particles[i].position = Self.wrap(particles[i].position)
                        }
                    }
                }
            case .poisonBinder:
                // Rusty iron-oxide stalks bind poison that drifts against them.
                near.forEach(near: h.position, radius: h.radius) { i, _, _ in
                    guard particles[i].kind == .poison, !removed.contains(i) else { return }
                    removed.insert(i)
                    toxicity = max(0, toxicity - 0.004)
                    h.meals = min(6, h.meals + 1)
                    emit(.ping, at: h.position, size: h.radius)
                    if !announcedIron && Self.distance(h.position, cellPosition) < 700 {
                        announcedIron = true
                        say("Iron bacteria trapped poison on their rusty stalks!")
                    }
                }
            case .glider(let pace):
                // Diatoms glide back and forth; desmids creep slowly. All algae
                // soak up nutrient bubbles and dissolved nutrients.
                let glide = pace * sin(h.age * 0.25 + h.phase)
                h.position.x += cos(h.phase) * glide * dt
                h.position.y += sin(h.phase) * glide * dt
                near.forEach(near: h.position, radius: h.radius * 1.6) { i, _, _ in
                    guard particles[i].kind == .nutrient, !removed.contains(i) else { return }
                    removed.insert(i)
                    h.meals += 1
                    emit(.plop, at: h.position, size: h.radius)
                }
                if Double.random(in: 0...1) < nutrients * 0.25 * dt { h.meals += 1 }
                // Heterocysts turn nitrogen from the air into nutrients for everyone.
                if species.fixesNitrogen {
                    nutrients = min(1, nutrients + 0.00005 * dt)
                    if !announcedNitrogen && Self.distance(h.position, cellPosition) < 500 {
                        announcedNitrogen = true
                        say("The pale beads in this \(species.title.lowercased()) are heterocysts – they fix nitrogen from the air and enrich the water.")
                    }
                }
            case .phage, .spore, .food, .mycelium, .amoeba:
                break
            }
            // Digest slowly.
            if h.meals > 0 {
                h.digest += dt
                if h.digest > (species.isLitterFeeder ? 10 : 15) {
                    h.digest = 0
                    h.meals -= 1
                    // Bacteria-eating nematodes excrete the extra nitrogen from the bacteria they eat.
                    if species.excretesNitrogen { nutrients = min(1, nutrients + 0.004) }
                    // Mesofauna leave a dropping of chewed litter behind them in their channel.
                    if species.isLitterFeeder && pelletCount < 15 * Self.areaScale && Double.random(in: 0...1) < 0.5 {
                        let tail = CGPoint(x: h.position.x - cos(h.heading) * h.radius * 1.05,
                                           y: h.position.y - sin(h.heading) * h.radius * 1.05)
                        var pellet = Particle(kind: .pellet, position: Self.wrap(tail),
                                              radius: h.radius * .random(in: 0.09...0.13), phase: .random(in: 0...(2 * .pi)))
                        pellet.serial = nextSerial
                        nextSerial += 1
                        droppings.append(pellet)
                        pelletCount += 1
                        if !announcedDroppings && Self.distance(h.position, cellPosition) < 600 {
                            announcedDroppings = true
                            say("A soil animal left a dropping in its channel. Bacteria will break it down into nutrients.")
                        }
                    }
                }
            }
            h.meals = min(h.meals, 6)
            h.position = Self.wrap(h.position)
            particles[j] = h
        }
        particles.remove(atOffsets: removed)
        particles.append(contentsOf: droppings)
    }

    /// Roaming animals (rotifers, water bears, nematodes, copepods, water mites):
    /// they wander and eat small prey that ends up at their mouth. How they move
    /// depends on their gait.
    private func updateGrazer(_ h: inout Particle, species: Species, grazer: Grazer, near: SpatialGrid,
                              removed: inout IndexSet, dt: Double) {
        let toCell = Self.delta(from: h.position, to: cellPosition)
        let dCell = hypot(toCell.dx, toCell.dy)
        let name = species.title.lowercased()
        // Smooth, purposeful wandering: slow drifts of heading made from
        // incommensurate waves, no per-frame dice rolls.
        var turn = sin(h.age * 0.23 + h.phase) * 0.35 + sin(h.age * 0.071 + h.phase * 2.3) * 0.25
        // Water bears plod: they turn even more slowly.
        if grazer.gait == .plodding { turn *= 0.5 }
        if grazer.gait == .tracking && dCell < 380 {
            // Bacteria-eating nematodes follow the scent of bacteria – including you.
            var delta = atan2(toCell.dy, toCell.dx) - h.heading
            while delta > .pi { delta -= 2 * .pi }
            while delta < -.pi { delta += 2 * .pi }
            turn = delta * 1.2
        }
        // Water bears shut down into a 'tun' when the water is poor: they pull
        // in head and legs, lose most of their water and stop moving and
        // eating. They wake again once the water is cleaner. `contraction`
        // is the tun state (0 = active, 1 = tun).
        var dormant = false
        if grazer.gait == .plodding {
            let wasTun = h.contraction > 0.9
            if waterQuality < Self.tunQuality {
                h.contraction = min(1, h.contraction + 0.25 * dt)
            } else if waterQuality > Self.wakeQuality {
                h.contraction = max(0, h.contraction - 0.12 * dt)
            }
            dormant = h.contraction > 0.3
            if dCell < 700 {
                if h.contraction > 0.9 && !announcedTun {
                    announcedTun = true
                    say("This \(name) has curled into a 'tun' – the water is too poor. Clean it and it will wake up.")
                } else if wasTun && h.contraction <= 0.9 && !announcedWaking {
                    announcedWaking = true
                    say("A \(name) is waking from its tun – the water is good enough again!")
                }
            }
        }
        if dormant { turn = 0 }
        h.heading += turn * dt
        var pace = grazer.pace
        switch grazer.gait {
        case .hopping:
            // Copepods move in jerky hops.
            pace *= 0.2 + 2.4 * pow(max(0, sin(h.age * 2.5 + h.phase)), 6)
        case .plodding:
            // Water bears walk steadily, pausing now and then to probe with their stylets.
            pace *= min(1, max(0, 0.5 + 2 * sin(h.age * 0.13 + h.phase))) * (1 - h.contraction)
        case .steady, .tracking:
            break
        }
        h.position.x += cos(h.heading) * pace * dt
        h.position.y += sin(h.heading) * pace * dt
        let mouth = Self.wrap(CGPoint(x: h.position.x + cos(h.heading) * h.radius * 0.8,
                                      y: h.position.y + sin(h.heading) * h.radius * 0.8))
        var meals = h.meals
        near.forEach(near: mouth, radius: h.radius * 0.45) { i, _, _ in
            guard !dormant, meals < 6, grazer.menu.contains(particles[i].kind), !particles[i].caught,
                  !removed.contains(i) else { return }
            removed.insert(i)
            meals += 1
        }
        if meals > h.meals { emit(.gulp, at: h.position, size: h.radius) }
        h.meals = meals
        if grazer.gait == .tracking && dCell < h.radius * 0.5 + Self.cellLength * 0.4 {
            health -= 0.22 * dt
            emit(.hurt, at: h.position, size: h.radius, spacing: 0.9)
            if message == nil { say("A \(name) is nibbling at you – swim away!") }
        }
    }

    /// Mites, springtails, proturans and pauropods: they look for decaying litter
    /// or fungal threads, walk to it and chew. Wherever they go they open a
    /// channel through the soil. Box mites fold shut and springtails jump away
    /// when your cell comes too close.
    private func updateMesofauna(_ h: inout Particle, feeder: LitterFeeder, litter: [Int], removed: inout IndexSet, dt: Double) {
        let toCell = Self.delta(from: h.position, to: cellPosition)
        let dCell = hypot(toCell.dx, toCell.dy)
        let near = dCell < 700
        var pace = feeder.pace
        let name = h.kind.species?.title.lowercased() ?? "animal"

        // Defences. `contraction` is 1 when folded shut (box mite) or the spring
        // has just fired (springtail).
        switch feeder.defence {
        case .foldShut:
            // Box mites fold their head shield down like a lid and tuck their legs in.
            if dCell < h.radius * 1.9 {
                if h.contraction < 0.5 && h.contraction + 3 * dt >= 0.5 { emit(.clack, at: h.position, size: h.radius, spacing: 0.05) }
                h.contraction = min(1, h.contraction + 3 * dt)
                h.restless = 3
            } else if h.restless > 0 {
                h.restless -= dt
            } else {
                h.contraction = max(0, h.contraction - 0.4 * dt)
            }
            if h.contraction > 0.9 && near && !announcedBoxMite {
                announcedBoxMite = true
                say("The \(name) folded shut – its armoured lid closes over mouth and legs. Give it a moment.")
            }
            if h.contraction > 0.3 { pace = 0 }
        case .jump:
            h.contraction = max(0, h.contraction - 1.5 * dt)
            let startled = dCell < h.radius * 2.4
            if h.contraction == 0 && (startled || Double.random(in: 0...1) < dt / 40) {
                // The furcula snaps down and flings it away.
                let away = startled ? atan2(-toCell.dy, -toCell.dx) : h.heading + .random(in: -1...1)
                h.velocity = CGVector(dx: cos(away) * 1500, dy: sin(away) * 1500)
                h.heading = away + .random(in: -0.8...0.8)
                h.contraction = 1
                h.foodTarget = nil
                emit(.boing, at: h.position, size: h.radius, spacing: 0.05)
                if near && !announcedJump {
                    announcedJump = true
                    say("Boing! The \(name) snapped its spring (furcula) and jumped away.")
                }
            }
            if h.contraction > 0.4 { pace = 0 }
        case .dash:
            // Quick dashes with sudden changes of direction.
            pace *= 0.3 + 1.3 * max(0, sin(h.age * 3 + h.phase))
            if Double.random(in: 0...1) < 0.35 * dt { h.heading += .random(in: -1.2...1.2) }
        case .none:
            break
        }

        // Look around for food now and then.
        h.retarget -= dt
        if h.retarget <= 0 {
            h.retarget = 1.5 + Double(h.serial % 7) * 0.1
            if h.meals < 6, let food = findFood(for: h, feeder: feeder, litter: litter) {
                h.foodTarget = food.point
                h.foodIsHypha = food.isHypha
            } else {
                h.foodTarget = nil
            }
        }

        // Head for the food, or wander.
        var turn = sin(h.age * 0.23 + h.phase) * 0.35 + sin(h.age * 0.071 + h.phase * 2.3) * 0.25
        if let target = h.foodTarget {
            let offset = Self.delta(from: h.position, to: target)
            var delta = atan2(offset.dy, offset.dx) - h.heading
            while delta > .pi { delta -= 2 * .pi }
            while delta < -.pi { delta += 2 * .pi }
            turn = max(-1.5, min(1.5, delta * 2))
        }
        if pace > 0 { h.heading += turn * dt }

        // Chew whatever is at the mouth.
        let mouth = CGPoint(x: h.position.x + cos(h.heading) * h.radius * 0.9,
                            y: h.position.y + sin(h.heading) * h.radius * 0.9)
        var eating = false
        if pace > 0, h.meals < 6 {
            if feeder.eatsLitter, let i = litter.first(where: {
                !removed.contains($0) && Self.distance(mouth, particles[$0].position) < particles[$0].radius * 0.8
            }) {
                eating = true
                // Mites shred litter fastest; the others mostly graze the fungi growing on it.
                particles[i].contraction += dt * feeder.shredRate
                if particles[i].contraction >= 1 {
                    removed.insert(i)
                    nutrients = min(1, nutrients + 0.01)
                    h.foodTarget = nil
                    emit(.bubbles, at: particles[i].position, size: particles[i].radius, spacing: 0)
                    if Self.distance(particles[i].position, cellPosition) < 800 && !announcedLitterGone {
                        announcedLitterGone = true
                        say("The leaf fragment has been eaten up – turned into droppings, channels and nutrients.")
                    }
                }
            } else if h.foodIsHypha, let target = h.foodTarget, Self.distance(mouth, target) < 22 {
                eating = true
            }
        }
        if eating {
            pace *= 0.1
            h.chew += dt
            // A crunch every second or so while it chews.
            if Int(h.chew) != Int(h.chew - dt) { emit(.crunch, at: mouth, size: h.radius, spacing: 0.3) }
            if h.chew > 4 {
                h.chew = 0
                h.meals += 1
                if h.meals >= 6 { h.foodTarget = nil }
            }
        }

        h.position.x += cos(h.heading) * pace * dt
        h.position.y += sin(h.heading) * pace * dt

        // Moving opens a channel behind it.
        h.trail += CGFloat(pace * dt)
        if h.trail > 30 {
            h.trail = 0
            extendBurrow(of: h.serial, to: h.position)
        }
    }

    /// The nearest food a mesofauna animal can find: a litter fragment, or a
    /// point on a fungal thread. Each prefers its own diet.
    private func findFood(for h: Particle, feeder: LitterFeeder, litter: [Int]) -> (point: CGPoint, isHypha: Bool)? {
        let range: CGFloat = 650
        let prefersLitter = feeder.prefersLitter
        var best: (point: CGPoint, isHypha: Bool, score: CGFloat)?
        if feeder.eatsLitter {
            for i in litter {
                let d = Self.distance(h.position, particles[i].position)
                let score = d * (prefersLitter ? 1 : 1.5)
                if d < range, score < (best?.score ?? .infinity) { best = (particles[i].position, false, score) }
            }
        }
        for hypha in hyphae where hypha.points.count > 1 {
            let base = hypha.points[0]
            let toBase = Self.delta(from: h.position, to: base)
            // Threads are at most ~60 × 12 points long.
            guard abs(toBase.dx) < range + 760, abs(toBase.dy) < range + 760 else { continue }
            for k in stride(from: 0, to: hypha.points.count, by: 3) {
                let q = hypha.points[k]
                let offset = CGVector(dx: toBase.dx + q.x - base.x, dy: toBase.dy + q.y - base.y)
                let d = hypot(offset.dx, offset.dy)
                let score = d * (prefersLitter ? 1.5 : 1)
                if d < range, score < (best?.score ?? .infinity) {
                    best = (Self.wrap(CGPoint(x: h.position.x + offset.dx, y: h.position.y + offset.dy)), true, score)
                }
            }
        }
        return best.map { ($0.point, $0.isHypha) }
    }

    /// Adds a point to the channel dug by animal `owner`.
    private func extendBurrow(of owner: Int, to position: CGPoint) {
        let index: Int
        if let existing = burrows.firstIndex(where: { $0.owner == owner }) {
            index = existing
        } else {
            burrows.append(Burrow(owner: owner))
            index = burrows.count - 1
        }
        var point = position
        if let last = burrows[index].points.last {
            // Keep the channel continuous across the edges of the torus.
            let step = Self.delta(from: Self.wrap(last), to: position)
            // A long gap (a springtail's jump) starts a fresh stretch.
            if hypot(step.dx, step.dy) > 120 {
                burrows[index].points.removeAll()
                burrows[index].times.removeAll()
            } else {
                point = CGPoint(x: last.x + step.dx, y: last.y + step.dy)
            }
        }
        burrows[index].points.append(point)
        burrows[index].times.append(time)
        if burrows[index].points.count > Self.channelPoints {
            burrows[index].points.removeFirst()
            burrows[index].times.removeFirst()
        }
    }

    /// Old stretches of channel silt up; open channels let air in and water drain,
    /// which slowly helps break down the poison.
    private func updateBurrows(dt: Double) {
        for i in burrows.indices {
            while let first = burrows[i].times.first, time - first > Self.channelLifetime {
                burrows[i].points.removeFirst()
                burrows[i].times.removeFirst()
            }
        }
        burrows.removeAll { $0.points.isEmpty }
        let open = min(1, Double(burrows.reduce(0) { $0 + $1.points.count }) / 1500)
        toxicity = max(0, toxicity - 0.0012 * open * dt)
    }

    /// Boid rules plus reactions to other organisms for one free-swimming prey.
    /// Turns `p` towards the combined desire; may eat neighbours (added to `removed`).
    private func steerPrey(_ p: inout Particle, index i: Int, grid: SpatialGrid,
                           removed: inout IndexSet, dt: Double) -> (fleeing: Bool, mates: Int) {
        let flock = p.kind.flocking
        var align = CGVector.zero, cohesion = CGVector.zero, separation = CGVector.zero
        var avoid = CGVector.zero, attract = CGVector.zero
        var mates = 0
        var ate = 0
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
            // Keep away from organisms that eat prey like this one.
            if let deterrence = other.kind.species?.deterrence {
                let range: CGFloat? = switch deterrence {
                case .within(let range): range
                case .radii(let radii): other.radius * radii
                case .scares(let kinds): kinds.contains(kind) ? other.radius * 1.2 + 50 : nil
                }
                if let range, d < range { push(&avoid, offset, d, range: range, sign: -1) }
                return
            }
            switch (kind, other.kind) {
            case (_, .poison) where d < 45:
                push(&avoid, offset, d, range: 45, sign: -1)
            case (.coccus, .ciliate) where d < 110:
                // Bacteria scatter from grazing ciliates.
                push(&avoid, offset, d, range: 110, sign: -1)
            case (.ciliate, .coccus) where d < 160 && !other.caught:
                // Ciliates sweep bacteria into their oral groove.
                if d < radius + other.radius + 2 {
                    removed.insert(j)
                    ate += 1
                    emit(.gulp, at: p.position, size: radius, spacing: 0.25)
                } else {
                    push(&attract, offset, d, range: 160, sign: 1)
                }
            case (.coccus, .pellet) where d < 220:
                // Bacteria swarm onto droppings and break them down.
                if d < radius + other.radius + 2 {
                    particles[j].contraction += 0.004
                } else {
                    push(&attract, offset, d, range: 220, sign: 1)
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
        p.meals = min(4, p.meals + ate)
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

    /// Ambush predators (sun animalcules) catch prey that swims into their arms.
    private static func isAmbusher(_ kind: ParticleKind) -> Bool {
        if case .ambush = kind.species?.behaviour { true } else { false }
    }

    private func updateAmoebas(dt: Double) {
        var eaten = IndexSet()
        // Amoebae graze on detritus, viruses and free-swimming prey; their reach
        // (0.8 × radius, at most 140 points) fits within one grid cell.
        let grid = SpatialGrid(particles: particles, minimumCellSize: 300)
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
            if d < a.radius + 70 && !discovered.contains(.amoeba) {
                var sketch = makeSketch(.amoeba)
                sketch.radius = Double(a.radius)
                sketch.phase = a.phase
                sketch.heading = a.heading
                sketch.pods = a.pods
                sketch.vacuoles = a.vacuoles
                discover(.amoeba, sketch: sketch)
            }
            if d < a.radius * 0.85 {
                health -= 0.3 * dt
                emit(.hurt, at: a.position, size: a.radius, spacing: 0.9)
                if message == nil { say("An amoeba is engulfing you – swim away fast!") }
            }

            // Graze on detritus and viruses; digestion releases nutrients.
            grid.forEach(near: a.position, radius: a.radius * 0.8) { j, _, _ in
                guard !eaten.contains(j) else { return }
                let kind = particles[j].kind
                guard kind == .detritus || kind.isVirus || (kind.isPrey && !particles[j].caught) else { return }
                eaten.insert(j)
                nutrients = min(1, nutrients + 0.006)
                emit(.gulp, at: a.position, size: a.radius)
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

    // MARK: Inside the cell

    /// Something touched the cell at `offset` (from the cell centre): start
    /// illustrating how the cell deals with it.
    private func absorb(_ kind: CellProcess.Kind, at offset: CGVector) {
        startProcess(kind, angle: atan2(-offset.dy, -offset.dx) - heading)
    }

    private func startProcess(_ kind: CellProcess.Kind, angle: Double) {
        guard processes.count < 16 else {
            // Too busy to show it: settle the energy at once.
            if kind == .food { energy = min(1, energy + 0.12) }
            if kind == .toxin { energy = max(0, energy - 0.035) }
            return
        }
        processes.append(CellProcess(kind: kind, angle: angle))
    }

    /// Advances the digestion pipelines. Food pays out a little ATP in
    /// glycolysis and most of it in respiration; breaking down poison costs ATP.
    private func updateProcesses(dt: Double) {
        for i in processes.indices {
            processes[i].progress += dt
            let t = processes[i].progress
            switch processes[i].kind {
            case .food:
                if t >= 1 && t < 2.5 { energy += 0.01 / 1.5 * dt }
                if t >= 2.5 && t < 4 { energy += 0.11 / 1.5 * dt }
            case .toxin:
                if t >= 1 && t < 3 { energy -= 0.035 / 2 * dt }
            case .export:
                break
            }
        }
        energy = min(1, max(0, energy))
        processes.removeAll { $0.progress >= $0.duration }

        // Describe the most interesting thing going on.
        func any(_ kind: CellProcess.Kind, _ range: Range<Double>) -> Bool {
            processes.contains { $0.kind == kind && range.contains($0.progress) }
        }
        let activity: String
        if any(.toxin, 1..<3) {
            activity = "Enzymes break the poison into harmless pieces – this uses up ATP."
        } else if any(.toxin, 0..<1) {
            activity = "Transport proteins pull the poison through the cell wall."
        } else if any(.food, 2.5..<4) {
            activity = "Respiration in the membrane turns pyruvate into lots of ATP (about 30 per sugar)."
        } else if any(.food, 1..<2.5) {
            activity = "Glycolysis: in the cytoplasm, sugar is split into pyruvate (+2 ATP)."
        } else if any(.food, 0..<1) {
            activity = "Your cell releases enzymes that digest the detritus outside."
        } else if any(.export, 0..<1.4) {
            activity = "Pumps in the membrane push nitrogen-rich compounds out into the water."
        } else if energy < 0.1 {
            activity = "Out of energy – find amber detritus to eat."
        } else if speed > 40 {
            activity = "The flagellar motor spins, driven by protons flowing back into the cell."
        } else {
            activity = "Ribosomes build proteins from the instructions in your DNA."
        }
        if activity != cellActivity { cellActivity = activity }
    }

    /// Celebrates each water-quality milestone the first time it is reached
    /// and hands out its reward.
    private func checkMilestones() {
        guard let milestone = nextMilestone, waterQuality >= milestone.threshold else { return }
        milestonesReached.insert(milestone)
        latestMilestone = milestone
        milestoneTime = time
        emit(.swell, at: cellPosition, size: 8, spacing: 0)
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
                for species in Self.cleanWaterAlgae { spawn(.organism(species)) }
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

    // MARK: Sound

    /// Hands over the sounds made since the last call (see MicrobeSoundscape).
    func takeSoundEvents() -> [SoundEvent] {
        defer { soundEvents.removeAll(keepingCapacity: true) }
        return soundEvents
    }

    /// The state of the dive that colours the ambient sound.
    var ambience: AmbienceState {
        AmbienceState(speed: min(1, Double(speed) / 150), quality: waterQuality, transpose: stratum.musicTranspose)
    }

    /// Something made a sound at `position`. Only sounds within earshot of your
    /// cell are kept, and each kind at most every `spacing` seconds so a busy
    /// swarm doesn't turn into noise.
    private func emit(_ cue: SoundCue, at position: CGPoint, size: CGFloat, spacing: Double = 0.12) {
        let offset = Self.delta(from: cellPosition, to: position)
        guard hypot(offset.dx, offset.dy) < MicrobeSoundscape.hearingRange, soundEvents.count < 16,
              time - (lastSound[cue] ?? -.infinity) >= spacing else { return }
        lastSound[cue] = time
        soundEvents.append(SoundEvent(cue: cue, offset: offset, size: size))
    }

    private func replenish() {
        // Count everything in one pass over the particles.
        var poison = 0, detritus = 0, litter = 0, coccus = 0, flagellate = 0, ciliate = 0, viruses = 0
        var grains = [Int](repeating: 0, count: Self.foodGrains.count)
        for particle in particles {
            switch particle.kind {
            case .poison: poison += 1
            case .detritus: detritus += 1
            case .litter: litter += 1
            case .coccus: coccus += 1
            case .flagellate: flagellate += 1
            case .ciliate: ciliate += 1
            case .organism(let species):
                if species.isPhage {
                    viruses += 1
                } else if let k = Self.foodGrains.firstIndex(where: { $0 === species }) {
                    grains[k] += 1
                }
            case .nutrient, .pellet: break
            }
        }
        let n = Self.areaScale
        let poisonTarget = Int((8 + 35 * toxicity) * Double(n))
        if poison < poisonTarget { spawn(.poison) }
        if detritus < 20 * n { spawn(.detritus) }
        for (k, grain) in Self.foodGrains.enumerated() where grains[k] < grainTargets[k] { spawn(.organism(grain)) }
        // Fresh litter keeps falling or dying back.
        if litter < ParticleKind.litterAmount(in: stratum) * n { spawn(.litter) }
        if coccus < Self.preyTargets.coccus { spawn(.coccus) }
        if flagellate < Self.preyTargets.flagellate { spawn(.flagellate) }
        if ciliate < Self.preyTargets.ciliate { spawn(.ciliate) }
        if viruses < 12 * n {
            if let phage = Self.phages.randomElement() { spawn(.organism(phage)) }
        }
    }

    // MARK: Viscosity and Brownian motion

    /// Standard normal random number (Box–Muller).
    static func gaussian() -> Double { gaussianPair().0 }

    /// Two independent standard normal numbers from one Box–Muller transform.
    private static func gaussianPair() -> (Double, Double) {
        let u1 = max(fastRandom.unit(), Double.ulpOfOne), u2 = fastRandom.unit()
        let r = sqrt(-2 * log(u1)), a = 2 * .pi * u2
        return (r * cos(a), r * sin(a))
    }

    /// Brownian motion needs a lot of random numbers every frame; the system
    /// generator is cryptographically strong and far slower than needed here.
    private static var fastRandom = FastRandom()

    /// Random Brownian displacement for one time step. Diffusion falls with
    /// size (Stokes–Einstein: D ∝ 1/radius), so the step scales with 1/√radius.
    static func brownianStep(radius: CGFloat, dt: Double) -> CGVector {
        let scale = sqrt(dt) * 8 / sqrt(Double(max(radius, 2)))
        let (x, y) = gaussianPair()
        return CGVector(dx: x * scale, dy: y * scale)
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

    private func discover(_ discovery: Species, sketch: SpecimenSketch? = nil) {
        guard !discovered.contains(discovery) else { return }
        discovered.insert(discovery)
        journal.insert(discovery)
        latestDiscovery = discovery
        if let finders = albumFinders[discovery.id], let first = finders.first {
            latestNews = finders.contains(playerName) ? .seenAgain : .alsoFound(firstFinder: first)
        } else {
            latestNews = .new
        }
        emit(.chime, at: cellPosition, size: 8, spacing: 0)
        sketches.append(sketch ?? makeSketch(discovery))
    }

    /// A record of the moment of discovery, with the pose of `particle` if given.
    private func makeSketch(_ discovery: Species, from particle: Particle? = nil) -> SpecimenSketch {
        var sketch = SpecimenSketch(discoveryID: discovery.id, finder: "", date: .now,
                                    stratum: stratum, diveTime: time)
        if let particle {
            sketch.radius = Double(particle.radius)
            sketch.phase = particle.phase
            sketch.heading = particle.heading
            sketch.age = particle.age
            sketch.meals = particle.meals
            sketch.digest = particle.digest
            sketch.contraction = particle.contraction
            sketch.germinated = particle.germinated
        }
        return sketch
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
        case .organism(let species): species.radius * .random(in: species.sizeVariation)
        case .poison: 9
        case .detritus: 8
        case .nutrient: 4
        case .litter: .random(in: 50...95)
        case .pellet: 7
        // Prey come in a range of sizes; the plankton is drawn large enough to see inside.
        case .coccus: .random(in: 6...9)
        case .flagellate: .random(in: 14...20)
        case .ciliate: .random(in: 32...44)
        }
        var particle = Particle(kind: kind, position: randomPoint(awayFromCell: true), radius: radius, phase: .random(in: 0...(2 * .pi)))
        particle.heading = .random(in: 0...(2 * .pi))
        particle.serial = nextSerial
        nextSerial += 1
        // Litter in the root zone is mostly dead roots; on the surface, fallen leaves.
        if kind == .litter {
            let rootShare: Double = switch stratum {
            case .roots, .deepSoil: 0.7
            case .topsoil: 0.4
            case .ground: 0.1
            default: 0
            }
            particle.germinated = Double.random(in: 0...1) < rootShare
        }
        // Stagger when the animals first look for food.
        particle.retarget = .random(in: 0...1.5)
        particles.append(particle)
    }

    private func spawnAmoeba() {
        let heading = Double.random(in: 0...(2 * .pi))
        amoebas.append(Amoeba(position: randomPoint(awayFromCell: true), radius: .random(in: 120...175),
                              heading: heading, phase: .random(in: 0...100),
                              pods: [heading - 0.9, heading, heading + 0.9]))
    }

    /// A microbial mat somewhere away from the start, with threads of
    /// cyanobacteria gliding over its surface and fraying out at its edge.
    private func spawnMat() {
        var mat = MicrobialMat(center: randomPoint(awayFromCell: true), radius: .random(in: 170...300),
                               seed: .random(in: 0...(2 * .pi)), filaments: [])
        let count = Int(mat.radius / 5)
        mat.filaments = (0..<count).map { _ in
            (angle: .random(in: 0...(2 * .pi)), distance: sqrt(.random(in: 0.05...1.05)),
             length: .random(in: 26...60), phase: .random(in: 0...(2 * .pi)))
        }
        mats.append(mat)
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

// MARK: - Water in each woodland layer

extension Stratum {
    /// Where the water film of a dive is, in this layer.
    var dropName: String {
        switch self {
        case .air: "Raindrop"
        case .treetops: "Dew on a leaf"
        case .branches: "Water film on bark"
        case .stems: "Stemflow down the trunk"
        case .ground: "Water in the moss"
        case .topsoil: "Soil pore water"
        case .roots: "Water around the roots"
        case .deepSoil: "Groundwater"
        }
    }

    /// Colour of clean water in this layer, as seen under the microscope:
    /// sky-blue rain, leaf-green dew, tea-coloured stemflow full of tannins,
    /// humic brown soil water, cool groundwater.
    var cleanWaterRGB: SIMD3<Double> {
        switch self {
        case .air: SIMD3(0.42, 0.70, 1.00)
        case .treetops: SIMD3(0.62, 0.90, 0.60)
        case .branches: SIMD3(0.55, 0.86, 0.80)
        case .stems: SIMD3(0.98, 0.80, 0.50)
        case .ground: SIMD3(0.80, 0.90, 0.55)
        case .topsoil: SIMD3(0.88, 0.72, 0.52)
        case .roots: SIMD3(0.95, 0.74, 0.70)
        case .deepSoil: SIMD3(0.60, 0.80, 0.94)
        }
    }
}
