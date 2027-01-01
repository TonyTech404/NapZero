import Foundation
import Testing

@testable import NapCore

private func estimate(_ nap: SimulatedNap, minutes: Double) -> SleepEstimate {
    var timeline = MotionTimeline()
    timeline.setRecorded(nap.samples(from: 0, to: minutes * 60), from: 0, to: minutes * 60)
    return SleepEstimator().estimate(timeline.blocks(until: minutes * 60))
}

private func isClose(_ estimate: SleepEstimate, to onset: TimeInterval, within seconds: TimeInterval = 60) -> Bool {
    estimate.onset.map { abs($0 - onset) <= seconds } ?? false
}

@Suite struct SleepEstimatorTests {
    @Test func findsOnset() {
        let result = estimate(SimulatedNap(onset: 12 * 60), minutes: 20)
        #expect(isClose(result, to: 12 * 60))
        guard case .asleep(_, .medium) = result else {
            Issue.record("expected steady breathing, got \(result)")
            return
        }
    }

    @Test func asleepAlmostAtOnce() {
        #expect(isClose(estimate(SimulatedNap(onset: 20), minutes: 10), to: 20))
    }

    @Test func fidgetingIsAwake() {
        #expect(estimate(SimulatedNap(onset: nil), minutes: 45) == .awake)
    }

    @Test func notStillForLongEnoughYet() {
        #expect(estimate(SimulatedNap(onset: 12 * 60), minutes: 15) == .awake)
    }

    @Test func oneTwitchDoesNotResetTheClock() {
        #expect(isClose(estimate(SimulatedNap(onset: 600, twitches: [720]), minutes: 20), to: 600))
    }

    @Test func wakingEarlyOnMovesOnsetLater() {
        let nap = SimulatedNap(onset: 300, twitches: [390, 420, 450, 480, 510])
        #expect(isClose(estimate(nap, minutes: 20), to: 510))
    }

    @Test func quickTurnCountsAsMovement() {
        func block(_ index: Int, _ x: Float, _ z: Float) -> MotionBlock {
            MotionBlock(
                index: index,
                samples: (0..<1500).map {
                    MotionSample(time: Double(index) * 30 + Double($0) / 50, x: x, y: 0, z: z)
                })
        }
        let turning = (0..<12).map { $0.isMultiple(of: 2) ? block($0, 0, -1) : block($0, 1, 0) }
        #expect(SleepEstimator().estimate(turning) == .awake)
        #expect(SleepEstimator().estimate((0..<12).map { block($0, 0, -1) }).onset == 0)
    }

    @Test func noDataIsUnknown() {
        #expect(SleepEstimator().estimate([]) == .unknown)
        #expect(estimate(SimulatedNap(onset: 60, gaps: [0..<3600]), minutes: 30) == .unknown)
    }

    @Test func gapIsNeverCountedAsStillness() {
        // Two still stretches of 4 minutes either side of a gap are not 5 minutes of stillness.
        let nap = SimulatedNap(onset: 0, gaps: [240..<360])
        #expect(estimate(nap, minutes: 10).onset == nil)
    }

    /// Known weakness, written down so nobody mistakes it for a feature.
    @Test func watchOnATableLooksLikeSleepButWithLowConfidence() {
        guard case .asleep(_, .low) = estimate(SimulatedNap(onset: nil, isOffWrist: true), minutes: 10) else {
            Issue.record("behaviour changed: update docs/ARCHITECTURE.md")
            return
        }
    }
}
