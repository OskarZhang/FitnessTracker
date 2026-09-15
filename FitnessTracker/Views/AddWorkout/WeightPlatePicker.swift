import SwiftUI
import UIKit

enum WeightDisplayFormatter {
    static func string(fromPounds pounds: Double) -> String {
        string(fromCents: Int((max(0, pounds) * 100).rounded()))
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

struct WeightPlatePicker: View {
    private static let coordinateSpaceName = "weightPlatePickerSpace"
    private static let denominations = [4_500, 2_500, 1_000, 500]

    @Binding private var weightInLbs: Double
    private let editorHeight: CGFloat
    private let onInteractionChanged: (Bool) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @State private var placedPlates: [PlacedWeightPlate] = []
    @State private var activeDrag: ActivePlateDrag?
    @State private var pickerSize: CGSize = .zero
    @State private var trayFrame: CGRect = .zero
    @State private var trayPlateFrames: [Int: CGRect] = [:]
    @State private var dropZoneFrame: CGRect = .zero
    @State private var isTargeted = false
    @State private var landingPlateID: UUID?
    @State private var pendingMutation: PendingPlateMutation?

    private let selectionFeedback = UISelectionFeedbackGenerator()
    private let liftFeedback = UIImpactFeedbackGenerator(style: .light)
    private let placementFeedback = UIImpactFeedbackGenerator(style: .rigid)

    init(
        weightInLbs: Binding<Double>,
        editorHeight: CGFloat = SetLoggingEditorMetrics.standardHeight,
        onInteractionChanged: @escaping (Bool) -> Void = { _ in }
    ) {
        self._weightInLbs = weightInLbs
        self.editorHeight = editorHeight
        self.onInteractionChanged = onInteractionChanged
    }

    var body: some View {
        GeometryReader { proxy in
            VStack(spacing: pickerSectionSpacing) {
                plateTray
                weightDropZone
            }
            .padding(.horizontal, pickerHorizontalPadding)
            .padding(.vertical, pickerVerticalPadding)
            .frame(
                width: proxy.size.width,
                height: proxy.size.height,
                alignment: .top
            )
            .overlay(alignment: .topLeading) {
                if let activeDrag {
                    WeightPlate3D(
                        cents: activeDrag.cents,
                        diameter: plateDiameter(for: activeDrag.cents),
                        edgeDepth: plateEdgeDepth(for: activeDrag.cents),
                        pose: activeDrag.pose
                    )
                        .position(activeDrag.location)
                        .id(activeDrag.id)
                        .transition(.identity)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .coordinateSpace(name: Self.coordinateSpaceName)
            .onAppear {
                pickerSize = proxy.size
            }
            .onChange(of: proxy.size) { _, newSize in
                pickerSize = newSize
            }
        }
        .frame(height: editorHeight)
        .background(Color.clear)
        .onAppear {
            rebuildPlateStack(from: weightInLbs)
            liftFeedback.prepare()
            placementFeedback.prepare()
            selectionFeedback.prepare()
        }
        .onChange(of: weightInLbs) { _, newValue in
            let newCents = Int((max(0, newValue) * 100).rounded())
            guard newCents != totalCents, activeDrag == nil else { return }
            rebuildPlateStack(from: newValue)
        }
        .onPreferenceChange(PlateTrayFramePreferenceKey.self) { trayFrame = $0 }
        .onPreferenceChange(TrayPlateFramesPreferenceKey.self) { trayPlateFrames = $0 }
        .onPreferenceChange(PlateDropZoneFramePreferenceKey.self) { dropZoneFrame = $0 }
        .onChange(of: interactionIsLocked) { _, isLocked in
            onInteractionChanged(isLocked)
        }
        .onDisappear {
            onInteractionChanged(false)
            commitPendingMutationImmediately()
        }
    }

    private var plateTray: some View {
        VStack(spacing: traySectionSpacing) {
            HStack(spacing: 8) {
                HStack(spacing: 0) {
                    Text("Add Plates")
                        .font(trayTitleFont)
                        .foregroundStyle(.primary)
                        .accessibilityLabel("Add plates")
                        .accessibilityIdentifier("setLogging.weightPicker")

                    Spacer(minLength: 8)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("setLogging.weightPicker.dismissRegion")

                clearButton
            }
            .frame(height: trayHeaderHeight)

            GeometryReader { trayProxy in
                let cardScale = sourceCardScale(for: trayProxy.size.width)

                HStack(spacing: 6) {
                    ForEach(Self.denominations, id: \.self) { cents in
                        VStack(spacing: 3) {
                            WeightPlate3D(
                                cents: cents,
                                diameter: plateDiameter(for: cents),
                                edgeDepth: plateEdgeDepth(for: cents),
                                pose: .tray
                            )
                            .opacity(trayPlateOpacity(for: cents))
                            .background {
                                GeometryReader { plateProxy in
                                    Color.clear.preference(
                                        key: TrayPlateFramesPreferenceKey.self,
                                        value: [
                                            cents: plateProxy.frame(
                                                in: .named(Self.coordinateSpaceName)
                                            )
                                        ]
                                    )
                                }
                            }
                            .frame(height: sourcePlateStageHeight)

                            Text("\(WeightDisplayFormatter.string(fromCents: cents)) lb")
                                .font(
                                    (compactLayout ? Font.caption2 : Font.subheadline)
                                        .weight(.bold)
                                        .monospacedDigit()
                                )
                                .foregroundStyle(.primary)
                                .monospacedDigit()
                                .lineLimit(1)
                        }
                            .padding(.top, 3)
                            .padding(.bottom, 4)
                            .frame(
                                width: sourceCardWidth(for: cents) * cardScale,
                                height: trayCardHeight,
                                alignment: .bottom
                            )
                            .contentShape(Rectangle())
                            .onTapGesture {
                                addTappedPlate(cents: cents)
                            }
                            .simultaneousGesture(dragGesture(cents: cents, origin: .tray))
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel("Add \(WeightDisplayFormatter.string(fromCents: cents)) pounds")
                            .accessibilityHint("Double tap or drag this plate to the weight stack")
                            .accessibilityAddTraits(.isButton)
                            .accessibilityIdentifier("setLogging.weightPicker.plate.\(identifierSuffix(for: cents))")
                            .accessibilityAction(.default) {
                                addTappedPlate(cents: cents)
                            }
                    }
                }
                .frame(maxWidth: .infinity)
                .overlay {
                    RoundedRectangle(
                        cornerRadius: FormLayoutMetrics.cardCornerRadius,
                        style: .continuous
                    )
                        .strokeBorder(
                            WorkoutFormHardware.accent.opacity(trayIsTargeted ? 0.9 : 0),
                            lineWidth: 2
                        )
                        .allowsHitTesting(false)
                }
                .animation(
                    .easeOut(duration: reduceMotion ? 0 : 0.14),
                    value: trayIsTargeted
                )
                .background {
                    GeometryReader { trayProxy in
                        Color.clear.preference(
                            key: PlateTrayFramePreferenceKey.self,
                            value: trayProxy.frame(in: .named(Self.coordinateSpaceName))
                        )
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Plate tray")
                .accessibilityIdentifier("setLogging.weightPicker.tray")
            }
            .frame(height: trayCardHeight)
        }
    }

    private var clearButton: some View {
        Button {
            clearPlates()
        } label: {
            Image(systemName: "trash")
                .font(.system(size: 15, weight: .semibold))
                .frame(width: 44, height: 44)
                .contentShape(Circle())
        }
        .buttonStyle(WorkoutFormButtonStyle(kind: .puck))
        .accessibilityLabel("Clear weight")
        .accessibilityHint("Removes all plates from the stack")
        .accessibilityIdentifier("setLogging.weightPicker.clearButton")
        .disabled(placedPlates.isEmpty || interactionIsLocked)
    }

    private var weightDropZone: some View {
        GeometryReader { proxy in
            ZStack {
                RoundedRectangle(
                    cornerRadius: FormLayoutMetrics.cardCornerRadius,
                    style: .continuous
                )
                    .fill(dropSurfaceColor)
                    .overlay {
                        RubberPlateTexture(seed: 421)
                            .clipShape(
                                RoundedRectangle(
                                    cornerRadius: FormLayoutMetrics.concentricCornerRadius(
                                        outerRadius: FormLayoutMetrics.cardCornerRadius,
                                        inset: 1
                                    ),
                                    style: .continuous
                                )
                            )
                            .opacity(colorScheme == .dark ? 0.3 : 0.18)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Weight stack")
                    .accessibilityValue(stackAccessibilityValue)
                    .accessibilityIdentifier("setLogging.weightPicker.dropZone")

                if dropZoneIsTargeted {
                    Ellipse()
                        .strokeBorder(WorkoutFormHardware.accent.opacity(0.96), lineWidth: 2)
                        .shadow(color: WorkoutFormHardware.accent.opacity(0.42), radius: 6)
                        .frame(width: 146, height: 48)
                        .position(x: proxy.size.width / 2, y: proxy.size.height - 55)
                        .transition(.opacity.combined(with: .scale(scale: 0.94)))
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }

                plateStack(in: proxy.size)

                VStack {
                    Spacer()
                    HStack(spacing: 8) {
                        Text("\(WeightDisplayFormatter.string(fromCents: totalCents)) lb")
                            .font(.headline.weight(.bold).monospacedDigit())
                            .foregroundStyle(.primary)
                            .monospacedDigit()

                        Spacer(minLength: 12)

                        Text(plateCountSummary)
                            .font(.caption.weight(.bold).monospacedDigit())
                            .tracking(0.7)
                            .foregroundStyle(.secondary)
                    }
                        .lineLimit(1)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("Selected weight")
                        .accessibilityValue(WeightDisplayFormatter.string(fromCents: totalCents))
                        .accessibilityIdentifier("setLogging.weightPicker.total")
                }
                .padding(.horizontal, FormLayoutMetrics.screenMargin)
                .padding(.bottom, 9)
            }
            .contentShape(
                RoundedRectangle(
                    cornerRadius: FormLayoutMetrics.cardCornerRadius,
                    style: .continuous
                )
            )
            .background {
                GeometryReader { dropProxy in
                    Color.clear.preference(
                        key: PlateDropZoneFramePreferenceKey.self,
                        value: dropProxy.frame(in: .named(Self.coordinateSpaceName))
                    )
                }
            }
        }
        .frame(height: dropZoneHeight)
        .overlay {
            WorkoutFormEditorBorder(cornerRadius: FormLayoutMetrics.cardCornerRadius)
        }
    }

    @ViewBuilder
    private func plateStack(in size: CGSize) -> some View {
        let centerX = size.width / 2
        let bottomPlateY = size.height - stackBottomInset
        let visiblePlates = Array(placedPlates.suffix(3))
        let widestVisiblePlate = visiblePlates
            .map { plateDiameter(for: $0.cents) }
            .max() ?? 0

        ZStack {
            if !visiblePlates.isEmpty {
                Ellipse()
                    .fill(Color.black.opacity(colorScheme == .dark ? 0.42 : 0.22))
                    .frame(
                        width: widestVisiblePlate * 1.52,
                        height: max(14, widestVisiblePlate * 0.18)
                    )
                    .blur(radius: 8)
                    .position(x: centerX, y: bottomPlateY + 17)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }

            ForEach(Array(visiblePlates.enumerated()), id: \.element.id) { index, plate in
                WeightPlate3D(
                    cents: plate.cents,
                    diameter: plateDiameter(for: plate.cents),
                    edgeDepth: plateEdgeDepth(for: plate.cents),
                    pose: .stacked
                )
                    .opacity(
                        landingPlateID == plate.id
                            ? 0
                            : (isDraggingStackPlate(plate.id) ? 0 : 1)
                    )
                    .position(
                        x: centerX,
                        y: bottomPlateY - CGFloat(index) * stackVerticalStep
                    )
                    .contentShape(Rectangle())
                    .onTapGesture {
                        removePlate(id: plate.id)
                    }
                    .simultaneousGesture(dragGesture(cents: plate.cents, origin: .stack(plate.id)))
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Remove \(WeightDisplayFormatter.string(fromCents: plate.cents)) pounds")
                    .accessibilityHint("Double tap or drag this plate back to the tray")
                    .accessibilityAddTraits(.isButton)
                    .accessibilityIdentifier("setLogging.weightPicker.stackPlate.\(index)")
                    .accessibilityAction(.default) {
                        removePlate(id: plate.id)
                    }
                    .transition(.opacity)
            }

        }
    }

    private var totalCents: Int {
        placedPlates.reduce(0) { $0 + $1.cents }
    }

    private var plateCountSummary: String {
        let plateLabel = placedPlates.count == 1 ? "PLATE" : "PLATES"
        return "\(placedPlates.count) \(plateLabel.lowercased())"
    }

    private var stackAccessibilityValue: String {
        let plateLabel = placedPlates.count == 1 ? "plate" : "plates"
        return "\(WeightDisplayFormatter.string(fromCents: totalCents)) pounds, \(placedPlates.count) \(plateLabel)"
    }

    private var dropZoneIsTargeted: Bool {
        isTargeted && activeDrag?.origin.isTray == true
    }

    private var trayIsTargeted: Bool {
        isTargeted && activeDrag?.origin.isTray == false
    }

    private var interactionIsLocked: Bool {
        activeDrag != nil || pendingMutation != nil
    }

    private var shouldAnimate: Bool {
        let arguments = ProcessInfo.processInfo.arguments
        let captureOverride = arguments.contains("UI_TEST_ENABLE_PLATE_ANIMATIONS")
        return !reduceMotion
            && (!arguments.contains("UI_TEST_DISABLE_ANIMATIONS") || captureOverride)
    }

    private func dragGesture(cents: Int, origin: PlateDragOrigin) -> some Gesture {
        DragGesture(minimumDistance: 3, coordinateSpace: .named(Self.coordinateSpaceName))
            .onChanged { value in
                let isFirstDragUpdate = activeDrag == nil
                if isFirstDragUpdate {
                    beginActiveDrag(cents: cents, origin: origin)
                }
                guard activeDrag?.origin == origin,
                      activeDrag?.cents == cents,
                      activeDrag?.acceptsGestureUpdates == true
                else { return }
                guard !isFirstDragUpdate else { return }
                if let sourceLocation = activeDrag?.sourceLocation {
                    activeDrag?.location = CGPoint(
                        x: sourceLocation.x + value.translation.width,
                        y: sourceLocation.y + value.translation.height
                    )
                }

                let targetFrame = origin.isTray ? dropZoneFrame : trayFrame
                let nowTargeted = targetFrame.contains(value.location)
                    || directionalDropThresholdReached(for: origin, translation: value.translation)
                if nowTargeted != isTargeted {
                    setTargeted(nowTargeted)
                    if nowTargeted {
                        selectionFeedback.selectionChanged()
                    }
                }
            }
            .onEnded { value in
                guard activeDrag?.origin == origin,
                      activeDrag?.cents == cents,
                      activeDrag?.acceptsGestureUpdates == true
                else { return }
                activeDrag?.acceptsGestureUpdates = false
                let targetFrame = origin.isTray ? dropZoneFrame : trayFrame
                let completedDrop = targetFrame.contains(value.location)
                    || directionalDropThresholdReached(for: origin, translation: value.translation)

                if completedDrop {
                    switch origin {
                    case .tray:
                        landActiveTrayPlate(cents: cents)
                    case .stack(let id):
                        returnActiveStackPlateToTray(id: id, cents: cents)
                    }
                } else {
                    returnActivePlateToSource()
                }
            }
    }

    private func beginActiveDrag(cents: Int, origin: PlateDragOrigin) {
        guard activeDrag == nil else { return }
        onInteractionChanged(true)
        let token = origin.plateID ?? UUID()
        let sourceLocation = origin.isTray
            ? trayLocation(for: cents)
            : stackLocation(for: token)

        liftFeedback.impactOccurred(intensity: 0.72)
        activeDrag = ActivePlateDrag(
            id: token,
            cents: cents,
            origin: origin,
            sourceLocation: sourceLocation,
            location: sourceLocation,
            pose: origin.isTray ? .tray : .stacked,
            hidesTraySource: origin.isTray,
            acceptsGestureUpdates: true
        )

        DispatchQueue.main.async {
            guard activeDrag?.id == token,
                  activeDrag?.acceptsGestureUpdates == true
            else { return }
            withAnimation(shouldAnimate ? .spring(response: 0.19, dampingFraction: 0.9) : nil) {
                activeDrag?.pose = .dragging
            }
        }
    }

    private func addTappedPlate(cents: Int) {
        guard !interactionIsLocked else { return }
        addPlate(cents: cents)
    }

    private func landActiveTrayPlate(cents: Int) {
        guard let activeDrag, activeDrag.origin.isTray else { return }
        let token = activeDrag.id
        let plate = PlacedWeightPlate(id: token, cents: cents)
        let projectedPlates = placedPlates + [plate]

        pendingMutation = .addition(plate)
        setTargeted(false)

        animateActivePlate(
            token: token,
            to: stackLocation(for: token, in: projectedPlates),
            pose: .stacked
        ) {
            commitPendingMutation(token: token)
        }
    }

    private func returnActiveStackPlateToTray(id: UUID, cents: Int) {
        guard let activeDrag, activeDrag.id == id,
              placedPlates.contains(where: { $0.id == id })
        else { return }

        pendingMutation = .removal(id: id)
        setTargeted(false)

        let token = activeDrag.id
        animateActivePlate(
            token: token,
            to: trayLocation(for: cents),
            pose: .tray
        ) {
            commitPendingMutation(token: token)
        }
    }

    private func returnActivePlateToSource() {
        guard let activeDrag else { return }
        let token = activeDrag.id
        setTargeted(false)

        animateActivePlate(
            token: token,
            to: activeDrag.sourceLocation,
            pose: activeDrag.origin.isTray ? .tray : .stacked
        ) {
            finishActiveDrag(token: token)
        }
    }

    private func finishActiveDrag(
        token: UUID,
        revealLandingPlate: Bool = false,
        completion: @escaping () -> Void = { }
    ) {
        guard activeDrag?.id == token else { return }

        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            if revealLandingPlate {
                landingPlateID = nil
            }
            activeDrag = nil
        }
        completion()
    }

    private func animateActivePlate(
        token: UUID,
        to location: CGPoint,
        pose: WeightPlatePose,
        completion: @escaping () -> Void
    ) {
        guard activeDrag?.id == token else { return }
        guard shouldAnimate else {
            activeDrag?.location = location
            activeDrag?.pose = pose
            completion()
            return
        }

        let approachOffset: CGFloat = pose == .stacked ? -8 : 8
        let approachLocation = CGPoint(x: location.x, y: location.y + approachOffset)

        withAnimation(
            .smooth(duration: 0.22),
            completionCriteria: .logicallyComplete
        ) {
            activeDrag?.location = approachLocation
            activeDrag?.pose = .dragging
        } completion: {
            guard activeDrag?.id == token else { return }
            if pose == .tray {
                activeDrag?.hidesTraySource = true
            }
            withAnimation(
                .spring(response: 0.2, dampingFraction: 0.9),
                completionCriteria: .logicallyComplete
            ) {
                activeDrag?.location = location
                activeDrag?.pose = pose
            } completion: {
                guard activeDrag?.id == token else { return }
                completion()
            }
        }
    }

    private func addPlate(cents: Int) {
        let plate = PlacedWeightPlate(cents: cents)
        placedPlates.append(plate)
        updateBoundWeight()
        placementFeedback.impactOccurred(intensity: 0.9)
    }

    private func removePlate(id: UUID) {
        guard !interactionIsLocked else { return }
        guard let index = placedPlates.firstIndex(where: { $0.id == id }) else { return }
        _ = withAnimation(shouldAnimate ? .spring(response: 0.28, dampingFraction: 0.78) : nil) {
            placedPlates.remove(at: index)
        }
        updateBoundWeight()
        placementFeedback.impactOccurred(intensity: 0.72)
    }

    private func clearPlates() {
        guard !interactionIsLocked else { return }
        withAnimation(shouldAnimate ? .easeOut(duration: 0.2) : nil) {
            placedPlates.removeAll()
        }
        updateBoundWeight()
        placementFeedback.impactOccurred(intensity: 0.72)
    }

    private func updateBoundWeight() {
        weightInLbs = Double(totalCents) / 100
    }

    private func commitPendingMutation(token: UUID) {
        guard activeDrag?.id == token, let pendingMutation else { return }

        switch pendingMutation {
        case .addition(let plate):
            landingPlateID = plate.id
            placementFeedback.impactOccurred(intensity: 0.9)
        case .removal:
            placementFeedback.impactOccurred(intensity: 0.72)
        }

        self.pendingMutation = nil
        guard shouldAnimate else {
            var transaction = Transaction(animation: nil)
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                apply(pendingMutation)
                landingPlateID = nil
                activeDrag = nil
            }
            return
        }

        withAnimation(.easeOut(duration: 0.14), completionCriteria: .logicallyComplete) {
            apply(pendingMutation)
        } completion: {
            guard activeDrag?.id == token else { return }
            finishActiveDrag(
                token: token,
                revealLandingPlate: pendingMutation.isAddition
            )
        }
    }

    private func commitPendingMutationImmediately() {
        guard let pendingMutation else { return }
        self.pendingMutation = nil
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            apply(pendingMutation)
            landingPlateID = nil
            activeDrag = nil
        }
    }

    private func apply(_ mutation: PendingPlateMutation) {
        switch mutation {
        case .addition(let plate):
            guard !placedPlates.contains(where: { $0.id == plate.id }) else { return }
            placedPlates.append(plate)
        case .removal(let id):
            guard let index = placedPlates.firstIndex(where: { $0.id == id }) else { return }
            placedPlates.remove(at: index)
        }
        updateBoundWeight()
    }

    private func rebuildPlateStack(from weight: Double) {
        var remainingCents = Int((max(0, weight) * 100).rounded())
        var rebuilt: [PlacedWeightPlate] = []

        for denomination in Self.denominations {
            while remainingCents >= denomination, rebuilt.count < 40 {
                rebuilt.append(PlacedWeightPlate(cents: denomination))
                remainingCents -= denomination
            }
        }

        if remainingCents > 0 {
            rebuilt.append(PlacedWeightPlate(cents: remainingCents))
        }

        placedPlates = rebuilt
    }

    private func trayPlateOpacity(for cents: Int) -> Double {
        guard let activeDrag, activeDrag.cents == cents else { return 1 }
        return activeDrag.hidesTraySource ? 0 : 1
    }

    private func isDraggingStackPlate(_ id: UUID) -> Bool {
        guard let activeDrag else { return false }
        if case .stack(let activeID) = activeDrag.origin {
            return activeID == id
        }
        return false
    }

    private func directionalDropThresholdReached(
        for origin: PlateDragOrigin,
        translation: CGSize
    ) -> Bool {
        if origin.isTray {
            return translation.height > 90
        }
        return translation.height < -70
    }

    private func trayLocation(for cents: Int) -> CGPoint {
        if let plateFrame = trayPlateFrames[cents], !plateFrame.isEmpty {
            return CGPoint(x: plateFrame.midX, y: plateFrame.midY)
        }

        guard let index = Self.denominations.firstIndex(of: cents) else {
            return CGPoint(x: pickerSize.width / 2, y: fallbackTrayCenterY)
        }
        if !trayFrame.isEmpty {
            let slotWidth = trayFrame.width / CGFloat(Self.denominations.count)
            return CGPoint(
                x: trayFrame.minX + slotWidth * (CGFloat(index) + 0.5),
                y: trayFrame.midY
            )
        }

        let pickerWidth = max(pickerSize.width, 320)
        let trayContentMinX = pickerHorizontalPadding
        let trayContentWidth = max(0, pickerWidth - trayContentMinX * 2)
        let slotWidth = trayContentWidth / CGFloat(Self.denominations.count)
        return CGPoint(
            x: trayContentMinX + slotWidth * (CGFloat(index) + 0.5),
            y: fallbackTrayCenterY
        )
    }

    private func stackLocation(
        for id: UUID,
        in plates: [PlacedWeightPlate]? = nil
    ) -> CGPoint {
        let visiblePlates = Array((plates ?? placedPlates).suffix(3))
        let visibleIndex = visiblePlates.firstIndex(where: { $0.id == id })
            ?? max(0, visiblePlates.count - 1)
        if !dropZoneFrame.isEmpty {
            return CGPoint(
                x: dropZoneFrame.midX,
                y: dropZoneFrame.maxY
                    - stackBottomInset
                    - CGFloat(visibleIndex) * stackVerticalStep
            )
        }

        let pickerWidth = max(pickerSize.width, 320)
        return CGPoint(
            x: pickerWidth / 2,
            y: max(0, pickerSize.height - stackBottomInset - fallbackStackBottomAdjustment)
                - CGFloat(visibleIndex) * stackVerticalStep
        )
    }

    private var dropSurfaceColor: Color {
        WorkoutFormHardware.moldedSurface(for: colorScheme)
    }

    private var compactLayout: Bool {
        verticalSizeClass == .compact
    }

    private var pickerHorizontalPadding: CGFloat {
        compactLayout ? 8 : 10
    }

    private var pickerVerticalPadding: CGFloat {
        compactLayout ? 4 : 6
    }

    private var pickerSectionSpacing: CGFloat {
        compactLayout ? 4 : 6
    }

    private var traySectionSpacing: CGFloat {
        2
    }

    private var trayHeaderHeight: CGFloat {
        if dynamicTypeSize.isAccessibilitySize {
            return compactLayout ? 44 : 60
        }
        return 44
    }

    private var trayTitleFont: Font {
        if compactLayout && dynamicTypeSize.isAccessibilitySize {
            return .caption.weight(.bold)
        }
        return Font.headline.weight(.bold)
    }

    private var trayCardHeight: CGFloat {
        if dynamicTypeSize.isAccessibilitySize && !compactLayout { return 120 }
        return compactLayout ? 82 : 104
    }

    private var dropZoneHeight: CGFloat {
        let trayHeight = trayHeaderHeight + traySectionSpacing + trayCardHeight
        let remainingHeight = editorHeight
            - pickerVerticalPadding * 2
            - pickerSectionSpacing
            - trayHeight
        return max(104, remainingHeight)
    }

    private var stackBottomInset: CGFloat {
        if dynamicTypeSize.isAccessibilitySize && !compactLayout { return 84 }
        return compactLayout ? 44 : 52
    }

    private var stackVerticalStep: CGFloat {
        compactLayout ? 10 : 12
    }

    private var fallbackTrayCenterY: CGFloat {
        compactLayout ? 96 : 105
    }

    private var fallbackStackBottomAdjustment: CGFloat {
        compactLayout ? 26 : 10
    }

    private func setTargeted(_ targeted: Bool) {
        withAnimation(.easeOut(duration: reduceMotion ? 0 : 0.12)) {
            isTargeted = targeted
        }
    }

    private func sourceCardWidth(for cents: Int) -> CGFloat {
        switch cents {
        case 4_500...: return 93
        case 2_500..<4_500: return 87
        case 1_000..<2_500: return 81
        default: return 74
        }
    }

    private func sourceCardScale(for availableWidth: CGFloat) -> CGFloat {
        let totalSpacing: CGFloat = 6 * CGFloat(Self.denominations.count - 1)
        let totalBaseWidth = Self.denominations.reduce(CGFloat.zero) {
            $0 + sourceCardWidth(for: $1)
        }
        guard totalBaseWidth > 0 else { return 1 }
        return max(0.82, (availableWidth - totalSpacing) / totalBaseWidth)
    }

    private var sourcePlateStageHeight: CGFloat {
        (plateDiameter(for: 4_500) + plateEdgeDepth(for: 4_500))
            * WeightPlatePose.tray.presentationScale
    }

    private func plateDiameter(for cents: Int) -> CGFloat {
        let portraitDiameter: CGFloat
        switch cents {
        case 4_500...: portraitDiameter = 88
        case 2_500..<4_500: portraitDiameter = 78
        case 1_000..<2_500: portraitDiameter = 67
        case 500..<1_000: portraitDiameter = 56
        default: portraitDiameter = 56
        }
        return portraitDiameter * (compactLayout ? 0.7 : 0.9)
    }

    private func plateEdgeDepth(for cents: Int) -> CGFloat {
        let portraitDepth: CGFloat
        switch cents {
        case 4_500...: portraitDepth = 8
        case 2_500..<4_500: portraitDepth = 7
        case 1_000..<2_500: portraitDepth = 6
        default: portraitDepth = 5
        }
        return portraitDepth * (compactLayout ? 0.7 : 0.9)
    }

    private func identifierSuffix(for cents: Int) -> String {
        WeightDisplayFormatter.string(fromCents: cents).replacingOccurrences(of: ".", with: "_")
    }
}

private struct PlacedWeightPlate: Identifiable, Equatable {
    let id: UUID
    let cents: Int

    init(id: UUID = UUID(), cents: Int) {
        self.id = id
        self.cents = cents
    }
}

private enum PlateDragOrigin: Equatable {
    case tray
    case stack(UUID)

    var isTray: Bool {
        if case .tray = self { return true }
        return false
    }

    var plateID: UUID? {
        if case .stack(let id) = self { return id }
        return nil
    }
}

private struct ActivePlateDrag {
    let id: UUID
    let cents: Int
    let origin: PlateDragOrigin
    let sourceLocation: CGPoint
    var location: CGPoint
    var pose: WeightPlatePose
    var hidesTraySource: Bool
    var acceptsGestureUpdates: Bool
}

private enum PendingPlateMutation {
    case addition(PlacedWeightPlate)
    case removal(id: UUID)

    var isAddition: Bool {
        if case .addition = self { return true }
        return false
    }
}

private enum WeightPlatePose: Equatable {
    case dragging
    case tray
    case stacked

    var pitch: Double {
        switch self {
        case .dragging, .tray: return 0
        case .stacked: return 71
        }
    }

    var yaw: Double {
        switch self {
        case .tray: return -45
        case .dragging, .stacked: return 0
        }
    }

    var edgeOffset: CGSize {
        switch self {
        case .tray: return CGSize(width: 0.9, height: 0.12)
        case .dragging: return CGSize(width: 0, height: 0.2)
        case .stacked: return CGSize(width: 0, height: 0.72)
        }
    }

    var presentationScale: CGFloat {
        switch self {
        case .tray: return 0.93
        case .dragging: return 1.01
        case .stacked: return 1.58
        }
    }

    var opticalWidthScale: CGFloat {
        switch self {
        case .tray: return 1.22
        case .dragging, .stacked: return 1
        }
    }

    var shadowElevation: FormShadowElevation? {
        switch self {
        case .dragging: return .floating
        case .tray: return .control
        case .stacked: return nil
        }
    }
}

private struct PlateTrayFramePreferenceKey: PreferenceKey {
    static var defaultValue: CGRect = .zero
    static func reduce(value: inout CGRect, nextValue: () -> CGRect) {
        value = nextValue()
    }
}

private struct TrayPlateFramesPreferenceKey: PreferenceKey {
    static var defaultValue: [Int: CGRect] = [:]

    static func reduce(value: inout [Int: CGRect], nextValue: () -> [Int: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

private struct PlateDropZoneFramePreferenceKey: PreferenceKey {
    static var defaultValue: CGRect = .zero
    static func reduce(value: inout CGRect, nextValue: () -> CGRect) {
        value = nextValue()
    }
}

private struct WeightPlate3D: View {
    let cents: Int
    let diameter: CGFloat
    let edgeDepth: CGFloat
    let pose: WeightPlatePose

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack {
            CircularPlateShape()
                .fill(
                    LinearGradient(
                        colors: [
                            colorScheme == .dark
                                ? Color(red: 0.19, green: 0.198, blue: 0.2)
                                : Color(red: 0.17, green: 0.178, blue: 0.18),
                            Color(red: 0.07, green: 0.073, blue: 0.074),
                            Color(red: 0.025, green: 0.027, blue: 0.028),
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay {
                    CircularPlateShape()
                        .strokeBorder(
                            LinearGradient(
                                colors: [
                                    .white.opacity(
                                        pose == .stacked
                                            ? 0.48
                                            : (colorScheme == .dark ? 0.2 : 0.14)
                                    ),
                                    .black.opacity(pose == .stacked ? 0.66 : 0.78),
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 1
                        )
                }
                .offset(
                    x: edgeDepth * pose.edgeOffset.width,
                    y: edgeDepth * pose.edgeOffset.height
                )

            CircularPlateShape()
                .fill(
                    LinearGradient(
                        colors: [
                            colorScheme == .dark
                                ? Color(red: 0.225, green: 0.232, blue: 0.234)
                                : Color(red: 0.205, green: 0.211, blue: 0.213),
                            colorScheme == .dark
                                ? Color(red: 0.15, green: 0.155, blue: 0.157)
                                : Color(red: 0.14, green: 0.145, blue: 0.147),
                            colorScheme == .dark
                                ? Color(red: 0.09, green: 0.094, blue: 0.096)
                                : Color(red: 0.082, green: 0.086, blue: 0.088),
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )

            CircularPlateShape()
                .fill(
                    RadialGradient(
                        colors: [
                            .white.opacity(colorScheme == .dark ? 0.095 : 0.075),
                            .clear,
                            .black.opacity(0.16),
                        ],
                        center: UnitPoint(x: 0.3, y: 0.22),
                        startRadius: 2,
                        endRadius: diameter * 0.72
                    )
                )

            RubberPlateTexture(seed: cents)
                .clipShape(CircularPlateShape().inset(by: diameter * 0.035))
                .opacity(colorScheme == .dark ? 0.42 : 0.5)

            CircularPlateShape()
                .strokeBorder(
                    LinearGradient(
                        colors: [
                            .white.opacity(
                                pose == .stacked
                                    ? 0.58
                                    : (colorScheme == .dark ? 0.34 : 0.27)
                            ),
                            .white.opacity(pose == .stacked ? 0.17 : 0.08),
                            .black.opacity(pose == .stacked ? 0.62 : 0.72),
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: max(1.15, diameter * 0.018)
                )
                .padding(diameter * 0.025)

            CircularPlateShape()
                .strokeBorder(
                    LinearGradient(
                        colors: [
                            .white.opacity(
                                pose == .stacked
                                    ? 0.3
                                    : (colorScheme == .dark ? 0.15 : 0.12)
                            ),
                            .black.opacity(0.5),
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: max(0.8, diameter * 0.012)
                )
                .padding(diameter * 0.105)

            CircularPlateShape()
                .strokeBorder(
                    LinearGradient(
                        colors: [
                            Color.black.opacity(0.46),
                            Color.white.opacity(colorScheme == .dark ? 0.1 : 0.075),
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: max(0.8, diameter * 0.015)
                )
                .padding(diameter * 0.19)

            MoldedPlateMarkings(
                value: WeightDisplayFormatter.string(fromCents: cents),
                diameter: diameter,
                emphasized: pose == .stacked
            )

            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [
                                colorScheme == .dark
                                    ? WorkoutFormHardware.aluminum.opacity(0.9)
                                    : WorkoutFormHardware.aluminum.opacity(0.82),
                                Color(white: 0.24),
                                colorScheme == .dark
                                    ? Color(white: 0.5)
                                    : Color(white: 0.44),
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .overlay {
                        Circle()
                            .strokeBorder(
                                LinearGradient(
                                    colors: [.white.opacity(0.4), .black.opacity(0.68)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                lineWidth: 0.9
                            )
                    }
                    .formShadow(elevation: .contact)

                Circle()
                    .fill(
                        RadialGradient(
                            colors: [Color(white: 0.09), Color(white: 0.012)],
                            center: UnitPoint(x: 0.42, y: 0.37),
                            startRadius: 1,
                            endRadius: diameter * 0.1
                        )
                    )
                    .frame(width: diameter * 0.145, height: diameter * 0.145)
                    .overlay {
                        Circle()
                            .strokeBorder(
                                LinearGradient(
                                    colors: [.black.opacity(0.8), .white.opacity(0.24)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                lineWidth: 0.9
                            )
                    }
            }
                .frame(width: diameter * 0.295, height: diameter * 0.295)
        }
        .frame(width: diameter, height: diameter)
        .frame(width: diameter + edgeDepth, height: diameter + edgeDepth)
        .compositingGroup()
        .scaleEffect(pose.presentationScale)
        .scaleEffect(x: pose.opticalWidthScale, y: 1)
        .rotation3DEffect(
            .degrees(pose.yaw),
            axis: (x: 0, y: 1, z: 0),
            anchor: .center,
            perspective: 0.32
        )
        .rotation3DEffect(
            .degrees(pose.pitch),
            axis: (x: 1, y: 0, z: 0),
            anchor: .center,
            perspective: 0.32
        )
        .formShadow(elevation: pose.shadowElevation)
    }
}

private struct CircularPlateShape: InsettableShape {
    private var insetAmount: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let side = min(rect.width, rect.height) - insetAmount * 2
        guard side > 0 else { return Path() }

        let circleRect = CGRect(
            x: rect.midX - side / 2,
            y: rect.midY - side / 2,
            width: side,
            height: side
        )
        return Path(ellipseIn: circleRect)
    }

    func inset(by amount: CGFloat) -> CircularPlateShape {
        var shape = self
        shape.insetAmount += amount
        return shape
    }
}

private struct RubberPlateTexture: View {
    let seed: Int

    var body: some View {
        Canvas { context, size in
            for index in 0..<48 {
                let xValue = (index * 37 + seed / 25) % 101
                let yValue = (index * 61 + seed / 10) % 103
                let x = CGFloat(xValue) / 100 * size.width
                let y = CGFloat(yValue) / 102 * size.height
                let dotSize = 0.55 + CGFloat((index + seed) % 3) * 0.2
                let color = index.isMultiple(of: 4)
                    ? Color.white.opacity(0.08)
                    : Color.black.opacity(0.13)
                context.fill(
                    Path(
                        ellipseIn: CGRect(
                            x: x - dotSize / 2,
                            y: y - dotSize / 2,
                            width: dotSize,
                            height: dotSize
                        )
                    ),
                    with: .color(color)
                )
            }

            for index in 0..<2 {
                let startX = CGFloat((index * 29 + seed / 50) % 83) / 100 * size.width
                let startY = CGFloat((index * 47 + seed / 20) % 89) / 100 * size.height
                var scratch = Path()
                scratch.move(to: CGPoint(x: startX, y: startY))
                scratch.addLine(
                    to: CGPoint(
                        x: min(size.width, startX + size.width * 0.09),
                        y: min(size.height, startY + size.height * 0.025)
                    )
                )
                context.stroke(
                    scratch,
                    with: .color(Color.white.opacity(0.055)),
                    lineWidth: 0.5
                )
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct MoldedPlateMarkings: View {
    let value: String
    let diameter: CGFloat
    let emphasized: Bool

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(spacing: 0) {
            marking(size: max(7.5, diameter * 0.115))
            Spacer(minLength: 0)
            marking(size: max(8.5, diameter * 0.16))
        }
        .frame(width: diameter * 0.56, height: diameter * 0.7)
        .accessibilityHidden(true)
    }

    private func marking(size: CGFloat) -> some View {
        Text(value)
            .font(
                .system(size: size, weight: .heavy, design: .rounded)
                    .monospacedDigit()
            )
            .foregroundStyle(
                WorkoutFormHardware.bone.opacity(
                    emphasized
                        ? (colorScheme == .dark ? 0.88 : 0.82)
                        : (colorScheme == .dark ? 0.64 : 0.56)
                )
            )
            .shadow(
                color: .white.opacity(emphasized ? 0.24 : 0.14),
                radius: 0,
                x: -0.55,
                y: -0.55
            )
            .shadow(color: .black.opacity(0.82), radius: 0.55, x: 0.75, y: 0.85)
    }
}

#Preview {
    VStack {
        Spacer()
        WeightPlatePicker(weightInLbs: .constant(36.25))
    }
    .background(Color(.systemBackground))
}
