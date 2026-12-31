//
//  SpeciesData.swift
//  NewYear2026
//
//  Loads the species described as data (SpeciesData.json) and appends them to
//  the hand-drawn ones. Each record names the species, gives its size, facts,
//  where it lives, how rare it is and how it behaves, and describes its body
//  as an `Anatomy` read off a freely licensed reference image.
//
//  The file is built by Tools/build_species_data.py from the per-group sheets
//  in Tools/species/; see Docs/SpeciesCatalogPlan.md.
//

import CoreGraphics
import Foundation

nonisolated struct SpeciesRecord: Decodable {
    var id: String
    var title: String
    var icon: String
    var latin: String
    var family: String
    var group: String
    var size: String
    var shell: String?
    var fact: String
    var radius: Double
    var sizeVariation: [Double]?
    /// Individuals per 2400 × 2400 patch, by woodland layer ("ground", "topsoil"…).
    var abundance: [String: Int]
    var elsewhere: Int?
    var rarity: Rarity?
    var behaviour: BehaviourRecord
    /// Prey keep this many body radii away.
    var keepAway: Double?
    var anatomy: Anatomy
    var source: String?
    var reference: ImageReference?
    var excretesNitrogen: Bool?
    var thrivesInCleanWater: Bool?

    struct BehaviourRecord: Decodable {
        /// glider, creeper, grazer, ambush, litterFeeder, spore or food.
        var kind: String
        var pace: Double?
        /// For grazers: steady, hopping, plodding or tracking.
        var gait: String?
        /// For grazers: what they eat (coccus, flagellate, ciliate, detritus).
        var menu: [String]?
        /// For litter feeders: none, foldShut, jump or dash.
        var defence: String?
    }

    var behaviourValue: Behaviour? {
        let b = behaviour
        let pace = b.pace ?? 10
        switch b.kind {
        case "glider": return .glider(pace: pace)
        case "creeper": return .creeper(pace: pace)
        case "ambush": return .ambush
        // Fungal and bacterial spores germinate into threads in good water;
        // food grains (pollen) drift and can be eaten by your cell.
        case "spore": return .spore
        case "food": return .food
        case "grazer":
            let gait: Gait = switch b.gait {
            case "hopping": .hopping
            case "plodding": .plodding
            case "tracking": .tracking
            default: .steady
            }
            let menu = Set((b.menu ?? ["coccus"]).compactMap(Self.particleKind))
            return .grazer(Grazer(pace: pace, gait: gait, menu: menu))
        case "litterFeeder":
            let defence: Defence = switch b.defence {
            case "foldShut": .foldShut
            case "jump": .jump
            case "dash": .dash
            default: .none
            }
            return .litterFeeder(LitterFeeder(pace: pace, defence: defence))
        default: return nil
        }
    }

    static func particleKind(_ name: String) -> ParticleKind? {
        switch name {
        case "coccus": .coccus
        case "flagellate": .flagellate
        case "ciliate": .ciliate
        case "detritus": .detritus
        default: nil
        }
    }

    /// The species, or nil if the record names an unknown behaviour.
    var species: Species? {
        guard let behaviour = behaviourValue else { return nil }
        var counts: [Stratum: Int] = [:]
        for stratum in Stratum.allCases {
            if let n = abundance["\(stratum)"] { counts[stratum] = n }
        }
        let variation = sizeVariation.flatMap { $0.count == 2 ? CGFloat($0[0])...CGFloat($0[1]) : nil } ?? 0.85...1.15
        return Species(id: id, title: title, icon: icon, plate: PlateTitle(latin, family, group, size), shell: shell, fact: fact,
                       body: .composite(anatomy), behaviour: behaviour, radius: CGFloat(radius), sizeVariation: variation,
                       abundance: Abundance(counts, elsewhere: elsewhere ?? 0),
                       deterrence: keepAway.map { .radii(CGFloat($0)) },
                       thrivesInCleanWater: thrivesInCleanWater ?? false, excretesNitrogen: excretesNitrogen ?? false,
                       // Credited on the album page as "Drawn after …".
                       source: source ?? reference.map { "a photograph by \($0.artist) (\($0.license))" },
                       rarity: rarity ?? .common, reference: reference)
    }
}

nonisolated extension Species {
    /// Species from SpeciesData.json in the app bundle (empty if it is missing).
    static let fromData: [Species] = {
        guard let url = Bundle.main.url(forResource: "SpeciesData", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return [] }
        return (try? decode(data)) ?? []
    }()

    static func decode(_ data: Data) throws -> [Species] {
        try JSONDecoder().decode([SpeciesRecord].self, from: data).compactMap(\.species)
    }

    /// Every species: the hand-drawn ones first, then those from data (an id
    /// that is already taken is skipped, so saved albums never change meaning).
    static let catalog: [Species] = {
        let taken = Set(handmade.map(\.id))
        return handmade + fromData.filter { !taken.contains($0.id) }
    }()
}
