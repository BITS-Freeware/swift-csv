import Foundation
import XCTest
@testable import CSV

/// A seeded mutation fuzzer over the vendored suite and generated inputs.
/// Nothing may trap; the streaming reader must agree with the batch reader
/// at random chunk sizes; the decoder must throw or succeed. Set
/// CSV_FUZZ_CASES and CSV_FUZZ_SEED to run a longer pass.
final class FuzzTests: XCTestCase {
    private static let inserts: [[UInt8]] = [
        [0x2C], [0x22], [0x0D], [0x0A], [0x0D, 0x0A], [0x27], [0x3B], [0x09], [0x20],
        [0xEF, 0xBB, 0xBF], [0xC3], [0x80], [0xFF], [0xED, 0xA0, 0x80], [0xF4, 0x90, 0x80, 0x80],
        [0xC0, 0xAF], [0xCC, 0x81], [0xD9, 0xA3], [0xF0, 0x9F, 0x98, 0x80],
        Array("99999999999999999999999999".utf8), Array("1e99999".utf8), Array("-0".utf8),
        Array(String(repeating: "\"", count: 40).utf8), Array(String(repeating: ",", count: 40).utf8),
    ]

    private struct Probe: Decodable {
        let a: Int8?, b: Decimal?, c: Date?, d: Bool?, e: UInt16?
    }

    private func corpus() throws -> [[UInt8]] {
        var seeds = try SpectrumHarness.loadAll().map { Array($0.csvData) }
        seeds.append(Array("a,b,c,d,e\r\n1,2.5,2026-12-02T17:30:00Z,true,7\r\n".utf8))
        seeds.append(Array("\u{FEFF}x;\"y\"\"z\"\r\n\"multi\nline\";\u{E9}\u{301}\r".utf8))
        return seeds
    }

    private func mutate(_ input: [UInt8], _ rng: inout SplitMix64) -> [UInt8] {
        var b = input
        for _ in 0..<(1 + rng.below(4)) {
            switch rng.below(6) {
            case 0 where !b.isEmpty:
                b[rng.below(b.count)] ^= UInt8(1) << UInt8(rng.below(8))
            case 1:
                b.insert(contentsOf: rng.pick(Self.inserts), at: rng.below(b.count + 1))
            case 2 where !b.isEmpty:
                b.removeSubrange(rng.below(b.count)...)
            case 3 where !b.isEmpty:
                let lo = rng.below(b.count), hi = min(b.count, lo + 1 + rng.below(16))
                b.insert(contentsOf: b[lo..<hi], at: rng.below(b.count + 1))
            case 4 where !b.isEmpty:
                b.remove(at: rng.below(b.count))
            default:
                b.insert(contentsOf: Array(Drive.randomField(&rng).utf8), at: rng.below(b.count + 1))
            }
        }
        return b
    }

    func testMutatedInputsNeverTrapAndReadersAgree() throws {
        let env = ProcessInfo.processInfo.environment
        let cases = env["CSV_FUZZ_CASES"].flatMap(Int.init) ?? 300
        var rng = SplitMix64(seed: env["CSV_FUZZ_SEED"].flatMap(UInt64.init) ?? 0xC5F_0005)
        let seeds = try corpus()
        for n in 0..<cases {
            let bytes = mutate(rng.pick(seeds), &rng)
            let dialect = rng.chance(50) ? Dialect() : Drive.randomDialect(&rng)
            var chunkRng = SplitMix64(seed: UInt64(n))
            if let m = Drive.mismatch(bytes, dialect, sizes: { _ in 1 + chunkRng.below(9) }) {
                XCTFail("case \(n) \(bytes): \(m)")
            }
            _ = try? CSV.parseTable(Data(bytes), dialect: dialect)
            _ = try? CSVDecoder(dialect: dialect).decode(Probe.self, from: Data("a,b,c,d,e\r\n".utf8) + Data(bytes))
            var limited = dialect
            limited.maxRowLength = 1 + rng.below(32)
            _ = Drive.stream(bytes, limited) { _ in 1 + rng.below(5) }
        }
    }
}
