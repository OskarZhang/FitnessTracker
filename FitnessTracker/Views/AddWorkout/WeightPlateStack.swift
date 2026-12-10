import Foundation

enum WeightDisplayFormatter {
    static func string(fromPounds pounds: Double) -> String {
        string(fromCents: WeightPlateStack.cents(fromPounds: pounds))
    }

    static func string(fromCents cents: Int) -> String {
        let safeCents = max(0, cents)
        let wholePounds = safeCents / 100
        let fractionalCents = safeCents % 100

        if fractionalCents == 0 {
            return "\(wholePounds)"
        }
        if fractionalCents % 10 == 0 {
            return String(format: "%d.%01d", wholePounds, fractionalCents / 10)
        }
        return String(format: "%d.%02d", wholePounds, fractionalCents)
    }
}

struct PlacedWeightPlate: Identifiable, Equatable {
    let id: UUID
    let cents: Int

    init(id: UUID = UUID(), cents: Int) {
        self.id = id
        self.cents = cents
    }
}

enum PendingPlateMutation {
    case addition(PlacedWeightPlate)
    case removal(id: UUID)

    var isAddition: Bool {
        if case .addition = self { return true }
        return false
    }
}

/// Keeps fractional pounds exact while plates are added, removed or reconstructed.
struct WeightPlateStack {
    static let denominations = [4_500, 2_500, 1_000, 500]

    private(set) var plates: [PlacedWeightPlate] = []

    var totalCents: Int {
        plates.reduce(0) { $0 + $1.cents }
    }

    var pounds: Double { Double(totalCents) / 100 }

    init(pounds: Double = 0) {
        var remainingCents = Self.cents(fromPounds: pounds)
        for denomination in Self.denominations {
            while remainingCents >= denomination, plates.count < 40 {
                plates.append(PlacedWeightPlate(cents: denomination))
                remainingCents -= denomination
            }
        }
        // Keep any fractional or unusually large remainder as a single plate.
        if remainingCents > 0 {
            plates.append(PlacedWeightPlate(cents: remainingCents))
        }
    }

    static func cents(fromPounds pounds: Double) -> Int {
        Int((max(0, pounds) * 100).rounded())
    }

    @discardableResult
    mutating func apply(_ mutation: PendingPlateMutation) -> Bool {
        switch mutation {
        case .addition(let plate):
            guard !plates.contains(where: { $0.id == plate.id }) else { return false }
            plates.append(plate)
        case .removal(let id):
            guard let index = plates.firstIndex(where: { $0.id == id }) else { return false }
            plates.remove(at: index)
        }
        return true
    }
}
