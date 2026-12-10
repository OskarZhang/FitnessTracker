enum ExerciseEquipment: String, CaseIterable {
    case barbell, dumbbell, kettlebell, cable, pullUpBar, bodyweight, machine, bench
    case plate, rings, band, sled, medicineBall, rope, abWheel, trapBar, generic

    var label: String {
        switch self {
        case .barbell: "Barbell"
        case .dumbbell: "Dumbbell"
        case .kettlebell: "Kettlebell"
        case .cable: "Cable"
        case .pullUpBar: "Pull-up bar"
        case .bodyweight: "Bodyweight"
        case .machine: "Machine"
        case .bench: "Bench"
        case .plate: "Weight plate"
        case .rings: "Rings"
        case .band: "Resistance band"
        case .sled: "Sled"
        case .medicineBall: "Medicine ball"
        case .rope: "Rope"
        case .abWheel: "Ab wheel"
        case .trapBar: "Trap bar"
        case .generic: "General"
        }
    }

    static func normalizedName(_ name: String) -> String {
        name.lowercased().split { !$0.isLetter && !$0.isNumber }.joined(separator: " ")
    }

    static func suggested(for name: String) -> Self {
        let normalized = normalizedName(name)
        // Explicit equipment takes precedence over a movement's usual implement.
        // Match whole words so that "band" doesn't match "abandon", for example.
        for word in normalized.split(separator: " ") {
            switch word {
            case "barbell", "bb": return .barbell
            case "dumbbell", "dumbbells", "db": return .dumbbell
            case "kettlebell", "kettlebells", "kb": return .kettlebell
            case "cable", "cables", "pulley": return .cable
            case "bodyweight", "bw": return .bodyweight
            case "machine", "smith": return .machine
            case "plate", "plates": return .plate
            case "ring", "rings", "trx": return .rings
            case "band", "bands", "banded": return .band
            case "sled": return .sled
            case "medball": return .medicineBall
            case "rope", "ropes": return .rope
            case "abwheel": return .abWheel
            case "trapbar": return .trapBar
            default: continue
            }
        }

        // The catalog uses movement names for exercises without explicit equipment.
        switch normalized {
        case "leg press", "leg extension", "leg curl", "hack squat", "pec deck", "hip abductor", "hip adductor":
            return .machine
        case "lat pulldown", "seated row", "face pull", "tricep extension":
            return .cable
        case "hanging leg raise", "hanging knee raise":
            return .pullUpBar
        case "bulgarian split squat", "step up", "weighted step up", "dragon flag",
             "chest supported row", "chest supported fly", "preacher curl", "spider curl":
            return .bench
        case "pistol squat", "sissy squat", "split squat", "lunge", "glute bridge",
             "tricep dip", "weighted dip", "russian twist", "plank", "crunch", "nordic curl":
            return .bodyweight
        case "turkish get up":
            return .kettlebell
        case "arnold press", "lateral raise", "front raise", "bicep curl", "hammer curl",
             "reverse fly", "shrug", "farmer s walk", "farmers walk", "single leg deadlift",
             "incline curl", "concentration curl", "zottman curl", "tate press", "renegade row",
             "cuban press", "wrist curl", "reverse wrist curl", "suitcase carry", "weighted lunge":
            return .dumbbell
        case "overhead press", "hip thrust", "skullcrusher", "upright row", "clean and press",
             "power clean", "snatch", "hang clean", "push jerk", "push press", "good morning",
             "landmine press", "landmine row", "t bar row", "drag curl", "rack pull",
             "pendlay row", "meadows row":
            return .barbell
        default:
            break
        }

        // Recognize common phrases even when a custom exercise adds qualifiers.
        let padded = " \(normalized) "
        func contains(_ phrases: String...) -> Bool {
            phrases.contains { padded.contains(" \($0) ") }
        }
        if contains("trap bar", "hex bar") { return .trapBar }
        if contains("ab wheel") { return .abWheel }
        if contains("calf raise", "calf raises") { return .machine }
        if contains("medicine ball", "med ball", "slam ball") { return .medicineBall }
        if contains("pull up", "pull ups", "pullup", "pullups", "chin up", "chin ups", "chinup", "chinups") {
            return .pullUpBar
        }
        if contains("push up", "push ups", "pushup", "pushups", "body weight") { return .bodyweight }
        if contains("goblet squat") { return .kettlebell }
        if contains("bench press", "deadlift", "squat") { return .barbell }
        if contains("bench") { return .bench }
        return .generic
    }
}
