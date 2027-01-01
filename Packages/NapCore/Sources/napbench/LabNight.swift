import Foundation
import NapCore

/// One night from the PhysioNet "sleep-accel" dataset: watch motion, and what the lab equipment saw.
struct LabNight: Sendable {
    let id: String
    /// Motion in 30-second blocks. Block 0 starts at the first block the lab scored.
    let blocks: [MotionBlock]
    /// For each block: true asleep, false awake, nil when the lab didn't score it.
    let isAsleep: [Bool?]

    static func ids(in folder: URL) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: folder.appending(path: "labels").path)
            .filter { $0.hasSuffix("_labeled_sleep.txt") }
            .map { $0.replacing("_labeled_sleep.txt", with: "") }
            .sorted()
    }

    init?(id: String, folder: URL) throws {
        var stages: [Int: Int] = [:]
        try Self.readRows(folder.appending(path: "labels/\(id)_labeled_sleep.txt"), columns: 2) { row in
            stages[Int((row[0] / MotionBlock.length).rounded())] = Int(row[1])
        }
        // Stage -1 is unscored, 0 is awake, and everything above is a kind of sleep.
        let scored = stages.filter { $0.value >= 0 }.keys
        guard let first = scored.min(), let last = scored.max() else { return nil }

        let start = Double(first) * MotionBlock.length
        let end = Double(last + 1) * MotionBlock.length
        var samples = [[MotionSample]](repeating: [], count: last - first + 1)
        try Self.readRows(folder.appending(path: "motion/\(id)_acceleration.txt"), columns: 4) { row in
            guard row[0] >= start, row[0] < end else { return }
            let time = row[0] - start
            samples[Int(time / MotionBlock.length)].append(
                MotionSample(time: time, x: Float(row[1]), y: Float(row[2]), z: Float(row[3])))
        }
        self.id = id
        blocks = samples.enumerated().map { MotionBlock(index: $0.offset, samples: $0.element) }
        isAsleep = (first...last).map { index in stages[index].flatMap { $0 < 0 ? nil : $0 > 0 } }
    }

    /// Reads numbers separated by spaces. Files are large, so nothing is copied into strings.
    private static func readRows(_ file: URL, columns: Int, _ body: ([Double]) -> Void) throws {
        var data = try Data(contentsOf: file)
        data.append(0)
        data.withUnsafeBytes { buffer in
            guard var cursor = buffer.bindMemory(to: CChar.self).baseAddress else { return }
            var row = [Double](repeating: 0, count: columns)
            while true {
                for column in 0..<columns {
                    var end: UnsafeMutablePointer<CChar>?
                    row[column] = strtod(cursor, &end)
                    guard let end, UnsafePointer(end) != cursor else { return }
                    cursor = UnsafePointer(end)
                }
                body(row)
            }
        }
    }
}
