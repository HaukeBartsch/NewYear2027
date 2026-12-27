//
//  ChirpSignal.swift
//  NewYear2026
//
//  Near-ultrasonic linear frequency sweeps ("chirps") and a matched-filter
//  detector that finds the first arrival of a chirp in a microphone recording.
//

import Accelerate
import Foundation

nonisolated enum ChirpSignal {
    static let duration = 0.02
    static let lowFrequency = 14_000.0
    static let highFrequency = 19_000.0
    /// Minimum ratio between the correlation peak and the mean correlation level.
    static let minimumSNR: Float = 7

    /// A Hann-windowed linear chirp. Even slots sweep up, odd slots sweep down,
    /// so consecutive chirps are easy to tell apart.
    static func samples(sampleRate: Double, descending: Bool, amplitude: Float = 1) -> [Float] {
        let count = Int(duration * sampleRate)
        let f0 = descending ? highFrequency : lowFrequency
        let f1 = descending ? lowFrequency : highFrequency
        let sweepRate = (f1 - f0) / duration
        return (0..<count).map { i in
            let t = Double(i) / sampleRate
            let phase = 2 * Double.pi * (f0 * t + 0.5 * sweepRate * t * t)
            let window = 0.5 - 0.5 * cos(2 * Double.pi * Double(i) / Double(count - 1))
            return Float(sin(phase) * window) * amplitude
        }
    }

    /// Returns the sample index (within `signal`) of the chirp's direct-path
    /// arrival, or nil if no chirp stands out from the noise.
    static func firstArrival(in signal: [Float], template: [Float], sampleRate: Double) -> Int? {
        let outputCount = signal.count - template.count + 1
        guard outputCount > template.count else { return nil }

        var correlation = [Float](repeating: 0, count: outputCount)
        signal.withUnsafeBufferPointer { s in
            template.withUnsafeBufferPointer { t in
                correlation.withUnsafeMutableBufferPointer { c in
                    guard let sp = s.baseAddress, let tp = t.baseAddress, let cp = c.baseAddress else { return }
                    vDSP_conv(sp, 1, tp, 1, cp, 1, vDSP_Length(outputCount), vDSP_Length(template.count))
                }
            }
        }
        let magnitude = vDSP.absolute(correlation)
        let peakIndex = Int(vDSP.indexOfMaximum(magnitude).0)
        let peak = magnitude[peakIndex]
        let mean = vDSP.mean(magnitude)
        guard mean > 0, peak / mean >= minimumSNR else { return nil }

        // Reflections from the table and walls can be stronger than the direct
        // path; the earliest strong correlation within 3 ms is the direct one.
        let lookback = Int(0.003 * sampleRate)
        for i in max(0, peakIndex - lookback)...peakIndex where magnitude[i] >= 0.5 * peak {
            return i
        }
        return peakIndex
    }
}
