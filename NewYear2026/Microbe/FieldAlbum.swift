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

/// What touching a specimen during a dive means for the journal.
nonisolated enum DiscoveryNews: Equatable, Sendable {
    /// Nobody at the table had found it yet.
    case new
    /// You had already found it in an earlier dive.
    case seenAgain
    /// A team mate found it first; you are added as a later finder.
    case alsoFound(firstFinder: String)
}

/// The moment a specimen was first touched: who, where, when, and the pose
/// it was in, so the album can redraw it exactly as it looked.
nonisolated struct SpecimenSketch: Codable, Sendable, Identifiable, Equatable {
    /// `Species.id`; one page per kind of specimen.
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
    /// When the album was last emptied by a restart; older pages are refused,
    /// so a team mate who missed the restart cannot bring them back.
    private(set) var startedAt: Date?
    @ObservationIgnored private let fileURL: URL?

    /// - Parameter fileURL: where the album is kept; `nil` keeps it in memory only.
    init(fileURL: URL? = FieldAlbum.defaultURL) {
        self.fileURL = fileURL
        if let fileURL, let data = try? Data(contentsOf: fileURL),
           let saved = try? JSONDecoder().decode([SpecimenSketch].self, from: data) {
            pages = saved.sorted { $0.date < $1.date }
        }
        if let startURL, let data = try? Data(contentsOf: startURL) {
            startedAt = try? JSONDecoder().decode(Date.self, from: data)
        }
    }

    /// Where the date of the last restart is kept, next to the pages.
    private var startURL: URL? {
        fileURL?.deletingLastPathComponent().appendingPathComponent("FieldAlbumStart.json")
    }

    /// Empties the album and refuses pages found before `date`.
    /// - Returns: `false` if the album was already reset at or after `date`.
    @discardableResult
    func reset(since date: Date) -> Bool {
        if let startedAt, startedAt >= date { return false }
        startedAt = date
        pages = []
        save()
        if let startURL, let data = try? JSONEncoder().encode(date) {
            try? data.write(to: startURL, options: .atomic)
        }
        return true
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
        for sketch in incoming where !sketch.finder.isEmpty && sketch.date >= startedAt ?? .distantPast {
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

extension Species {
    /// The species on an album page; unknown ids (from a newer version of the
    /// game, shared by a team mate) fall back to the first creature.
    static func of(_ sketch: SpecimenSketch) -> Species {
        named(sketch.discoveryID) ?? creatures[0]
    }
}

extension PlateTitle {
    /// Scientific name, family, group and size of a plate's specimen.
    init(_ sketch: SpecimenSketch) {
        let species = Species.of(sketch)
        if species.bodyPlan == .pollen && PlateLayout.isPinePollen(sketch) {
            self.init("Pinus sylvestris", "Pinaceae", "Pollen grain · Scots pine", "50–60 µm")
        } else {
            self = species.plate
        }
    }
}
