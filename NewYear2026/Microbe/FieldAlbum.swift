//
//  FieldAlbum.swift
//  NewYear2026
//
//  The field album: every microscopic specimen your team has touched during a
//  Microbe Dive, kept as a pencil plate drawn from the moment of discovery.
//  Pages are shared with the whole team; the earliest finder is credited.
//

import Foundation
import Observation

/// The moment a specimen was first touched: who, where, when, and the pose
/// it was in, so the album can redraw it exactly as it looked.
nonisolated struct SpecimenSketch: Codable, Sendable, Identifiable, Equatable {
    /// `MicrobeDiscovery.rawValue`; one page per kind of specimen.
    var discoveryID: String
    var id: String { discoveryID }
    /// Player who found it first.
    var finder: String
    /// Team mates who found it later.
    var alsoFoundBy: [String] = []
    var date: Date
    var stratum: Stratum
    /// Seconds into the dive.
    var diveTime: Double

    // Pose at the moment of discovery.
    var radius: Double = 40
    var phase: Double = 0.3
    var heading: Double = 0
    var age: Double = 0
    var meals = 0
    var digest: Double = 0
    var contraction: Double = 0
    var germinated = false
    /// Amoeba: pseudopod directions and food vacuoles.
    var pods: [Double] = []
    var vacuoles: [CGPoint] = []
    /// Mycelium: the fungal threads around your cell, relative to it.
    var threads: [[CGPoint]] = []
}

@Observable
final class FieldAlbum {
    /// Pages in the order they were first found.
    private(set) var pages: [SpecimenSketch] = []
    @ObservationIgnored private let fileURL: URL?

    /// - Parameter fileURL: where the album is kept; `nil` keeps it in memory only.
    init(fileURL: URL? = FieldAlbum.defaultURL) {
        self.fileURL = fileURL
        if let fileURL, let data = try? Data(contentsOf: fileURL),
           let saved = try? JSONDecoder().decode([SpecimenSketch].self, from: data) {
            pages = saved.sorted { $0.date < $1.date }
        }
    }

    static var defaultURL: URL? {
        guard let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return nil }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appendingPathComponent("FieldAlbum.json")
    }

    /// Adds pages found by you or your team. For a specimen found by several
    /// players, the earliest find keeps the page and the others are listed.
    /// - Returns: `true` if the album changed.
    @discardableResult
    func merge(_ incoming: [SpecimenSketch]) -> Bool {
        var byID = Dictionary(uniqueKeysWithValues: pages.map { ($0.id, $0) })
        for sketch in incoming where !sketch.finder.isEmpty {
            guard let existing = byID[sketch.id] else {
                byID[sketch.id] = sketch
                continue
            }
            var first = sketch.date < existing.date ? sketch : existing
            let names = [existing.finder, sketch.finder] + existing.alsoFoundBy + sketch.alsoFoundBy
            var others: [String] = []
            for name in names where name != first.finder && !others.contains(name) { others.append(name) }
            first.alsoFoundBy = others
            byID[sketch.id] = first
        }
        let merged = byID.values.sorted { $0.date < $1.date }
        guard merged != pages else { return false }
        pages = merged
        save()
        return true
    }

    private func save() {
        guard let fileURL, let data = try? JSONEncoder().encode(pages) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }
}

// MARK: - Plate texts

extension MicrobeDiscovery {
    /// The animal, plant or particle kind drawn on the plate.
    var particleKind: ParticleKind? {
        switch self {
        case .tailedPhage: .tailedPhage
        case .filamentousPhage: .filamentousPhage
        case .envelopedVirus: .envelopedVirus
        case .roundSpore: .roundSpore
        case .ovalSpore: .ovalSpore
        case .mycelium, .amoeba: nil
        case .diatom: .diatom
        case .desmid: .desmid
        case .heliozoan: .heliozoan
        case .testateAmoeba: .testateAmoeba
        case .difflugia: .difflugia
        case .euglypha: .euglypha
        case .pinnularia: .pinnularia
        case .keratella: .keratella
        case .tardigrade: .tardigrade
        case .nematode: .nematode
        case .vorticella: .vorticella
        case .ironBacteria: .ironBacteria
        case .haematococcus: .haematococcus
        case .melosira: .melosira
        case .synedra: .synedra
        case .pollen: .pollen
        case .copepod: .copepod
        case .waterMite: .waterMite
        case .oribatidMite: .oribatidMite
        case .springtail: .springtail
        case .proturan: .proturan
        case .pauropod: .pauropod
        }
    }
}

/// Scientific name, family, group and size of a plate's specimen.
struct PlateTitle {
    var latin: String
    var family: String
    var group: String
    var size: String

    init(_ sketch: SpecimenSketch) {
        let discovery = MicrobeDiscovery(rawValue: sketch.discoveryID) ?? .diatom
        switch discovery {
        case .tailedPhage:
            self = .init("Tequatrovirus T4", "Straboviridae", "Tailed bacteriophage", "0.2 µm")
        case .filamentousPhage:
            self = .init("Inovirus M13", "Inoviridae", "Filamentous bacteriophage", "0.9 µm long, 6 nm wide")
        case .envelopedVirus:
            self = .init("Cystovirus phi6", "Cystoviridae", "Enveloped bacteriophage", "85 nm")
        case .roundSpore:
            self = .init("Penicillium sp.", "Aspergillaceae", "Fungi · conidium", "3 µm")
        case .ovalSpore:
            self = .init("Cladosporium sp.", "Cladosporiaceae", "Fungi · conidium", "4–8 µm")
        case .mycelium:
            self = .init("Cenococcum geophilum", "Gloniaceae", "Fungi · mycorrhizal mycelium", "hyphae 2–8 µm wide")
        case .amoeba:
            self = .init("Amoeba proteus", "Amoebidae", "Amoebozoa", "0.2–0.7 mm")
        case .diatom:
            self = .init("Cyclotella meneghiniana", "Stephanodiscaceae", "Centric diatom", "10–40 µm")
        case .desmid:
            self = .init("Micrasterias rotata", "Desmidiaceae", "Green alga · desmid", "0.2–0.3 mm")
        case .heliozoan:
            self = .init("Actinophrys sol", "Actinophryidae", "Heliozoa · sun animalcule", "40–50 µm")
        case .testateAmoeba:
            self = .init("Arcella vulgaris", "Arcellidae", "Testate amoeba", "0.1–0.15 mm")
        case .difflugia:
            self = .init("Difflugia oblonga", "Difflugiidae", "Testate amoeba", "0.1–0.3 mm")
        case .euglypha:
            self = .init("Euglypha tuberculata", "Euglyphidae", "Testate amoeba · Cercozoa", "45–100 µm")
        case .pinnularia:
            self = .init("Pinnularia viridis", "Pinnulariaceae", "Pennate diatom", "0.1–0.2 mm")
        case .keratella:
            self = .init("Keratella cochlearis", "Brachionidae", "Rotifera · wheel animal", "0.1–0.2 mm")
        case .tardigrade:
            self = .init("Macrobiotus hufelandi", "Macrobiotidae", "Tardigrada · water bear", "0.3–0.7 mm")
        case .nematode:
            self = .init("Caenorhabditis elegans", "Rhabditidae", "Nematoda · roundworm", "1 mm")
        case .vorticella:
            self = .init("Vorticella campanula", "Vorticellidae", "Ciliophora · bell animalcule", "bell 50–150 µm")
        case .ironBacteria:
            self = .init("Gallionella ferruginea", "Gallionellaceae", "Iron-oxidising bacterium", "cell 1–2 µm, stalk to 0.2 mm")
        case .haematococcus:
            self = .init("Haematococcus pluvialis", "Haematococcaceae", "Green alga · resting cyst", "10–50 µm")
        case .melosira:
            self = .init("Melosira varians", "Melosiraceae", "Chain-forming diatom", "cells 10–30 µm")
        case .synedra:
            self = .init("Ulnaria ulna (Synedra)", "Fragilariaceae", "Needle diatom", "up to 0.5 mm")
        case .pollen:
            self = PlateLayout.isPinePollen(sketch)
                ? .init("Pinus sylvestris", "Pinaceae", "Pollen grain · Scots pine", "50–60 µm")
                : .init("Betula pendula", "Betulaceae", "Pollen grain · silver birch", "20–25 µm")
        case .copepod:
            self = .init("Bryocamptus sp.", "Canthocamptidae", "Crustacea · harpacticoid copepod", "0.4–0.7 mm")
        case .waterMite:
            self = .init("Hydrachna geographica", "Hydrachnidae", "Arachnida · water mite", "2–8 mm")
        case .oribatidMite:
            self = .init("Steganacarus magnus", "Phthiracaridae", "Acari · Oribatida", "0.6–1 mm")
        case .springtail:
            self = .init("Folsomia candida", "Isotomidae", "Collembola", "1.5–3 mm")
        case .proturan:
            self = .init("Acerentomon sp.", "Acerentomidae", "Protura · coneheads", "1–1.5 mm")
        case .pauropod:
            self = .init("Pauropus silvaticus", "Pauropodidae", "Myriapoda · Pauropoda", "0.5–1.5 mm")
        }
    }

    private init(_ latin: String, _ family: String, _ group: String, _ size: String) {
        self.latin = latin
        self.family = family
        self.group = group
        self.size = size
    }
}
