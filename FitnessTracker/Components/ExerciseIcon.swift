import SwiftUI

extension ExerciseEquipment {
    var assetName: String { "equipment-\(rawValue)" }

    fileprivate var image: some View {
        Image(decorative: assetName)
            .resizable()
            .scaledToFit()
    }
}

/// A choice applies to every workout with this exercise name, including past sessions.
struct ExerciseIcon: View {
    private let name: String
    private let editable: Bool
    @AppStorage private var prediction: ExerciseEquipment?
    @AppStorage private var selection: ExerciseEquipment?
    @State private var showingPicker = false

    init(name: String, editable: Bool = false) {
        self.name = name
        self.editable = editable
        let keys = ExerciseIconKeys(name)
        _selection = AppStorage(keys.manual)
        _prediction = AppStorage(keys.automatic)
    }

    var body: some View {
        let suggested = prediction ?? ExerciseEquipment.suggested(for: name)
        let equipment = selection ?? suggested
        if editable {
            Button { showingPicker = true } label: {
                equipment.image.frame(width: 26, height: 26)
            }
            .accessibilityLabel("Choose exercise icon")
            .accessibilityValue(equipment.label)
            .accessibilityIdentifier("workoutDetail.iconButton")
            .task(id: selection == nil ? name : nil) {
                if selection == nil { await ExerciseIconResolver.shared.resolve(name) }
            }
            .sheet(isPresented: $showingPicker) {
                ExerciseIconPicker(name: name, suggested: suggested, selection: $selection)
            }
        } else {
            equipment.image
        }
    }

    #if DEBUG
    static func resetChoicesForUITests() {
        for key in UserDefaults.standard.dictionaryRepresentation().keys where key.hasPrefix(ExerciseIconKeys.prefix) {
            UserDefaults.standard.removeObject(forKey: key)
        }
    }
    #endif
}

private struct ExerciseIconPicker: View {
    let name: String
    let suggested: ExerciseEquipment
    @Binding var selection: ExerciseEquipment?
    @Environment(\.dismiss) private var dismiss
    @ScaledMetric(relativeTo: .caption) private var columnWidth: CGFloat = 100

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("Use this icon for every \(name) workout.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: columnWidth), spacing: 10)], spacing: 10) {
                        option(nil)
                        ForEach(ExerciseEquipment.allCases, id: \.self) { option($0) }
                    }
                }
                .padding()
            }
            .background { SkeuomorphicScreenBackground() }
            .navigationTitle("Exercise icon")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                }
            }
        }
    }

    private func option(_ equipment: ExerciseEquipment?) -> some View {
        let isSelected = selection == equipment
        return Button {
            selection = equipment
            dismiss()
        } label: {
            VStack(spacing: 8) {
                if let equipment {
                    equipment.image.frame(width: 34, height: 34)
                } else {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.title2)
                        .frame(height: 34)
                }
                Text(equipment?.label ?? "Automatic")
                    .font(.caption.weight(.medium))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(isSelected ? Color.accentColor : .primary)
            .frame(maxWidth: .infinity, minHeight: 88)
            .background(isSelected ? Color.accentColor.opacity(0.09) : Color.primary.opacity(0.045),
                        in: RoundedRectangle(cornerRadius: 16))
            .overlay(alignment: .topTrailing) {
                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(Color.accentColor)
                        .padding(6)
                        .accessibilityHidden(true)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(equipment?.label ?? "Automatic, \(suggested.label)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("exerciseIcon.\(equipment?.rawValue ?? "automatic")")
    }
}
