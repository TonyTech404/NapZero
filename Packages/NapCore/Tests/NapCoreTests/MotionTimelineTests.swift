import Foundation
import Testing

@testable import NapCore

@Suite struct MotionTimelineTests {
    private let nap = SimulatedNap(onset: 300)

    @Test func overlappingSourcesAreNotCountedTwice() {
        var timeline = MotionTimeline()
        timeline.addLive(nap.samples(from: 600, to: 900))
        timeline.setRecorded(nap.samples(from: 0, to: 900), from: 0, to: 900)
        #expect(timeline.blocks(until: 900).allSatisfy { $0.sampleCount == 1500 })
    }

    @Test func liveFillsInUntilTheRecordingCatchesUp() {
        var timeline = MotionTimeline()
        timeline.setRecorded(nap.samples(from: 0, to: 420), from: 0, to: 600)
        timeline.addLive(nap.samples(from: 600, to: 720))
        #expect(timeline.blocks(until: 720)[14...19].allSatisfy { $0.sampleCount == 0 })
        timeline.setRecorded(nap.samples(from: 420, to: 720), from: 420, to: 720)
        #expect(timeline.blocks(until: 720).allSatisfy { $0.sampleCount == 1500 })
    }

    @Test func anEmptyReadNeverErasesData() {
        var timeline = MotionTimeline()
        timeline.setRecorded(nap.samples(from: 0, to: 300), from: 0, to: 300)
        timeline.setRecorded([], from: 0, to: 300)
        #expect(timeline.recordedPerMinute(until: 300) == [3000, 3000, 3000, 3000, 3000])
    }
}
