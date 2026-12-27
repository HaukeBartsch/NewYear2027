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
    case hello(name: String, manual: Bool, echoReady: Bool, position: SIMD2<Float>?)
    case requestAspect(Aspect)
    case requestNewWoodland
    case rangingRound(RangingRound)
    case rangingReport(RangingReport)
    case world(WorldSnapshot)

    func encoded() -> Data? {
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        return try? encoder.encode(self)
    }

    static func decode(_ data: Data) -> GameMessage? {
        try? PropertyListDecoder().decode(GameMessage.self, from: data)
    }
}
