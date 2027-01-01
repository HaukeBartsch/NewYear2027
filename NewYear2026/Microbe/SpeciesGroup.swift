//
//  SpeciesGroup.swift
//  NewYear2026
//
//  The broad groups the journal and the field album are organised by, so a
//  catalogue of thousands of species stays easy to browse. A species' group
//  is read from the group line of its plate ("Ciliophora · heterotrich").
//

import Foundation

nonisolated enum SpeciesGroup: String, CaseIterable, Identifiable, Sendable {
    case virusesAndBacteria
    case algae
    case fungiAndPollen
    case amoebae
    case flagellates
    case ciliates
    case smallAnimals
    case arthropods
    case others

    var id: String { rawValue }

    var title: String {
        switch self {
        case .virusesAndBacteria: "Viruses, bacteria & archaea"
        case .algae: "Algae & diatoms"
        case .fungiAndPollen: "Fungi & pollen"
        case .amoebae: "Amoebae"
        case .flagellates: "Flagellates"
        case .ciliates: "Ciliates"
        case .smallAnimals: "Worms, rotifers, snails & water bears"
        case .arthropods: "Mites, springtails & crustaceans"
        case .others: "Others"
        }
    }

    var icon: String {
        switch self {
        case .virusesAndBacteria: "🦠"
        case .algae: "🌿"
        case .fungiAndPollen: "🍄"
        case .amoebae: "🫧"
        case .flagellates: "〰️"
        case .ciliates: "🪮"
        case .smallAnimals: "🪱"
        case .arthropods: "🕷️"
        case .others: "✳️"
        }
    }

    /// Words in a plate's group line that place a species in a group, checked
    /// in this order (so "cyanobacterium" is a bacterium, not an alga).
    private static let keywords: [(String, SpeciesGroup)] = [
        ("phage", .virusesAndBacteria), ("virus", .virusesAndBacteria), ("bacteri", .virusesAndBacteria),
        ("archae", .virusesAndBacteria),
        ("alga", .algae), ("diatom", .algae), ("desmid", .algae), ("chlorophyt", .algae), ("charophyt", .algae),
        ("fungi", .fungiAndPollen), ("pollen", .fungiAndPollen), ("yeast", .fungiAndPollen),
        ("amoeb", .amoebae), ("heliozoa", .amoebae), ("cercozoa", .amoebae), ("foraminifer", .amoebae),
        ("euglenozoa", .flagellates), ("flagellate", .flagellates), ("dinoflagell", .flagellates),
        ("ciliophora", .ciliates), ("ciliate", .ciliates),
        ("rotifera", .smallAnimals), ("tardigrada", .smallAnimals), ("nematoda", .smallAnimals),
        ("annelida", .smallAnimals), ("gastrotricha", .smallAnimals), ("platyhelminth", .smallAnimals),
        ("mollusca", .smallAnimals), ("porifera", .smallAnimals), ("cnidaria", .smallAnimals), ("bryozoa", .smallAnimals),
        ("crustacea", .arthropods), ("arachnida", .arthropods), ("acari", .arthropods), ("collembola", .arthropods),
        ("protura", .arthropods), ("diplura", .arthropods), ("myriapoda", .arthropods), ("insecta", .arthropods),
    ]

    init(groupLine: String) {
        let line = groupLine.lowercased()
        self = Self.keywords.first { line.contains($0.0) }?.1 ?? .others
    }
}

nonisolated extension Species {
    var group: SpeciesGroup { SpeciesGroup(groupLine: plate.group) }

    /// The catalogue by group, in group order (catalogue order within a
    /// group); groups without species are left out.
    static let byGroup: [(group: SpeciesGroup, species: [Species])] = {
        let grouped = Dictionary(grouping: catalog, by: \.group)
        return SpeciesGroup.allCases.compactMap { group in grouped[group].map { (group, $0) } }
    }()
}
