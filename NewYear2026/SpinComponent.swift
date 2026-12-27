//
//  SpinComponent.swift
//  NewYear2026
//
//  Created by Hauke Bartsch on 27/12/2026.
//

import RealityKit

/// A component that spins the entity around a given axis.
struct SpinComponent: Component {
    let spinAxis: SIMD3<Float> = [0, 1, 0]
}
