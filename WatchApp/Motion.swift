import CoreMotion
import NapCore

/// Motion the watch has already recorded by itself.
protocol MotionHistory: Sendable {
    func startRecording(for duration: TimeInterval) async
    func read(from: TimeInterval, to: TimeInterval, napStart: Date) async -> [MotionSample]
}

actor WatchMotionHistory: MotionHistory {
    private let recorder = CMSensorRecorder()

    nonisolated static var isAvailable: Bool { CMSensorRecorder.isAccelerometerRecordingAvailable() }
    nonisolated static var authorization: CMAuthorizationStatus { CMSensorRecorder.authorizationStatus() }

    func startRecording(for duration: TimeInterval) {
        guard Self.isAvailable else { return }
        recorder.recordAccelerometer(forDuration: duration)
    }

    func read(from: TimeInterval, to: TimeInterval, napStart: Date) -> [MotionSample] {
        guard Self.isAvailable else { return [] }
        var samples: [MotionSample] = []
        // Short windows: a developer reported crashes when reading long ranges.
        for start in stride(from: from, to: to, by: 300) {
            let end = min(start + 300, to)
            autoreleasepool {
                guard
                    let list = recorder.accelerometerData(
                        from: napStart.addingTimeInterval(start), to: napStart.addingTimeInterval(end)
                    )
                else { return }
                var iterator = NSFastEnumerationIterator(list)
                while let item = iterator.next() {
                    guard let data = item as? CMRecordedAccelerometerData else { continue }
                    let time = data.startDate.timeIntervalSince(napStart)
                    guard time >= start, time < end else { continue }
                    let a = data.acceleration
                    samples.append(MotionSample(time: time, x: Float(a.x), y: Float(a.y), z: Float(a.z)))
                }
            }
        }
        return samples
    }
}

/// Made-up motion, so the whole flow can run without falling asleep.
struct DemoMotionHistory: MotionHistory {
    static let nap = SimulatedNap(onset: 6 * 60)
    func startRecording(for duration: TimeInterval) async {}
    func read(from: TimeInterval, to: TimeInterval, napStart: Date) async -> [MotionSample] {
        Self.nap.samples(from: from, to: to)
    }
}

/// Motion arriving right now. It covers the newest minutes, which the recording returns late.
final class LiveMotion: @unchecked Sendable {
    private let manager = CMMotionManager()
    private let queue = OperationQueue()
    private let lock = NSLock()
    private var buffer: [MotionSample] = []

    func start(napStart: Date) {
        guard manager.isAccelerometerAvailable, !manager.isAccelerometerActive else { return }
        queue.maxConcurrentOperationCount = 1
        manager.accelerometerUpdateInterval = 1 / MotionBlock.sampleRate
        manager.startAccelerometerUpdates(to: queue) { [weak self] data, _ in
            guard let self, let data else { return }
            let a = data.acceleration
            // Worked out per sample, because the uptime clock pauses whenever the processor sleeps.
            let age = ProcessInfo.processInfo.systemUptime - data.timestamp
            let sample = MotionSample(
                time: Date.now.timeIntervalSince(napStart) - age, x: Float(a.x), y: Float(a.y), z: Float(a.z))
            lock.withLock { self.buffer.append(sample) }
        }
    }

    func stop() { manager.stopAccelerometerUpdates() }

    func drain() -> [MotionSample] {
        lock.withLock {
            defer { buffer.removeAll(keepingCapacity: true) }
            return buffer
        }
    }
}

/// Combines both sources for one nap and estimates sleep from them.
actor MotionPipeline {
    private let napStart: Date
    private let history: any MotionHistory
    private let live = LiveMotion()
    private var timeline = MotionTimeline()
    /// Everything before this minute has been received in full.
    private var completeMinutes = 0

    init(napStart: Date, history: any MotionHistory) {
        self.napStart = napStart
        self.history = history
    }

    func startLive() { live.start(napStart: napStart) }
    func stopLive() { live.stop() }

    func readRecording(now: Date) async -> NapLog.RecordingCheck {
        let time = now.timeIntervalSince(napStart)
        let from = Double(completeMinutes * 60)
        if time > from {
            let samples = await history.read(from: from, to: time, napStart: napStart)
            timeline.setRecorded(samples, from: from, to: time)
        }
        let perMinute = timeline.recordedPerMinute(until: time)
        while completeMinutes < perMinute.count, perMinute[completeMinutes] >= 2950 { completeMinutes += 1 }
        return NapLog.RecordingCheck(time: time, samplesPerMinute: perMinute)
    }

    func estimate(now: Date) -> SleepEstimate {
        timeline.addLive(live.drain())
        return SleepEstimator().estimate(timeline.blocks(until: now.timeIntervalSince(napStart)))
    }

    func packedMotion(until date: Date) -> PackedMotion {
        PackedMotion(timeline.allSamples(until: date.timeIntervalSince(napStart)))
    }
}
