import SwiftUI

struct AddWorkoutView: View {
    @StateObject var viewModel: AddWorkoutViewModel
    @Binding var isPresented: Bool

    init(
        isPresented: Binding<Bool>,
        exerciseService: any ExerciseServing = Container.shared.resolve(ExerciseService.self),
        healthKitManager: any HealthKitManaging = Container.shared.resolve(HealthKitManager.self)
    ) {
        self._isPresented = isPresented
        self._viewModel = StateObject(
            wrappedValue: AddWorkoutViewModel(
                exerciseService: exerciseService,
                healthKitManager: healthKitManager
            )
        )
    }

    init(isPresented: Binding<Bool>, viewModel: AddWorkoutViewModel) {
        self._isPresented = isPresented
        self._viewModel = StateObject(wrappedValue: viewModel)
    }

    var body: some View {
        NavigationStack {
            ExercisePickerView(viewModel: viewModel, isPresented: $isPresented)
                .navigationDestination(isPresented: $viewModel.showingSetLogger) {
                    if let setLoggingViewModel = viewModel.setLoggingViewModel {
                        SetLoggingView(
                            viewModel: setLoggingViewModel,
                            onDiscard: { isPresented = false },
                            onSave: { isPresented = false }
                        )
                            .navigationBarBackButtonHidden(true)
                            .toolbar {
                                ToolbarItem(placement: .cancellationAction) {
                                    Button {
                                        setLoggingViewModel.minimize()
                                        isPresented = false
                                    } label: {
                                        Label("Minimize workout", systemImage: "chevron.down")
                                    }
                                    .accessibilityHint("Keeps this workout in the floating stack so you can resume it")
                                    .accessibilityIdentifier("setLogging.minimizeButton")
                                }
                            }
                    }
                }
        }
        .presentationSizing(AddWorkoutPresentationSizing(isLogging: viewModel.showingSetLogger))
        .presentationDragIndicator(.visible)
    }
}

/// Grow the same presentation as the task moves from a focused picker to the
/// logger. Keeping one stack preserves the draft while the available display
/// space changes.
private struct AddWorkoutPresentationSizing: PresentationSizing {
    var isLogging: Bool

    func proposedSize(for root: PresentationSizingRoot, context: PresentationSizingContext) -> ProposedViewSize {
        if isLogging {
            return PagePresentationSizing.page.proposedSize(for: root, context: context)
        }
        return FormPresentationSizing.form.proposedSize(for: root, context: context)
    }
}

#Preview {
    AddWorkoutView(isPresented: .constant(true))
}
