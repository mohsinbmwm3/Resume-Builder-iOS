import CryptoKit
import Foundation

/// The decisions behind sync, kept free of SwiftData and networking so they can be unit tested.
///
/// The model: every document has a timestamp in milliseconds. The newest write wins. The device keeps a
/// "ledger" of what it last sent or received (a hash of the content and the timestamp), which tells it
/// what changed locally since, and what was deleted.
struct SyncLedgerEntry: Codable, Equatable {
    var hash: String
    var stamp: Int64
}

/// A document as it exists on this device right now.
struct LocalDoc {
    let collection: String
    let id: UUID
    /// The model's own updatedAt, in milliseconds.
    let stamp: Int64
    let hash: String
    let data: Data
    /// True for an empty stand-in, such as a blank career profile or a half-typed achievement.
    /// It is only uploaded if the server already has that document (so clearing one still syncs).
    let placeholder: Bool

    var key: String { SyncLogic.key(collection, id) }

    /// The timestamp used when comparing with the server. A placeholder that was never synced counts as oldest,
    /// so it can never overwrite real data from another device.
    func comparisonStamp(entry: SyncLedgerEntry?) -> Int64 {
        placeholder && entry == nil ? 0 : stamp
    }
}

/// A change to send to the server.
struct OutgoingChange {
    let collection: String
    let id: UUID
    let stamp: Int64
    let deleted: Bool
    let data: Data?
}

/// A change that came from the server.
struct IncomingChange {
    let collection: String
    let id: UUID
    let stamp: Int64
    let deleted: Bool
    let data: Data?

    var key: String { SyncLogic.key(collection, id) }
}

enum IncomingAction: Equatable {
    case apply
    case delete
    case ignore
    /// The server says deleted, but this device has edits it hasn't sent. The edits win and are sent next.
    case keepLocal
}

enum SyncLogic {
    static func key(_ collection: String, _ id: UUID) -> String {
        "\(collection)/\(id.uuidString.lowercased())"
    }

    static func hash(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    static func millis(_ date: Date) -> Int64 { Int64((date.timeIntervalSince1970 * 1000).rounded()) }
    static func date(millis: Int64) -> Date { Date(timeIntervalSince1970: Double(millis) / 1000) }

    /// What to send: changed documents, and tombstones for documents that were deleted here.
    static func plan(local: [LocalDoc], ledger: [String: SyncLedgerEntry], now: Int64) -> [OutgoingChange] {
        var out: [OutgoingChange] = []
        var present = Set<String>()

        for doc in local {
            present.insert(doc.key)
            let entry = ledger[doc.key]
            if doc.placeholder && entry == nil { continue }
            if entry?.hash == doc.hash { continue }

            var stamp = doc.stamp
            if let entry {
                // Changed since the last sync. If the model's own timestamp wasn't updated by the edit,
                // treat "now" as the edit time. Either way the stamp must move forward.
                stamp = doc.stamp > entry.stamp ? doc.stamp : max(now, entry.stamp + 1)
            }
            out.append(OutgoingChange(collection: doc.collection, id: doc.id, stamp: stamp, deleted: false, data: doc.data))
        }

        for (key, entry) in ledger where !present.contains(key) {
            let parts = key.split(separator: "/", maxSplits: 1).map(String.init)
            guard parts.count == 2, let id = UUID(uuidString: parts[1]) else { continue }
            out.append(OutgoingChange(collection: parts[0], id: id, stamp: max(now, entry.stamp + 1), deleted: true, data: nil))
        }
        return out.sorted { $0.collection + $0.id.uuidString < $1.collection + $1.id.uuidString }
    }

    /// What to do with a change from the server, given what this device has.
    static func action(for remote: IncomingChange, local: (stamp: Int64, hash: String)?, entry: SyncLedgerEntry?) -> IncomingAction {
        if remote.deleted {
            guard let local else { return .ignore }
            // A deletion is stamped when it reached the server, not when the person pressed delete, so it can't
            // be compared fairly with an edit. Losing typed text is worse than a document coming back,
            // so unsent edits always win over a deletion.
            let hasUnsentEdits = entry.map { $0.hash != local.hash } ?? true
            return hasUnsentEdits ? .keepLocal : .delete
        }
        guard let local else {
            // We deleted it here and haven't told the server yet. Our deletion goes out next.
            return entry == nil ? .apply : .ignore
        }
        // Our own change coming back.
        if let entry, entry.stamp >= remote.stamp, entry.hash == local.hash { return .ignore }
        return remote.stamp > local.stamp ? .apply : .ignore
    }
}
