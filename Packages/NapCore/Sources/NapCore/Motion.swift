import Foundation

/// One accelerometer reading, in g. `time` is seconds since the nap started.
public struct MotionSample: Sendable, Equatable {
    public var time: TimeInterval
    public var x, y, z: Float

    public init(time: TimeInterval, x: Float, y: Float, z: Float) {
        self.time = time
        self.x = x
        self.y = y
        self.z = z
    }
}

/// What 30 seconds of motion looked like.
public struct MotionBlock: Codable, Sendable, Equatable {
    public static let length: TimeInterval = 30
    public static let sampleRate = 50.0

    public var index: Int
    public var sampleCount: Int
    /// Seconds in which the wrist clearly moved.
    public var activeSeconds: Int
    /// Average direction of gravity, used to spot a change of position.
    public var gravity: [Float]
    /// 0 to 1. High when there is a steady rhythm at breathing speed.
    public var breathing: Float

    public var start: TimeInterval { Double(index) * Self.length }
    public var coverage: Double { Double(sampleCount) / (Self.length * Self.sampleRate) }

    public init(index: Int, samples: [MotionSample], movementThreshold: Float = 0.02) {
        self.index = index
        sampleCount = samples.count
        guard !samples.isEmpty else {
            activeSeconds = 0
            gravity = [0, 0, 0]
            breathing = 0
            return
        }
        let count = Float(samples.count)
        gravity = [
            samples.reduce(0) { $0 + $1.x } / count,
            samples.reduce(0) { $0 + $1.y } / count,
            samples.reduce(0) { $0 + $1.z } / count,
        ]
        let bySecond = Dictionary(grouping: samples) { Int($0.time.rounded(.down)) }
        activeSeconds = bySecond.values.count { second in
            second.count >= 5 && Self.spread(second) > movementThreshold
        }
        breathing = Self.rhythm(samples, start: Double(index) * Self.length)
    }

    /// Angle in degrees between this block's wrist position and another's.
    public func tilt(from other: MotionBlock) -> Float {
        let dot = zip(gravity, other.gravity).reduce(Float(0)) { $0 + $1.0 * $1.1 }
        let size = { (v: [Float]) in v.reduce(Float(0)) { $0 + $1 * $1 }.squareRoot() }
        let product = size(gravity) * size(other.gravity)
        guard product > 0 else { return 0 }
        return acos(min(1, max(-1, dot / product))) * 180 / .pi
    }

    private static func spread(_ samples: [MotionSample]) -> Float {
        let count = Float(samples.count)
        return [\MotionSample.x, \.y, \.z].reduce(Float(0)) { total, axis in
            let mean = samples.reduce(0) { $0 + $1[keyPath: axis] } / count
            return total + samples.reduce(0) { $0 + ($1[keyPath: axis] - mean) * ($1[keyPath: axis] - mean) } / count
        }.squareRoot()
    }

    /// Strongest repeat at 2 to 8 seconds, on the axis that moves most.
    private static func rhythm(_ samples: [MotionSample], start: TimeInterval) -> Float {
        let rate = 5.0
        let size = Int(length * rate)
        var best: (variance: Float, values: [Float]) = (0, [])
        for axis in [\MotionSample.x, \.y, \.z] {
            var sums = [Float](repeating: 0, count: size)
            var counts = [Float](repeating: 0, count: size)
            for sample in samples {
                let slot = Int((sample.time - start) * rate)
                guard sums.indices.contains(slot) else { continue }
                sums[slot] += sample[keyPath: axis]
                counts[slot] += 1
            }
            guard !counts.contains(0) else { return 0 }
            let raw = zip(sums, counts).map { $0 / $1 }
            // Remove slow drift with a moving average longer than one breath.
            let half = 20
            let values = raw.indices.map { i -> Float in
                let window = raw[max(0, i - half)...min(size - 1, i + half)]
                return raw[i] - window.reduce(0, +) / Float(window.count)
            }
            let variance = values.reduce(0) { $0 + $1 * $1 }
            if variance > best.variance { best = (variance, values) }
        }
        guard best.variance > 0 else { return 0 }
        let values = best.values
        var strongest: Float = 0
        for lag in 10...40 {
            var product: Float = 0
            var left: Float = 0
            var right: Float = 0
            for i in 0..<(size - lag) {
                product += values[i] * values[i + lag]
                left += values[i] * values[i]
                right += values[i + lag] * values[i + lag]
            }
            let scale = (left * right).squareRoot()
            if scale > 0 { strongest = max(strongest, product / scale) }
        }
        return min(1, strongest)
    }
}

/// Collects motion for one nap from the watch's own recording and from live sensors.
public struct MotionTimeline: Sendable {
    private var recorded: [Int: [MotionSample]] = [:]
    private var live: [Int: [MotionSample]] = [:]
    private var cache: [Int: MotionBlock] = [:]

    public init() {}

    /// Replaces the recording for whole blocks between two times.
    public mutating func setRecorded(_ samples: [MotionSample], from: TimeInterval, to: TimeInterval) {
        let first = Int(from / MotionBlock.length)
        let end = Int((to / MotionBlock.length).rounded(.up))
        guard first < end else { return }
        let grouped = Self.byBlock(samples)
        for index in first..<end {
            // A later read should never lose data an earlier read returned.
            let new = grouped[index] ?? []
            if new.count >= recorded[index, default: []].count { recorded[index] = new }
        }
    }

    public mutating func addLive(_ samples: [MotionSample]) {
        for (index, new) in Self.byBlock(samples) { live[index, default: []].append(contentsOf: new) }
    }

    /// The better of the two sources for each block. They are never mixed, so nothing is counted twice.
    public func samples(in index: Int) -> [MotionSample] {
        let a = recorded[index] ?? []
        let b = live[index] ?? []
        return a.count >= b.count ? a : b
    }

    /// Summaries of every block that has finished by `time`.
    public mutating func blocks(until time: TimeInterval) -> [MotionBlock] {
        let count = max(0, Int(time / MotionBlock.length))
        return (0..<count).map { index in
            let samples = samples(in: index)
            if let known = cache[index], known.sampleCount == samples.count { return known }
            let block = MotionBlock(index: index, samples: samples)
            cache[index] = block
            return block
        }
    }

    /// Samples the watch's own recording returned for each minute.
    public func recordedPerMinute(until time: TimeInterval) -> [Int] {
        (0..<max(0, Int(time / 60))).map { minute in
            (recorded[minute * 2]?.count ?? 0) + (recorded[minute * 2 + 1]?.count ?? 0)
        }
    }

    public func allSamples(until time: TimeInterval) -> [MotionSample] {
        (0..<max(0, Int((time / MotionBlock.length).rounded(.up)))).flatMap { samples(in: $0) }
    }

    private static func byBlock(_ samples: [MotionSample]) -> [Int: [MotionSample]] {
        Dictionary(grouping: samples.filter { $0.time >= 0 }) { Int($0.time / MotionBlock.length) }
    }
}
