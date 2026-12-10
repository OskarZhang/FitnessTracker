import CoreData
import Foundation

/// V0–V2 stay at the original URL as a local backup. Only a successfully opened
/// and fetched V3 copy becomes the writable store. Called once at startup or on retry.
struct WorkoutStore {
    let originalURL: URL

    private enum Selection: Codable {
        case preparing(UUID)
        case active(UUID)
    }

    private var directory: URL {
        originalURL.deletingLastPathComponent().appendingPathComponent("WorkoutHistory", isDirectory: true)
    }

    private var selectionFile: URL { directory.appendingPathComponent("selection.json") }

    private func storeURL(for id: UUID) -> URL {
        directory.appendingPathComponent(id.uuidString, isDirectory: true)
            .appendingPathComponent(originalURL.lastPathComponent)
    }

    func open<T>(_ load: (URL) throws -> T) throws -> T {
        let files = FileManager.default
        if try exists(selectionFile) {
            switch try JSONDecoder().decode(Selection.self, from: Data(contentsOf: selectionFile)) {
            case .active(let id):
                // Never recreate a missing active store or silently roll back newer workouts.
                let active = storeURL(for: id)
                guard try exists(active) else { throw CocoaError(.fileReadNoSuchFile) }
                return try load(active)
            case .preparing(let id):
                // A previous attempt failed or the process was killed before publication.
                guard try exists(originalURL) else { throw CocoaError(.fileReadNoSuchFile) }
                let failed = storeURL(for: id).deletingLastPathComponent()
                if try exists(failed) {
                    // SwiftData may still have open handles. Let iOS reclaim the temporary copy.
                    try files.moveItem(at: failed, to: files.temporaryDirectory.appendingPathComponent(id.uuidString))
                }
            }
        } else if try exists(directory),
                  try files.contentsOfDirectory(atPath: directory.path).contains(where: { UUID(uuidString: $0) != nil }) {
            // A lost selection file is different from the first launch of the upgrade.
            throw CocoaError(.fileReadCorruptFile)
        }

        guard try exists(originalURL) else { return try load(originalURL) }
        let options = [NSReadOnlyPersistentStoreOption: true]
        let metadata = try NSPersistentStoreCoordinator.metadataForPersistentStore(
            type: .sqlite, at: originalURL, options: options
        )
        guard let hashes = metadata[NSStoreModelVersionHashesKey] as? [String: Data],
              hashes["Exercise"] != nil else { throw CocoaError(.fileReadCorruptFile) }
        if hashes["WorkoutSession"] != nil { return try load(originalURL) }

        let id = UUID()
        let candidate = storeURL(for: id)
        try files.createDirectory(at: directory, withIntermediateDirectories: true)
        try select(.preparing(id))
        try files.createDirectory(at: candidate.deletingLastPathComponent(), withIntermediateDirectories: false)
        // Core Data snapshots committed WAL transactions as well as the main SQLite file.
        let coordinator = NSPersistentStoreCoordinator(managedObjectModel: NSManagedObjectModel())
        try coordinator.replacePersistentStore(
            at: candidate, withPersistentStoreFrom: originalURL, sourceOptions: options, type: .sqlite
        )
        let value = try load(candidate)
        try select(.active(id))
        return value
    }

    private func select(_ selection: Selection) throws {
        try JSONEncoder().encode(selection).write(to: selectionFile, options: .atomic)
    }

    private func exists(_ url: URL) throws -> Bool {
        do {
            _ = try FileManager.default.attributesOfItem(atPath: url.path)
            return true
        } catch CocoaError.fileReadNoSuchFile {
            return false
        }
    }
}
