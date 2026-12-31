//
//  MicrobeSoundscape.swift
//  NewYear2026
//
//  Sound and music for the Microbe Dive, synthesised live (no audio files):
//
//  * a noise floor like surf heard under water – filtered noise in slow swells,
//    a deep rumble, and a whoosh that follows your swimming speed;
//  * slow, generative ambient music – a pad drifting through four chords, a
//    bass drone and bubble-like bell notes, in a key set by the woodland layer;
//  * a sound for every interaction near your cell – small organisms sound
//    high, large ones low, snapped to the music's pentatonic scale. Loudness,
//    stereo position and muffling follow the distance and direction from you.
//
//  Everything passes a steep low-pass filter so the 14–19 kHz echo-location
//  chirps (see ChirpSignal) stay clear of the game's own sound.
//

import AVFoundation
import os

/// Kinds of sound an interaction in the water film makes.
nonisolated enum SoundCue: Sendable {
    /// Something swallows its prey.
    case gulp
    /// Prey sticks to a sun animalcule's arms.
    case snag
    /// A phage bursts a bacterium.
    case pop
    /// Poison is broken down or bound.
    case ping
    /// Your cell takes in food.
    case plop
    /// Your cell is hurt.
    case hurt
    /// A new specimen for the journal.
    case chime
    /// A bell animalcule's stalk coils up.
    case zip
    /// A springtail jumps.
    case boing
    /// A box mite folds shut.
    case clack
    /// A soil animal chews litter or fungus.
    case crunch
    /// Bubbles of released nutrients, a spore germinating.
    case bubbles
    /// A water-quality milestone.
    case swell
}

nonisolated struct SoundEvent: Sendable {
    var cue: SoundCue
    /// From your cell to where the sound happened, in world points.
    var offset: CGVector
    /// Size (radius) of the organism making it: small ones sound high, large ones low.
    var size: CGFloat
}

/// The state of the dive that colours the ambience.
nonisolated struct AmbienceState: Sendable {
    /// Swimming speed, 0…1.
    var speed = 0.0
    /// Water quality, 0…1: murky water sounds darker.
    var quality = 0.5
    /// Key of the music, in semitones from D.
    var transpose = 0
}

nonisolated final class MicrobeSoundscape: @unchecked Sendable {
    /// Sounds further away than this (in world points) are not heard.
    static let hearingRange: CGFloat = 750

    private struct Inbox {
        var events: [SoundEvent] = []
        var ambience = AmbienceState()
    }

    private let engine = AVAudioEngine()
    private let inbox = OSAllocatedUnfairLock(uncheckedState: Inbox())
    // Used on the main thread only.
    private var running = false
    private var muted = false

    func start() {
        guard !running else { return }
        #if os(iOS) || os(tvOS) || os(visionOS)
        // Echo-location may already be recording and playing; don't disturb it.
        let session = AVAudioSession.sharedInstance()
        if session.category != .playAndRecord {
            try? session.setCategory(.ambient, options: [.mixWithOthers])
        }
        try? session.setActive(true)
        #endif
        let outputRate = engine.outputNode.outputFormat(forBus: 0).sampleRate
        let sampleRate = outputRate > 0 ? outputRate : 48_000
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2) else { return }

        let synth = SoundSynth(sampleRate: Float(sampleRate))
        let inbox = self.inbox
        let source = AVAudioSourceNode(format: format) { _, _, frameCount, bufferList -> OSStatus in
            // Never wait on the audio thread: pick up new events if the lock is free.
            inbox.withLockIfAvailable { box in
                synth.receive(box.events, ambience: box.ambience)
                box.events.removeAll(keepingCapacity: true)
            }
            let buffers = UnsafeMutableAudioBufferListPointer(bufferList)
            guard buffers.count >= 2,
                  let left = buffers[0].mData?.assumingMemoryBound(to: Float.self),
                  let right = buffers[1].mData?.assumingMemoryBound(to: Float.self) else { return noErr }
            synth.render(left: left, right: right, frames: Int(frameCount))
            return noErr
        }

        // A soft echo and a large, dark hall: sound travels far under water.
        let delay = AVAudioUnitDelay()
        delay.delayTime = 0.43
        delay.feedback = 30
        delay.lowPassCutoff = 2200
        delay.wetDryMix = 14
        let reverb = AVAudioUnitReverb()
        reverb.loadFactoryPreset(.largeHall2)
        reverb.wetDryMix = 38
        // Two stacked low-passes keep the echo-location band (14–19 kHz) quiet.
        let filter = AVAudioUnitEQ(numberOfBands: 3)
        for (band, (type, frequency)) in zip(filter.bands, [(AVAudioUnitEQFilterType.lowPass, Float(6500)),
                                                            (.lowPass, 7000), (.highPass, 28)]) {
            band.filterType = type
            band.frequency = frequency
            band.bypass = false
        }
        let chain: [AVAudioNode] = [source, delay, reverb, filter, engine.mainMixerNode]
        for node in chain.dropLast() { engine.attach(node) }
        for (from, to) in zip(chain, chain.dropFirst()) {
            if #available(iOS 27.0, macOS 27.0, tvOS 27.0, visionOS 27.0, *) {
                try? engine.connectNode(from, to: to, format: format)
            } else {
                engine.connect(from, to: to, format: format)
            }
        }
        engine.mainMixerNode.outputVolume = muted ? 0 : 0.9
        engine.prepare()
        do {
            try engine.start()
            running = true
        } catch {
            engine.stop()
        }
    }

    func stop() {
        guard running else { return }
        engine.stop()
        running = false
    }

    func setMuted(_ muted: Bool) {
        self.muted = muted
        engine.mainMixerNode.outputVolume = muted ? 0 : 0.9
    }

    /// Hands this frame's sounds and the current state of the dive to the synthesiser.
    func post(_ events: [SoundEvent], ambience: AmbienceState) {
        guard running else { return }
        inbox.withLock { box in
            // If the audio thread falls behind, drop old sounds rather than pile them up.
            if box.events.count > 48 { box.events.removeFirst(box.events.count - 24) }
            box.events.append(contentsOf: events)
            box.ambience = ambience
        }
    }
}

extension Stratum {
    /// Key of the dive's music: brighter and higher up in the trees, deeper underground.
    nonisolated var musicTranspose: Int {
        switch self {
        case .air: 5
        case .treetops: 4
        case .branches: 2
        case .stems, .ground: 0
        case .topsoil: -2
        case .roots: -3
        case .deepSoil: -5
        }
    }
}

// MARK: - Synthesiser (audio thread only)

/// Generates the soundscape sample by sample. Everything is allocated up front;
/// `receive` and `render` run on the audio thread.
private nonisolated final class SoundSynth: @unchecked Sendable {
    private let sampleRate: Float
    private let tableSize = 4096
    private let table: UnsafeMutablePointer<Float>
    private var noiseSeed: UInt32 = 0x9E37_79B9
    private var time: Float = 0
    private var ambience = AmbienceState()

    // Noise floor: surf (per channel), hiss, rumble and the swimming whoosh.
    private var surf: (Float, Float) = (0, 0)
    private var hiss: (Float, Float) = (0, 0)
    private var rumble: Float = 0
    private var whooshLow: Float = 0, whooshHigh: Float = 0
    private var speed: Float = 0

    // Music: two banks of five notes, cross-fading from chord to chord.
    /// D minor 9, B♭ major 7, F major 9, C 6/9 (MIDI notes).
    private let chords: [[Int]] = [[50, 57, 60, 64, 65], [46, 53, 57, 62, 65], [41, 48, 52, 55, 57], [48, 55, 57, 62, 64]]
    /// D minor pentatonic: D F G A C.
    private let scale = [2, 5, 7, 9, 0]
    private var chordIndex = 0
    private var bankFrequency = [Float](repeating: 0, count: 10)
    private var padPhase = [Float](repeating: 0, count: 20)
    private var bassPhase: [Float] = [0, 0]
    private var bankGain: [Float] = [1, 0]
    private var activeBank = 0
    private var chordClock: Float = 0
    private var fade: Float = 1
    private var padTone: (Float, Float) = (0, 0)
    private var nextBell: Float = 3
    private var transpose = 0

    // Interaction sounds.
    private struct Voice {
        var active = false
        var delay: Float = 0
        var t: Float = 0
        var phase: Float = 0, phase2: Float = 0
        var frequency: Float = 440
        var glideMultiplier: Float = 1
        var glideSamples = 0
        var partialRatio: Float = 2, partialGain: Float = 0
        var toneGain: Float = 1
        var noiseGain: Float = 0, noiseCoefficient: Float = 0.3, noiseState: Float = 0
        var attack: Float = 0.005, decay: Float = 0.2
        var tremolo: Float = 0
        var vibrato: Float = 0
        var gainLeft: Float = 0, gainRight: Float = 0
        var lowPass: Float = 1, lowPassState: Float = 0
    }

    /// How a cue sounds: pitch relative to the organism's pitch, glide, partials, noise and envelope.
    private struct Recipe {
        var from: Float = 1, to: Float = 1, glide: Float = 0.05
        var partialRatio: Float = 2, partialGain: Float = 0
        var toneGain: Float = 1
        var noiseGain: Float = 0, noiseCutoff: Float = 3000
        var attack: Float = 0.004, decay: Float = 0.2
        var tremolo: Float = 0, vibrato: Float = 0
        var gain: Float = 0.2
    }

    private var voices = [Voice](repeating: Voice(), count: 40)

    init(sampleRate: Float) {
        self.sampleRate = sampleRate
        table = .allocate(capacity: tableSize + 1)
        for i in 0...tableSize { table[i] = sin(2 * .pi * Float(i) / Float(tableSize)) }
        setChord(0, bank: 0)
    }

    deinit { table.deallocate() }

    // MARK: Helpers

    /// Sine of a phase in turns (0…1), from the table.
    @inline(__always) private func sine(_ phase: Float) -> Float {
        let x = phase * Float(tableSize)
        let i = Int(x)
        let f = x - Float(i)
        return table[i] + (table[i + 1] - table[i]) * f
    }

    @inline(__always) private func wrap(_ phase: Float) -> Float { phase >= 1 ? phase - Float(Int(phase)) : phase }

    @inline(__always) private func noise() -> Float {
        noiseSeed ^= noiseSeed << 13
        noiseSeed ^= noiseSeed >> 17
        noiseSeed ^= noiseSeed << 5
        return Float(noiseSeed) / Float(UInt32.max) * 2 - 1
    }

    /// One-pole low-pass coefficient for a cutoff frequency.
    private func coefficient(_ cutoff: Float) -> Float { 1 - exp(-2 * .pi * min(cutoff, sampleRate * 0.45) / sampleRate) }

    private func frequency(midi: Int) -> Float { 440 * pow(2, Float(midi - 69) / 12) }

    /// Snaps a frequency to the nearest note of the (transposed) pentatonic scale.
    private func snapped(_ frequency: Float) -> Float {
        let midi = Int((69 + 12 * log2(max(frequency, 20) / 440)).rounded())
        var best = midi
        for offset in [0, -1, 1, -2, 2] {
            let pitchClass = ((midi + offset - transpose) % 12 + 12) % 12
            if scale.contains(pitchClass) {
                best = midi + offset
                break
            }
        }
        return self.frequency(midi: best)
    }

    /// The note `steps` scale degrees above `frequency`.
    private func step(_ frequency: Float, by steps: Int) -> Float {
        var f = snapped(frequency)
        for _ in 0..<steps { f = snapped(f * 1.09) }
        return f
    }

    /// Pitch of an organism: small ones high, large ones low.
    private func pitch(size: CGFloat) -> Float {
        let f = 2200 * pow(8 / max(Float(size), 4), 0.85)
        return snapped(min(2600, max(70, f)))
    }

    private func setChord(_ index: Int, bank: Int) {
        for (n, midi) in chords[index % chords.count].enumerated() {
            bankFrequency[bank * 5 + n] = frequency(midi: midi + transpose)
        }
    }

    // MARK: Events

    func receive(_ events: [SoundEvent], ambience: AmbienceState) {
        if ambience.transpose != transpose {
            transpose = ambience.transpose
            setChord(chordIndex, bank: activeBank)
        }
        self.ambience = ambience
        for event in events { play(event) }
    }

    private func play(_ event: SoundEvent) {
        let distance = Float(hypot(event.offset.dx, event.offset.dy))
        let range = Float(MicrobeSoundscape.hearingRange)
        guard distance < range else { return }
        let near = pow(1 - distance / range, 1.6)
        let pan = max(-1, min(1, Float(event.offset.dx) / 500))
        // Further away: quieter and more muffled.
        let muffle = coefficient(6000 * (1 - 0.85 * distance / range))
        let f = pitch(size: event.size)
        func start(_ recipe: Recipe, at frequency: Float, delay: Float = 0) {
            startVoice(recipe, frequency: frequency, gain: recipe.gain * near, pan: pan, lowPass: muffle, delay: delay)
        }
        switch event.cue {
        case .gulp:
            start(Recipe(from: 1.35, to: 0.7, glide: 0.16, partialGain: 0.25, noiseGain: 0.15, noiseCutoff: 2500,
                         decay: 0.22, gain: 0.22), at: f)
        case .snag:
            start(Recipe(from: 2, to: 2, partialRatio: 3.01, partialGain: 0.3, attack: 0.002, decay: 0.45, gain: 0.16), at: f)
        case .pop:
            start(Recipe(from: 3, to: 2.2, glide: 0.05, toneGain: 0.5, noiseGain: 0.8, noiseCutoff: 5000,
                         attack: 0.001, decay: 0.09, gain: 0.11), at: f)
        case .ping:
            start(Recipe(from: 4, to: 4, partialRatio: 2.41, partialGain: 0.5, attack: 0.002, decay: 0.8, gain: 0.12), at: f)
        case .plop:
            start(Recipe(from: 0.7, to: 1.5, glide: 0.07, attack: 0.002, decay: 0.14, gain: 0.2), at: f)
        case .hurt:
            start(Recipe(from: 1, to: 0.7, glide: 0.4, partialRatio: 1.06, partialGain: 0.8, noiseGain: 0.3, noiseCutoff: 400,
                         attack: 0.01, decay: 0.6, gain: 0.32), at: snapped(70))
        case .chime:
            for k in 0..<3 {
                start(Recipe(partialRatio: 2.76, partialGain: 0.35, attack: 0.003, decay: 1.6, gain: 0.14),
                      at: step(max(f, 400), by: k * 2), delay: Float(k) * 0.11)
            }
        case .zip:
            start(Recipe(from: 3, to: 0.9, glide: 0.07, attack: 0.001, decay: 0.1, gain: 0.13), at: f)
        case .boing:
            start(Recipe(from: 1, to: 2.5, glide: 0.14, partialGain: 0.2, decay: 0.35, vibrato: 0.06, gain: 0.17), at: f)
        case .clack:
            start(Recipe(from: 1.6, to: 1.6, toneGain: 0.6, noiseGain: 0.6, noiseCutoff: 3500, attack: 0.001, decay: 0.05,
                         gain: 0.15), at: f)
        case .crunch:
            start(Recipe(from: 0.5, to: 0.5, toneGain: 0.3, noiseGain: 1, noiseCutoff: 2500, attack: 0.005, decay: 0.3,
                         tremolo: 18, gain: 0.12), at: f)
        case .bubbles:
            for k in 0..<5 {
                start(Recipe(from: 0.75, to: 1.4, glide: 0.06, attack: 0.002, decay: 0.12, gain: 0.12),
                      at: step(f, by: k), delay: Float(k) * 0.075)
            }
        case .swell:
            for k in 0..<4 {
                start(Recipe(partialGain: 0.15, attack: 0.6, decay: 3, gain: 0.09), at: step(snapped(220), by: k * 2))
            }
        }
    }

    private func startVoice(_ r: Recipe, frequency: Float, gain: Float, pan: Float, lowPass: Float, delay: Float) {
        // A free voice, or else the one closest to finishing.
        var index = 0
        var best: Float = -.infinity
        for i in voices.indices {
            if !voices[i].active { index = i; break }
            let progress = (voices[i].t - voices[i].attack) / voices[i].decay
            if progress > best { best = progress; index = i }
        }
        let f0 = min(5000, frequency * r.from), f1 = min(5000, frequency * r.to)
        let glideSamples = max(1, Int(r.glide * sampleRate))
        let angle = (pan + 1) * .pi / 4
        voices[index] = Voice(active: true, delay: delay, t: 0, phase: 0, phase2: 0, frequency: f0,
                              glideMultiplier: pow(f1 / f0, 1 / Float(glideSamples)), glideSamples: glideSamples,
                              partialRatio: r.partialRatio, partialGain: r.partialGain, toneGain: r.toneGain,
                              noiseGain: r.noiseGain, noiseCoefficient: coefficient(r.noiseCutoff), noiseState: 0,
                              attack: r.attack, decay: r.decay, tremolo: r.tremolo, vibrato: r.vibrato,
                              gainLeft: gain * cos(angle), gainRight: gain * sin(angle), lowPass: lowPass, lowPassState: 0)
    }

    // MARK: Rendering

    func render(left: UnsafeMutablePointer<Float>, right: UnsafeMutablePointer<Float>, frames: Int) {
        let dt = 1 / sampleRate
        let blockTime = Float(frames) * dt
        let quality = Float(ambience.quality)
        speed += (Float(ambience.speed) - speed) * min(1, blockTime * 3)
        advanceMusic(by: blockTime)

        // Per-block settings.
        let swell = 0.5 + 0.5 * (0.6 * sin(2 * .pi * 0.065 * time) + 0.4 * sin(2 * .pi * 0.103 * time + 1.7))
        let surfGain = 0.05 + 0.07 * pow(swell, 1.5)
        let hissGain = 0.025 * swell * swell * swell
        let surfCoefficient = coefficient(300 + 500 * quality)
        let hissCoefficient = coefficient(2200)
        let rumbleCoefficient = coefficient(90)
        let whooshGain = 0.06 * speed
        let whooshLowCoefficient = coefficient(250), whooshHighCoefficient = coefficient(1500)
        let padCoefficient = coefficient(500 + 1300 * quality)
        var noteGain = [Float](repeating: 0, count: 5)
        for n in 0..<5 { noteGain[n] = 0.75 + 0.25 * sin(2 * .pi * (0.13 + 0.03 * Float(n)) * time + Float(n)) }
        let bassGain = 0.04 * (0.8 + 0.2 * sin(2 * .pi * 0.05 * time))

        for i in 0..<frames {
            // Noise floor.
            let nl = noise(), nr = noise()
            surf.0 += surfCoefficient * (nl - surf.0)
            surf.1 += surfCoefficient * (nr - surf.1)
            hiss.0 += hissCoefficient * (nl - hiss.0)
            hiss.1 += hissCoefficient * (nr - hiss.1)
            rumble += rumbleCoefficient * ((nl + nr) * 0.5 - rumble)
            let wn = noise()
            whooshLow += whooshLowCoefficient * (wn - whooshLow)
            whooshHigh += whooshHighCoefficient * (wn - whooshHigh)
            let whoosh = (whooshHigh - whooshLow) * whooshGain
            var l = surf.0 * surfGain * 3 + hiss.0 * hissGain + rumble * 0.5 + whoosh
            var r = surf.1 * surfGain * 3 + hiss.1 * hissGain + rumble * 0.5 + whoosh

            // Pad: each note as two slightly detuned oscillators, one per side.
            var padL: Float = 0, padR: Float = 0
            for bank in 0..<2 where bankGain[bank] > 0.001 {
                let g = bankGain[bank] * 0.02
                for n in 0..<5 {
                    let f = bankFrequency[bank * 5 + n]
                    let k = (bank * 5 + n) * 2
                    padPhase[k] = wrap(padPhase[k] + f * 0.9985 * dt)
                    padPhase[k + 1] = wrap(padPhase[k + 1] + f * 1.0015 * dt)
                    let a = padPhase[k], b = padPhase[k + 1]
                    padL += (sine(a) + 0.18 * sine(wrap(a * 2))) * g * noteGain[n]
                    padR += (sine(b) + 0.18 * sine(wrap(b * 2))) * g * noteGain[n]
                }
                // Bass drone an octave below the chord's root.
                bassPhase[bank] = wrap(bassPhase[bank] + bankFrequency[bank * 5] * 0.5 * dt)
                let bass = sine(bassPhase[bank]) * bassGain * bankGain[bank]
                padL += bass
                padR += bass
            }
            padTone.0 += padCoefficient * (padL - padTone.0)
            padTone.1 += padCoefficient * (padR - padTone.1)
            l += padTone.0
            r += padTone.1

            // Interaction sounds and bells.
            for v in voices.indices where voices[v].active {
                if voices[v].delay > 0 {
                    voices[v].delay -= dt
                    continue
                }
                var voice = voices[v]
                let t = voice.t
                let envelope = t < voice.attack ? t / voice.attack : exp(-4.6 * (t - voice.attack) / voice.decay)
                if voice.glideSamples > 0 {
                    voice.frequency *= voice.glideMultiplier
                    voice.glideSamples -= 1
                }
                var f = voice.frequency
                if voice.vibrato > 0 { f *= 1 + voice.vibrato * sine(wrap(t * 7)) }
                voice.phase = wrap(voice.phase + f * dt)
                voice.phase2 = wrap(voice.phase2 + f * voice.partialRatio * dt)
                var s = (sine(voice.phase) + voice.partialGain * sine(voice.phase2)) * voice.toneGain
                if voice.noiseGain > 0 {
                    voice.noiseState += voice.noiseCoefficient * (noise() - voice.noiseState)
                    // Noise only at the start: a click or splash.
                    s += voice.noiseGain * voice.noiseState * envelope * envelope
                }
                if voice.tremolo > 0 {
                    let x = 0.5 + 0.5 * sine(wrap(t * voice.tremolo))
                    s *= x * x * x * x
                }
                voice.lowPassState += voice.lowPass * (s - voice.lowPassState)
                let out = voice.lowPassState * envelope
                l += out * voice.gainLeft
                r += out * voice.gainRight
                voice.t += dt
                if voice.t > voice.attack + voice.decay { voice.active = false }
                voices[v] = voice
            }

            // Keep it gentle and never clip.
            left[i] = tanh(l)
            right[i] = tanh(r)
        }
        time += blockTime
    }

    /// Moves through the chords and drops in a bubble-like bell now and then.
    private func advanceMusic(by seconds: Float) {
        chordClock += seconds
        if chordClock > 14 {
            chordClock = 0
            chordIndex = (chordIndex + 1) % chords.count
            activeBank = 1 - activeBank
            setChord(chordIndex, bank: activeBank)
            fade = 0
        }
        if fade < 1 {
            fade = min(1, fade + seconds / 5)
            bankGain[activeBank] = sin(fade * .pi / 2)
            bankGain[1 - activeBank] = cos(fade * .pi / 2)
        }
        nextBell -= seconds
        if nextBell <= 0 {
            // Clean water: more bells.
            let quality = Float(ambience.quality)
            nextBell = Float.random(in: 1.5...5) * (1.4 - 0.8 * quality)
            let midi = 74 + [0, 3, 5, 7, 10, 12, 15, 17][Int.random(in: 0..<8)] + transpose
            let f = frequency(midi: midi)
            // Bubbles rise slightly in pitch as they ring.
            startVoice(Recipe(from: 0.94, to: 1, glide: 0.03, partialRatio: 2.76, partialGain: 0.3, attack: 0.004,
                              decay: 2.2, gain: 0.05 + 0.03 * quality),
                       frequency: f, gain: 0.05 + 0.03 * quality, pan: Float.random(in: -0.8...0.8),
                       lowPass: coefficient(4000), delay: 0)
        }
    }
}
