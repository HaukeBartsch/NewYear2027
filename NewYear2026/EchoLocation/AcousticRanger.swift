//
//  AcousticRanger.swift
//  NewYear2026
//
//  Plays chirps through the speaker and continuously records the microphone
//  into a ring buffer indexed by an absolute sample counter. Chirp arrival
//  times are measured on this device's own audio clock, which is all the
//  two-way ranging in `RangingSolver` needs — no clock sync between devices.
//

import AVFoundation
import Foundation

nonisolated enum RangingError: LocalizedError {
    case microphoneDenied
    case noMicrophone
    case unsupported

    var errorDescription: String? {
        switch self {
        case .microphoneDenied: "Microphone access is needed for echo-location."
        case .noMicrophone: "No microphone available."
        case .unsupported: "Echo-location isn't supported on this device."
        }
    }
}

/// Thread-safe circular buffer of microphone samples.
nonisolated final class AudioRing: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [Float]
    private var written: Int64 = 0

    init(capacity: Int) {
        storage = [Float](repeating: 0, count: capacity)
    }

    /// Absolute index of the next sample to be written.
    var totalWritten: Int64 { lock.withLock { written } }

    func append(_ samples: UnsafePointer<Float>, count: Int) {
        lock.withLock {
            let capacity = storage.count
            for i in 0..<count {
                storage[Int((written + Int64(i)) % Int64(capacity))] = samples[i]
            }
            written += Int64(count)
        }
    }

    /// Copies `count` samples starting at absolute index `start`, if still buffered.
    func read(from start: Int64, count: Int) -> [Float]? {
        lock.withLock {
            let capacity = Int64(storage.count)
            guard start >= 0, start >= written - capacity, start + Int64(count) <= written else { return nil }
            return (0..<count).map { storage[Int((start + Int64($0)) % capacity)] }
        }
    }
}

/// A search window for one emitter's chirp in the local recording.
nonisolated struct ChirpWindow: Sendable {
    let emitter: String
    let start: Int64
    let length: Int
    let descending: Bool
}

nonisolated final class AcousticRanger: @unchecked Sendable {
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let ring = AudioRing(capacity: 48_000 * 10)
    private let lock = NSLock()
    private var chirpBuffers: [Bool: AVAudioPCMBuffer] = [:]
    private var _inputSampleRate: Double = 48_000
    private var _isRunning = false

    var isRunning: Bool { lock.withLock { _isRunning } }
    var inputSampleRate: Double { lock.withLock { _inputSampleRate } }
    var currentSampleIndex: Int64 { ring.totalWritten }

    func start() async throws {
        guard !isRunning else { return }
        #if os(tvOS)
        throw RangingError.unsupported
        #else
        guard await AVAudioApplication.requestRecordPermission() else { throw RangingError.microphoneDenied }

        #if os(iOS) || os(visionOS)
        let session = AVAudioSession.sharedInstance()
        // Measurement mode disables automatic gain control and voice processing,
        // which would otherwise smear the chirps.
        try session.setCategory(.playAndRecord, mode: .measurement, options: [.defaultToSpeaker, .mixWithOthers])
        try? session.setPreferredSampleRate(48_000)
        try? session.setPreferredIOBufferDuration(0.005)
        try session.setActive(true)
        #endif

        let input = engine.inputNode
        let inputFormat = input.outputFormat(forBus: 0)
        guard inputFormat.sampleRate > 0, inputFormat.channelCount > 0 else { throw RangingError.noMicrophone }
        lock.withLock { _inputSampleRate = inputFormat.sampleRate }
        // Tap buffers must be 100–400 ms. Sample indices are counted, so the
        // tap's latency doesn't affect the measured arrival times.
        let tapSize = AVAudioFrameCount(inputFormat.sampleRate * 0.1)
        if #available(iOS 27.0, macOS 27.0, visionOS 27.0, *) {
            try input.installAudioTap(onBus: 0, bufferSize: tapSize, format: inputFormat, tapProvider: AcousticRanger.makeSendableTap(ring))
        } else {
            input.installTap(onBus: 0, bufferSize: tapSize, format: inputFormat, block: AcousticRanger.makeTap(ring))
        }

        let outputRate = engine.outputNode.outputFormat(forBus: 0).sampleRate
        guard let outputFormat = AVAudioFormat(standardFormatWithSampleRate: outputRate > 0 ? outputRate : 48_000, channels: 1) else {
            throw RangingError.unsupported
        }
        engine.attach(player)
        if #available(iOS 27.0, macOS 27.0, visionOS 27.0, *) {
            try engine.connectNode(player, to: engine.mainMixerNode, format: outputFormat)
        } else {
            engine.connect(player, to: engine.mainMixerNode, format: outputFormat)
        }

        var buffers: [Bool: AVAudioPCMBuffer] = [:]
        for descending in [false, true] {
            let samples = ChirpSignal.samples(sampleRate: outputFormat.sampleRate, descending: descending, amplitude: 0.9)
            guard let buffer = AVAudioPCMBuffer(pcmFormat: outputFormat, frameCapacity: AVAudioFrameCount(samples.count)),
                  let channel = buffer.floatChannelData?[0] else { continue }
            buffer.frameLength = AVAudioFrameCount(samples.count)
            for (i, s) in samples.enumerated() { channel[i] = s }
            buffers[descending] = buffer
        }
        lock.withLock { chirpBuffers = buffers }

        engine.prepare()
        try engine.start()
        player.play()
        lock.withLock { _isRunning = true }
        #endif
    }

    func stop() {
        guard isRunning else { return }
        player.stop()
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        lock.withLock { _isRunning = false }
    }

    /// Plays this device's chirp immediately.
    func emitChirp(descending: Bool) {
        guard isRunning, let buffer = lock.withLock({ chirpBuffers[descending] }) else { return }
        player.scheduleBuffer(buffer, completionHandler: nil)
    }

    /// Finds the chirp of every emitter inside its search window. Returns
    /// arrival times in seconds on the local microphone clock.
    func detectArrivals(in windows: [ChirpWindow]) -> [String: Double] {
        let rate = inputSampleRate
        let templates = [false: ChirpSignal.samples(sampleRate: rate, descending: false),
                         true: ChirpSignal.samples(sampleRate: rate, descending: true)]
        var arrivals: [String: Double] = [:]
        for window in windows {
            guard let template = templates[window.descending],
                  let samples = ring.read(from: window.start, count: window.length),
                  let index = ChirpSignal.firstArrival(in: samples, template: template, sampleRate: rate) else { continue }
            arrivals[window.emitter] = Double(window.start + Int64(index)) / rate
        }
        return arrivals
    }

    /// Built outside any actor so the real-time audio thread never touches the main actor.
    private static func makeTap(_ ring: AudioRing) -> AVAudioNodeTapBlock {
        { buffer, _ in
            guard let channel = buffer.floatChannelData?[0] else { return }
            ring.append(channel, count: Int(buffer.frameLength))
        }
    }

    @available(iOS 27.0, macOS 27.0, visionOS 27.0, *)
    private static func makeSendableTap(_ ring: AudioRing) -> @Sendable (AVReadOnlyAudioPCMBuffer, AVAudioTime) -> Void {
        { buffer, _ in
            guard case .float(let samples) = buffer.channelData(0) else { return }
            samples.withUnsafeBufferPointer { pointer in
                guard let base = pointer.baseAddress else { return }
                ring.append(base, count: pointer.count)
            }
        }
    }
}
