import Foundation

/// Made-up motion for tests and demos. It is a stand-in for a real wrist, not a model of one.
public struct SimulatedNap: Sendable {
    /// Seconds after the start when the person falls asleep. Nil means they never do.
    public var onset: TimeInterval?
    /// Times of a single brief movement during sleep.
    public var twitches: [TimeInterval]
    /// Times when no data was recorded.
    public var gaps: [Range<TimeInterval>]
    /// A watch lying on a table: sensor noise only.
    public var isOffWrist: Bool

    public init(
        onset: TimeInterval?, twitches: [TimeInterval] = [], gaps: [Range<TimeInterval>] = [], isOffWrist: Bool = false
    ) {
        self.onset = onset
        self.twitches = twitches
        self.gaps = gaps
        self.isOffWrist = isOffWrist
    }

    /// The same time always gives the same value, so overlapping reads agree.
    public func samples(from: TimeInterval, to: TimeInterval) -> [MotionSample] {
        let first = Int((from * MotionBlock.sampleRate).rounded(.up))
        let end = Int((to * MotionBlock.sampleRate).rounded(.up))
        guard first < end else { return [] }
        return (first..<end).compactMap { tick in
            let time = Double(tick) / MotionBlock.sampleRate
            guard !gaps.contains(where: { $0.contains(time) }) else { return nil }
            func noise(_ axis: Int) -> Float { (Self.random(tick * 3 + axis) - 0.5) * 0.003 }
            var x: Float = 0.05 + noise(0)
            var y: Float = 0.1 + noise(1)
            let z: Float = -0.99 + noise(2)
            if !isOffWrist {
                x += 0.008 * Float(sin(2 * .pi * 0.25 * time))
                if isMoving(at: time) {
                    x += 0.25 * Float(sin(2 * .pi * 1.3 * time))
                    y += 0.2 * Float(sin(2 * .pi * 0.9 * time + 1))
                }
            }
            return MotionSample(time: time, x: x, y: y, z: z)
        }
    }

    private func isMoving(at time: TimeInterval) -> Bool {
        if twitches.contains(where: { ($0..<($0 + 5)).contains(time) }) { return true }
        if let onset, time >= onset { return false }
        // Awake: fidgets for 6 seconds out of every 45.
        return time.truncatingRemainder(dividingBy: 45) < 6
    }

    private static func random(_ seed: Int) -> Float {
        var z = UInt64(bitPattern: Int64(seed)) &+ 0x9E37_79B9_7F4A_7C15
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return Float((z ^ (z >> 31)) >> 40) / Float(1 << 24)
    }
}
