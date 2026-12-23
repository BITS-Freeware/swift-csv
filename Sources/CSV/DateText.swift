import Foundation

/// Reads and writes `Date` fields for one `decode` or `encode` call. It keeps
/// its formatter, because making one takes far longer than using it.
final class DateText {
    private enum Form {
        case iso8601(ISO8601DateFormatter)
        case formatted(DateFormatter)
        /// Whole seconds since this date.
        case seconds(since: Date)
    }

    private let form: Form

    convenience init(_ strategy: CSVDecoder.DateStrategy) {
        switch strategy {
        case .iso8601: self.init(CSVEncoder.DateStrategy.iso8601)
        case .iso8601WithFractionalSeconds: self.init(CSVEncoder.DateStrategy.iso8601WithFractionalSeconds)
        case .formatted(let format): self.init(CSVEncoder.DateStrategy.formatted(format))
        case .unixTimestamp: self.init(CSVEncoder.DateStrategy.unixTimestamp)
        case .secondsSince1970: self.init(CSVEncoder.DateStrategy.secondsSince1970)
        }
    }

    init(_ strategy: CSVEncoder.DateStrategy) {
        switch strategy {
        case .iso8601:
            form = .iso8601(ISO8601DateFormatter())
        case .iso8601WithFractionalSeconds:
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            form = .iso8601(formatter)
        case .formatted(let format):
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.dateFormat = format
            form = .formatted(formatter)
        case .unixTimestamp:
            form = .seconds(since: Date(timeIntervalSinceReferenceDate: 0))
        case .secondsSince1970:
            form = .seconds(since: Date(timeIntervalSince1970: 0))
        }
    }

    func date(from text: String) -> Date? {
        switch form {
        case .iso8601(let formatter): return formatter.date(from: text)
        case .formatted(let formatter): return formatter.date(from: text)
        case .seconds(let start): return Int64(text).map { start.addingTimeInterval(TimeInterval($0)) }
        }
    }

    /// The text for `date`, or `nil` when the strategy can't write it.
    func text(from date: Date) -> String? {
        guard date.timeIntervalSinceReferenceDate.isFinite else { return nil }
        switch form {
        case .iso8601(let formatter): return formatter.string(from: date)
        case .formatted(let formatter): return formatter.string(from: date)
        case .seconds(let start):
            return Int64(exactly: date.timeIntervalSince(start).rounded(.towardZero)).map(String.init)
        }
    }
}
