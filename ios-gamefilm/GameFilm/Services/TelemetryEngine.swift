import Foundation

/// Pure math that turns tracked foot positions into speed, route depth and break timing.
nonisolated enum TelemetryEngine {
    static let yardsPerSecondToMph: Double = 3600.0 / 1760.0

    struct Geometry: Sendable {
        var yardsAcross: Double
        var aspect: Double
        var downfieldSign: Double

        func yards(from a: TelemetrySample, to b: TelemetrySample) -> (dx: Double, dy: Double) {
            let dx = (b.x - a.x) * yardsAcross
            let dy = (b.y - a.y) * yardsAcross * aspect
            return (dx, dy)
        }

        func distance(_ a: TelemetrySample, _ b: TelemetrySample) -> Double {
            let d = yards(from: a, to: b)
            return (d.dx * d.dx + d.dy * d.dy).squareRoot()
        }

        func downfield(from a: TelemetrySample, to b: TelemetrySample) -> Double {
            yards(from: a, to: b).dx * downfieldSign
        }
    }

    /// Smoothed speed (mph) at every sample using a centered time window.
    static func speeds(_ samples: [TelemetrySample], geometry: Geometry, window: Double = 0.18) -> [Double] {
        guard samples.count > 1 else { return samples.map { _ in 0 } }
        var result: [Double] = []
        result.reserveCapacity(samples.count)
        var lo = 0
        var hi = 0
        for i in samples.indices {
            let t = samples[i].t
            while lo < i && samples[lo].t < t - window { lo += 1 }
            if hi < i { hi = i }
            while hi + 1 < samples.count && samples[hi + 1].t <= t + window { hi += 1 }
            let dt = samples[hi].t - samples[lo].t
            if dt <= 0.02 {
                result.append(result.last ?? 0)
                continue
            }
            var path = 0.0
            if hi > lo {
                for k in lo..<hi { path += geometry.distance(samples[k], samples[k + 1]) }
            }
            result.append(min(path / dt * yardsPerSecondToMph, 26))
        }
        return result
    }

    /// Instant speed estimate for the live HUD from the last ~0.3s of samples.
    static func liveSpeed(_ samples: [TelemetrySample], geometry: Geometry) -> Double {
        guard let last = samples.last else { return 0 }
        let recent = samples.filter { $0.t >= last.t - 0.3 }
        guard recent.count > 2, let first = recent.first else { return 0 }
        let dt = last.t - first.t
        guard dt > 0.08 else { return 0 }
        var path = 0.0
        for k in 0..<(recent.count - 1) { path += geometry.distance(recent[k], recent[k + 1]) }
        return min(path / dt * yardsPerSecondToMph, 26)
    }

    static func depth(_ samples: [TelemetrySample], geometry: Geometry) -> Double {
        guard let first = samples.first, let last = samples.last else { return 0 }
        return max(0, geometry.downfield(from: first, to: last))
    }

    private static func heading(_ a: TelemetrySample, _ b: TelemetrySample, geometry: Geometry) -> Double {
        let d = geometry.yards(from: a, to: b)
        return atan2(d.dy, d.dx)
    }

    static func analyze(
        samples: [TelemetrySample],
        geometry: Geometry,
        position: PlayerPosition
    ) -> (PlayMetrics, [Insight]) {
        guard samples.count > 4, let first = samples.first else {
            return (.empty, [Insight(kind: .info, text: "No player movement tracked in this clip", time: 0)])
        }
        let spd = speeds(samples, geometry: geometry)
        var topIndex = 0
        for i in spd.indices where spd[i] > spd[topIndex] { topIndex = i }
        let topSpeed = spd[topIndex]

        var distance = 0.0
        for k in 0..<(samples.count - 1) { distance += geometry.distance(samples[k], samples[k + 1]) }

        // Break detection: biggest heading change across a 0.3s lookback / lookahead while moving.
        var breakIndex: Int?
        var bestTurn = 0.0
        let span = 0.3
        var lo = 0
        var hi = 0
        for i in samples.indices {
            let t = samples[i].t
            while lo < i && samples[lo].t < t - span { lo += 1 }
            if hi < i { hi = i }
            while hi + 1 < samples.count && samples[hi + 1].t <= t + span { hi += 1 }
            guard lo < i, hi > i, spd[i] > 4 else { continue }
            guard geometry.distance(samples[lo], samples[i]) > 0.8,
                  geometry.distance(samples[i], samples[hi]) > 0.8 else { continue }
            let h1 = heading(samples[lo], samples[i], geometry: geometry)
            let h2 = heading(samples[i], samples[hi], geometry: geometry)
            var turn = abs(h2 - h1)
            if turn > .pi { turn = 2 * .pi - turn }
            if turn > bestTurn {
                bestTurn = turn
                breakIndex = i
            }
        }
        if bestTurn < 0.6 { breakIndex = nil }

        var breakDuration: Double?
        var depth: Double
        if let b = breakIndex {
            depth = max(0, geometry.downfield(from: first, to: samples[b]))
            let bt = samples[b].t
            let before = samples.indices.filter { samples[$0].t >= bt - 0.8 && $0 <= b }
            let peakBefore = before.map { spd[$0] }.max() ?? spd[b]
            let threshold = peakBefore * 0.88
            var start = b
            while start > 0 && spd[start] < threshold && samples[start].t > bt - 0.8 { start -= 1 }
            var end = b
            while end < samples.count - 1 && spd[end] < threshold && samples[end].t < bt + 0.9 { end += 1 }
            breakDuration = min(max(samples[end].t - samples[start].t, 0.12), 1.2)
        } else {
            depth = samples.map { geometry.downfield(from: first, to: $0) }.max() ?? 0
            depth = max(0, depth)
        }

        let standards: [Double] = [5, 6, 8, 10, 12, 15, 18, 20, 25, 30]
        let nearest = standards.min { abs($0 - depth) < abs($1 - depth) } ?? depth
        let drift = abs(depth - nearest)

        let speedScore = min(topSpeed / position.eliteSpeed, 1) * 100
        let breakScore: Double
        if let bd = breakDuration {
            breakScore = max(0, min(1, (0.7 - bd) / 0.5)) * 100
        } else {
            breakScore = 70
        }
        let depthScore = max(0, 1 - drift / 2) * 100
        let raw = speedScore * 0.45 + breakScore * 0.35 + depthScore * 0.2
        let score = Int(min(99, max(35, raw)).rounded())

        let headline = headlineFor(topSpeed: topSpeed, position: position, breakDuration: breakDuration, drift: drift)

        var insights: [Insight] = []
        if let b = breakIndex {
            let t = samples[b].t
            if drift <= 0.5 {
                insights.append(Insight(kind: .target, text: String(format: "Cut at %.1f yds, on target · %.2fs", depth, t), time: t))
            } else {
                insights.append(Insight(kind: .drift, text: String(format: "Cut at %.1f yds, drifted %.1f yds off %.0f", depth, drift, nearest), time: t))
            }
            if let bd = breakDuration {
                let grade = bd < 0.3 ? "elite" : (bd < 0.45 ? "solid" : "slow exit")
                insights.append(Insight(kind: .breakCut, text: String(format: "Break took %.2fs · %@", bd, grade), time: t))
            }
        } else {
            insights.append(Insight(kind: .info, text: String(format: "Straight-line run · %.1f yds downfield", depth), time: samples[samples.count / 2].t))
        }
        insights.append(Insight(kind: .speed, text: String(format: "Top speed %.1f mph at %.1fs", topSpeed, samples[topIndex].t), time: samples[topIndex].t))

        let metrics = PlayMetrics(
            topSpeedMph: topSpeed,
            topSpeedTime: samples[topIndex].t,
            routeDepthYds: depth,
            breakTime: breakIndex.map { samples[$0].t },
            breakDuration: breakDuration,
            breakX: breakIndex.map { samples[$0].x },
            breakY: breakIndex.map { samples[$0].y },
            drift: drift,
            distanceYds: distance,
            score: score,
            headline: headline
        )
        return (metrics, insights.sorted { $0.time < $1.time })
    }

    private static func headlineFor(topSpeed: Double, position: PlayerPosition, breakDuration: Double?, drift: Double) -> String {
        let fast = topSpeed >= position.eliteSpeed * 0.85
        guard let bd = breakDuration else {
            return fast ? "Explosive straight-line burst" : "Build more top-end speed"
        }
        let sharp = drift <= 0.5
        let quick = bd < 0.4
        switch (sharp, quick, fast) {
        case (true, true, true): return "Sharp route, explosive exit"
        case (true, true, false): return "Sharp cut, build top speed"
        case (true, false, _): return "Sharp route, slow exit"
        case (false, true, _): return "Quick break, clean up depth"
        case (false, false, _): return "Drifting route, rounded break"
        }
    }

    static func sampleAt(time: Double, in samples: [TelemetrySample]) -> TelemetrySample? {
        guard let first = samples.first else { return nil }
        if time <= first.t { return first }
        var lo = 0
        var hi = samples.count - 1
        while lo < hi {
            let mid = (lo + hi + 1) / 2
            if samples[mid].t <= time { lo = mid } else { hi = mid - 1 }
        }
        guard lo + 1 < samples.count else { return samples[lo] }
        let a = samples[lo]
        let b = samples[lo + 1]
        let f = (time - a.t) / max(b.t - a.t, 0.0001)
        return TelemetrySample(t: time, x: a.x + (b.x - a.x) * f, y: a.y + (b.y - a.y) * f)
    }

    static func speedAt(time: Double, samples: [TelemetrySample], speeds: [Double]) -> Double {
        guard !samples.isEmpty, samples.count == speeds.count else { return 0 }
        var lo = 0
        var hi = samples.count - 1
        while lo < hi {
            let mid = (lo + hi + 1) / 2
            if samples[mid].t <= time { lo = mid } else { hi = mid - 1 }
        }
        return speeds[lo]
    }

    /// Synthetic route used for sample plays so the app has something to explore on first launch.
    static func syntheticRoute(depth: Double, breakAngle: Double, topSpeed: Double, yardsAcross: Double, aspect: Double, seed: Double) -> [TelemetrySample] {
        var samples: [TelemetrySample] = []
        let dt = 1.0 / 30.0
        var x = 0.12
        var y = 0.62
        var t = 0.0
        var traveled = 0.0
        var heading = 0.0
        let yps = topSpeed / yardsPerSecondToMph
        while t < 6.8 {
            let accel = min(1, t / 1.6)
            var speed = yps * (0.35 + 0.65 * accel)
            if traveled >= depth && traveled < depth + 1.6 {
                speed *= 0.62
                heading = breakAngle
            }
            let stepYds = speed * dt
            traveled += stepYds
            x += cos(heading) * stepYds / yardsAcross
            y += sin(heading) * stepYds / (yardsAcross * aspect)
            let wobble = sin(t * 9 + seed) * 0.0012
            samples.append(TelemetrySample(t: t, x: x, y: y + wobble))
            t += dt
            if x > 0.95 || y < 0.05 || y > 0.95 { break }
        }
        return samples
    }
}
