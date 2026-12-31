//
//  GameMessages.swift
//  NewYear2026
//
//  The peer-to-peer protocol. The host (the device with the lowest ID) runs
//  the simulation and the echo-location rounds; all others render snapshots.
//

import Foundation

/// The complete shared game state, broadcast by the host about once a second.
/// Every peer keeps the latest one so any of them can take over as host.
nonisolated struct WorldSnapshot: Codable, Sendable {
    var seed: UInt64
    var elapsed: Double
    var players: [PlayerInfo]
    var field: Data
    var animals: [AnimalState]
    var won: Bool
    var log: [String]
}

/// The host asks all echo-located devices to chirp one after another.
nonisolated struct RangingRound: Codable, Sendable {
    var id: Int
    /// Players in chirp order; slot index = position in this array.
    var order: [String]
    var slotDuration: Double
}

/// Arrival times (seconds on the reporter's own microphone clock) of every chirp it heard.
nonisolated struct RangingReport: Codable, Sendable {
    var roundID: Int
    var reporter: String
    var arrivals: [String: Double]
}

nonisolated enum GameMessage: Codable, Sendable {
    /// First message on a new connection; identifies the sender.
    case ping
    case hello(name: String, stratum: Stratum, manual: Bool, echoReady: Bool, position: SIMD2<Float>?)
    case requestAspect(Aspect)
    case requestNewWoodland
    /// Asks the host to start over for everyone: new woods and an empty album.
    case requestRestart
    /// From the host: empty the field album; pages found before `since` are refused from now on.
    case albumReset(since: Date)
    /// A player surfaced from a Microbe Dive (played locally on their device).
    case microbeDive(strength: Float, extraSites: Int)
    /// Field-album pages: sent to the host, which merges and shares them with everyone.
    case albumPages([SpecimenSketch])
    case rangingRound(RangingRound)
    case rangingReport(RangingReport)
    case world(WorldSnapshot)

    var isPing: Bool {
        if case .ping = self { return true }
        return false
    }
}
