import Foundation

struct ExerciseIconKeys {
    static let prefix = "exerciseIcon_"
    let manual: String
    let automatic: String

    init(_ name: String) {
        // Preserve the existing override key, including punctuation and emoji distinctions.
        let normalized = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let suffix = Data(normalized.utf8).base64EncodedString()
        manual = Self.prefix + suffix
        automatic = Self.prefix + "auto_" + suffix
    }
}

@MainActor
final class ExerciseIconResolver {
    typealias Predictor = (String) async throws -> ExerciseEquipment?

    static let shared: ExerciseIconResolver = {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("UI_TEST_ICON_MODEL_KETTLEBELL") {
            return ExerciseIconResolver { _ in .kettlebell }
        }
        if arguments.contains("UI_TEST_ICON_MODEL_UNAVAILABLE") {
            return ExerciseIconResolver { _ in nil }
        }
        #endif
        return ExerciseIconResolver(predict: LocalExerciseIconModel.predict)
    }()

    private let defaults: UserDefaults
    private let predict: Predictor
    private var pending: [String: Task<Void, Never>] = [:]
    private var lastRequest: Task<Void, Never>?

    init(defaults: UserDefaults = .standard, predict: @escaping Predictor) {
        self.defaults = defaults
        self.predict = predict
    }

    func resolve(_ name: String) async {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let keys = ExerciseIconKeys(name)
        guard !name.isEmpty, !Task.isCancelled, needsPrediction(keys) else { return }
        if let request = pending[keys.automatic] {
            await request.value
            return
        }

        // History can display several exercises at once. Share duplicate requests and
        // serialize model sessions without tying their lifetime to a particular row.
        let previous = lastRequest
        let request = Task {
            await previous?.value
            guard needsPrediction(keys) else { return }
            // Failures leave the cache empty so a later appearance can retry.
            guard let icon = try? await predict(name) else { return }
            defaults.set(icon.rawValue, forKey: keys.automatic)
        }
        pending[keys.automatic] = request
        lastRequest = request
        await request.value
        pending[keys.automatic] = nil
        if pending.isEmpty { lastRequest = nil }
    }

    private func needsPrediction(_ keys: ExerciseIconKeys) -> Bool {
        [keys.manual, keys.automatic].allSatisfy { key in
            defaults.string(forKey: key).flatMap(ExerciseEquipment.init(rawValue:)) == nil
        }
    }
}
