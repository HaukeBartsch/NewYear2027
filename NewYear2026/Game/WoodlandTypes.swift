//
//  WoodlandTypes.swift
//  NewYear2026
//
//  Core value types shared by the simulation, the network protocol and the UI.
//

import SwiftUI

/// One of the six aspects of the woods a player (device) controls.
/// Each aspect radiates an influence around the device's position on the table,
/// at the vertical stratum the player has chosen.
nonisolated enum Aspect: Int, Codable, CaseIterable, Identifiable, Sendable {
    case rain
    case sunlight
    case deadwood
    case wildflowers
    case soil
    case ancientTrees

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .rain: "Rain & Water"
        case .sunlight: "Sunlight"
        case .deadwood: "Deadwood & Decay"
        case .wildflowers: "Wildflowers & Seeds"
        case .soil: "Rich Soil"
        case .ancientTrees: "Ancient Trees"
        }
    }

    var symbol: String {
        switch self {
        case .rain: "cloud.rain.fill"
        case .sunlight: "sun.max.fill"
        case .deadwood: "leaf.fill"
        case .wildflowers: "camera.macro"
        case .soil: "mountain.2.fill"
        case .ancientTrees: "tree.fill"
        }
    }

    var color: Color {
        switch self {
        case .rain: Color(red: 0.25, green: 0.55, blue: 0.95)
        case .sunlight: Color(red: 0.98, green: 0.80, blue: 0.20)
        case .deadwood: Color(red: 0.62, green: 0.40, blue: 0.22)
        case .wildflowers: Color(red: 0.92, green: 0.42, blue: 0.70)
        case .soil: Color(red: 0.55, green: 0.36, blue: 0.24)
        case .ancientTrees: Color(red: 0.20, green: 0.62, blue: 0.35)
        }
    }
}

/// The vertical layers of the volumetric woodland, from the sky down to the water table.
nonisolated enum Stratum: Int, Codable, CaseIterable, Identifiable, Sendable {
    case air, treetops, branches, stems, ground, topsoil, roots, deepSoil

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .air: "Air"
        case .treetops: "Treetops"
        case .branches: "Branches"
        case .stems: "Stems"
        case .ground: "Ground"
        case .topsoil: "Topsoil"
        case .roots: "Root Zone"
        case .deepSoil: "Deep Soil"
        }
    }

    var symbol: String {
        switch self {
        case .air: "wind"
        case .treetops: "cloud.sun.fill"
        case .branches: "point.3.connected.trianglepath.dotted"
        case .stems: "cylinder.fill"
        case .ground: "leaf.fill"
        case .topsoil: "square.3.layers.3d.down.right"
        case .roots: "arrow.triangle.branch"
        case .deepSoil: "drop.fill"
        }
    }

    var isUnderground: Bool { rawValue > Stratum.ground.rawValue }

    /// The layers most relevant to show for this stratum.
    var focusLayers: [Layer] {
        switch self {
        case .air: [.moisture, .moths]
        case .treetops: [.canopy, .lichen, .moths]
        case .branches: [.shelter, .spiders, .lichen]
        case .stems: [.beetles, .moss, .deadwood]
        case .ground: [.moss, .ferns, .flowers, .mice]
        case .topsoil: [.soil, .bacteria, .moles]
        case .roots: [.rootHealth, .fungi]
        case .deepSoil: [.waterTable]
        }
    }

    /// Influence radius multiplier: weather spreads wide, deep soil a little wider.
    var radiusFactor: Float {
        switch self {
        case .air: 1.4
        case .deepSoil: 1.2
        default: 1
        }
    }

    /// What an aspect does when applied at this stratum. Positive values push a
    /// layer up, negative values push it down.
    func effects(of aspect: Aspect) -> [Layer: Float] {
        switch (self, aspect) {
        case (.air, .rain): [.moisture: 0.45, .lichen: 0.1]
        case (.air, .sunlight): [.light: 0.3, .moths: 0.3]
        case (.air, .deadwood): [.deadwood: 0.1]
        case (.air, .wildflowers): [.moths: 0.4, .flowers: 0.2]
        case (.air, .soil): [.soil: 0.05]
        case (.air, .ancientTrees): [.moisture: 0.1, .shelter: 0.1]

        case (.treetops, .rain): [.moisture: 0.2, .lichen: 0.3, .canopy: 0.1]
        case (.treetops, .sunlight): [.light: 0.6, .canopy: -0.3]
        case (.treetops, .deadwood): [.canopy: -0.15, .deadwood: 0.3]
        case (.treetops, .wildflowers): [.moths: 0.25, .canopy: 0.1]
        case (.treetops, .soil): [.canopy: 0.1]
        case (.treetops, .ancientTrees): [.canopy: 0.6, .shelter: 0.3]

        case (.branches, .rain): [.moss: 0.3, .lichen: 0.2]
        case (.branches, .sunlight): [.light: 0.35, .spiders: 0.2, .lichen: 0.15]
        case (.branches, .deadwood): [.deadwood: 0.4, .spiders: 0.1]
        case (.branches, .wildflowers): [.moths: 0.2, .flowers: 0.1]
        case (.branches, .soil): [.lichen: 0.05]
        case (.branches, .ancientTrees): [.shelter: 0.5, .spiders: 0.2, .lichen: 0.2]

        case (.stems, .rain): [.moss: 0.3, .bacteria: 0.2]
        case (.stems, .sunlight): [.light: 0.2, .beetles: 0.15, .lichen: 0.2]
        case (.stems, .deadwood): [.deadwood: 0.5, .beetles: 0.3]
        case (.stems, .wildflowers): [.lichen: 0.1, .flowers: 0.1]
        case (.stems, .soil): [.bacteria: 0.1]
        case (.stems, .ancientTrees): [.shelter: 0.6, .beetles: 0.1, .lichen: 0.2]

        case (.ground, .rain): [.moisture: 0.7]
        case (.ground, .sunlight): [.light: 0.4, .flowers: 0.2, .moisture: -0.3]
        case (.ground, .deadwood): [.deadwood: 0.8]
        case (.ground, .wildflowers): [.flowers: 0.8]
        case (.ground, .soil): [.soil: 0.5, .moss: 0.1]
        case (.ground, .ancientTrees): [.shelter: 0.3, .ferns: 0.2]

        case (.topsoil, .rain): [.moisture: 0.3, .bacteria: 0.3, .fungi: 0.2]
        case (.topsoil, .sunlight): [.moisture: -0.3, .bacteria: 0.15]
        case (.topsoil, .deadwood): [.soil: 0.3, .bacteria: 0.3]
        case (.topsoil, .wildflowers): [.mice: 0.2, .flowers: 0.2]
        case (.topsoil, .soil): [.soil: 0.8, .moles: 0.2, .bacteria: 0.2]
        case (.topsoil, .ancientTrees): [.fungi: 0.2]

        case (.roots, .rain): [.rootHealth: 0.25, .fungi: 0.15]
        case (.roots, .sunlight): [.rootHealth: -0.1]
        case (.roots, .deadwood): [.fungi: 0.4]
        case (.roots, .wildflowers): [.rootHealth: 0.1, .fungi: 0.1]
        case (.roots, .soil): [.rootHealth: 0.3, .fungi: 0.3]
        case (.roots, .ancientTrees): [.rootHealth: 0.5, .fungi: 0.3]

        case (.deepSoil, .rain): [.waterTable: 0.6]
        case (.deepSoil, .sunlight): [.waterTable: -0.2]
        case (.deepSoil, .deadwood): [.soil: 0.1]
        case (.deepSoil, .wildflowers): [.rootHealth: 0.05]
        case (.deepSoil, .soil): [.waterTable: 0.2]
        case (.deepSoil, .ancientTrees): [.waterTable: 0.1, .rootHealth: 0.1]
        }
    }

    /// Human-readable summary like "+Moisture  +Lichen".
    func effectSummary(of aspect: Aspect) -> String {
        effects(of: aspect)
            .sorted { abs($0.value) > abs($1.value) }
            .map { ($0.value > 0 ? "+" : "−") + $0.key.title }
            .joined(separator: "  ")
    }
}

/// Every value stored per grid cell. Environment layers first, then organisms.
nonisolated enum Layer: Int, CaseIterable, Sendable {
    case moisture, light, deadwood, soil, flowers, shelter, canopy, waterTable, rootHealth
    case bacteria, fungi, moss, lichen, ferns, beetles, moths, spiders, mice, moles

    /// The living species layers shown in the biodiversity panel.
    static let organisms: [Layer] = [.bacteria, .fungi, .moss, .lichen, .ferns, .beetles, .moths, .spiders, .mice, .moles]

    var title: String {
        switch self {
        case .moisture: "Moisture"
        case .light: "Light"
        case .deadwood: "Deadwood"
        case .soil: "Soil"
        case .flowers: "Flowers"
        case .shelter: "Shelter"
        case .canopy: "Canopy"
        case .waterTable: "Groundwater"
        case .rootHealth: "Root Health"
        case .bacteria: "Bacteria"
        case .fungi: "Fungi"
        case .moss: "Moss"
        case .lichen: "Lichen"
        case .ferns: "Ferns"
        case .beetles: "Beetles"
        case .moths: "Moths"
        case .spiders: "Spiders"
        case .mice: "Mice"
        case .moles: "Moles"
        }
    }

    var color: Color {
        switch self {
        case .moisture: Color(red: 0.35, green: 0.60, blue: 0.95)
        case .light: Color(red: 0.98, green: 0.85, blue: 0.35)
        case .deadwood: Color(red: 0.60, green: 0.42, blue: 0.25)
        case .soil: Color(red: 0.50, green: 0.35, blue: 0.22)
        case .flowers: Color(red: 0.92, green: 0.45, blue: 0.70)
        case .shelter: Color(red: 0.35, green: 0.50, blue: 0.30)
        case .canopy: Color(red: 0.20, green: 0.55, blue: 0.25)
        case .waterTable: Color(red: 0.20, green: 0.45, blue: 0.85)
        case .rootHealth: Color(red: 0.85, green: 0.70, blue: 0.45)
        case .bacteria: Color(red: 0.85, green: 0.55, blue: 0.25)
        case .fungi: Color(red: 0.90, green: 0.88, blue: 0.80)
        case .moss: Color(red: 0.45, green: 0.78, blue: 0.25)
        case .lichen: Color(red: 0.70, green: 0.78, blue: 0.62)
        case .ferns: Color(red: 0.18, green: 0.58, blue: 0.30)
        case .beetles: Color(red: 0.35, green: 0.45, blue: 0.75)
        case .moths: Color(red: 0.85, green: 0.80, blue: 0.62)
        case .spiders: Color(red: 0.55, green: 0.55, blue: 0.58)
        case .mice: Color(red: 0.72, green: 0.62, blue: 0.55)
        case .moles: Color(red: 0.40, green: 0.30, blue: 0.28)
        }
    }
}

/// The larger omnivores the players try to attract permanently.
nonisolated enum Omnivore: Int, Codable, CaseIterable, Identifiable, Sendable {
    case badger, boar, fox, raccoon, bear

    var id: Int { rawValue }

    var emoji: String {
        switch self {
        case .badger: "🦡"
        case .boar: "🐗"
        case .fox: "🦊"
        case .raccoon: "🦝"
        case .bear: "🐻"
        }
    }

    var title: String {
        switch self {
        case .badger: "Badger"
        case .boar: "Wild Boar"
        case .fox: "Red Fox"
        case .raccoon: "Raccoon"
        case .bear: "Brown Bear"
        }
    }

    /// The layers whose combined richness defines the animal's habitat.
    var needs: [Layer] {
        switch self {
        case .badger: [.soil, .moles, .beetles, .shelter]
        case .boar: [.soil, .fungi, .ferns, .moisture]
        case .fox: [.mice, .beetles, .flowers, .shelter]
        case .raccoon: [.moisture, .beetles, .mice, .moss]
        case .bear: [.moths, .beetles, .mice, .flowers, .shelter, .rootHealth]
        }
    }

    /// How rich the habitat must be before the animal starts to come.
    var attractionThreshold: Float {
        switch self {
        case .badger: 0.45
        case .boar: 0.55
        case .fox: 0.32
        case .raccoon: 0.48
        case .bear: 0.31
        }
    }
}

/// The settling state of one large omnivore.
nonisolated struct AnimalState: Codable, Sendable, Identifiable, Equatable {
    var species: Omnivore
    /// Habitat quality 0...1 of the best home range on the map.
    var score: Float = 0
    /// Settling progress 0...1. Reaching 1 makes the animal a permanent resident.
    var progress: Float = 0
    var resident = false
    /// Center of the animal's home range in map coordinates.
    var home = SIMD2<Float>(0.5, 0.35)

    var id: Int { species.rawValue }

    enum Status: String {
        case absent = "Absent"
        case visiting = "Visiting"
        case settling = "Settling"
        case resident = "Resident"
    }

    var status: Status {
        if resident { return .resident }
        if progress <= 0.001 { return .absent }
        return progress < 0.35 ? .visiting : .settling
    }
}

/// Everything the host knows about a connected player.
nonisolated struct PlayerInfo: Codable, Sendable, Identifiable, Equatable {
    var id: String
    var name: String
    var aspect: Aspect?
    /// The vertical layer this device acts on.
    var stratum: Stratum = .ground
    /// Position on the map (x 0...1, y 0...Terrain.mapHeight).
    var position: SIMD2<Float>?
    /// True when the player positions the device by touch instead of echo-location.
    var manual: Bool
    /// True when the device's microphone and speaker are ready for echo-location.
    var echoReady: Bool = false
    /// True while echo-location hasn't produced a position for this device yet.
    var locating: Bool = true
}
