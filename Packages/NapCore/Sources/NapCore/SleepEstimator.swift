import Foundation

public enum SleepEstimate: Codable, Sendable, Equatable {
    public enum Confidence: String, Codable, Sendable { case low, medium }

    /// Seconds after the nap started.
    case asleep(since: TimeInterval, confidence: Confidence)
    case awake
    /// Too little motion data to say.
    case unknown

    public var onset: TimeInterval? {
        if case .asleep(let since, _) = self { since } else { nil }
    }
}

/// Estimates when sleep began, from motion alone.
///
/// Experimental. Lying still while awake looks much like sleep, so this can place sleep too early.
public struct SleepEstimator: Sendable {
    public struct Settings: Codable, Sendable, Equatable {
        /// How long the wrist has to stay still.
        public var stillTime: TimeInterval = 5 * 60
        /// How long people lie still before they are really asleep. Without this, the alarm came over
        /// 5 minutes early for half the people in a sleep lab. Results are in docs/RESEARCH.md.
        public var settleTime: TimeInterval = 5 * 60
        /// Restless blocks allowed inside that time.
        public var allowedMoves = 1
        /// Seconds of movement a block can have and still count as still.
        public var maxActiveSeconds = 2
        /// Degrees the wrist can turn between blocks and still count as still.
        public var maxTilt: Float = 10
        /// Share of expected samples a block needs before we trust it.
        public var minCoverage = 0.5
        public init() {}
    }

    private enum Kind { case still, moving, missing }

    public var settings: Settings
    public init(settings: Settings = Settings()) { self.settings = settings }

    /// Finds the first long stretch of stillness. Missing data always breaks a stretch.
    public func estimate(_ blocks: [MotionBlock]) -> SleepEstimate {
        let kinds = classify(blocks)
        let needed = max(1, Int((settings.stillTime / MotionBlock.length).rounded(.up)))

        for start in kinds.indices where kinds[start] == .still && start + needed <= kinds.count {
            let stretch = kinds[start..<(start + needed)]
            guard !stretch.contains(.missing),
                stretch.count(where: { $0 == .moving }) <= settings.allowedMoves
            else { continue }
            let breathing = blocks[start..<(start + needed)].reduce(Float(0)) { $0 + $1.breathing } / Float(needed)
            return .asleep(
                since: blocks[start].start + settings.settleTime, confidence: breathing >= 0.3 ? .medium : .low)
        }

        let known = kinds.count { $0 != .missing }
        return Double(known) < 0.6 * Double(max(1, kinds.count)) ? .unknown : .awake
    }

    private func classify(_ blocks: [MotionBlock]) -> [Kind] {
        var kinds: [Kind] = []
        for (index, block) in blocks.enumerated() {
            if block.coverage < settings.minCoverage {
                kinds.append(.missing)
            } else if block.activeSeconds > settings.maxActiveSeconds {
                kinds.append(.moving)
            } else if kinds.last == .still, block.tilt(from: blocks[index - 1]) > settings.maxTilt {
                // A quick turn that was too short to count as activity.
                kinds.append(.moving)
            } else {
                kinds.append(.still)
            }
        }
        return kinds
    }
}
