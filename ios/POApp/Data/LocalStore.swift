import Foundation
import SalesforceSDKCore

/// Small per-user JSON file store in Application Support, used for the
/// offline cache (reference data, PO lists and details) and the outbox of
/// POs raised while offline. Files are written atomically and protected
/// with iOS data protection until first unlock.
struct LocalStore {
    let directory: URL

    /// Store for the signed-in user (org + user id), so a user switch never
    /// shows another user's cache or sends their queued POs.
    static func forCurrentUser() -> LocalStore {
        let identity = UserAccountManager.shared.currentUserAccount?.accountIdentity
        let key = [identity?.orgId, identity?.userId].compactMap { $0 }.joined(separator: "-")
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("POApp/\(key.isEmpty ? "anonymous" : key)", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return LocalStore(directory: dir)
    }

    private static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        return e
    }()

    private static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    func save<T: Encodable>(_ value: T, as name: String) {
        guard let data = try? Self.encoder.encode(value) else { return }
        try? data.write(to: url(name), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    func load<T: Decodable>(_ type: T.Type, from name: String) -> T? {
        guard let data = try? Data(contentsOf: url(name)) else { return nil }
        return try? Self.decoder.decode(T.self, from: data)
    }

    func modified(_ name: String) -> Date? {
        (try? FileManager.default.attributesOfItem(atPath: url(name).path))?[.modificationDate] as? Date
    }

    private func url(_ name: String) -> URL {
        directory.appendingPathComponent(name.replacingOccurrences(of: "/", with: "_") + ".json")
    }
}

/// A cached value plus when it was last fetched from Salesforce.
struct Cached<T: Codable>: Codable {
    var value: T
    var fetchedAt: Date
}
