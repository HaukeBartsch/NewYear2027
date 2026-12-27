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
    case tailedPhage, filamentousPhage, envelopedVirus, roundSpore, ovalSpore, mycelium

    var id: String { rawValue }

    var title: String {
        switch self {
        case .tailedPhage: "Tailed phage"
        case .filamentousPhage: "Filamentous phage"
        case .envelopedVirus: "Spiky virus"
        case .roundSpore: "Round fungal spore"
        case .ovalSpore: "Oval fungal spore"
        case .mycelium: "Mycelium"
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
        }
    }
}

enum ParticleKind: Equatable {
    case tailedPhage, filamentousPhage, envelopedVirus
    case roundSpore, ovalSpore
    case poison, detritus, nutrient

    var isVirus: Bool { self == .tailedPhage || self == .filamentousPhage || self == .envelopedVirus }
    var isSpore: Bool { self == .roundSpore || self == .ovalSpore }

    var discovery: MicrobeDiscovery? {
        switch self {
        case .tailedPhage: .tailedPhage
        case .filamentousPhage: .filamentousPhage
        case .envelopedVirus: .envelopedVirus
        case .roundSpore: .roundSpore
        case .ovalSpore: .ovalSpore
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

    // Rendered every frame by the TimelineView; not observed.
    @ObservationIgnored private(set) var particles: [Particle] = []
    @ObservationIgnored private(set) var hyphae: [Hypha] = []
    @ObservationIgnored private(set) var cellPosition = CGPoint(x: 1200, y: 1200)
    @ObservationIgnored private(set) var heading = 0.0
    @ObservationIgnored private(set) var speed: CGFloat = 0
    @ObservationIgnored private(set) var onHighway = false
    @ObservationIgnored private(set) var time = 0.0
    @ObservationIgnored var steering: CGVector?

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
    }

    // MARK: Player actions

    /// Spend energy to release nitrogen-rich compounds into the water.
    func releaseNutrients() {
        guard energy >= 0.15 else {
            message = "Not enough energy – eat some amber detritus first."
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
        message = "Nutrients released – the water gets richer."
    }

    // MARK: Simulation

    func step(dt rawDt: Double) {
        let dt = min(rawDt, 1.0 / 20)
        time += dt
        moveCell(dt: dt)
        updateParticles(dt: dt)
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
            message = "Your cell burst – a daughter cell carries on the mission."
        }
    }

    private func updateParticles(dt: Double) {
        var removed = IndexSet()
        for i in particles.indices {
            var p = particles[i]
            p.age += dt
            // Brownian motion of everything in the water film.
            let jitter = p.kind == .nutrient ? 0 : 14.0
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
                    if latestDiscovery?.rawValue != p.kind.discovery?.rawValue || message == nil {
                        message = "A virus latched on! Swim away and eat to recover."
                    }
                    removed.insert(i)
                case .roundSpore, .ovalSpore:
                    if let discovery = p.kind.discovery, !discovered.contains(discovery) { discover(discovery) }
                    // Gently nudge the spore aside.
                    if d > 0 {
                        p.position.x -= toCell.dx / d * 2
                        p.position.y -= toCell.dy / d * 2
                    }
                case .poison:
                    toxicity = max(0, toxicity - 0.022)
                    energy = max(0, energy - 0.035)
                    poisonsFiltered += 1
                    if poisonsFiltered == 1 || poisonsFiltered % 10 == 0 {
                        message = "Poison broken down (\(poisonsFiltered) so far) – the water is cleaner."
                    }
                    removed.insert(i)
                case .detritus:
                    energy = min(1, energy + 0.12)
                    removed.insert(i)
                case .nutrient:
                    break
                }
            }

            // Spores germinate into new mycelium once the water is good enough.
            if p.kind.isSpore && !p.germinated && p.age > 6 && waterQuality > 0.5 && Double.random(in: 0...1) < 0.05 * dt {
                p.germinated = true
                spawnHypha(at: p.position, length: Int.random(in: 25...45), grown: false)
                message = "A spore germinated – new mycelium is growing!"
            }
            particles[i] = p
        }
        particles.remove(atOffsets: removed)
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
        if message != nil && Int(time * 10) % 50 == 0 && time.truncatingRemainder(dividingBy: 5) < dt { message = nil }
    }

    private func replenish() {
        let poisonTarget = Int(8 + 35 * toxicity)
        if count(.poison) < poisonTarget { spawn(.poison) }
        if count(.detritus) < 20 { spawn(.detritus) }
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
        while true {
            let p = CGPoint(x: .random(in: 60...(MicrobeWorld.size.width - 60)), y: .random(in: 60...(MicrobeWorld.size.height - 60)))
            if !awayFromCell || hypot(p.x - cellPosition.x, p.y - cellPosition.y) > 450 { return p }
        }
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
        }
        particles.append(Particle(kind: kind, position: randomPoint(awayFromCell: true), radius: radius, phase: .random(in: 0...(2 * .pi))))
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
