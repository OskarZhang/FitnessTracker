import SwiftUI

private enum AntiqueBrass {
    private static func rgb(_ hex: UInt32) -> Color {
        Color(
            red: Double(hex >> 16) / 255,
            green: Double((hex >> 8) & 0xff) / 255,
            blue: Double(hex & 0xff) / 255
        )
    }

    private static let rubber = rgb(0x2b241e)
    static let face = [rubber, rgb(0x3b312a), rgb(0x352c25), rubber, rgb(0x191411)]
    static let darkFace = face.map { $0.mix(with: .white, by: 0.038) }
    static let highlight = rubber.mix(with: .white, by: 0.19)
    static let edge = rubber.mix(with: .white, by: 0.028)
    static let shadow = rubber.mix(with: .black, by: 0.38)
    static let underside = rubber.mix(with: .black, by: 0.68)
    static let sidewall = Gradient(colors: [underside, rubber, rgb(0x433830), rubber, underside])
    static let groove = rgb(0x100e0c)
    static let stamp = rgb(0xf1d3a9)
    static let sleeve = [0x775636, 0xcf9e68, 0xffebca, 0xeac48d, 0x9b6a42].map(rgb)
}

// The upright tray and horizontal stack are endpoints of the same pose.
// When both amounts are zero the plate is facing the user, ready to drag.
struct WeightPlatePose: Equatable {
    let trayAmount: CGFloat
    let stackAmount: CGFloat

    static let tray = Self(trayAmount: 1, stackAmount: 0)
    static let dragging = Self(trayAmount: 0, stackAmount: 0)
    static let stacked = Self(trayAmount: 0, stackAmount: 1)

    var pitch: Double { 62 * stackAmount }
    var yaw: Double { -45 * trayAmount }
    var edgeOffset: CGSize {
        CGSize(width: 0.9 * trayAmount, height: 0.2 - 0.08 * trayAmount - 0.2 * stackAmount)
    }
    var opticalWidthScale: CGFloat { 1 + 0.22 * trayAmount }
    var lift: CGFloat { max(0, 1 - trayAmount - stackAmount) }

    func presentationScale(for typeSize: DynamicTypeSize) -> CGFloat {
        // Leave room for the larger weight and plate count below the stack.
        let expansion: CGFloat = typeSize.isAccessibilitySize ? 0.28 : 0.57
        return 1.01 - 0.08 * trayAmount + expansion * stackAmount
    }

    func projectedRadius(diameter: CGFloat, typeSize: DynamicTypeSize) -> CGFloat {
        diameter / 2 * presentationScale(for: typeSize) * cos(pitch * .pi / 180)
    }

    func rim(_ upright: Double, _ flat: Double) -> Double {
        upright + (flat - upright) * stackAmount
    }
}

struct WeightPlate3D: View {
    let cents: Int
    let diameter: CGFloat
    let edgeDepth: CGFloat
    let pose: WeightPlatePose

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        // Extend the cylinder below the face. The top of the capsule remains
        // concentric with the face as the plate pitches onto the stack.
        let wall = edgeDepth * 2.18 * pose.stackAmount
        ZStack {
            Capsule()
                .fill(
                    LinearGradient(
                        gradient: AntiqueBrass.sidewall,
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay {
                    Capsule()
                        .fill(LinearGradient(gradient: AntiqueBrass.sidewall, startPoint: .leading, endPoint: .trailing))
                        .opacity(pose.stackAmount)
                }
                .overlay {
                    Capsule().strokeBorder(.black.opacity(0.6), lineWidth: diameter * 0.012)
                }
                .frame(width: diameter, height: diameter + wall)
                .offset(
                    x: edgeDepth * pose.edgeOffset.width,
                    y: edgeDepth * pose.edgeOffset.height + wall / 2
                )

            rubberFace
            MoldedPlateMarkings(cents: cents, diameter: diameter, stackAmount: pose.stackAmount, wall: wall)
            BrassPlateHub(diameter: diameter)
        }
        .frame(width: diameter, height: diameter)
        .frame(width: diameter + edgeDepth, height: diameter + edgeDepth)
        .compositingGroup()
        .scaleEffect(pose.presentationScale(for: dynamicTypeSize))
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
            perspective: 0
        )
        .shadow(
            color: .black.opacity((colorScheme == .dark ? 0.48 : 0.26) * pose.stackAmount),
            radius: 2.4
        )
        // Keep the same view hierarchy as the plate turns and touches down.
        .shadow(
            color: .black.opacity((colorScheme == .dark ? 0.38 : 0.16) * pose.lift),
            radius: 3 + 10 * pose.lift
        )
    }

    private var rubberFace: some View {
        let dark = colorScheme == .dark
        return ZStack {
            // Keep the rolled shoulder lit evenly around the full circumference.
            Circle()
                .fill(
                    RadialGradient(
                        colors: [AntiqueBrass.shadow, AntiqueBrass.edge, AntiqueBrass.highlight,
                                 AntiqueBrass.edge, AntiqueBrass.underside],
                        center: .center,
                        startRadius: diameter * 0.42, endRadius: diameter * 0.5
                    )
                )
                .overlay {
                    Circle().strokeBorder(
                        .white.opacity(pose.rim(0.12, 0.22)),
                        lineWidth: diameter * 0.016
                    )
                }

            Circle()
                .fill(
                    RadialGradient(
                        colors: dark ? AntiqueBrass.darkFace : AntiqueBrass.face,
                        center: .center,
                        startRadius: diameter * 0.15, endRadius: diameter * 0.423
                    )
                )
                .overlay {
                    Circle().strokeBorder(
                        .black.opacity(0.44),
                        lineWidth: diameter * 0.022
                    )
                }
                .padding(diameter * 0.077)

            RubberPlateTexture(seed: cents)
                .clipShape(Circle().inset(by: diameter * 0.025))
                .opacity(0.58)
        }
    }
}

private struct BrassPlateHub: View {
    let diameter: CGFloat

    var body: some View {
        ZStack {
            // Recessed rubber seat surrounding the brushed brass sleeve.
            Circle()
                .fill(
                    RadialGradient(
                        colors: [.black, AntiqueBrass.highlight],
                        center: .center, startRadius: diameter * 0.138, endRadius: diameter * 0.162
                    )
                )

            Circle()
                .fill(
                    RadialGradient(
                        colors: AntiqueBrass.sleeve,
                        center: .center, startRadius: diameter * 0.089, endRadius: diameter * 0.138
                    )
                )
                .overlay {
                    Circle().strokeBorder(.white.opacity(0.38), lineWidth: diameter * 0.007)
                }
                .padding(diameter * 0.024)

            Circle()
                .fill(
                    RadialGradient(
                        colors: [.black, Color(white: 0.045), Color(white: 0.15)],
                        center: .center, startRadius: diameter * 0.04, endRadius: diameter * 0.089
                    )
                )
                .overlay {
                    Circle().strokeBorder(
                        .black.opacity(0.72),
                        lineWidth: diameter * 0.012
                    )
                }
                .padding(diameter * 0.073)
        }
        .frame(width: diameter * 0.324, height: diameter * 0.324)
    }
}

struct RubberPlateTexture: View {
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
    let cents: Int
    let diameter: CGFloat
    let stackAmount: CGFloat
    let wall: CGFloat

    var body: some View {
        ZStack {
            Text(verbatim: "LB")
                .font(.system(size: diameter * 0.108, weight: .heavy, design: .rounded))
                .tracking(diameter * 0.012)
                .foregroundStyle(AntiqueBrass.stamp.opacity(0.72))
                .shadow(color: .black.opacity(0.72), radius: 0.65)
                .offset(y: -diameter * 0.28)

            // Carry the stamp onto the front rim so the next plate won't cover it.
            Text(WeightDisplayFormatter.string(fromCents: cents))
                .font(.system(size: diameter * 0.18, weight: .heavy, design: .rounded).monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.4)
                .frame(width: diameter * 0.43)
                .foregroundStyle(AntiqueBrass.stamp)
                .shadow(color: .black.opacity(0.72), radius: 0.75)
                .scaleEffect(x: 1 - 0.43 * stackAmount, y: 1 - 0.05 * stackAmount)
                .offset(y: diameter * (0.285 + 0.215 * stackAmount) + wall * 0.46)

            ForEach([-1.0, 1.0], id: \.self) { side in
                Circle()
                    .trim(from: 0.142, to: 0.358)
                    .stroke(
                        AntiqueBrass.groove,
                        style: StrokeStyle(lineWidth: diameter * 0.052, lineCap: .round)
                    )
                    .frame(width: diameter * 0.706, height: diameter * 0.706)
                    .rotationEffect(.degrees(86 * side))
                    .shadow(color: .white.opacity(0.17), radius: 0.65)
            }
        }
        .accessibilityHidden(true)
    }
}
