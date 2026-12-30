import Foundation
import Vapor

enum PlanFormat: String, Codable, Sendable, Equatable { case post, video, story }
enum PlanStatus: String, Codable, Sendable, Equatable { case idea, draft, ready, published }

// Client-write DTO. Server-owned identity and revision are not writable here.
struct PlanInput: Content, Equatable {
    let title: String
    let caption: String
    let format: PlanFormat
    let status: PlanStatus
    let scheduledDay: String

    func validated() throws -> PlanInput {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedCaption = caption.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (1...120).contains(trimmedTitle.count), trimmedTitle.utf8.count <= 480 else {
            throw APIProblem.invalid("Title must contain 1–120 characters and at most 480 UTF-8 bytes.")
        }
        guard trimmedCaption.count <= 1000, trimmedCaption.utf8.count <= 4000 else {
            throw APIProblem.invalid("Caption must contain at most 1000 characters and 4000 UTF-8 bytes.")
        }
        if status == .ready || status == .published {
            guard !trimmedCaption.isEmpty else {
                throw APIProblem.invalid("Ready and published plans require a caption.")
            }
        }
        guard Self.validDay(scheduledDay) else {
            throw APIProblem.invalid("scheduledDay must be a valid YYYY-MM-DD calendar date.")
        }
        return PlanInput(title: trimmedTitle, caption: trimmedCaption, format: format,
                         status: status, scheduledDay: scheduledDay)
    }

    private static func validDay(_ day: String) -> Bool {
        let bytes = Array(day.utf8)
        guard bytes.count == 10, bytes[4] == 45, bytes[7] == 45,
              bytes.enumerated().allSatisfy({ index, byte in
                  index == 4 || index == 7 || (48...57).contains(byte)
              }),
              let year = Int(day.prefix(4)),
              let month = Int(day.dropFirst(5).prefix(2)),
              let number = Int(day.suffix(2)),
              (1...9999).contains(year), (1...12).contains(month), (1...31).contains(number)
        else { return false }

        var calendar = Calendar(identifier: .gregorian)
        guard let utc = TimeZone(secondsFromGMT: 0) else { return false }
        calendar.timeZone = utc
        let components = DateComponents(year: year, month: month, day: number)
        guard let date = calendar.date(from: components) else { return false }
        let roundTrip = calendar.dateComponents([.year, .month, .day], from: date)
        return roundTrip.year == year && roundTrip.month == month && roundTrip.day == number
    }
}

struct PlanUpdate: Content {
    let expectedRevision: Int
    let plan: PlanInput
}

struct Plan: Content, Equatable {
    let id: Int
    let revision: Int
    let plan: PlanInput
}

struct PlanQuery: Content {
    var limit: Int?
    var offset: Int?
    var status: PlanStatus?

    func validated() throws -> PageRequest {
        let limit = limit ?? 20
        let offset = offset ?? 0
        guard (1...50).contains(limit), (0...1000).contains(offset) else {
            throw APIProblem.invalid("limit must be 1–50 and offset must be 0–1000.")
        }
        return PageRequest(limit: limit, offset: offset, status: status)
    }
}

struct PageRequest: Sendable {
    let limit: Int
    let offset: Int
    let status: PlanStatus?

    fileprivate init(limit: Int, offset: Int, status: PlanStatus?) {
        self.limit = limit
        self.offset = offset
        self.status = status
    }
}

struct PlanPage: Content {
    let items: [Plan]
    let total: Int
    let offset: Int
    let limit: Int
    let nextOffset: Int?
}

struct HealthResponse: Content { let status: String }

enum APIProblem: AbortError {
    case invalid(String)
    case missing
    case staleRevision
    case capacity

    var status: HTTPResponseStatus {
        switch self {
        case .invalid: .badRequest
        case .missing: .notFound
        case .staleRevision: .conflict
        case .capacity: .serviceUnavailable
        }
    }

    var reason: String {
        switch self {
        case .invalid(let message): message
        case .missing: "Plan not found."
        case .staleRevision: "Revision no longer matches; fetch the current plan before replacing it."
        case .capacity: "The local demo store is full."
        }
    }
}
