import Foundation

struct PendingSetLoggingSession: Codable {
    // Optional so sessions saved before multiple drafts were supported still decode.
    let id: UUID?
    let exerciseName: String
    let sets: [StrengthSetData]
    let startedAt: Date?
    let stopwatchStartedAt: Date?
    // Legacy metadata retained for backward-compatible decoding.
    let isNewExercise: Bool

    init(
        id: UUID? = UUID(),
        exerciseName: String,
        sets: [StrengthSetData],
        startedAt: Date? = nil,
        stopwatchStartedAt: Date? = nil,
        isNewExercise: Bool
    ) {
        self.id = id
        self.exerciseName = exerciseName
        self.sets = sets
        self.startedAt = startedAt
        self.stopwatchStartedAt = stopwatchStartedAt
        self.isNewExercise = isNewExercise
    }
}

enum AppProcessSession {
    static let currentID = ProcessInfo.processInfo.globallyUniqueString
}

enum SetLoggingSessionStore {
    private static let pendingSessionKey = "pendingSetLoggingSession"
    private static let minimizedSessionsKey = "minimizedSetLoggingSessions"
    private static let legacyRestoreOnNextLaunchKey = "pendingSetLoggingSession.restoreOnNextLaunch"
    private static let restoreOwnerSessionIDKey = "pendingSetLoggingSession.restoreOwnerSessionID"
    // Restore intent is owned by active add-session logging flow.
    // Only SetLoggingView should request restore after persisting a pending add session.

    private static var restoreOwnerSessionID: String? {
        UserDefaults.standard.string(forKey: restoreOwnerSessionIDKey)
    }

    static func load() -> PendingSetLoggingSession? {
        guard let data = UserDefaults.standard.data(forKey: pendingSessionKey) else {
            return nil
        }
        return try? JSONDecoder().decode(PendingSetLoggingSession.self, from: data)
    }

    @discardableResult
    static func save(_ session: PendingSetLoggingSession) -> Bool {
        guard let data = try? JSONEncoder().encode(session) else { return false }
        UserDefaults.standard.set(data, forKey: pendingSessionKey)
        return true
    }

    static func loadMinimized() -> [PendingSetLoggingSession] {
        guard let data = UserDefaults.standard.data(forKey: minimizedSessionsKey),
              let sessions = try? JSONDecoder().decode([PendingSetLoggingSession].self, from: data)
        else { return [] }
        return sessions
    }

    static func saveMinimized(_ session: PendingSetLoggingSession) {
        guard let id = session.id else { return }
        var sessions = loadMinimized()
        if let index = sessions.firstIndex(where: { $0.id == id }) {
            sessions[index] = session
        } else {
            sessions.append(session)
        }
        persistMinimized(sessions)
    }

    static func removeMinimized(id: UUID) {
        var sessions = loadMinimized()
        guard sessions.contains(where: { $0.id == id }) else { return }
        sessions.removeAll { $0.id == id }
        persistMinimized(sessions)
    }

    private static func persistMinimized(_ sessions: [PendingSetLoggingSession]) {
        guard !sessions.isEmpty else {
            UserDefaults.standard.removeObject(forKey: minimizedSessionsKey)
            return
        }
        guard let data = try? JSONEncoder().encode(sessions) else { return }
        UserDefaults.standard.set(data, forKey: minimizedSessionsKey)
    }

    static func clearActive(ifOwnedBy id: UUID) {
        guard load()?.id == id else { return }
        UserDefaults.standard.removeObject(forKey: pendingSessionKey)
        clearRestoreRequest()
    }

    static func clear() {
        UserDefaults.standard.removeObject(forKey: pendingSessionKey)
        UserDefaults.standard.removeObject(forKey: minimizedSessionsKey)
        clearRestoreRequest()
    }

    static var hasPendingSession: Bool {
        load() != nil
    }

    static var shouldRestoreOnNextLaunch: Bool {
        hasPendingSession
            && (
                restoreOwnerSessionID != nil
                    || UserDefaults.standard.bool(forKey: legacyRestoreOnNextLaunchKey)
            )
    }

    static func requestRestoreOnNextLaunch(ownerSessionID: String) {
        guard hasPendingSession else { return }
        UserDefaults.standard.set(ownerSessionID, forKey: restoreOwnerSessionIDKey)
        UserDefaults.standard.removeObject(forKey: legacyRestoreOnNextLaunchKey)
    }

    static func clearRestoreRequest() {
        UserDefaults.standard.removeObject(forKey: restoreOwnerSessionIDKey)
        UserDefaults.standard.removeObject(forKey: legacyRestoreOnNextLaunchKey)
    }

    static func clearRestoreRequestIfOwned(by ownerSessionID: String) {
        guard restoreOwnerSessionID == ownerSessionID else { return }
        clearRestoreRequest()
    }

    static func consumeRestoreRequest() -> Bool {
        guard shouldRestoreOnNextLaunch else { return false }
        clearRestoreRequest()
        return true
    }
}
