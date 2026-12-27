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

enum ParticleKind: Equatable {
    case tailedPhage, filamentousPhage, envelopedVirus
    case roundSpore, ovalSpore
    case poison, detritus, nutrient
    case diatom, desmid, heliozoan, testateAmoeba
    /// Food for the Haeckel creatures, from small and slow to large and fast.
    case coccus, flagellate, ciliate

    static let haeckelKinds: [ParticleKind] = [.diatom, .desmid, .heliozoan, .testateAmoeba]
    static let preyKinds: [ParticleKind] = [.coccus, .flagellate, .ciliate]

    var isPrey: Bool { ParticleKind.preyKinds.contains(self) }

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
    var isHaeckel: Bool { ParticleKind.haeckelKinds.contains(self) }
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
    static let size = CGSize(width: 2400, height: 2400)
    static let cellLength: CGFloat = 36
    static let cellWidth: CGFloat = 14
    /// How many of each prey species the water film holds.
    static let preyTargets = (coccus: 70, flagellate: 35, ciliate: 12)

    // Rendered every frame by the TimelineView; not observed.
    @ObservationIgnored private(set) var particles: [Particle] = []
    @ObservationIgnored private(set) var hyphae: [Hypha] = []
    @ObservationIgnored private(set) var amoebas: [Amoeba] = []
    @ObservationIgnored private(set) var cellPosition = CGPoint(x: 1200, y: 1200)
    @ObservationIgnored private(set) var heading = 0.0
    @ObservationIgnored private(set) var speed: CGFloat = 0
    @ObservationIgnored private(set) var onHighway = false
    @ObservationIgnored private(set) var time = 0.0
    @ObservationIgnored var steering: CGVector?
    @ObservationIgnored private var messageTime = 0.0

    // HUD state.
    private(set) var energy = 0.7
    private(set) var health = 1.0
    private(set) var toxicity = 0.65
    private(set) var nutrients = 0.15
    private(set) var discovered: Set<MicrobeDiscovery> = []
    private(set) var latestDiscovery: MicrobeDiscovery?
    private(set) var message: String?
    private(set) var poisonsFiltered = 0
    let startQuality: Double

    /// 0…1: clean water rich in nutrients.
    var waterQuality: Double { (1 - toxicity) * 0.6 + nutrients * 0.4 }

    init() {
        startQuality = (1 - 0.65) * 0.6 + 0.15 * 0.4
        for _ in 0..<6 { spawnHypha(at: randomPoint(), length: Int.random(in: 30...60), grown: true) }
        for kind in [ParticleKind.roundSpore, .ovalSpore] {
            for _ in 0..<14 { spawn(kind) }
        }
        for kind in [ParticleKind.tailedPhage, .filamentousPhage, .envelopedVirus] {
            for _ in 0..<5 { spawn(kind) }
        }
        for _ in 0..<30 { spawn(.poison) }
        for _ in 0..<25 { spawn(.detritus) }
        for _ in 0..<4 { spawnAmoeba() }
        for kind in ParticleKind.haeckelKinds {
            for _ in 0..<5 { spawn(kind) }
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
        replenish()
    }

    private func moveCell(dt: Double) {
        onHighway = hyphae.contains { hypha in
            zip(hypha.points, hypha.points.dropFirst()).contains { distance(cellPosition, toSegment: $0, $1) < 16 }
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
        cellPosition.x = min(max(cellPosition.x, 40), MicrobeWorld.size.width - 40)
        cellPosition.y = min(max(cellPosition.y, 40), MicrobeWorld.size.height - 40)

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
            let toCell = CGVector(dx: cellPosition.x - p.position.x, dy: cellPosition.y - p.position.y)
            let d = hypot(toCell.dx, toCell.dy)
            // Phages drift towards a host they sense nearby.
            if p.kind.isVirus && d < 260 && d > 1 {
                p.position.x += toCell.dx / d * 22 * dt
                p.position.y += toCell.dy / d * 22 * dt
            }
            p.position.x += p.velocity.dx * dt
            p.position.y += p.velocity.dy * dt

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

    /// Prey swim; sun animalcules ambush them, shelled amoebae chase them,
    /// and the algae (diatoms, desmids) glide and take up dissolved nutrients.
    private func updateFoodWeb(dt: Double) {
        var removed = IndexSet()

        // Prey: swim, or get reeled in by a sun animalcule.
        for i in particles.indices where particles[i].kind.isPrey {
            var p = particles[i]
            if p.caught {
                let dx = p.target.x - p.position.x, dy = p.target.y - p.position.y
                let d = hypot(dx, dy)
                if d < 4 {
                    removed.insert(i)
                    // Credit the sun animalcule that pulled it in.
                    if let j = particles.indices.first(where: {
                        particles[$0].kind == .heliozoan
                            && hypot(particles[$0].position.x - p.target.x, particles[$0].position.y - p.target.y) < particles[$0].radius * 2
                    }) {
                        particles[j].meals += 1
                    }
                } else {
                    p.position.x += dx / d * 35 * dt
                    p.position.y += dy / d * 35 * dt
                }
            } else {
                // Each individual swims at its own pace.
                let individual = 0.7 + 0.6 * (p.phase / (2 * .pi))
                switch p.kind {
                case .coccus:
                    // Run and tumble: straight runs, then a random new direction.
                    if Double.random(in: 0...1) < 1.2 * dt { p.heading = .random(in: 0...(2 * .pi)) }
                case .flagellate:
                    p.heading += Double.random(in: -3...3) * dt + sin(p.age * 5 + p.phase) * 1.5 * dt
                default:
                    p.heading += sin(p.age * 0.4 + p.phase) * 0.5 * dt
                }
                let speed = p.kind.swimSpeed * individual
                p.position.x += cos(p.heading) * speed * dt
                p.position.y += sin(p.heading) * speed * dt
                if p.position.x < 20 || p.position.x > MicrobeWorld.size.width - 20
                    || p.position.y < 20 || p.position.y > MicrobeWorld.size.height - 20 {
                    p.heading += .pi
                    p.position.x = min(max(p.position.x, 20), MicrobeWorld.size.width - 20)
                    p.position.y = min(max(p.position.y, 20), MicrobeWorld.size.height - 20)
                }
            }
            particles[i] = p
        }

        // Predators and algae.
        for j in particles.indices where particles[j].kind.isHaeckel {
            var h = particles[j]
            switch h.kind {
            case .heliozoan:
                // Ambush: anything swimming into the axopods sticks and is reeled in.
                for i in particles.indices where particles[i].kind.isPrey && !particles[i].caught && !removed.contains(i) {
                    if hypot(particles[i].position.x - h.position.x, particles[i].position.y - h.position.y) < h.radius * 2.2 {
                        particles[i].caught = true
                        particles[i].target = h.position
                    }
                }
            case .testateAmoeba:
                // Slowly creeps after the nearest small prey and engulfs it.
                var best: (index: Int, distance: CGFloat)?
                for i in particles.indices where (particles[i].kind == .coccus || particles[i].kind == .flagellate)
                    && !particles[i].caught && !removed.contains(i) {
                    let d = hypot(particles[i].position.x - h.position.x, particles[i].position.y - h.position.y)
                    if d < 280 && d < (best?.distance ?? .infinity) { best = (i, d) }
                }
                if let best {
                    let prey = particles[best.index].position
                    if best.distance < h.radius {
                        removed.insert(best.index)
                        h.meals += 1
                    } else {
                        h.position.x += (prey.x - h.position.x) / best.distance * 18 * dt
                        h.position.y += (prey.y - h.position.y) / best.distance * 18 * dt
                    }
                }
            default:
                // Diatoms glide back and forth; desmids creep slowly. Both soak
                // up nutrient bubbles and dissolved nutrients.
                let glide = (h.kind == .diatom ? 10.0 : 3.0) * sin(h.age * 0.25 + h.phase)
                h.position.x += cos(h.phase) * glide * dt
                h.position.y += sin(h.phase) * glide * dt
                for i in particles.indices where particles[i].kind == .nutrient && !removed.contains(i) {
                    if hypot(particles[i].position.x - h.position.x, particles[i].position.y - h.position.y) < h.radius * 1.6 {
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
            particles[j] = h
        }
        particles.remove(atOffsets: removed)
    }

    private func updateAmoebas(dt: Double) {
        var eaten = IndexSet()
        for i in amoebas.indices {
            var a = amoebas[i]
            a.phase += dt
            let toCell = CGVector(dx: cellPosition.x - a.position.x, dy: cellPosition.y - a.position.y)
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
            let margin = a.radius + 20
            if a.position.x < margin || a.position.x > MicrobeWorld.size.width - margin
                || a.position.y < margin || a.position.y > MicrobeWorld.size.height - margin {
                a.heading += .pi * dt
                a.position.x = min(max(a.position.x, margin), MicrobeWorld.size.width - margin)
                a.position.y = min(max(a.position.y, margin), MicrobeWorld.size.height - margin)
            }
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
            for (j, particle) in particles.enumerated() where !eaten.contains(j)
                && (particle.kind == .detritus || particle.kind.isVirus || (particle.kind.isPrey && !particle.caught)) {
                guard hypot(particle.position.x - a.position.x, particle.position.y - a.position.y) < a.radius * 0.8 else { continue }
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
                if hyphae.count < 60, Double.random(in: 0...1) < 0.04, let last = hyphae[i].points.last {
                    hyphae.append(Hypha(points: [last], heading: hyphae[i].heading + (Bool.random() ? 0.9 : -0.9),
                                        maxLength: hyphae[i].maxLength / 2))
                }
            }
        }
    }

    private func updateWater(dt: Double) {
        // Pollution keeps seeping in and nutrients get used up.
        toxicity = min(1, toxicity + 0.003 * dt)
        nutrients = max(0, nutrients - 0.002 * dt)
        if message != nil && time - messageTime > 4 { message = nil }
    }

    private func say(_ text: String) {
        message = text
        messageTime = time
    }

    private func replenish() {
        let poisonTarget = Int(8 + 35 * toxicity)
        if count(.poison) < poisonTarget { spawn(.poison) }
        if count(.detritus) < 20 { spawn(.detritus) }
        if count(.coccus) < Self.preyTargets.coccus { spawn(.coccus) }
        if count(.flagellate) < Self.preyTargets.flagellate { spawn(.flagellate) }
        if count(.ciliate) < Self.preyTargets.ciliate { spawn(.ciliate) }
        if particles.filter(\.kind.isVirus).count < 12 {
            spawn([ParticleKind.tailedPhage, .filamentousPhage, .envelopedVirus].randomElement() ?? .tailedPhage)
        }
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
            p = CGPoint(x: .random(in: 60...(MicrobeWorld.size.width - 60)), y: .random(in: 60...(MicrobeWorld.size.height - 60)))
            if !awayFromCell || hypot(p.x - cellPosition.x, p.y - cellPosition.y) > 450 { break }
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
