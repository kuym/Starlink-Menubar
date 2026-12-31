import SceneKit
import simd

/// What a click in the dish view landed on. Worked out from the camera's own matrices (which include the lens
/// shift), with some slack round the small targets.
extension SkyScene {
    enum ClickTarget { case antenna, cardinal, obstructions }

    /// Slack round the antenna and the azimuth call-out, and the radius round a cardinal letter's centre (letters are ~14 pt), in points.
    static let clickSlack: Float = 6
    static let cardinalClickRadius: Float = 16

    /// The target under `point` (view coordinates, origin bottom left): the antenna first, then the cardinal
    /// letters and the azimuth/elevation call-out (which acts as one), then the obstruction map. Only meaningful in the dish view, where scene and world coincide.
    func clickTarget(at point: CGPoint, viewport: CGSize, camera: SCNNode) -> ClickTarget? {
        guard let lens = camera.camera, viewport.width > 0, viewport.height > 0 else { return nil }
        let size = SIMD2(Float(viewport.width), Float(viewport.height))
        let p = SIMD2(Float(point.x), Float(point.y))
        let viewProjection = simd_float4x4(lens.projectionTransform) * simd_inverse(camera.simdWorldTransform)
        func project(_ w: SIMD3<Float>) -> SIMD2<Float>? {
            let c = viewProjection * SIMD4(w, 1)
            guard c.w > 1e-4 else { return nil }
            return (SIMD2(c.x, c.y) / c.w + 1) / 2 * size
        }

        if let corners = antennaCorners {
            let projected = corners.compactMap(project)
            if projected.count == corners.count, Self.distance(p, toHullOf: projected) <= Self.clickSlack { return .antenna }
        }
        for az: Float in [0, 90, 180, 270] {
            if let c = project(onCompass(Self.cardinalPosition(azDeg: az))), simd_distance(c, p) <= Self.cardinalClickRadius { return .cardinal }
        }
        if let outline = azimuthCallout(facing: camera) {
            let projected = outline.compactMap(project)
            if projected.count == outline.count, Self.distance(p, toHullOf: projected) <= Self.clickSlack { return .cardinal }
        }
        guard let boresight = clickableDomeBoresight else { return nil }
        // Any point on the ray through the pixel gives its direction from the camera.
        let ndc = p / size * 2 - 1
        let far = simd_inverse(viewProjection) * SIMD4(ndc.x, ndc.y, 0.5, 1)
        let origin = camera.simdWorldPosition
        var dir = simd_normalize(SIMD3(far.x, far.y, far.z) / far.w - origin)
        if simd_dot(dir, camera.simdWorldFront) < 0 { dir = -dir }
        return Self.rayHitsDome(origin: origin, dir: dir, boresight: boresight) ? .obstructions : nil
    }

    /// Whether a ray enters or leaves the unit dome through the part that has dots: above the ground and within
    /// the antenna's field of view.
    static func rayHitsDome(origin: SIMD3<Float>, dir: SIMD3<Float>, boresight: SIMD3<Float>) -> Bool {
        let o = origin - SIMD3(0, groundY, 0)
        let b = simd_dot(o, dir), disc = b * b - simd_length_squared(o) + 1
        guard disc >= 0 else { return false }
        let minFacing = sin(fieldOfViewMinElevationDeg * .pi / 180)
        return [-b - disc.squareRoot(), -b + disc.squareRoot()].contains { t in
            let n = o + dir * t
            return t > 0 && n.y >= 0 && simd_dot(n, boresight) >= minFacing
        }
    }

    /// Distance from `p` to the convex hull of `points`; 0 inside.
    static func distance(_ p: SIMD2<Float>, toHullOf points: [SIMD2<Float>]) -> Float {
        func cross(_ a: SIMD2<Float>, _ b: SIMD2<Float>, _ c: SIMD2<Float>) -> Float {
            (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)
        }
        let sorted = points.sorted { ($0.x, $0.y) < ($1.x, $1.y) }
        func chain(_ pts: [SIMD2<Float>]) -> [SIMD2<Float>] {
            var h: [SIMD2<Float>] = []
            for q in pts {
                while h.count >= 2, cross(h[h.count - 2], h[h.count - 1], q) <= 0 { h.removeLast() }
                h.append(q)
            }
            return Array(h.dropLast())
        }
        let hull = chain(sorted) + chain(sorted.reversed())      // counter-clockwise
        guard hull.count >= 3 else { return points.map { simd_distance($0, p) }.min() ?? .infinity }
        var inside = true, nearest = Float.infinity
        for (i, a) in hull.enumerated() {
            let b = hull[(i + 1) % hull.count]
            if cross(a, b, p) < 0 { inside = false }
            let t = max(0, min(1, simd_dot(p - a, b - a) / max(simd_length_squared(b - a), 1e-9)))
            nearest = min(nearest, simd_distance(p, a + (b - a) * t))
        }
        return inside ? 0 : nearest
    }
}
