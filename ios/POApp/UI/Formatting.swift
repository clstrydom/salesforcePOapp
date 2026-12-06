import SwiftUI

enum Fmt {
    static func money(_ value: Decimal?) -> String {
        (value ?? 0).formatted(.currency(code: Locale.current.currency?.identifier ?? "USD"))
    }

    static func number(_ value: Decimal?) -> String {
        (value ?? 0).formatted(.number.precision(.fractionLength(0...2)))
    }

    private static let dayIn: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    /// Salesforce Date ("2026-12-26") for display.
    static func day(_ value: String?) -> String? {
        guard let value, let date = dayIn.date(from: value) else { return value }
        return date.formatted(.dateTime.day().month(.abbreviated).year().locale(.current))
    }

    /// Date picker value to a Salesforce Date string (local calendar day).
    static func apiDay(_ date: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// Salesforce Datetime ("2026-12-06T02:24:33.000Z") for display.
    static func dateTime(_ value: String?) -> String? {
        guard let value else { return nil }
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        guard let date = iso.date(from: value) else { return value }
        return date.formatted(date: .abbreviated, time: .shortened)
    }
}

/// Coloured capsule for a PO status.
struct StatusBadge: View {
    let status: String

    var body: some View {
        Text(status)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(color.opacity(0.15)))
            .foregroundStyle(color)
    }

    private var color: Color {
        switch POStatus(rawValue: status) {
        case .draft: .gray
        case .submitted: .orange
        case .approved: .green
        case .rejected: .red
        case .ordered: .blue
        case .partiallyReceived: .teal
        case .received: .indigo
        case .cancelled: .secondary
        case nil: .gray
        }
    }
}
