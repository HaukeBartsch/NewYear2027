//
//  Anatomy.swift
//  NewYear2026
//
//  A body assembled from parts, for species that come from data
//  (SpeciesData.json) rather than a hand-written drawing routine:
//
//  * a body: a spine from tail to head with a width profile read off a
//    reference image (half-widths at evenly spaced stations along the long
//    axis), optionally bent, segmented and textured;
//  * appendages attached along the outline or at either end – flagella, cilia,
//    cirri, legs, antennae, spines, toes, a wheel organ (corona), pseudopods…;
//  * organelles placed in body coordinates – nuclei, vacuoles, chloroplasts,
//    gut, jaws, eyes…
//
//  Everything is placed in body coordinates, so it moves with the body: when
//  the body undulates, squeezes (metaboly) or contracts, appendages and
//  organelles follow. Appendages beat, sweep, step or rotate; organelles
//  stream around (cyclosis), pulse, chew or drift.
//
//  Units: lengths are fractions of the half-length of the body (the species'
//  radius), positions along the body run from -1 (tail) to 1 (head), and
//  positions across it from -1 (left edge) to 1 (right edge).
//

import CoreGraphics
import Foundation

nonisolated struct Anatomy: Codable, Sendable, Equatable {
    /// Half-widths of the body at evenly spaced stations from tail (first) to
    /// head (last). Narrow end values make pointed ends, wide ones blunt ends.
    var profile: [Double]
    /// Bluntness of the tail and head ends, 0…1: 1 (the default) rounds an end
    /// off with the circle that fits the profile there, smaller values flatten it.
    var ends: [Double]? = nil
    /// Curvature of the long axis: 0 straight, 0.4 a crescent.
    var bend: Double = 0
    /// Visible segments or rings (constrictions across the body).
    var segments: Int = 0
    var segmentDepth: Double = 0.12
    var tint: RGB
    var accent: RGB? = nil
    var fillOpacity: Double = 0.6
    /// Thickness of a glassy cuticle (skin) over the body cavity, as a fraction
    /// of the widest half-width; 0 draws the body as a single fill. With a
    /// cuticle the `tint` is the cavity's colour and the skin is a pale,
    /// translucent rim around it, as in water bears, mites and rotifers.
    var cuticle: Double = 0
    /// Outline stroke weight relative to the standard line.
    var outlineWeight: Double = 1
    var texture: Texture? = nil
    var appendages: [Appendage] = []
    var organelles: [Organelle] = []
    var motion: Motion = Motion()
    /// Label for the body or shell itself on the album plate.
    var label: String? = nil

    /// Patterns on the body surface, clipped to the outline.
    struct Texture: Codable, Sendable, Equatable {
        enum Kind: String, Codable, Sendable {
            /// Fine lines across the body (diatom striae, cuticle rings).
            case striae
            /// Lines along the body, twisted by `twist` (rows of cilia, ridges).
            case ribs
            /// Glued mineral grains (a sand shell).
            case grains
            /// Armour plates in a grid (Coleps).
            case plates
            /// Small dots: pores, or the cells of a colony (Volvox).
            case dots
            /// Rays from a centre, with a central and a marginal ring (a
            /// centric diatom's valve, a sun-like scale).
            case radial
            /// A coiled suture winding out from a centre, crossed by `count`
            /// chamber walls (a snail's shell, a coiled testate amoeba).
            case spiral
        }
        var kind: Kind
        var count: Int
        /// Turns of a spiral along the body for ribs; whorls of a coil for spiral.
        var twist: Double = 0
        /// Centre of a radial or spiral pattern along the body (-1…1).
        var at: Double = 0
        /// Radius of a radial or spiral pattern, as a fraction of the body's half-width there.
        var size: Double = 1
    }

    struct Appendage: Codable, Sendable, Equatable {
        enum Kind: String, Codable, Sendable {
            /// A whip with a travelling wave.
            case flagellum
            /// A row of short, beating hairs with a metachronal wave.
            case cilia
            /// Thick, tapering bundles of cilia that step like legs.
            case cirri
            /// A rigid, tapering spine or seta.
            case spine
            /// A jointed walking leg.
            case leg
            /// A jointed feeler that sweeps slowly.
            case antenna
            /// A rotifer's wheel organ: two discs of cilia that seem to spin.
            case corona
            /// Pointed toes on the foot.
            case toes
            /// Blunt, flowing extensions of an amoeba.
            case pseudopods
            /// Thin, straight rays with travelling granules.
            case filopodia
            /// A thin arm ending in a knob.
            case tentacle
            /// Many fine hairs or scales, swept back.
            case bristles
            /// A stubby, tapered leg without joints (water bears, larvae).
            case lobe
        }
        enum Side: String, Codable, Sendable {
            case left, right, both
            /// From the end of the body (at -1 or 1), along the axis.
            case axial
        }
        var kind: Kind
        /// Position along the body (-1 tail … 1 head).
        var at: Double
        /// A row or series runs from `at - span` to `at + span`.
        var span: Double = 0
        var side: Side = .both
        /// How many, per side.
        var count: Int = 1
        var length: Double
        /// Tilt from the outward normal, in degrees: positive towards the head.
        var angle: Double = 0
        /// Beats (strokes, steps) per second.
        var beat: Double = 1
        /// Amplitude of the beat, in degrees.
        var sweep: Double = 20
        /// Stroke width in points at standard size.
        var width: Double = 0.7
        /// Segments of a leg or antenna.
        var joints: Int = 3
        /// Hooked claws at the tip of a leg or lobe.
        var claws: Int = 0
        var label: String? = nil
    }

    struct Organelle: Codable, Sendable, Equatable {
        enum Kind: String, Codable, Sendable {
            case nucleus
            /// A ciliate's large, sausage-shaped macronucleus.
            case macronucleus
            /// A macronucleus like a string of beads (Stentor, Spirostomum).
            case beadedMacronucleus
            case contractileVacuole
            /// Food vacuoles; extra ones appear as the organism eats.
            case foodVacuoles
            /// Green chloroplast discs.
            case chloroplasts
            /// A long chloroplast band along the body.
            case ribbonChloroplast
            /// Pale, starch-making centres of the chloroplasts.
            case pyrenoids
            /// A red eyespot.
            case eyespot
            case mitochondria
            /// Small granules, often streaming around the cell.
            case granules
            /// A clear vacuole with dancing crystals (Closterium).
            case crystals
            /// The gut of an animal, along the body.
            case gut
            /// Grinding jaws that chew (a rotifer's mastax).
            case mastax
            /// A pair of dark eyes.
            case eyes
            case eggs
            /// Coloured oil droplets.
            case oil
            /// Daughter colonies inside a colony (Volvox).
            case colonies
            /// Bubbly cells packed into the body cavity (fat and storage cells).
            case storageCells
        }
        var kind: Kind
        /// Position along the body (-1 tail … 1 head).
        var at: Double = 0
        /// Position across the body (-1 … 1 of the local half-width).
        var offset: Double = 0
        /// Radius (or half-width) in units of the half-length.
        var size: Double = 0.15
        var count: Int = 1
        /// Several are spread from `at - span` to `at + span`.
        var span: Double = 0
        var color: RGB? = nil
        /// Streaming around the cell (cyclosis), in laps per 10 seconds.
        var drift: Double = 0
        var label: String? = nil
    }

    struct Motion: Codable, Sendable, Equatable {
        /// Side-to-side wave along the body, as a fraction of the half-length.
        var undulation: Double = 0
        /// Wavelengths along the body.
        var waves: Double = 1
        /// Waves (or squeezes, or wobbles) per second.
        var frequency: Double = 1
        /// Euglenoid squeezing: a bulge running along the body (fraction of width).
        var metaboly: Double = 0
        /// Periodic shortening (Stentor, Spirostomum, bdelloid rotifers), 0…1.
        var contraction: Double = 0
        /// Seconds between contractions.
        var contractionPeriod: Double = 8
        /// Rocking of the whole body, in degrees (rolling cells).
        var rocking: Double = 0
        /// Bulges running from head to tail as the animal crawls: the fluid-filled
        /// body keeps its volume, so it fattens where it bunches up (fraction of width).
        var peristalsis: Double = 0
    }
}

// MARK: - Decoding with defaults

// The data file only states what differs from the defaults, so every field
// with a default may be left out.

nonisolated extension KeyedDecodingContainer {
    fileprivate func value<T: Decodable>(_ key: Key, default value: T) throws -> T {
        try decodeIfPresent(T.self, forKey: key) ?? value
    }
}

nonisolated extension Anatomy {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        profile = try c.decode([Double].self, forKey: .profile)
        ends = try c.decodeIfPresent([Double].self, forKey: .ends)
        bend = try c.value(.bend, default: 0)
        segments = try c.value(.segments, default: 0)
        segmentDepth = try c.value(.segmentDepth, default: 0.12)
        tint = try c.decode(RGB.self, forKey: .tint)
        accent = try c.decodeIfPresent(RGB.self, forKey: .accent)
        fillOpacity = try c.value(.fillOpacity, default: 0.6)
        cuticle = try c.value(.cuticle, default: 0)
        outlineWeight = try c.value(.outlineWeight, default: 1)
        texture = try c.decodeIfPresent(Texture.self, forKey: .texture)
        appendages = try c.value(.appendages, default: [])
        organelles = try c.value(.organelles, default: [])
        motion = try c.value(.motion, default: Motion())
        label = try c.decodeIfPresent(String.self, forKey: .label)
    }
}

nonisolated extension Anatomy.Texture {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        kind = try c.decode(Kind.self, forKey: .kind)
        count = try c.value(.count, default: 12)
        twist = try c.value(.twist, default: 0)
        at = try c.value(.at, default: 0)
        size = try c.value(.size, default: 1)
    }
}

nonisolated extension Anatomy.Appendage {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        kind = try c.decode(Kind.self, forKey: .kind)
        at = try c.decode(Double.self, forKey: .at)
        span = try c.value(.span, default: 0)
        side = try c.value(.side, default: .both)
        count = try c.value(.count, default: 1)
        length = try c.decode(Double.self, forKey: .length)
        angle = try c.value(.angle, default: 0)
        beat = try c.value(.beat, default: 1)
        sweep = try c.value(.sweep, default: 20)
        width = try c.value(.width, default: 0.7)
        joints = try c.value(.joints, default: 3)
        claws = try c.value(.claws, default: 0)
        label = try c.decodeIfPresent(String.self, forKey: .label)
    }
}

nonisolated extension Anatomy.Organelle {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        kind = try c.decode(Kind.self, forKey: .kind)
        at = try c.value(.at, default: 0)
        offset = try c.value(.offset, default: 0)
        size = try c.value(.size, default: 0.15)
        count = try c.value(.count, default: 1)
        span = try c.value(.span, default: 0)
        color = try c.decodeIfPresent(RGB.self, forKey: .color)
        drift = try c.value(.drift, default: 0)
        label = try c.decodeIfPresent(String.self, forKey: .label)
    }
}

nonisolated extension Anatomy.Motion {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        undulation = try c.value(.undulation, default: 0)
        waves = try c.value(.waves, default: 1)
        frequency = try c.value(.frequency, default: 1)
        metaboly = try c.value(.metaboly, default: 0)
        contraction = try c.value(.contraction, default: 0)
        contractionPeriod = try c.value(.contractionPeriod, default: 8)
        rocking = try c.value(.rocking, default: 0)
        peristalsis = try c.value(.peristalsis, default: 0)
    }
}

// MARK: - Geometry

/// The body at one moment: spine, normals and widths, in body units (the
/// half-length of the relaxed body is 1).
nonisolated struct BodyFrame {
    static let samples = 48
    let spine: [CGPoint]
    let normals: [CGVector]
    let widths: [CGFloat]
    /// How far the body is contracted (0…1).
    let contraction: CGFloat

    init(_ anatomy: Anatomy, time: Double, phase: Double) {
        let n = Self.samples
        let motion = anatomy.motion
        // Periodic contraction: quick to shorten, slow to stretch out again.
        var c = 0.0
        if motion.contraction > 0 {
            let cycle = (time / motion.contractionPeriod + phase / (2 * .pi)).truncatingRemainder(dividingBy: 1)
            c = motion.contraction * (cycle < 0.08 ? cycle / 0.08 : max(0, 1 - (cycle - 0.08) / 0.5))
        }
        contraction = CGFloat(c)
        let length = 1 - c
        let omega = 2 * .pi * motion.frequency
        let rTail = anatomy.endRadius(head: false), rHead = anatomy.endRadius(head: true)
        var spine: [CGPoint] = [], widths: [CGFloat] = []
        for k in 0...n {
            let u = -1 + 2 * Double(k) / Double(n)
            var y = anatomy.bend * (1 - u * u) * 0.5
            if motion.undulation > 0 {
                // The wave runs from head to tail and grows towards the tail.
                let envelope = 0.35 + 0.65 * (1 - u) / 2
                y += motion.undulation * envelope * sin(.pi * motion.waves * u + omega * time + phase)
            }
            spine.append(CGPoint(x: u * length, y: y))
            var w = Self.interpolate(anatomy.profile, at: u)
            // Round each end off within the body (a profile of 1s is a sphere).
            if u > 1 - rHead, rHead > 0.001 {
                let x = (u - (1 - rHead)) / rHead
                w *= sqrt(max(0, 1 - x * x))
            } else if u < rTail - 1, rTail > 0.001 {
                let x = (rTail - 1 - u) / rTail
                w *= sqrt(max(0, 1 - x * x))
            }
            if motion.metaboly > 0 {
                // A bulge travels from head to tail and back.
                let centre = 0.9 * sin(omega * 0.25 * time + phase)
                w *= 1 + motion.metaboly * (exp(-pow(u - centre, 2) / 0.08) - 0.3)
            }
            if motion.peristalsis > 0 {
                // Bunched-up stretches fatten, stretched ones thin, as a wave
                // runs from the head to the tail.
                w *= 1 + motion.peristalsis * sin(2 * .pi * 1.2 * u + omega * time + phase)
            }
            if anatomy.segments > 0 {
                let s = (u + 1) / 2 * Double(anatomy.segments)
                let fraction = s - s.rounded()
                w *= 1 - anatomy.segmentDepth * exp(-fraction * fraction / 0.004)
            }
            // A contracted body keeps its volume: shorter and wider.
            widths.append(CGFloat(w / max(0.4, sqrt(length))))
        }
        var normals: [CGVector] = []
        for k in 0...n {
            let a = spine[max(0, k - 1)], b = spine[min(n, k + 1)]
            let dx = b.x - a.x, dy = b.y - a.y, len = max(hypot(dx, dy), 0.0001)
            normals.append(CGVector(dx: -dy / len, dy: dx / len))
        }
        self.spine = spine
        self.normals = normals
        self.widths = widths
    }

    /// Smooth (Catmull–Rom) interpolation of evenly spaced stations, u in -1…1.
    static func interpolate(_ values: [Double], at u: Double) -> Double {
        guard values.count > 1 else { return values.first ?? 0.3 }
        let x = (min(1, max(-1, u)) + 1) / 2 * Double(values.count - 1)
        let i = min(values.count - 2, Int(x)), t = x - Double(i)
        let p0 = values[max(0, i - 1)], p1 = values[i], p2 = values[i + 1], p3 = values[min(values.count - 1, i + 2)]
        let t2 = t * t, t3 = t2 * t
        let v = 0.5 * (2 * p1 + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2 + (-p0 + 3 * p1 - 3 * p2 + p3) * t3)
        return max(0, v)
    }

    private func index(_ u: Double) -> (Int, CGFloat) {
        let x = (min(1, max(-1, u)) + 1) / 2 * Double(Self.samples)
        let i = min(Self.samples - 1, Int(x))
        return (i, CGFloat(x - Double(i)))
    }

    func centre(at u: Double) -> CGPoint {
        let (i, t) = index(u)
        return CGPoint(x: spine[i].x + (spine[i + 1].x - spine[i].x) * t, y: spine[i].y + (spine[i + 1].y - spine[i].y) * t)
    }

    /// Unit normal, pointing to the right side (+1) of the body.
    func normal(at u: Double) -> CGVector {
        let (i, t) = index(u)
        let dx = normals[i].dx + (normals[i + 1].dx - normals[i].dx) * t
        let dy = normals[i].dy + (normals[i + 1].dy - normals[i].dy) * t
        let len = max(hypot(dx, dy), 0.0001)
        return CGVector(dx: dx / len, dy: dy / len)
    }

    /// Unit tangent, pointing towards the head.
    func tangent(at u: Double) -> CGVector {
        let n = normal(at: u)
        return CGVector(dx: n.dy, dy: -n.dx)
    }

    func width(at u: Double) -> CGFloat {
        let (i, t) = index(u)
        return widths[i] + (widths[i + 1] - widths[i]) * t
    }

    /// A point in body coordinates: `u` along (-1…1), `v` across (-1…1 of the half-width).
    func point(at u: Double, across v: Double) -> CGPoint {
        let c = centre(at: u), n = normal(at: u), w = width(at: u) * CGFloat(v)
        return CGPoint(x: c.x + n.dx * w, y: c.y + n.dy * w)
    }

    /// The closed outline (the ends are already rounded off in the widths).
    var outline: CGPath {
        let n = Self.samples
        let path = CGMutablePath()
        var right: [CGPoint] = [], left: [CGPoint] = []
        for k in 0...n {
            let c = spine[k], nn = normals[k], w = widths[k]
            right.append(CGPoint(x: c.x + nn.dx * w, y: c.y + nn.dy * w))
            left.append(CGPoint(x: c.x - nn.dx * w, y: c.y - nn.dy * w))
        }
        path.addLines(between: right + left.reversed())
        path.closeSubpath()
        return path
    }

    /// The outline moved inwards by `thickness` (body units) all round: the
    /// body cavity inside a cuticle.
    func outline(inset thickness: CGFloat) -> CGPath {
        let n = Self.samples
        let reach = max(0.05, 1 - Double(thickness))
        let path = CGMutablePath()
        var right: [CGPoint] = [], left: [CGPoint] = []
        for k in 0...n {
            let u = (-1 + 2 * Double(k) / Double(n)) * reach
            let c = centre(at: u), nn = normal(at: u), w = max(0, width(at: u) - thickness)
            right.append(CGPoint(x: c.x + nn.dx * w, y: c.y + nn.dy * w))
            left.append(CGPoint(x: c.x - nn.dx * w, y: c.y - nn.dy * w))
        }
        path.addLines(between: right + left.reversed())
        path.closeSubpath()
        return path
    }

    /// The rounded end at the head or tail: its centre, its radius along and
    /// across the body, and where along the body it starts.
    func endCircle(head: Bool, anatomy: Anatomy) -> (centre: CGPoint, along: CGFloat, across: CGFloat, u: Double) {
        let r = anatomy.endRadius(head: head)
        let u = head ? 1 - r : r - 1
        // Along the (possibly contracted) spine.
        let length = (spine[Self.samples].x - spine[0].x) / 2
        return (centre(at: u), CGFloat(r) * length, width(at: u), u)
    }
}

extension Anatomy {
    /// Length (along the body) of the rounded end at the head or tail: the
    /// circle that fits the profile there – where the width at distance R from
    /// the end is R – flattened by the end's bluntness.
    nonisolated func endRadius(head: Bool) -> Double {
        let blunt = min(1, max(0, head ? (ends?.last ?? 1) : (ends?.first ?? 1)))
        var low = 0.0, high = 1.0
        for _ in 0..<18 {
            let mid = (low + high) / 2
            if BodyFrame.interpolate(profile, at: head ? 1 - mid : mid - 1) > mid { low = mid } else { high = mid }
        }
        return low * blunt
    }

    /// The cuticle's thickness in body units (0 without a cuticle).
    nonisolated var cuticleThickness: CGFloat {
        CGFloat(cuticle * (profile.max() ?? 0.3))
    }

    /// How far the drawing reaches beyond the centre, in body units, for page layout.
    nonisolated var reach: (along: Double, across: Double) {
        let frame = BodyFrame(self, time: 0, phase: 0)
        let box = frame.outline.boundingBoxOfPath
        var along = max(abs(box.minX), abs(box.maxX)), across = max(abs(box.minY), abs(box.maxY))
        for appendage in appendages {
            let extra = appendage.kind == .corona ? appendage.length * 0.6 : appendage.length
            if appendage.side == .axial {
                along = max(along, 1 + extra)
            } else {
                across = max(across, Double(frame.width(at: appendage.at)) + extra)
                along = max(along, abs(appendage.at) + extra * 0.6)
            }
        }
        return (along, across)
    }
}
