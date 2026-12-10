import Combine
import SwiftUI
import SwiftUIIntrospect

private final class SearchContext: ObservableObject {

    @Published var searchText: String = ""
    @Published var debouncedSearchText: String = ""

    init() {
        $searchText
            .debounce(for: .seconds(0.3), scheduler: RunLoop.main)
            .assign(to: &$debouncedSearchText)
    }
}

struct ExercisePickerView: View {
    @ObservedObject var viewModel: AddWorkoutViewModel
    @Binding var isPresented: Bool
    @FocusState private var isNameFocused
    @State private var hasSetInitialFocus = false
    @State private var suggestions: [String] = []
    @StateObject private var searchContext = SearchContext()
    private let feedback = UIImpactFeedbackGenerator(style: .medium)

    private var query: String { searchContext.searchText.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var canCreate: Bool {
        !query.isEmpty && !suggestions.contains { $0.caseInsensitiveCompare(query) == .orderedSame }
    }

    var body: some View {
        ZStack {
            SkeuomorphicScreenBackground()
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("Search or create an exercise", text: $searchContext.searchText)
                        .font(.body)
                        .autocorrectionDisabled()
                        .focused($isNameFocused)
                        .submitLabel(.go)
                        .introspect(.textField, on: .iOS(.v26)) { textField in
                            if !hasSetInitialFocus && isPresented {
                                textField.becomeFirstResponder()
                                hasSetInitialFocus = true
                            }
                        }
                        .onSubmit {
                            guard !query.isEmpty else { return }
                            select(suggestions.first { $0.caseInsensitiveCompare(query) == .orderedSame } ?? query)
                        }
                        .accessibilityIdentifier("addWorkout.exerciseInput")
                    if !query.isEmpty {
                        Button {
                            searchContext.searchText = ""
                            isNameFocused = true
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.secondary)
                                .frame(width: 44, height: 44)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Clear search")
                        .accessibilityIdentifier("addWorkout.clearSearchButton")
                    }
                }
                .padding(.horizontal, 14)
                .frame(minHeight: 52)
                .workoutFormPanel(cornerRadius: FormLayoutMetrics.controlCornerRadius, depth: .recessed, active: isNameFocused)
                .padding(.horizontal, FormLayoutMetrics.screenMargin)
                .padding(.top, 12)

                Text(query.isEmpty ? "Recent & suggested" : (suggestions.isEmpty ? "No matching exercises" : "Search results"))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, FormLayoutMetrics.screenMargin)

                List {
                    ForEach(suggestions, id: \.self) { name in
                        exerciseButton(name: name, isNew: false)
                            .accessibilityIdentifier("addWorkout.suggestion.\(name)")
                    }
                    if canCreate {
                        exerciseButton(name: query, isNew: true)
                            .accessibilityIdentifier("addWorkout.createExerciseButton")
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .scrollDismissesKeyboard(.interactively)
                .accessibilityIdentifier("addWorkout.suggestionsList")
            }
            .frame(maxWidth: 620)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .navigationTitle("Exercises")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button { isPresented = false } label: {
                    Label("Close", systemImage: "xmark")
                }
                    .accessibilityLabel("Close exercise picker")
                    .accessibilityIdentifier("addWorkout.closeButton")
            }
        }
        .onAppear {
            isNameFocused = true
            suggestions = viewModel.getExerciseSuggestions(name: query)
        }
        .onReceive(searchContext.$debouncedSearchText.removeDuplicates()) { name in
            suggestions = viewModel.getExerciseSuggestions(name: name.trimmingCharacters(in: .whitespacesAndNewlines))
        }
    }

    private func select(_ name: String) {
        isNameFocused = false
        viewModel.selectedExercise = name
        feedback.impactOccurred()
    }

    private func exerciseButton(name: String, isNew: Bool) -> some View {
        Button { select(name) } label: {
            HStack(spacing: 12) {
                Group {
                    if isNew {
                        Image(systemName: "plus")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(Color.accentColor)
                    } else {
                        ExerciseIcon(name: name)
                            .foregroundStyle(Color.primary.opacity(0.84))
                            .padding(2)
                    }
                }
                .frame(width: 32, height: 32)
                .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(isNew ? "Create \(name)" : name)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                    if isNew {
                        Text("Add your own exercise").font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(minHeight: 58)
            .contentShape(Rectangle())
        }
        .buttonStyle(WorkoutFormButtonStyle(kind: .molded, cornerRadius: FormLayoutMetrics.cardCornerRadius))
        .listRowSeparator(.hidden)
        .listRowBackground(Color.clear)
        .listRowInsets(.init(top: 4, leading: FormLayoutMetrics.screenMargin, bottom: 5, trailing: FormLayoutMetrics.screenMargin))
    }
}
