//
//  Species.swift
//  NewYear2026
//
//  The building blocks of the species catalogue (see SpeciesCatalog.swift and
//  Docs/SpeciesCatalogPlan.md). A species is data – names, facts, size,
//  abundance – plus a body plan (how it is drawn) and a behaviour (how it
//  lives in the water film). Adding an organism means adding a catalogue entry
//  that reuses an existing body plan and behaviour.
//

import CoreGraphics
import Foundation

/// How an organism is drawn: the drawing routine, its album plate, anatomy
/// labels and motion study. Several species can share one body plan.
nonisolated enum BodyPlan: Sendable, Equatable {
    // Viruses, spores, pollen.
    case tailedPhage, filamentousPhage, envelopedVirus
    case roundSpore, ovalSpore, pollen
    // Not particles: drawn by the world itself.
    case mycelium, amoeba
    // Algae and bacteria.
    case centricDiatom, pennateDiatom, chainDiatom, needleDiatom, lobedDesmid, redCyst, ironStalk
    /// Filaments: a gliding thread of cells (Oscillatoria, Klebsormidium), a
    /// necklace of beads in jelly (Nostoc), a branched orange thread (Trentepohlia).
    case trichome, beadedFilament, branchedFilament
    // Protists.
    case heliozoan, honeycombTest, sandTest, scaleTest, stalkedBell
    // Microscopic animals.
    case loricateRotifer, tardigrade, nematode, copepod, waterMite
    // Soil mesofauna.
    case boxMite, springtail, proturan, pauropod
    /// Assembled from parts described as data (see Anatomy.swift), for the
    /// species loaded from SpeciesData.json.
    case composite(Anatomy)

    /// What a meal looks like inside the cell, for body plans that do not draw their own.
    enum MealStyle { case none, oilDroplets, starchGrains, foodVacuoles }

    var mealStyle: MealStyle {
        switch self {
        case .centricDiatom: .oilDroplets
        case .lobedDesmid: .starchGrains
        case .heliozoan, .honeycombTest, .sandTest, .scaleTest: .foodVacuoles
        default: .none
        }
    }
}

/// A colour as red, green and blue fractions (0…1); in JSON `[r, g, b]`.
nonisolated struct RGB: Sendable, Equatable, Codable {
    var r: Double, g: Double, b: Double
    init(_ r: Double, _ g: Double, _ b: Double) {
        self.r = r
        self.g = g
        self.b = b
    }

    init(from decoder: Decoder) throws {
        var container = try decoder.unkeyedContainer()
        self.init(try container.decode(Double.self), try container.decode(Double.self), try container.decode(Double.self))
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.unkeyedContainer()
        try container.encode(r)
        try container.encode(g)
        try container.encode(b)
    }
}

/// How one species varies the drawing of its body plan. Every field has a
/// default that reproduces the body plan's original drawing, so a species only
/// sets what makes it different. What each field means depends on the plan:
///
/// | Plan | `tint` | `accent` | `count` | `spines` | `elongation` | `taper` | `depth` |
/// |---|---|---|---|---|---|---|---|
/// | centricDiatom | glass disc | central rosette | radial ribs (24) | marginal spines | – | – | – |
/// | pennateDiatom | valve | chloroplasts | ribs per half (15) | – | slimmer valve | pointed ends | – |
/// | needleDiatom | valve | plastids | striae per half (20) | – | slimmer needle | pointed ends | – |
/// | chainDiatom | frustules | chloroplasts | cells (5–7) | linking spines | slimmer cells | – | – |
/// | lobedDesmid | cell | chloroplast | lobes per half (5) | teeth (40) | longer cell | – | lobe depth |
/// | heliozoan | body | – | axopods (36) | – | – | – | axopod length |
/// | honeycombTest | shell | – | facets across (16) | marginal spines | oval shell | – | – |
/// | sandTest | shell | pseudopods | sand grains (46) | horns at the back | longer shell | – | neck length |
/// | scaleTest | shell | filopodia | – | spines | slimmer shell | – | – |
/// | loricateRotifer | lorica | gut | front spines (6) | – | – | – | rear spine length |
/// | redCyst | envelope | cell (fixed colour instead of red ↔ green) | cells in a packet (1) | – | – | – | – |
/// | trichome | cells | band chloroplast (none: blue-green granules) | cells (26) | – | thinner thread | – | sway of the tip |
/// | beadedFilament | cells | jelly | beads (30) | beads between heterocysts (9; 0 = none) | – | – | – |
/// | branchedFilament | cells | oil droplets | cells in the main axis (8) | branches (2) | – | – | – |
/// | nematode | body | gut | – | – | slimmer body | – | – |
/// | stalkedBell | bell | macronucleus | cilia (14) | – | – | – | – |
///
/// The other body plans are drawn as they are.
nonisolated struct Look: Sendable {
    var tint: RGB? = nil
    var accent: RGB? = nil
    var count: Int? = nil
    var spines: Int? = nil
    /// Length relative to width, compared with the original drawing (1).
    var elongation: CGFloat = 1
    /// 0 = blunt, rounded ends; 1 = sharply pointed ends.
    var taper: CGFloat = 0
    /// How pronounced lobes, necks or appendages are, compared with the original (1).
    var depth: CGFloat = 1

    static let standard = Look()
}

/// How a roaming grazer moves.
nonisolated enum Gait: Sendable {
    /// Smooth, purposeful wandering.
    case steady
    /// Jerky hops (copepods).
    case hopping
    /// Slow, turning half as fast, pausing to probe – and curling into a tun
    /// when the water gets poor (water bears).
    case plodding
    /// Follows the scent of bacteria – including your cell – and nibbles at it (nematodes).
    case tracking
}

/// A roaming animal that eats small prey reaching its mouth.
nonisolated struct Grazer: Sendable {
    var pace: Double
    var gait: Gait
    var menu: Set<ParticleKind>
}

/// How a soil animal defends itself when your cell comes close.
nonisolated enum Defence: Sendable {
    case none
    /// Folds its head shield down like a lid (box mites).
    case foldShut
    /// Snaps its spring and jumps away (springtails).
    case jump
    /// Runs in quick dashes with sudden turns (pauropods).
    case dash
}

/// A soil animal that eats litter and fungal threads and opens channels.
nonisolated struct LitterFeeder: Sendable {
    var pace: Double
    var defence: Defence
    /// Chews litter fragments (otherwise only grazes fungal threads).
    var eatsLitter = true
    /// How fast it shreds a litter fragment (fraction per second).
    var shredRate = 0.005
    /// Prefers litter over fungal threads when both are near.
    var prefersLitter = false
}

/// How an organism lives in the water film.
nonisolated enum Behaviour: Sendable {
    /// Drifts towards bacteria it senses (including you), bursts cocci and multiplies.
    case phage
    /// Waits for good water, then germinates into mycelium.
    case spore
    /// Drifts in the water; your cell can eat it.
    case food
    /// Fungal threads and the large amoebae are not particles; the world handles them.
    case mycelium, amoeba
    /// Algae: glides back and forth and soaks up nutrients.
    case glider(pace: Double)
    /// Waits for prey to swim into its arms and reels it in.
    case ambush
    /// Creeps after the nearest small prey and engulfs it.
    case creeper(pace: Double)
    case grazer(Grazer)
    /// Sits on a spring-loaded stalk, whirls bacteria in and coils up when disturbed.
    case bellOnStalk
    /// Binds poison drifting against it.
    case poisonBinder
    case litterFeeder(LitterFeeder)
}

/// How free-swimming prey keep away from an organism.
nonisolated enum Deterrence: Sendable {
    /// All prey keep this far away.
    case within(CGFloat)
    /// All prey keep this many body radii away.
    case radii(CGFloat)
    /// Only these prey keep away, by 1.2 body radii plus 50 points.
    case scares(Set<ParticleKind>)
}

/// How many live in a 2400 × 2400 patch of water film in each woodland layer.
nonisolated struct Abundance: Sendable {
    private let counts: [Stratum: Int]
    private let elsewhere: Int

    init(_ counts: [Stratum: Int], elsewhere: Int = 0) {
        self.counts = counts
        self.elsewhere = elsewhere
    }

    static func everywhere(_ n: Int) -> Abundance { Abundance([:], elsewhere: n) }

    func callAsFunction(_ stratum: Stratum) -> Int { counts[stratum] ?? elsewhere }
}

/// Scientific name, family, group and size, as printed on an album plate.
nonisolated struct PlateTitle: Sendable {
    var latin: String
    var family: String
    var group: String
    var size: String

    init(_ latin: String, _ family: String, _ group: String, _ size: String) {
        self.latin = latin
        self.family = family
        self.group = group
        self.size = size
    }
}

/// How often a species turns up in a dive.
nonisolated enum Rarity: String, Codable, Sendable, CaseIterable {
    case common, uncommon, rare, veryRare

    /// Relative chance of being among the species of one dive.
    var weight: Double {
        switch self {
        case .common: 1
        case .uncommon: 0.4
        case .rare: 0.12
        case .veryRare: 0.03
        }
    }
}

/// A freely licensed photograph or plate the drawing was checked against.
nonisolated struct ImageReference: Codable, Sendable, Equatable {
    var page: String
    var license: String
    var artist: String
}

/// One kind of organism the player can find and log in the field journal.
nonisolated final class Species: Sendable, Hashable, Identifiable {
    /// Stable identifier, stored in saved and shared album pages.
    let id: String
    let title: String
    /// Journal icon.
    let icon: String
    let plate: PlateTitle
    /// Hard shell or soft body, and what it is made of.
    let shell: String?
    let fact: String
    let bodyPlan: BodyPlan
    /// How this species varies its body plan's drawing.
    let look: Look
    /// Album plate labels of the body plan this species words differently:
    /// standard label → this species' label, or "" to leave it out.
    let anatomyLabels: [String: String]
    let behaviour: Behaviour
    /// Typical size (half the length for elongated organisms).
    let radius: CGFloat
    /// Individuals vary in size by this factor.
    let sizeVariation: ClosedRange<CGFloat>
    let abundance: Abundance
    let deterrence: Deterrence?
    /// Returns in numbers when the water gets clean (the "Algae return" milestone).
    let thrivesInCleanWater: Bool
    /// Releases the extra nitrogen from its prey into the water as it digests.
    let excretesNitrogen: Bool
    /// Turns nitrogen from the air into nutrients (cyanobacteria with heterocysts).
    let fixesNitrogen: Bool
    /// The public-domain plate the drawing follows, credited on the album page.
    let source: String?
    let rarity: Rarity
    /// The freely licensed image the body shape was read from, if any.
    let reference: ImageReference?

    init(id: String, title: String, icon: String, plate: PlateTitle, shell: String? = nil, fact: String,
         body: BodyPlan, look: Look = .standard, anatomyLabels: [String: String] = [:], behaviour: Behaviour, radius: CGFloat, sizeVariation: ClosedRange<CGFloat> = 0.85...1.15,
         abundance: Abundance, deterrence: Deterrence? = nil,
         thrivesInCleanWater: Bool = false, excretesNitrogen: Bool = false, fixesNitrogen: Bool = false,
         source: String? = nil, rarity: Rarity = .common, reference: ImageReference? = nil) {
        self.rarity = rarity
        self.reference = reference
        self.id = id
        self.title = title
        self.icon = icon
        self.plate = plate
        self.shell = shell
        self.fact = fact
        self.bodyPlan = body
        self.look = look
        self.anatomyLabels = anatomyLabels
        self.behaviour = behaviour
        self.radius = radius
        self.sizeVariation = sizeVariation
        self.abundance = abundance
        self.deterrence = deterrence
        self.thrivesInCleanWater = thrivesInCleanWater
        self.excretesNitrogen = excretesNitrogen
        self.fixesNitrogen = fixesNitrogen
        self.source = source
    }

    static func == (lhs: Species, rhs: Species) -> Bool { lhs === rhs }
    func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(self)) }

    /// Looks up a species by its stable identifier.
    static func named(_ id: String) -> Species? { byID[id] }
    private static let byID = Dictionary(uniqueKeysWithValues: catalog.map { ($0.id, $0) })

    /// Organisms that live and move in the water film (everything except
    /// viruses, spores, pollen, mycelium and the large amoebae).
    static let creatures = catalog.filter(\.isCreature)

    var isCreature: Bool {
        switch behaviour {
        case .phage, .spore, .food, .mycelium, .amoeba: false
        default: true
        }
    }

    var isPhage: Bool { if case .phage = behaviour { true } else { false } }
    var isSpore: Bool { if case .spore = behaviour { true } else { false } }

    /// Soil animals that chew litter and open channels.
    var litterFeeder: LitterFeeder? { if case .litterFeeder(let feeder) = behaviour { feeder } else { nil } }
    var isLitterFeeder: Bool { litterFeeder != nil }

    var grazer: Grazer? { if case .grazer(let grazer) = behaviour { grazer } else { nil } }

    /// Anchored in place by a stalk.
    var isAnchored: Bool { if case .bellOnStalk = behaviour { true } else { false } }

    /// Loaded from SpeciesData.json and drawn from its anatomy.
    var anatomy: Anatomy? { if case .composite(let anatomy) = bodyPlan { anatomy } else { nil } }

    /// Roams and faces where it is going (its heading); everything else is
    /// turned by its phase.
    var movesByHeading: Bool {
        switch behaviour {
        case .grazer, .litterFeeder: true
        default: false
        }
    }
}
