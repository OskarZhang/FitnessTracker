import SwiftUI
import UIKit

struct WeightPlatePicker: View {
    private static let coordinateSpaceName = "weightPlatePickerSpace"

    @Binding private var weightInLbs: Double
    private let editorHeight: CGFloat
    private let onInteractionChanged: (Bool) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @State private var stack = WeightPlateStack()
    @State private var transfers: [PlateTransfer] = []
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
                ForEach(transfers) { transfer in
                    transferView(transfer)
                }
                if let activeDrag {
                    let trayScale = min(1, sourceCardScale(for: pickerSize.width - pickerHorizontalPadding * 2))
                    WeightPlate3D(
                        cents: activeDrag.cents,
                        diameter: plateDiameter(for: activeDrag.cents),
                        edgeDepth: plateEdgeDepth(for: activeDrag.cents),
                        pose: activeDrag.pose
                    )
                        .scaleEffect(activeDrag.pose == .tray ? trayScale : 1)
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
            stack = WeightPlateStack(pounds: weightInLbs)
            liftFeedback.prepare()
            placementFeedback.prepare()
            selectionFeedback.prepare()
        }
        .onChange(of: weightInLbs) { _, newValue in
            let newCents = WeightPlateStack.cents(fromPounds: newValue)
            guard newCents != stack.totalCents, activeDrag == nil else { return }
            transfers.removeAll()
            stack = WeightPlateStack(pounds: newValue)
        }
        .onChange(of: interactionIsLocked) { _, isLocked in
            onInteractionChanged(isLocked)
        }
        .onDisappear {
            transfers.removeAll()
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
                let plateScale = min(1, cardScale)

                HStack(spacing: 6) {
                    ForEach(WeightPlateStack.denominations, id: \.self) { cents in
                        VStack(spacing: 3) {
                            trayPlate(cents: cents, scale: plateScale)

                            Text("\(WeightDisplayFormatter.string(fromCents: cents)) lb")
                                .font(
                                    (compactLayout ? Font.caption2 : Font.subheadline)
                                        .weight(.bold)
                                        .monospacedDigit()
                                )
                                .foregroundStyle(.primary)
                                .monospacedDigit()
                                .lineLimit(1)
                                .minimumScaleFactor(0.65)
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
                        .animation(shouldAnimate ? .easeOut(duration: 0.14) : nil, value: trayIsTargeted)
                }
                .onGeometryChange(for: CGRect.self) {
                    $0.frame(in: .named(Self.coordinateSpaceName))
                } action: { trayFrame = $0 }
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Plate tray")
                .accessibilityIdentifier("setLogging.weightPicker.tray")
            }
            .frame(height: trayCardHeight)
        }
    }

    private func trayPlate(cents: Int, scale: CGFloat) -> some View {
        let diameter = plateDiameter(for: cents) * scale
        let inTransit = transfers.contains { $0.plate.cents == cents }
        let reveal = trayPlateReveal(for: cents, diameter: diameter, inTransit: inTransit)
        let depth = reduceMotion ? 0 : 1 - reveal

        return WeightPlate3D(
            cents: cents,
            diameter: diameter,
            edgeDepth: plateEdgeDepth(for: cents) * scale,
            pose: .tray
        )
        .formShadow(elevation: .control)
        .compositingGroup()
        .scaleEffect(1 - depth * 0.14)
        .offset(x: diameter * depth * 0.08, y: -diameter * depth * 0.05)
        .opacity(1 - (1 - reveal) * (1 - reveal))
        .animation(shouldAnimate ? .smooth(duration: 0.3) : nil, value: inTransit)
        // Measure the slot, independent of the plate moving forward in it.
        .frame(height: sourcePlateStageHeight * scale)
        .onGeometryChange(for: CGRect.self) {
            $0.frame(in: .named(Self.coordinateSpaceName))
        } action: { trayPlateFrames[cents] = $0 }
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
        .disabled(stack.plates.isEmpty || interactionIsLocked)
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
                        Text("\(WeightDisplayFormatter.string(fromCents: stack.totalCents)) lb")
                            .font(.headline.weight(.bold).monospacedDigit())
                            .foregroundStyle(.primary)
                            .monospacedDigit()
                            .contentTransition(.numericText(value: stack.pounds))
                            .animation(shouldAnimate ? .smooth(duration: 0.26) : nil, value: stack.totalCents)

                        Spacer(minLength: 12)

                        Text(plateCountSummary)
                            .font(.caption.weight(.bold).monospacedDigit())
                            .tracking(0.7)
                            .foregroundStyle(.secondary)
                    }
                        .lineLimit(1)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("Selected weight")
                        .accessibilityValue(WeightDisplayFormatter.string(fromCents: stack.totalCents))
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
            .onGeometryChange(for: CGRect.self) {
                $0.frame(in: .named(Self.coordinateSpaceName))
            } action: { dropZoneFrame = $0 }
        }
        .frame(height: dropZoneHeight)
        .overlay {
            RoundedRectangle(cornerRadius: FormLayoutMetrics.cardCornerRadius, style: .continuous)
                .strokeBorder(FormPalette.hairline(for: colorScheme), lineWidth: 1)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    @ViewBuilder
    private func plateStack(in size: CGSize) -> some View {
        let centerX = size.width / 2
        let bottomPlateY = size.height - stackBottomInset
        let visiblePlates = Array(stack.plates.suffix(3))
        let widestVisiblePlate = visiblePlates
            .map { plateDiameter(for: $0.cents) }
            .max() ?? 0

        ZStack {
            if visiblePlates.contains(where: { !isArriving($0.id) }) {
                Ellipse()
                    .fill(Color.black.opacity(colorScheme == .dark ? 0.26 : 0.12))
                    .frame(
                        width: widestVisiblePlate * WeightPlatePose.stacked.presentationScale(for: dynamicTypeSize) * 0.96,
                        height: max(14, widestVisiblePlate * 0.18)
                    )
                    .blur(radius: 8)
                    .position(x: centerX, y: bottomPlateY)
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
                        landingPlateID == plate.id || isArriving(plate.id)
                            ? 0
                            : (isDraggingStackPlate(plate.id) ? 0 : 1)
                    )
                    .position(
                        x: centerX,
                        y: size.height - stackInset(at: index, in: visiblePlates)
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
                    .transition(.asymmetric(insertion: .opacity, removal: .identity))
            }

        }
    }

    private var plateCountSummary: String {
        let plateLabel = stack.plates.count == 1 ? "plate" : "plates"
        return "\(stack.plates.count) \(plateLabel)"
    }

    private var stackAccessibilityValue: String {
        "\(WeightDisplayFormatter.string(fromCents: stack.totalCents)) pounds, \(plateCountSummary)"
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
                if activeDrag == nil {
                    beginActiveDrag(cents: cents, origin: origin)
                }
                guard activeDrag?.origin == origin,
                      activeDrag?.cents == cents,
                      activeDrag?.acceptsGestureUpdates == true
                else { return }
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
        transfers.removeAll { $0.plate.id == token }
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
            acceptsGestureUpdates: true
        )

        DispatchQueue.main.async {
            guard activeDrag?.id == token,
                  activeDrag?.acceptsGestureUpdates == true
            else { return }
            withAnimation(shouldAnimate ? .smooth(duration: 0.23) : nil) {
                activeDrag?.pose = .dragging
            }
        }
    }

    private func addTappedPlate(cents: Int) {
        guard !interactionIsLocked else { return }
        let plate = PlacedWeightPlate(cents: cents)
        // Log taps immediately. Each plate owns just its visual transfer, so a
        // second tap never waits for the first to land or writes to a later set.
        if canShowTransfer(cents) {
            transfers.append(PlateTransfer(plate: plate, removingFrom: nil))
        }
        withAnimation(shouldAnimate ? .smooth(duration: 0.25) : nil) {
            apply(.addition(plate))
        }
        let visibleIDs = stack.plates.suffix(3).map(\.id)
        transfers.removeAll { $0.isAddition && !visibleIDs.contains($0.plate.id) }
        if !isArriving(plate.id) { placementFeedback.impactOccurred(intensity: 0.9) }
    }

    private func canShowTransfer(_ cents: Int) -> Bool {
        shouldAnimate && WeightPlateStack.denominations.contains(cents)
    }

    private func isArriving(_ id: UUID) -> Bool {
        transfers.contains { $0.isAddition && $0.plate.id == id }
    }

    private func transferView(_ transfer: PlateTransfer) -> some View {
        let cents = transfer.plate.cents
        let trayScale = min(1, sourceCardScale(for: pickerSize.width - pickerHorizontalPadding * 2))
        return MovingPlate(
            cents: cents,
            diameter: plateDiameter(for: cents),
            edgeDepth: plateEdgeDepth(for: cents),
            trayScale: trayScale,
            tray: trayLocation(for: cents),
            stack: transfer.removingFrom ?? stackLocation(for: transfer.plate.id),
            adding: transfer.isAddition,
            progress: transfer.progress
        )
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .transition(.identity)
        .task {
            // Mount at the source before starting the first animated transaction.
            await Task.yield()
            guard !Task.isCancelled,
                  let index = transfers.firstIndex(where: { $0.id == transfer.id }) else { return }
            withAnimation(.linear(duration: transfer.isAddition ? 0.48 : 0.4)) {
                transfers[index].progress = 1
            } completion: {
                guard transfers.contains(where: { $0.id == transfer.id }) else { return }
                transfers.removeAll { $0.id == transfer.id }
                placementFeedback.impactOccurred(intensity: transfer.isAddition ? 0.9 : 0.65)
            }
        }
    }

    private func landActiveTrayPlate(cents: Int) {
        guard let activeDrag, activeDrag.origin.isTray else { return }
        let token = activeDrag.id
        let plate = PlacedWeightPlate(id: token, cents: cents)
        let projectedPlates = stack.plates + [plate]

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
              stack.plates.contains(where: { $0.id == id })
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

        // Carry through to the target without stopping above it for a second animation.
        let current = activeDrag?.location ?? location
        let distance = hypot(current.x - location.x, current.y - location.y)
        let duration = min(0.45, 0.34 + distance * 0.00065)
        withAnimation(
            .spring(duration: duration, bounce: 0.035),
            completionCriteria: .logicallyComplete
        ) {
            activeDrag?.location = location
            activeDrag?.pose = pose
        } completion: {
            guard activeDrag?.id == token else { return }
            completion()
        }
    }

    private func removePlate(id: UUID) {
        guard !interactionIsLocked, let plate = stack.plates.first(where: { $0.id == id }) else { return }
        let animateReturn = canShowTransfer(plate.cents) && !isArriving(id)
        transfers.removeAll { $0.plate.id == id }
        if animateReturn {
            transfers.append(PlateTransfer(plate: plate, removingFrom: stackLocation(for: id)))
        }
        withAnimation(shouldAnimate ? .smooth(duration: 0.24) : nil) {
            apply(.removal(id: id))
        }
        if !animateReturn { placementFeedback.impactOccurred(intensity: 0.72) }
    }

    private func clearPlates() {
        guard !interactionIsLocked else { return }
        transfers.removeAll()
        withAnimation(shouldAnimate ? .easeOut(duration: 0.2) : nil) {
            stack = WeightPlateStack()
        }
        weightInLbs = stack.pounds
        placementFeedback.impactOccurred(intensity: 0.72)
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
        if stack.apply(mutation) {
            weightInLbs = stack.pounds
        }
    }

    private func trayPlateReveal(for cents: Int, diameter: CGFloat, inTransit: Bool) -> CGFloat {
        guard let drag = activeDrag, drag.cents == cents else { return inTransit ? 0.55 : 1 }
        // At either endpoint the moving plate and its slot already match before
        // the drag overlay is removed. The landing spring drives both together.
        if drag.pose == .tray { return 0 }
        if drag.pose == .stacked { return 1 }
        guard shouldAnimate else { return drag.origin.isTray ? 0 : 1 }

        // Uncover the next plate in proportion to the actual pull. Reversing
        // direction or dragging a plate back into the tray retraces the motion.
        let tray = trayLocation(for: cents)
        let distance = hypot(drag.location.x - tray.x, drag.location.y - tray.y)
        let clearance = min(1, distance / diameter)
        let amount = clearance * clearance * (3 - 2 * clearance)
        return drag.origin.isTray ? amount * 0.62 : amount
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

        guard let index = WeightPlateStack.denominations.firstIndex(of: cents) else {
            return CGPoint(x: pickerSize.width / 2, y: fallbackTrayCenterY)
        }
        if !trayFrame.isEmpty {
            let slotWidth = trayFrame.width / CGFloat(WeightPlateStack.denominations.count)
            return CGPoint(
                x: trayFrame.minX + slotWidth * (CGFloat(index) + 0.5),
                y: trayFrame.midY
            )
        }

        let pickerWidth = max(pickerSize.width, 320)
        let trayContentMinX = pickerHorizontalPadding
        let trayContentWidth = max(0, pickerWidth - trayContentMinX * 2)
        let slotWidth = trayContentWidth / CGFloat(WeightPlateStack.denominations.count)
        return CGPoint(
            x: trayContentMinX + slotWidth * (CGFloat(index) + 0.5),
            y: fallbackTrayCenterY
        )
    }

    private func stackLocation(
        for id: UUID,
        in plates: [PlacedWeightPlate]? = nil
    ) -> CGPoint {
        let visiblePlates = Array((plates ?? stack.plates).suffix(3))
        let visibleIndex = visiblePlates.firstIndex(where: { $0.id == id })
            ?? max(0, visiblePlates.count - 1)
        let inset = stackInset(at: visibleIndex, in: visiblePlates)
        if !dropZoneFrame.isEmpty {
            return CGPoint(x: dropZoneFrame.midX, y: dropZoneFrame.maxY - inset)
        }

        let pickerWidth = max(pickerSize.width, 320)
        return CGPoint(
            x: pickerWidth / 2,
            y: max(0, pickerSize.height - inset - fallbackStackBottomAdjustment)
        )
    }

    private func stackInset(at index: Int, in plates: [PlacedWeightPlate]) -> CGFloat {
        let inset = stackBottomInset + CGFloat(index) * stackVerticalStep
        guard plates.indices.contains(index) else { return inset }
        // Keep the front rim visible when a wider plate sits on a narrower one.
        let diameter = plateDiameter(for: plates[index].cents)
        let widest = plates[index...].map { plateDiameter(for: $0.cents) }.max() ?? diameter
        return inset - WeightPlatePose.stacked.projectedRadius(diameter: widest - diameter, typeSize: dynamicTypeSize)
    }

    private var dropSurfaceColor: Color {
        FormPalette.molded(for: colorScheme)
    }

    private var compactLayout: Bool {
        editorHeight < SetLoggingEditorMetrics.standardHeight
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
        if dynamicTypeSize.isAccessibilitySize && !compactLayout { return 71 }
        return compactLayout ? 44 : 52
    }

    private var stackVerticalStep: CGFloat {
        compactLayout || dynamicTypeSize.isAccessibilitySize ? 10 : 12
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
        let totalSpacing: CGFloat = 6 * CGFloat(WeightPlateStack.denominations.count - 1)
        let totalBaseWidth = WeightPlateStack.denominations.reduce(CGFloat.zero) {
            $0 + sourceCardWidth(for: $1)
        }
        guard totalBaseWidth > 0 else { return 1 }
        // Narrow split panes must fit all four plates. Scale the illustrations
        // with their cards, while keeping the smallest card a full touch target.
        let smallestCardWidth = WeightPlateStack.denominations.map { sourceCardWidth(for: $0) }.min() ?? 74
        let minimumScale = FormLayoutMetrics.minimumHitTarget / smallestCardWidth
        return max(minimumScale, (availableWidth - totalSpacing) / totalBaseWidth)
    }

    private var sourcePlateStageHeight: CGFloat {
        (plateDiameter(for: 4_500) + plateEdgeDepth(for: 4_500))
            * WeightPlatePose.tray.presentationScale(for: dynamicTypeSize)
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

private struct PlateTransfer: Identifiable {
    let id = UUID()
    let plate: PlacedWeightPlate
    let removingFrom: CGPoint?
    var progress: CGFloat = 0

    var isAddition: Bool { removingFrom == nil }
}

private struct MovingPlate: View, Animatable {
    let cents: Int
    let diameter: CGFloat
    let edgeDepth: CGFloat
    let trayScale: CGFloat
    let tray: CGPoint
    var stack: CGPoint
    let adding: Bool
    var progress: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGPoint.AnimatableData> {
        get { AnimatablePair(progress, stack.animatableData) }
        set {
            progress = newValue.first
            stack.animatableData = newValue.second
        }
    }

    private func ease(_ value: CGFloat) -> CGFloat {
        let t = min(max(value, 0), 1)
        return t * t * (3 - 2 * t)
    }

    var body: some View {
        // Follow the same arc in reverse on removal. The rim turns toward the
        // viewer before the face pitches down onto the stack.
        let t = adding ? min(progress / 0.86, 1) : 1 - progress
        let travel = ease(t)
        let arc = 4 * travel * (1 - travel)
        let height = min(58, max(22, (stack.y - tray.y) * 0.39))
        let pose = WeightPlatePose(
            trayAmount: 1 - ease(t / 0.54),
            stackAmount: ease((t - 0.22) / 0.78)
        )
        let settle = adding ? sin(.pi * max(0, (progress - 0.86) / 0.14)) : 0
        let x = tray.x + (stack.x - tray.x) * travel
        let y = tray.y + (stack.y - tray.y) * travel - height * arc + 1.25 * settle
        let scale = 1 - (1 - trayScale) * pose.trayAmount
        WeightPlate3D(cents: cents, diameter: diameter, edgeDepth: edgeDepth, pose: pose)
            .scaleEffect(scale)
            .rotationEffect(.degrees((stack.x - tray.x) * 0.045 * arc))
            .position(x: x, y: y)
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
    var acceptsGestureUpdates: Bool
}

#Preview {
    VStack {
        Spacer()
        WeightPlatePicker(weightInLbs: .constant(36.25))
    }
    .background(Color(.systemBackground))
}
