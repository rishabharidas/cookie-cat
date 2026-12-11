import AppKit
import CoreGraphics

/// Exact 2.5D KuroCat cat renderer adapted from chanke17/KuroCat (MIT License),
/// without the keyboard/mouse desk, and extended with wireless headphones & music notes.
final class CatRenderer {
    static let logicalSize = CGSize(width: 300, height: 260)

    private let seatAnchor = CGPoint(x: 150, y: 214)

    // KuroCat exact palette helpers
    private static let catBlack = NSColor(calibratedRed: 0.08, green: 0.08, blue: 0.10, alpha: 1.0)
    private static let catBlackPaw = NSColor(calibratedRed: 0.065, green: 0.065, blue: 0.085, alpha: 1.0)
    private static let catBlackCrease = NSColor(calibratedRed: 0.34, green: 0.48, blue: 0.40, alpha: 0.72) // signature mint-sage crease
    private static let whiskerDefault = NSColor(calibratedRed: 0.55, green: 0.56, blue: 0.60, alpha: 0.72)
    private static let lightOutline = NSColor(calibratedRed: 0.55, green: 0.45, blue: 0.36, alpha: 0.35)

    private func bodyColor(_ skin: SkinSpec) -> NSColor {
        switch skin.id {
        case .black: return Self.catBlack
        case .britishBlue: return NSColor(calibratedRed: 0.61, green: 0.645, blue: 0.69, alpha: 1.0)
        case .shorthair: return NSColor(calibratedRed: 0.96, green: 0.955, blue: 0.94, alpha: 1.0)
        case .white: return NSColor(calibratedRed: 0.97, green: 0.97, blue: 0.98, alpha: 1.0)
        case .orangeWhite: return NSColor(calibratedRed: 0.965, green: 0.955, blue: 0.935, alpha: 1.0)
        }
    }

    private func earTailColor(_ skin: SkinSpec) -> NSColor {
        switch skin.id {
        case .black: return Self.catBlack
        case .britishBlue: return NSColor(calibratedRed: 0.385, green: 0.415, blue: 0.455, alpha: 1.0)
        case .shorthair: return NSColor(calibratedRed: 0.68, green: 0.70, blue: 0.73, alpha: 1.0)
        case .white: return NSColor(calibratedRed: 0.95, green: 0.95, blue: 0.97, alpha: 1.0)
        case .orangeWhite: return NSColor(calibratedRed: 0.88, green: 0.68, blue: 0.46, alpha: 1.0)
        }
    }

    private func pawColor(_ skin: SkinSpec) -> NSColor {
        switch skin.id {
        case .black: return Self.catBlackPaw
        case .britishBlue: return NSColor(calibratedRed: 0.64, green: 0.675, blue: 0.72, alpha: 1.0)
        case .shorthair: return NSColor(calibratedRed: 0.96, green: 0.96, blue: 0.97, alpha: 1.0)
        case .white: return NSColor(calibratedRed: 0.99, green: 0.99, blue: 1.0, alpha: 1.0)
        case .orangeWhite: return NSColor(calibratedRed: 0.98, green: 0.97, blue: 0.95, alpha: 1.0)
        }
    }

    private func creaseColor(_ skin: SkinSpec) -> NSColor {
        switch skin.id {
        case .black: return Self.catBlackCrease
        case .britishBlue: return NSColor(calibratedRed: 0.298, green: 0.329, blue: 0.369, alpha: 0.52) // #4C545E85
        case .shorthair: return NSColor(calibratedRed: 0.36, green: 0.38, blue: 0.42, alpha: 0.65)
        case .white: return NSColor(calibratedRed: 0.62, green: 0.62, blue: 0.68, alpha: 0.65)
        case .orangeWhite: return NSColor(calibratedRed: 0.52, green: 0.34, blue: 0.18, alpha: 0.55)
        }
    }

    /// Projects a 3D point on KuroCat's head ellipsoid rotated by (yawRad, pitchRad).
    private func projectHead3D(
        x: CGFloat, y: CGFloat, z: CGFloat,
        yawRad: CGFloat, pitchRad: CGFloat
    ) -> (pt: CGPoint, z: CGFloat) {
        let cy = cos(yawRad), sy = sin(yawRad)
        let x1 = x * cy + z * sy
        let z1 = -x * sy + z * cy

        let cp = cos(pitchRad), sp = sin(pitchRad)
        let y2 = y * cp + z1 * sp
        let z2 = -y * sp + z1 * cp

        return (CGPoint(x: x1, y: y2), z2)
    }

    /// Returns true only when `localPoint` (in unscaled 300x260 coordinates) is on the actual cat head or body.
    static func hitTest(localPoint p: CGPoint, physics: CatPhysics) -> Bool {
        let headCenter = CGPoint(x: 150 + physics.headYaw * 7.5, y: 122 + physics.headBobY)
        let hdx = (p.x - headCenter.x) / 45.0
        let hdy = (p.y - headCenter.y) / 38.0
        if hdx * hdx + hdy * hdy <= 1.0 {
            return true
        }

        let bdx = (p.x - 150.0) / 48.0
        let bdy = (p.y - 178.0) / 52.0
        if bdx * bdx + bdy * bdy <= 1.0 {
            return true
        }
        return false
    }

    func draw(
        in ctx: CGContext,
        skin: SkinSpec,
        physics: CatPhysics,
        eyeTheme: EyeColorTheme = .chartreuse,
        showBorder: Bool = true,
        musicDevice: MusicDeviceStyle = .headphones
    ) {
        ctx.saveGState()

        let seatX = seatAnchor.x
        let seatY = seatAnchor.y
        let breath = sin(physics.breathPhase) * 1.6
        let bodyTilt = physics.headYaw * 0.06
            + sin(physics.musicBeatPhase * 0.5) * 0.025 * physics.musicLevel
            + physics.dragSwayAngle

        let headCenter = CGPoint(
            x: seatX + bodyTilt * 36.0 + physics.headYaw * 7.5 - physics.sleepLevel * 16.0,
            y: 122.0 + physics.headBobY + physics.headPitch * 4.8 + breath * 1.1
        )

        // 1. Tail (behind body when awake; wraps around front when curled into sleep donut!)
        if physics.sleepLevel <= 0.45 {
            drawTail(in: ctx, seatX: seatX, seatY: seatY, physics: physics, skin: skin, showBorder: showBorder)
        }

        // 2. 3D-Projected Ears (behind unified silhouette)
        drawEarsLayer(in: ctx, center: headCenter, physics: physics, skin: skin, showBorder: showBorder)

        // 3. Unified C1-Continuous Head + Neck + Pear Torso Silhouette
        drawUnifiedSilhouette(
            in: ctx,
            seatX: seatX,
            seatY: seatY,
            headCenter: headCenter,
            breath: breath,
            physics: physics,
            bodyTilt: bodyTilt,
            skin: skin,
            showBorder: showBorder
        )

        // 3.5 Fitted Wireless Headphone Band (behind eyes/features so band never covers eyes)
        if physics.musicLevel > 0.02 && musicDevice == .headphones {
            drawWirelessHeadband(in: ctx, center: headCenter, physics: physics, skin: skin, eyeTheme: eyeTheme)
        }

        // 4. 2.5D Turning Head Features: Luminous Eyes & Whiskers
        drawHeadFeatures(in: ctx, center: headCenter, physics: physics, skin: skin, eyeTheme: eyeTheme)

        // 5. Front Paws (Idle Sitting, locked to bodyTilt & squashY physics; tucked away in donut sleep)
        if physics.sleepLevel < 0.70 {
            ctx.saveGState()
            ctx.setAlpha(max(0.0, 1.0 - physics.sleepLevel * 1.5))
            drawFrontPaws(in: ctx, seatX: seatX, seatY: seatY, bodyTilt: bodyTilt, physics: physics, skin: skin, showBorder: showBorder)
            ctx.restoreGState()
        }

        // Wrapped donut tail drawn in front of lower body when curled up sleeping
        if physics.sleepLevel > 0.45 {
            drawTail(in: ctx, seatX: seatX, seatY: seatY, physics: physics, skin: skin, showBorder: showBorder)
        }

        // 6. Audio device visual (Wireless Headphone earcups OR Bluetooth Speaker beside Cookie)
        if physics.musicLevel > 0.02 {
            switch musicDevice {
            case .headphones:
                drawWirelessCups(in: ctx, center: headCenter, physics: physics, skin: skin, eyeTheme: eyeTheme)
            case .speaker:
                drawBluetoothSpeaker(in: ctx, seatX: seatX, seatY: seatY, physics: physics, eyeTheme: eyeTheme)
            }
        }

        // 7. Idle limb actions (paw-licking / ear-scratching)
        drawIdleLimbs(in: ctx, seatX: seatX, seatY: seatY, headCenter: headCenter, physics: physics, skin: skin)

        // 8. Floating particles (music notes, sparkles/hearts, sleep z)
        drawParticles(in: ctx, physics: physics)

        ctx.restoreGState()
    }

    // MARK: - Tail (KuroCat low sweep out to the right with upward curl)

    private func drawTail(in ctx: CGContext, seatX: CGFloat, seatY: CGFloat, physics: CatPhysics, skin: SkinSpec, showBorder: Bool) {
        let p = physics.tailPhase
        let hunt = physics.huntingLevel
        let sleep = physics.sleepLevel
        let wag1 = sin(p) * (8.0 + hunt * 5.5) * (1.0 - sleep * 0.85)
        let wag2 = cos(p * 1.3) * (6.0 + hunt * 4.5) * (1.0 - sleep * 0.85)
        let huntDrop = hunt * 14.0

        // Awake sweeping tail vs. curled-up donut tail wrapped snugly around the front/chin
        let awakeRoot = CGPoint(x: seatX + 34, y: seatY - 6)
        let awakeC1   = CGPoint(x: seatX + 64, y: seatY + 2 + wag1 * 0.35 + huntDrop * 0.4)
        let awakeC2   = CGPoint(x: seatX + 66 + wag2 * 0.4, y: seatY - 26 + wag1 * 0.7 + huntDrop)
        let awakeTip  = CGPoint(x: seatX + 91 + wag2 * 0.5, y: seatY - 30 + wag1 * 0.85 + huntDrop)

        let sleepRoot = CGPoint(x: seatX + 52, y: seatY - 10)
        let sleepC1   = CGPoint(x: seatX + 66, y: seatY + 18)
        let sleepC2   = CGPoint(x: seatX + 14, y: seatY + 24)
        let sleepTip  = CGPoint(x: seatX - 28, y: seatY + 12)

        let root = CGPoint(x: lerp(awakeRoot.x, sleepRoot.x, sleep), y: lerp(awakeRoot.y, sleepRoot.y, sleep))
        let c1   = CGPoint(x: lerp(awakeC1.x, sleepC1.x, sleep),     y: lerp(awakeC1.y, sleepC1.y, sleep))
        let c2   = CGPoint(x: lerp(awakeC2.x, sleepC2.x, sleep),     y: lerp(awakeC2.y, sleepC2.y, sleep))
        let tip  = CGPoint(x: lerp(awakeTip.x, sleepTip.x, sleep),   y: lerp(awakeTip.y, sleepTip.y, sleep))

        let width: CGFloat = 11.0 * skin.shape.tailThickness
        ctx.saveGState()
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        if showBorder {
            ctx.setStrokeColor(skin.palette.outline)
            ctx.setLineWidth(width + 3.2)
            ctx.move(to: root)
            ctx.addCurve(to: tip, control1: c1, control2: c2)
            ctx.strokePath()
        }

        let tailColor = skin.id == .britishBlue ? skin.palette.earOuter : earTailColor(skin).cgColor
        ctx.setStrokeColor(tailColor)
        ctx.setLineWidth(width)
        ctx.move(to: root)
        ctx.addCurve(to: tip, control1: c1, control2: c2)
        ctx.strokePath()
        ctx.restoreGState()
    }

    // MARK: - Unified C1-Continuous Cat Silhouette (Crown -> Cheeks -> Plush Neck -> Pear Hips)

    private func drawUnifiedSilhouette(
        in ctx: CGContext,
        seatX: CGFloat,
        seatY: CGFloat,
        headCenter: CGPoint,
        breath: CGFloat,
        physics: CatPhysics,
        bodyTilt: CGFloat,
        skin: SkinSpec,
        showBorder: Bool
    ) {
        let yaw = physics.headYaw
        let pitch = physics.headPitch
        let hTilt = physics.headTilt

        let cH = cos(hTilt), sH = sin(hTilt)
        func H(_ lx: CGFloat, _ ly: CGFloat) -> CGPoint {
            CGPoint(x: headCenter.x + lx * cH - ly * sH, y: headCenter.y + lx * sH + ly * cH)
        }

        let sy = physics.squashY
        let sx = 1.0 + (1.0 - sy) * 0.55
        let cB = cos(bodyTilt), sB = sin(bodyTilt)
        func B(_ lx: CGFloat, _ ly: CGFloat) -> CGPoint {
            let rx = lx * sx, ry = ly * sy
            return CGPoint(x: seatX + rx * cB - ry * sB, y: seatY + rx * sB + ry * cB)
        }

        let sleep = physics.sleepLevel
        let cheekScale = skin.shape.cheekFullness
        let bodyScale = skin.shape.bodyWidth
        let cheekShift = yaw * 3.0
        let crownDrop = pitch * 2.0
        let cheekHalfW: CGFloat = 42.5 * cheekScale
        let crownCtrlW: CGFloat = 26.0
        let crownBaseY: CGFloat = -30.0
        let cheekY: CGFloat = 5.0
        let neckPinchXRight: CGFloat = 2.5 - sleep * 14.0
        let neckPinchXLeft: CGFloat = 2.5 - sleep * 3.5
        let neckCtrlY: CGFloat = 24.0 - sleep * 22.0
        let hipHalfW: CGFloat = 49.0 * bodyScale + sleep * 5.0
        let lHipHalfW: CGFloat = 49.0 * bodyScale - sleep * 6.0
        let waistCtrlW: CGFloat = 51.5 * bodyScale + sleep * 8.0
        let lWaistCtrlW: CGFloat = 51.5 * bodyScale - sleep * 6.0
        let waistCtrlY: CGFloat = -48.0 - sleep * 4.0
        let lWaistCtrlY: CGFloat = -48.0 + sleep * 34.0
        let botOuterW: CGFloat = 47.0 * bodyScale + sleep * 8.0
        let botInnerW: CGFloat = 36.0 * bodyScale + sleep * 10.0
        let botHalfW: CGFloat = 24.0 * bodyScale + sleep * 12.0
        let leftCheekX: CGFloat = -cheekHalfW + cheekShift * 0.4
        let rightCheekX: CGFloat = cheekHalfW + cheekShift * 0.4

        let crown  = H(cheekShift * 0.2, crownBaseY + crownDrop)
        let rCheek = H(rightCheekX, cheekY)
        let rHip   = B(hipHalfW, -14)
        let rBot   = B(botHalfW, 12)
        let lBot   = B(-botHalfW, 12)
        let lHip   = B(-lHipHalfW, -14)
        let lCheek = H(leftCheekX, cheekY)

        let cheekCtrlTopY: CGFloat = -14.0
        let path = CGMutablePath()
        path.move(to: crown)
        path.addCurve(to: rCheek, control1: H(crownCtrlW + cheekShift * 0.3, crownBaseY + crownDrop), control2: H(rightCheekX + 1.5, cheekCtrlTopY))
        path.addCurve(to: rHip,   control1: H(rightCheekX - neckPinchXRight, neckCtrlY), control2: B(waistCtrlW, waistCtrlY + breath * 0.5))
        path.addCurve(to: rBot,   control1: B(botOuterW, 5), control2: B(botInnerW, 12))
        path.addLine(to: lBot)
        path.addCurve(to: lHip,   control1: B(-botInnerW, 12), control2: B(-lWaistCtrlW, 5))
        path.addCurve(to: lCheek, control1: B(-lWaistCtrlW, lWaistCtrlY + breath * 0.5), control2: H(leftCheekX + neckPinchXLeft, neckCtrlY))
        path.addCurve(to: crown,  control1: H(leftCheekX - 1.5, cheekCtrlTopY), control2: H(-crownCtrlW + cheekShift * 0.3, crownBaseY + crownDrop))
        path.closeSubpath()

        ctx.saveGState()
        ctx.setFillColor(bodyColor(skin).cgColor)
        ctx.addPath(path)
        ctx.fillPath()
        if skin.id == .orangeWhite || skin.id == .shorthair {
                ctx.saveGState()
                ctx.addPath(path)
                ctx.clip()

                let yawRad = yaw * 0.50, pitchRad = pitch * 0.36
                let patchColor = earTailColor(skin).cgColor
                let stripeColor = skin.id == .shorthair
                    ? NSColor(calibratedRed: 0.42, green: 0.45, blue: 0.48, alpha: 0.68).cgColor
                    : NSColor(calibratedRed: 0.76, green: 0.52, blue: 0.28, alpha: 0.65).cgColor

                func headPt(_ lx: CGFloat, _ ly: CGFloat) -> CGPoint {
                    let depth = 29.6 * sqrt(max(0, 1 - pow(lx / 46.0, 2) - pow(ly / 40.0, 2)))
                    let p = projectHead3D(x: lx, y: ly, z: depth, yawRad: yawRad, pitchRad: pitchRad).pt
                    return CGPoint(x: headCenter.x + p.x * cH - p.y * sH, y: headCenter.y + p.x * sH + p.y * cH)
                }

                // 1. Left & Right Head/Cheek Color Masks (forming KuroCat's inverted-V white blaze between the eyes!)
                for sign in [-1.0, 1.0] as [CGFloat] {
                    let mask = CGMutablePath()
                    mask.move(to: headPt(sign * 3.5, -36))
                    mask.addQuadCurve(to: headPt(sign * 9.0, -4), control: headPt(sign * 6.0, -18))
                    mask.addQuadCurve(to: headPt(sign * 26.0, 6), control: headPt(sign * 16.0, 5))
                    mask.addLine(to: H(sign * 78.0, 12))
                    mask.addLine(to: H(sign * 78.0, -58))
                    mask.closeSubpath()
                    ctx.setFillColor(patchColor)
                    ctx.addPath(mask)
                    ctx.fillPath()

                    // Tabby stripes on forehead & outer cheek
                    ctx.setStrokeColor(stripeColor)
                    ctx.setLineWidth(2.1)
                    ctx.setLineCap(.round)
                    let f0 = headPt(sign * 13.0, -25.0), f1 = headPt(sign * 10.5, -17.0)
                    ctx.move(to: f0); ctx.addLine(to: f1)
                    let f2 = headPt(sign * 22.0, -24.0), f3 = headPt(sign * 18.5, -16.5)
                    ctx.move(to: f2); ctx.addLine(to: f3)
                    let c0 = headPt(sign * 31.0, 0.5), c1 = headPt(sign * 41.0, 3.0)
                    ctx.move(to: c0); ctx.addLine(to: c1)
                    ctx.strokePath()
                }

                // 2. Left & Right Torso Saddle/Hip Patches (leaving entire chest, belly & front legs white!)
                for sign in [-1.0, 1.0] as [CGFloat] {
                    let hipPatch = CGMutablePath()
                    hipPatch.move(to: B(sign * 52, -50))
                    hipPatch.addQuadCurve(to: B(sign * 27, -22), control: B(sign * 34, -38))
                    hipPatch.addQuadCurve(to: B(sign * 34, 8), control: B(sign * 22, -4))
                    hipPatch.addLine(to: B(sign * 52, 10))
                    hipPatch.closeSubpath()
                    ctx.setFillColor(patchColor)
                    ctx.addPath(hipPatch)
                    ctx.fillPath()

                    // Subtle flank tabby stripe
                    ctx.setStrokeColor(stripeColor)
                    ctx.setLineWidth(2.4)
                    ctx.move(to: B(sign * 44, -22))
                    ctx.addQuadCurve(to: B(sign * 33, -16), control: B(sign * 38, -21))
                    ctx.strokePath()
                }

                ctx.restoreGState()
        } else if skin.id == .britishBlue {
            ctx.saveGState()
            ctx.addPath(path)
            ctx.clip()

            let yawRad = yaw * 0.50, pitchRad = pitch * 0.36
            let patchColor = earTailColor(skin).cgColor

            func headPt(_ lx: CGFloat, _ ly: CGFloat) -> CGPoint {
                let depth = 29.6 * sqrt(max(0, 1 - pow(lx / 46.0, 2) - pow(ly / 40.0, 2)))
                let p = projectHead3D(x: lx, y: ly, z: depth, yawRad: yawRad, pitchRad: pitchRad).pt
                return CGPoint(x: headCenter.x + p.x * cH - p.y * sH, y: headCenter.y + p.x * sH + p.y * cH)
            }

            // 1. Plush British Bicolor hood/cheek mask leaving a soft rounded muzzle & chin bib
            // Outer boundary uses H(±78, ...) so extreme yaw/pitch or wide cheeks never leave an edge gap
            let hood = CGMutablePath()
            hood.move(to: H(-78, -58))
            hood.addLine(to: H(78, -58))
            hood.addLine(to: H(78, 22))
            hood.addQuadCurve(to: headPt(22, 6), control: headPt(42, 16))
            hood.addQuadCurve(to: headPt(0, -1), control: headPt(11, 0))
            hood.addQuadCurve(to: headPt(-22, 6), control: headPt(-11, 0))
            hood.addQuadCurve(to: H(-78, 22), control: headPt(-42, 16))
            hood.closeSubpath()
            ctx.setFillColor(patchColor)
            ctx.addPath(hood)
            ctx.fillPath()

            // 2. Plush shoulder/flank saddle wrap leaving a soft oval chest & belly bib
            // When sleeping, smoothly widen the flank wrap around the curled donut back
            let sleepSpread = sleep * 14.0
            for sign in [-1.0, 1.0] as [CGFloat] {
                let flank = CGMutablePath()
                flank.move(to: B(sign * 88, -95))
                flank.addQuadCurve(to: B(sign * (25 - sleepSpread * 0.4), -24 + sleep * 4.0), control: B(sign * (36 - sleepSpread * 0.6), -58))
                flank.addQuadCurve(to: B(sign * (29 - sleepSpread * 0.3), 24), control: B(sign * (19 - sleepSpread * 0.3), -2))
                flank.addLine(to: B(sign * 88, 28))
                flank.closeSubpath()
                ctx.setFillColor(patchColor)
                ctx.addPath(flank)
                ctx.fillPath()
            }

            ctx.restoreGState()
        }
        ctx.restoreGState()

        if showBorder {
            ctx.saveGState()
            ctx.setStrokeColor(skin.palette.outline)
            ctx.setLineWidth(1.6)
            ctx.addPath(path)
            ctx.strokePath()
            ctx.restoreGState()
        } else if skin.id == .white {
            ctx.saveGState()
            ctx.setStrokeColor(Self.lightOutline.cgColor)
            ctx.setLineWidth(1.0)
            ctx.addPath(path)
            ctx.strokePath()
            ctx.restoreGState()
        }

        // Tucked hind paws peeking softly along bottom edge (tucked under when curled in donut sleep)
        if sleep < 0.65 {
            ctx.saveGState()
            ctx.setAlpha(max(0.0, 1.0 - sleep * 1.6))
            ctx.translateBy(x: seatX, y: seatY)
            ctx.rotate(by: bodyTilt)
            ctx.scaleBy(x: sx, y: sy)
            ctx.setFillColor(pawColor(skin).cgColor)

            let leftHindX: CGFloat = -35.0
            let hindW: CGFloat = 17.0
            let rightHindX: CGFloat = 18.0
            let leftHindY: CGFloat = 3.0
            let leftHindH: CGFloat = 11.0
            let rightHindY: CGFloat = skin.id == .black ? 4.5 : 3.0
            let rightHindH: CGFloat = skin.id == .black ? 12.5 : 11.0

            ctx.fillEllipse(in: CGRect(x: leftHindX, y: leftHindY, width: hindW, height: leftHindH))
            if physics.idleAction != .scratching || physics.idleActionBlend < 0.02 {
                ctx.fillEllipse(in: CGRect(x: rightHindX, y: rightHindY, width: hindW, height: rightHindH))
            }

            let rimColor = creaseColor(skin).withAlphaComponent(0.58)
            ctx.setStrokeColor(rimColor.cgColor)
            ctx.setLineWidth(1.3)
            ctx.setLineCap(.round)
            ctx.addArc(center: CGPoint(x: leftHindX + hindW * 0.5, y: leftHindY + leftHindH * 0.5), radius: 7.5, startAngle: 0.25, endAngle: .pi - 0.25, clockwise: false)
            ctx.strokePath()
            if physics.idleAction != .scratching || physics.idleActionBlend < 0.02 {
                ctx.addArc(center: CGPoint(x: rightHindX + hindW * 0.5, y: rightHindY + rightHindH * 0.5), radius: 7.5, startAngle: 0.25, endAngle: .pi - 0.25, clockwise: false)
                ctx.strokePath()
            }
            ctx.restoreGState()
        }
    }

    // MARK: - 2.5D Ears Layer

    private func drawEarsLayer(in ctx: CGContext, center: CGPoint, physics: CatPhysics, skin: SkinSpec, showBorder: Bool) {
        ctx.saveGState()
        ctx.translateBy(x: center.x, y: center.y)
        ctx.rotate(by: physics.headTilt)

        let yawRad = physics.headYaw * 0.50
        let pitchRad = physics.headPitch * 0.36
        let fold = physics.huntingLevel * 0.22 + physics.sleepLevel * 0.14 + physics.angryLevel * 0.26
        let twitchL = physics.earTwitchLeft * 0.14
        let twitchR = -physics.earTwitchRight * 0.14

        drawEar3D(in: ctx, isLeft: true, yawRad: yawRad, pitchRad: pitchRad, fold: fold, twitch: twitchL, skin: skin, showBorder: showBorder)
        drawEar3D(in: ctx, isLeft: false, yawRad: yawRad, pitchRad: pitchRad, fold: fold, twitch: twitchR, skin: skin, showBorder: showBorder)

        ctx.restoreGState()
    }

    private func drawEar3D(
        in ctx: CGContext,
        isLeft: Bool,
        yawRad: CGFloat,
        pitchRad: CGFloat,
        fold: CGFloat,
        twitch: CGFloat,
        skin: SkinSpec,
        showBorder: Bool
    ) {
        let sign: CGFloat = isLeft ? -1.0 : 1.0
        let foldAngle = sign * (0.06 + fold * 0.34) + twitch
        let earLen: CGFloat = 32.0 * skin.shape.earSize

        let tipDx = sin(foldAngle) * earLen
        let tipDy = -cos(foldAngle) * earLen

        let innerBase3D = projectHead3D(x: sign * 9.0, y: -16.0, z: 0.0, yawRad: yawRad, pitchRad: pitchRad).pt
        let outerBase3D = projectHead3D(x: sign * 35.0, y: -5.0, z: -2.0, yawRad: yawRad, pitchRad: pitchRad).pt
        let tip3D       = projectHead3D(x: sign * 24.5 + tipDx, y: -20.0 + tipDy, z: -3.0, yawRad: yawRad, pitchRad: pitchRad).pt

        let tipSpread: CGFloat = 3.8
        let tipLeft  = CGPoint(x: tip3D.x - sign * tipSpread, y: tip3D.y + 2.8)
        let tipRight = CGPoint(x: tip3D.x + sign * tipSpread, y: tip3D.y + 3.2)

        let ear = CGMutablePath()
        ear.move(to: innerBase3D)
        ear.addQuadCurve(to: tipLeft, control: CGPoint(x: (innerBase3D.x + tipLeft.x) * 0.5 - sign * 1.5, y: (innerBase3D.y + tipLeft.y) * 0.5 - 2.0))
        ear.addQuadCurve(to: tipRight, control: CGPoint(x: tip3D.x, y: tip3D.y - 2.2))
        ear.addQuadCurve(to: outerBase3D, control: CGPoint(x: (outerBase3D.x + tipRight.x) * 0.5 + sign * 2.5, y: (outerBase3D.y + tipRight.y) * 0.5 - 2.0))
        ear.closeSubpath()

        ctx.saveGState()
        ctx.setFillColor(earTailColor(skin).cgColor)
        ctx.addPath(ear)
        ctx.fillPath()
        if showBorder {
            ctx.setStrokeColor(skin.palette.outline)
            ctx.setLineWidth(1.6)
            ctx.addPath(ear)
            ctx.strokePath()
        }

        if skin.id == .britishBlue {
            let inI = CGPoint(x: innerBase3D.x + (tip3D.x - innerBase3D.x) * 0.24 + sign * 3.0, y: innerBase3D.y + (tip3D.y - innerBase3D.y) * 0.16)
            let outI = CGPoint(x: outerBase3D.x + (tip3D.x - outerBase3D.x) * 0.20 - sign * 3.8, y: outerBase3D.y + (tip3D.y - outerBase3D.y) * 0.18)
            let tipI = CGPoint(x: (innerBase3D.x + outerBase3D.x) * 0.16 + tip3D.x * 0.68, y: (innerBase3D.y + outerBase3D.y) * 0.14 + tip3D.y * 0.72 + 2.5)
            let inner = CGMutablePath()
            inner.move(to: inI)
            inner.addQuadCurve(to: tipI, control: CGPoint(x: (inI.x + tipI.x) * 0.5 - sign * 0.8, y: (inI.y + tipI.y) * 0.5))
            inner.addQuadCurve(to: outI, control: CGPoint(x: (outI.x + tipI.x) * 0.5 + sign * 1.2, y: (outI.y + tipI.y) * 0.5))
            inner.closeSubpath()
            ctx.setFillColor(skin.palette.earInner)
            ctx.addPath(inner)
            ctx.fillPath()
        }
        ctx.restoreGState()
    }

    // MARK: - 2.5D Head Features (Luminous Eyes & Whiskers)

    private func drawHeadFeatures(in ctx: CGContext, center: CGPoint, physics: CatPhysics, skin: SkinSpec, eyeTheme: EyeColorTheme) {
        ctx.saveGState()
        ctx.translateBy(x: center.x, y: center.y)
        ctx.rotate(by: physics.headTilt)

        let yawRad = physics.headYaw * 0.50
        let pitchRad = physics.headPitch * 0.36

        drawEye3D(in: ctx, isLeft: true, yawRad: yawRad, pitchRad: pitchRad, physics: physics, skin: skin, eyeTheme: eyeTheme)
        drawEye3D(in: ctx, isLeft: false, yawRad: yawRad, pitchRad: pitchRad, physics: physics, skin: skin, eyeTheme: eyeTheme)

        // Delicate small nose & `ω` mouth on all skins (projected in 3D head space)
        let nose = projectHead3D(x: 0, y: 8.6, z: 29.0, yawRad: yawRad, pitchRad: pitchRad).pt
        let mouthL = projectHead3D(x: -4.2, y: 12.6, z: 28.4, yawRad: yawRad, pitchRad: pitchRad).pt
        let mouthM = projectHead3D(x: 0, y: 11.6, z: 28.8, yawRad: yawRad, pitchRad: pitchRad).pt
        let mouthR = projectHead3D(x: 4.2, y: 12.6, z: 28.4, yawRad: yawRad, pitchRad: pitchRad).pt
        ctx.saveGState()
        let nPath = CGMutablePath()
        nPath.move(to: CGPoint(x: nose.x - 2.3, y: nose.y - 1.1))
        nPath.addQuadCurve(to: CGPoint(x: nose.x + 2.3, y: nose.y - 1.1), control: CGPoint(x: nose.x, y: nose.y - 1.6))
        nPath.addQuadCurve(to: CGPoint(x: nose.x, y: nose.y + 1.5), control: CGPoint(x: nose.x + 1.8, y: nose.y + 0.6))
        nPath.addQuadCurve(to: CGPoint(x: nose.x - 2.3, y: nose.y - 1.1), control: CGPoint(x: nose.x - 1.8, y: nose.y + 0.6))
        nPath.closeSubpath()
        ctx.setFillColor(skin.palette.nose)
        ctx.addPath(nPath)
        ctx.fillPath()
        if physics.yawnLevel > 0.12 {
            // Cute rounded oval pink yawn mouth
            let yw = 7.4 * physics.yawnLevel
            let yh = 9.4 * physics.yawnLevel
            let yawnRect = CGRect(x: mouthM.x - yw * 0.5, y: mouthM.y - 1.0, width: yw, height: yh)
            ctx.setFillColor(CGColor(red: 0.90, green: 0.44, blue: 0.54, alpha: 1.0))
            ctx.fillEllipse(in: yawnRect)
            ctx.setStrokeColor(skin.palette.outline)
            ctx.setLineWidth(1.1)
            ctx.strokeEllipse(in: yawnRect)
        } else if physics.angryLevel > 0.38 {
            // Grumpy inverted `∧` mouth when belly-rubbed
            ctx.setStrokeColor(skin.palette.mouth)
            ctx.setAlpha(0.88)
            ctx.setLineWidth(1.3)
            ctx.setLineCap(.round)
            ctx.move(to: CGPoint(x: mouthL.x, y: mouthL.y + 0.6))
            ctx.addQuadCurve(to: CGPoint(x: mouthR.x, y: mouthR.y + 0.6), control: CGPoint(x: mouthM.x, y: mouthM.y - 3.0))
            ctx.strokePath()
        } else {
            ctx.setStrokeColor(skin.palette.mouth)
            ctx.setAlpha(0.75)
            ctx.setLineWidth(1.1)
            ctx.setLineCap(.round)
            ctx.move(to: mouthL)
            ctx.addQuadCurve(to: mouthM, control: CGPoint(x: (mouthL.x + mouthM.x) * 0.5, y: mouthL.y + 1.6))
            ctx.addQuadCurve(to: mouthR, control: CGPoint(x: (mouthM.x + mouthR.x) * 0.5, y: mouthR.y + 1.6))
            ctx.strokePath()

            // Small pink tongue peeking out when licking paw
            if physics.idleAction == .lickingPaw && physics.idleActionBlend > 0.2 {
                let lickOut = (0.35 + 0.65 * max(0.0, sin(physics.idleActionPhase * 11.0 - 0.4))) * physics.idleActionBlend
                let tW: CGFloat = 4.6
                let tH: CGFloat = 3.2 + lickOut * 3.4
                let tongueRect = CGRect(x: mouthM.x - tW * 0.5 - 0.8, y: mouthM.y + 0.4, width: tW, height: tH)
                ctx.setAlpha(min(1.0, physics.idleActionBlend * 1.4))
                ctx.setFillColor(CGColor(red: 1.0, green: 0.48, blue: 0.61, alpha: 1.0))
                ctx.fillEllipse(in: tongueRect)
                ctx.setStrokeColor(skin.palette.outline)
                ctx.setLineWidth(0.7)
                ctx.strokeEllipse(in: tongueRect)
            }
        }
        ctx.restoreGState()

        drawWhiskers3D(in: ctx, yawRad: yawRad, pitchRad: pitchRad, physics: physics, skin: skin)
        ctx.restoreGState()
    }

    private func drawEye3D(
        in ctx: CGContext,
        isLeft: Bool,
        yawRad: CGFloat,
        pitchRad: CGFloat,
        physics: CatPhysics,
        skin: SkinSpec,
        eyeTheme: EyeColorTheme
    ) {
        let sign: CGFloat = isLeft ? -1.0 : 1.0
        let eyeColor = eyeTheme.primaryNSColor

        let proj = projectHead3D(x: sign * 17.2, y: -2.0, z: 27.5, yawRad: yawRad, pitchRad: pitchRad)
        let eyeNormalAngle = yawRad + sign * 0.34
        let foreshortenX = max(0.64, min(1.06, cos(eyeNormalAngle) / cos(0.34)))
        let foreshortenY = max(0.78, min(1.03, cos(pitchRad * 0.85)))

        ctx.saveGState()
        ctx.translateBy(x: proj.pt.x, y: proj.pt.y)
        ctx.scaleBy(x: foreshortenX, y: foreshortenY)

        // Happy closed eyes when petting, yawning, idle grooming/scratching, or sleeping (keep boba eyes open for pawSwat!)
        let isHappy = physics.pettingLevel > 0.35 || physics.idleAction == .lickingPaw || physics.idleAction == .scratching || physics.yawnLevel > 0.35
        if isHappy || physics.sleepLevel > 0.65 {
            ctx.setStrokeColor(eyeColor.cgColor)
            // Delicate, thinner eyelids for sleeping (1.45px) and soft squints (1.85px)
            ctx.setLineWidth(physics.sleepLevel > 0.5 ? 1.45 : 1.85)
            ctx.setLineCap(.round)
            ctx.move(to: CGPoint(x: -11.5, y: 1.0))
            ctx.addQuadCurve(to: CGPoint(x: 11.5, y: 1.0), control: CGPoint(x: sign * 1.5, y: 3.4))
            ctx.strokePath()
            ctx.restoreGState()
            return
        }

        let hunt = physics.huntingLevel
        ctx.rotate(by: sign * (0.06 * (1.0 - hunt * 0.6)))

        let rx: CGFloat = 12.0 + hunt * 1.1
        let ry: CGFloat = 10.8 + hunt * 1.8
        let eyeRect = CGRect(x: -rx, y: -ry, width: rx * 2, height: ry * 2)

        ctx.saveGState()
        ctx.addEllipse(in: eyeRect)
        ctx.clip()

        let closure = physics.blinkAmount
        if closure >= 1 {
            ctx.restoreGState()
            ctx.restoreGState()
            return
        }
        if closure > 0 {
            ctx.clip(to: CGRect(x: -rx - 2, y: -ry + 2 * ry * closure, width: 2 * rx + 4, height: 2 * ry * (1 - closure)))
        }

        // Furrowed angry brow clip slanting inward toward the nose
        if physics.angryLevel > 0.2 {
            let anger = physics.angryLevel
            let browClip = CGMutablePath()
            let outerY = -ry + 1.0 * anger
            let innerY = -ry + 9.5 * anger
            let leftTopY = isLeft ? outerY : innerY
            let rightTopY = isLeft ? innerY : outerY
            browClip.move(to: CGPoint(x: -rx - 2, y: leftTopY))
            browClip.addLine(to: CGPoint(x: rx + 2, y: rightTopY))
            browClip.addLine(to: CGPoint(x: rx + 2, y: ry + 2))
            browClip.addLine(to: CGPoint(x: -rx - 2, y: ry + 2))
            browClip.closeSubpath()
            ctx.addPath(browClip)
            ctx.clip()
        }

        ctx.setFillColor(eyeColor.cgColor)
        ctx.fill(eyeRect)

        let px = physics.eyeLookX * (4.2 - hunt * 1.2)
        let py = physics.eyeLookY * (3.6 - hunt * 1.0)
        let normalW: CGFloat = 5.0
        let normalH: CGFloat = 13.5
        let huntDiameter: CGFloat = 18.8
        let pupilW = normalW + (huntDiameter - normalW) * hunt
        let pupilH = normalH + (huntDiameter - normalH) * hunt
        let pupilRect = CGRect(x: px - pupilW * 0.5, y: py - pupilH * 0.5, width: pupilW, height: pupilH)

        ctx.setFillColor(Self.catBlack.cgColor)
        ctx.fillEllipse(in: pupilRect)

        if hunt > 0.25 {
            let glintAlpha = min(1.0, (hunt - 0.25) / 0.55) * 0.92
            ctx.setFillColor(NSColor(calibratedWhite: 1.0, alpha: glintAlpha).cgColor)
            let glintR: CGFloat = 2.1 + hunt * 0.9
            ctx.fillEllipse(in: CGRect(x: px - pupilW * 0.22 - glintR * 0.5, y: py - pupilH * 0.22 - glintR * 0.5, width: glintR * 2, height: glintR * 2))
        }

        ctx.restoreGState()
        ctx.restoreGState()
    }

    private func drawWhiskers3D(in ctx: CGContext, yawRad: CGFloat, pitchRad: CGFloat, physics: CatPhysics, skin: SkinSpec) {
        let wiggle = sin(physics.breathPhase * 2.0) * (physics.pettingLevel * 1.2)
        // Extra downward offset when looking down so whiskers never collide with the bottom of the eyes
        let downClearance = max(0.0, physics.headPitch) * 2.4
        ctx.saveGState()
        ctx.setStrokeColor(skin.palette.whisker)
        ctx.setLineWidth(1.0)
        ctx.setLineCap(.round)

        for sign in [-1.0, 1.0] as [CGFloat] {
            let rows: [(CGFloat, CGFloat, CGFloat)] = [
                (12.2 + downClearance, 37.5, 10.6 + downClearance + wiggle),
                (15.6 + downClearance, 38.8, 15.6 + downClearance + wiggle * 0.5),
                (19.0 + downClearance, 36.5, 20.6 + downClearance - wiggle * 0.4),
            ]
            for (y0, xEnd, yEnd) in rows {
                let p0 = projectHead3D(x: sign * 25.5, y: y0, z: 24.5, yawRad: yawRad, pitchRad: pitchRad).pt
                let p2 = projectHead3D(x: sign * xEnd, y: yEnd, z: 17.0, yawRad: yawRad, pitchRad: pitchRad).pt
                let ctrl = CGPoint(x: (p0.x + p2.x) * 0.5, y: (p0.y + p2.y) * 0.5 - 0.8)
                ctx.move(to: p0)
                ctx.addQuadCurve(to: p2, control: ctrl)
            }
        }
        ctx.strokePath()
        ctx.restoreGState()
    }

    // MARK: - Front Paws (KuroCat Idle Sitting)

    private func drawFrontPaws(in ctx: CGContext, seatX: CGFloat, seatY: CGFloat, bodyTilt: CGFloat, physics: CatPhysics, skin: SkinSpec, showBorder: Bool) {
        let idleTopY: CGFloat = -30
        let idleTopX: CGFloat = 18.0
        let idleBotX: CGFloat = 16.0
        let dangleY: CGFloat = physics.dragStretch * 22.0
        let chestParallax: CGFloat = physics.headYaw * 3.5

        let sy = physics.squashY
        let sx = 1.0 + (1.0 - sy) * 0.55

        ctx.saveGState()
        ctx.translateBy(x: seatX, y: seatY)
        ctx.rotate(by: bodyTilt)
        ctx.scaleBy(x: sx, y: sy)

        let swatSide: CGFloat = physics.pawSwatSide
        let swatLifting = (physics.idleAction == .pawSwat || physics.idleAction == .bellyScratch) && physics.idleActionBlend > 0.02
        let leftLifting = (physics.idleAction == .lickingPaw && physics.idleActionBlend > 0.02) || (swatLifting && swatSide < 0)
        let rightLifting = (swatLifting && swatSide > 0)
        if !leftLifting {
            drawIdleFrontLeg(
                in: ctx,
                top: CGPoint(x: -idleTopX + chestParallax, y: idleTopY),
                bottom: CGPoint(x: -idleBotX + chestParallax * 0.4, y: 12 + dangleY),
                isLeft: true,
                skin: skin,
                showBorder: showBorder
            )
        }
        if !rightLifting {
            drawIdleFrontLeg(
                in: ctx,
                top: CGPoint(x: idleTopX + chestParallax, y: idleTopY),
                bottom: CGPoint(x: idleBotX + chestParallax * 0.4, y: 12 + dangleY),
                isLeft: false,
                skin: skin,
                showBorder: showBorder
            )
        }
        ctx.restoreGState()
    }

    private func drawIdleFrontLeg(in ctx: CGContext, top: CGPoint, bottom: CGPoint, isLeft: Bool, skin: SkinSpec, showBorder: Bool) {
        let sign: CGFloat = isLeft ? -1.0 : 1.0
        ctx.saveGState()

        ctx.setFillColor(pawColor(skin).cgColor)
        // Full seamless leg-to-paw fill on dual-color cats so legs & chest blend with zero gap
        if skin.id == .orangeWhite || skin.id == .shorthair || skin.id == .white {
            let legFillRect = CGRect(x: bottom.x - 8.0, y: top.y, width: 16.0, height: bottom.y - top.y + 5.0)
            ctx.addPath(CGPath(roundedRect: legFillRect, cornerWidth: 6.5, cornerHeight: 6.5, transform: nil))
            ctx.fillPath()
        } else {
            let cuff = CGRect(x: bottom.x - 7.5, y: bottom.y - 13, width: 15, height: 18)
            let cuffPath = CGPath(roundedRect: cuff, cornerWidth: 6.5, cornerHeight: 6.5, transform: nil)
            ctx.addPath(cuffPath)
            ctx.fillPath()
        }

        // Smooth bottom U-rim on paw tip (never a closed box around the top!)
        if showBorder {
            ctx.setStrokeColor(skin.palette.outline)
            ctx.setLineWidth(1.3)
            ctx.setLineCap(.round)
            ctx.addArc(center: CGPoint(x: bottom.x, y: bottom.y - 1.0), radius: 6.8, startAngle: 0.15, endAngle: .pi - 0.15, clockwise: false)
            ctx.strokePath()
        }

        ctx.setStrokeColor(creaseColor(skin).cgColor)
        ctx.setLineWidth(1.45)
        ctx.setLineCap(.round)

        ctx.move(to: CGPoint(x: top.x + sign * 8.5, y: top.y))
        ctx.addQuadCurve(to: CGPoint(x: bottom.x + sign * 7.5, y: bottom.y - 1), control: CGPoint(x: top.x + sign * 9.5, y: (top.y + bottom.y) * 0.5))

        ctx.move(to: CGPoint(x: top.x - sign * 7.0, y: top.y + 4))
        ctx.addQuadCurve(to: CGPoint(x: bottom.x - sign * 6.0, y: bottom.y - 1), control: CGPoint(x: top.x - sign * 6.5, y: (top.y + bottom.y) * 0.5))
        ctx.strokePath()
        ctx.restoreGState()
    }

    // MARK: - Fitted Wireless Headphones (Matching Reference Image)

    private func cupPoint(side: CGFloat, yaw: CGFloat, yawRad: CGFloat, pitchRad: CGFloat) -> CGPoint {
        var pt = projectHead3D(x: side * 44.5, y: -1.0, z: -2.0, yawRad: yawRad, pitchRad: pitchRad).pt
        // Match the silhouette's cheekShift (yaw * 3.0) so cups stay pinned to the outer cheek edges
        let cheekEdge = side * 43.5 + yaw * 3.0
        if side < 0 {
            pt.x = min(pt.x, cheekEdge)
        } else {
            pt.x = max(pt.x, cheekEdge)
        }
        return pt
    }

    private func drawWirelessHeadband(in ctx: CGContext, center: CGPoint, physics: CatPhysics, skin: SkinSpec, eyeTheme: EyeColorTheme) {
        ctx.saveGState()
        ctx.translateBy(x: center.x, y: center.y)
        ctx.rotate(by: physics.headTilt)
        ctx.setAlpha(physics.musicLevel)

        let yaw = physics.headYaw
        let yawRad = yaw * 0.50
        let pitchRad = physics.headPitch * 0.36

        let leftEnd = cupPoint(side: -1, yaw: yaw, yawRad: yawRad, pitchRad: pitchRad)
        let rightEnd = cupPoint(side: 1, yaw: yaw, yawRad: yawRad, pitchRad: pitchRad)

        // Pitch-aware wider/higher arch so the band hugs the crown without crossing the upper eyes
        let crownShift = yaw * 1.5
        let pitchLift = min(0, physics.headPitch) * 6.5
        let bandPts: [CGPoint] = [
            leftEnd,
            CGPoint(x: -37.0 + crownShift, y: -23.0 + pitchLift * 0.7),
            CGPoint(x: crownShift, y: -35.0 + pitchLift),
            CGPoint(x: 37.0 + crownShift, y: -23.0 + pitchLift * 0.7),
            rightEnd,
        ]
        let bandPath = smoothOpenPath(through: bandPts)
        ctx.addPath(bandPath)
        ctx.setStrokeColor(CGColor(red: 0.10, green: 0.11, blue: 0.14, alpha: 1.0))
        ctx.setLineWidth(6.2)
        ctx.setLineCap(.round)
        ctx.strokePath()

        ctx.addPath(bandPath)
        ctx.setStrokeColor(CGColor(red: 0.24, green: 0.26, blue: 0.31, alpha: 1.0))
        ctx.setLineWidth(4.0)
        ctx.strokePath()

        // Crisp subtle top highlight arc on headband
        let hlPts = [
            CGPoint(x: -16 + crownShift, y: -33.2 + pitchLift),
            CGPoint(x: crownShift, y: -35.3 + pitchLift),
            CGPoint(x: 16 + crownShift, y: -33.2 + pitchLift),
        ]
        ctx.addPath(smoothOpenPath(through: hlPts))
        ctx.setStrokeColor(CGColor(red: 0.85, green: 0.88, blue: 0.92, alpha: 0.70))
        ctx.setLineWidth(1.1)
        ctx.strokePath()

        ctx.restoreGState()
    }

    private func drawWirelessCups(in ctx: CGContext, center: CGPoint, physics: CatPhysics, skin: SkinSpec, eyeTheme: EyeColorTheme) {
        ctx.saveGState()
        ctx.translateBy(x: center.x, y: center.y)
        ctx.rotate(by: physics.headTilt)
        ctx.setAlpha(physics.musicLevel)

        let yaw = physics.headYaw
        let yawRad = yaw * 0.50
        let pitchRad = physics.headPitch * 0.36
        let farSign: CGFloat = yaw >= 0 ? 1.0 : -1.0
        let nearSign: CGFloat = -farSign

        let leftCup = cupPoint(side: -1, yaw: yaw, yawRad: yawRad, pitchRad: pitchRad)
        let rightCup = cupPoint(side: 1, yaw: yaw, yawRad: yawRad, pitchRad: pitchRad)

        drawWirelessCup(side: farSign, cup: farSign < 0 ? leftCup : rightCup, physics: physics, skin: skin, eyeTheme: eyeTheme, in: ctx)
        drawWirelessCup(side: nearSign, cup: nearSign < 0 ? leftCup : rightCup, physics: physics, skin: skin, eyeTheme: eyeTheme, in: ctx)
        ctx.restoreGState()
    }

    private func drawWirelessCup(side: CGFloat, cup: CGPoint, physics: CatPhysics, skin: SkinSpec, eyeTheme: EyeColorTheme, in ctx: CGContext) {
        let depthScale = 1.0 - side * physics.headYaw * 0.22
        let pulse = 1.0 + (0.5 - 0.5 * cos(physics.musicBeatPhase)) * 0.04
        let w: CGFloat = 7.4 * max(0.68, depthScale) * pulse
        let h: CGFloat = 17.0 * pulse
        let ringColor = eyeTheme.primaryNSColor.cgColor

        ctx.saveGState()
        ctx.translateBy(x: cup.x, y: cup.y)
        ctx.rotate(by: -side * 0.08)

        // Dark outer earcup shell
        let cupRect = CGRect(x: -w * 0.65, y: -h * 0.52, width: w * 1.3, height: h * 1.04)
        ctx.setFillColor(CGColor(red: 0.15, green: 0.17, blue: 0.21, alpha: 1.0))
        ctx.fillEllipse(in: cupRect)
        ctx.setStrokeColor(CGColor(red: 0.28, green: 0.31, blue: 0.36, alpha: 0.9))
        ctx.setLineWidth(1.2)
        ctx.strokeEllipse(in: cupRect)

        // Thin glowing ring matching the cat's eye color
        let ringRect = CGRect(x: -w * 0.36 + side * 0.8, y: -h * 0.34, width: w * 0.72, height: h * 0.68)
        ctx.setStrokeColor(ringColor)
        ctx.setLineWidth(1.4)
        ctx.strokeEllipse(in: ringRect)

        ctx.restoreGState()
    }

    // MARK: - Bluetooth Speaker (Beside Cookie)

    private func drawBluetoothSpeaker(in ctx: CGContext, seatX: CGFloat, seatY: CGFloat, physics: CatPhysics, eyeTheme: EyeColorTheme) {
        let spkCenter = CGPoint(x: seatX - 70.0, y: seatY + 2.0)

        ctx.saveGState()
        ctx.setAlpha(physics.musicLevel)

        // Soft ground shadow
        ctx.setFillColor(CGColor(red: 0.04, green: 0.05, blue: 0.07, alpha: 0.35))
        ctx.fillEllipse(in: CGRect(x: spkCenter.x - 14.0, y: seatY + 15.0, width: 28.0, height: 6.0))

        ctx.translateBy(x: spkCenter.x, y: spkCenter.y)

        let w: CGFloat = 24.0
        let h: CGFloat = 31.0
        let bodyRect = CGRect(x: -w * 0.5, y: -h * 0.5, width: w, height: h)
        let bodyPath = CGPath(roundedRect: bodyRect, cornerWidth: 8.5, cornerHeight: 8.5, transform: nil)

        // Charcoal speaker body
        ctx.setFillColor(CGColor(red: 0.16, green: 0.18, blue: 0.22, alpha: 1.0))
        ctx.addPath(bodyPath)
        ctx.fillPath()

        ctx.setStrokeColor(CGColor(red: 0.32, green: 0.35, blue: 0.42, alpha: 0.95))
        ctx.setLineWidth(1.2)
        ctx.addPath(bodyPath)
        ctx.strokePath()

        // Top cap highlight ellipse
        ctx.setFillColor(CGColor(red: 0.25, green: 0.28, blue: 0.34, alpha: 0.9))
        ctx.fillEllipse(in: CGRect(x: -w * 0.36, y: -h * 0.5 + 2.5, width: w * 0.72, height: 5.0))

        // Subtle speaker grille dots
        ctx.setFillColor(CGColor(red: 0.09, green: 0.10, blue: 0.13, alpha: 0.85))
        for row in 0..<3 {
            let gy = -6.0 + CGFloat(row) * 4.2
            for col in -1...1 {
                let gx = CGFloat(col) * 4.5
                ctx.fillEllipse(in: CGRect(x: gx - 1.1, y: gy - 1.1, width: 2.2, height: 2.2))
            }
        }

        // Glowing accent band matching Cookie's eye color
        let accentColor = eyeTheme.primaryNSColor.cgColor
        ctx.setStrokeColor(accentColor)
        ctx.setLineWidth(1.8)
        ctx.setLineCap(.round)
        ctx.move(to: CGPoint(x: -w * 0.42, y: 8.5))
        ctx.addQuadCurve(to: CGPoint(x: w * 0.42, y: 8.5), control: CGPoint(x: 0, y: 11.2))
        ctx.strokePath()

        // Pulsing soundwave arcs on left and right
        let wavePhase = 0.5 - 0.5 * cos(physics.musicBeatPhase)
        for sign in [-1.0, 1.0] as [CGFloat] {
            for idx in 0..<2 {
                let radius = 15.5 + CGFloat(idx) * 4.5 + wavePhase * 1.8
                let alpha = (0.75 - CGFloat(idx) * 0.28) * (0.55 + wavePhase * 0.45)
                ctx.setStrokeColor(eyeTheme.primaryNSColor.withAlphaComponent(alpha).cgColor)
                ctx.setLineWidth(1.4)
                let startA: CGFloat = sign > 0 ? -0.52 : .pi - 0.52
                let endA: CGFloat = sign > 0 ? 0.52 : .pi + 0.52
                ctx.addArc(center: CGPoint(x: sign * 2.0, y: -1.0), radius: radius, startAngle: startA, endAngle: endA, clockwise: false)
                ctx.strokePath()
            }
        }

        ctx.restoreGState()
    }

    // MARK: - Idle Limbs (Licking Paw / Scratching)

    private func drawIdleLimbs(in ctx: CGContext, seatX: CGFloat, seatY: CGFloat, headCenter: CGPoint, physics: CatPhysics, skin: SkinSpec) {
        let blend = physics.idleActionBlend
        guard blend > 0.02 else { return }

        let yawRad = physics.headYaw * 0.50
        let pitchRad = physics.headPitch * 0.36
        ctx.saveGState()

        switch physics.idleAction {
        case .lickingPaw:
            let start = CGPoint(x: seatX - 18, y: seatY - 30)
            let mLocal = projectHead3D(x: -5, y: 14, z: 26, yawRad: yawRad, pitchRad: pitchRad).pt
            let mouth = CGPoint(x: headCenter.x + mLocal.x, y: headCenter.y + mLocal.y)
            let bob = sin(physics.idleActionPhase * 11.0) * 2.5 * blend
            let pawPos = CGPoint(x: lerp(seatX - 16, mouth.x, blend), y: lerp(seatY + 12, mouth.y + 4.0 + bob, blend))

            // Smoothly animates the SAME left front leg from resting position up to mouth
            ctx.setStrokeColor(skin.palette.outline)
            ctx.setLineWidth(13.0)
            ctx.setLineCap(.round)
            ctx.move(to: start)
            ctx.addQuadCurve(to: pawPos, control: CGPoint(x: start.x - 9 * blend, y: (start.y + pawPos.y) * 0.5))
            ctx.strokePath()

            ctx.setStrokeColor(pawColor(skin).cgColor)
            ctx.setLineWidth(10.5)
            ctx.move(to: start)
            ctx.addQuadCurve(to: pawPos, control: CGPoint(x: start.x - 9 * blend, y: (start.y + pawPos.y) * 0.5))
            ctx.strokePath()

            ctx.setFillColor(pawColor(skin).cgColor)
            ctx.fillEllipse(in: CGRect(x: pawPos.x - 7.5, y: pawPos.y - 6.0, width: 15, height: 12))

        case .scratching:
            let hip = CGPoint(x: seatX + 26, y: seatY - 6)
            let cLocal = projectHead3D(x: 42, y: -4, z: 8, yawRad: yawRad, pitchRad: pitchRad).pt
            let target = CGPoint(x: headCenter.x + cLocal.x, y: headCenter.y + cLocal.y)
            let kick = sin(physics.idleActionPhase * 22.0) * 6.0 * blend
            let footPos = CGPoint(x: lerp(seatX + 26, target.x + 4, blend), y: lerp(seatY + 10, target.y + kick, blend))

            // Smoothly animates the SAME right hind leg from resting tuck up to cheek/ear
            ctx.setStrokeColor(skin.palette.outline)
            ctx.setLineWidth(12.5)
            ctx.setLineCap(.round)
            ctx.move(to: hip)
            ctx.addQuadCurve(to: footPos, control: CGPoint(x: hip.x + 22 * blend, y: (hip.y + footPos.y) * 0.55))
            ctx.strokePath()

            ctx.setStrokeColor(bodyColor(skin).cgColor)
            ctx.setLineWidth(10.0)
            ctx.move(to: hip)
            ctx.addQuadCurve(to: footPos, control: CGPoint(x: hip.x + 22 * blend, y: (hip.y + footPos.y) * 0.55))
            ctx.strokePath()

            ctx.setFillColor(pawColor(skin).cgColor)
            ctx.fillEllipse(in: CGRect(x: footPos.x - 7.0, y: footPos.y - 5.5, width: 14, height: 11))

        case .pawSwat:
            // Smoothly lift the SAME front leg from its resting spot to swat beside the cheek
            let side: CGFloat = physics.pawSwatSide
            let sy = physics.squashY
            let shoulder = CGPoint(x: seatX + side * 18.0 + physics.headYaw * 3.5, y: seatY - 30.0 * sy)
            let restBottom = CGPoint(x: seatX + side * 16.0 + physics.headYaw * 1.4, y: seatY + 12.0 * sy)
            let swingX = sin(physics.idleActionPhase * 22.0) * 7.0 * blend
            let swingY = cos(physics.idleActionPhase * 22.0) * 4.5 * blend
            let target = CGPoint(x: headCenter.x + side * 44.0 + swingX, y: headCenter.y + 14.0 + swingY)
            let pawPos = CGPoint(x: lerp(restBottom.x, target.x, blend), y: lerp(restBottom.y, target.y, blend))

            ctx.setStrokeColor(skin.palette.outline)
            ctx.setLineWidth(13.0)
            ctx.setLineCap(.round)
            ctx.move(to: shoulder)
            ctx.addQuadCurve(to: pawPos, control: CGPoint(x: shoulder.x + side * 14.0 * blend, y: (shoulder.y + pawPos.y) * 0.5))
            ctx.strokePath()

            ctx.setStrokeColor(pawColor(skin).cgColor)
            ctx.setLineWidth(10.5)
            ctx.move(to: shoulder)
            ctx.addQuadCurve(to: pawPos, control: CGPoint(x: shoulder.x + side * 14.0 * blend, y: (shoulder.y + pawPos.y) * 0.5))
            ctx.strokePath()

            ctx.setFillColor(pawColor(skin).cgColor)
            ctx.fillEllipse(in: CGRect(x: pawPos.x - 7.5, y: pawPos.y - 6.0, width: 15, height: 12))

        case .bellyScratch:
            // Fast angry swipe from chest toward the belly cursor
            let side: CGFloat = physics.pawSwatSide
            let sy = physics.squashY
            let shoulder = CGPoint(x: seatX + side * 18.0, y: seatY - 30.0 * sy)
            let restBottom = CGPoint(x: seatX + side * 16.0, y: seatY + 12.0 * sy)
            let swipe = sin(physics.idleActionPhase * 28.0) * 10.0 * blend
            let target = CGPoint(
                x: physics.angryCursorLocal.x + swipe * 0.7,
                y: physics.angryCursorLocal.y - abs(swipe) * 0.4
            )
            let pawPos = CGPoint(x: lerp(restBottom.x, target.x, blend), y: lerp(restBottom.y, target.y, blend))

            ctx.setStrokeColor(skin.palette.outline)
            ctx.setLineWidth(13.0)
            ctx.setLineCap(.round)
            ctx.move(to: shoulder)
            ctx.addQuadCurve(to: pawPos, control: CGPoint(x: shoulder.x + side * 16.0 * blend, y: (shoulder.y + pawPos.y) * 0.45))
            ctx.strokePath()

            ctx.setStrokeColor(pawColor(skin).cgColor)
            ctx.setLineWidth(10.5)
            ctx.move(to: shoulder)
            ctx.addQuadCurve(to: pawPos, control: CGPoint(x: shoulder.x + side * 16.0 * blend, y: (shoulder.y + pawPos.y) * 0.45))
            ctx.strokePath()

            ctx.setFillColor(pawColor(skin).cgColor)
            ctx.fillEllipse(in: CGRect(x: pawPos.x - 7.5, y: pawPos.y - 6.0, width: 15, height: 12))

        case .none:
            break
        }
        ctx.restoreGState()
    }

    // MARK: - Particles & Helpers

    private func drawParticles(in ctx: CGContext, physics: CatPhysics) {
        for p in physics.particles {
            let progress = p.age / p.lifetime
            let alpha = progress < 0.2 ? (progress / 0.2) : max(0, 1.0 - (progress - 0.2) / 0.8)

            ctx.saveGState()
            ctx.setAlpha(alpha)

            if p.kind == .scratchMark {
                // 3 crisp diagonal claw scratch marks on screen (`///`)
                ctx.translateBy(x: p.x, y: p.y)
                ctx.rotate(by: -0.35 + p.phase)
                ctx.setLineCap(.round)

                let offsets: [CGFloat] = [-4.5, 0.0, 4.5]
                let lengths: [CGFloat] = [14.0, 18.0, 13.0]
                for (dx, len) in zip(offsets, lengths) {
                    let p0 = CGPoint(x: dx, y: -len * 0.5)
                    let p1 = CGPoint(x: dx - 2.0, y: len * 0.5)
                    let ctrl = CGPoint(x: dx + 1.2, y: 0)
                    ctx.setStrokeColor(CGColor(red: 0.12, green: 0.05, blue: 0.08, alpha: 0.45))
                    ctx.setLineWidth(2.0)
                    ctx.move(to: p0); ctx.addQuadCurve(to: p1, control: ctrl)
                    ctx.strokePath()

                    ctx.setStrokeColor(p.color)
                    ctx.setLineWidth(1.1)
                    ctx.move(to: p0); ctx.addQuadCurve(to: p1, control: ctrl)
                    ctx.strokePath()
                }
                ctx.restoreGState()
                continue
            }

            let symbol: String
            switch p.kind {
            case .noteSingle: symbol = "♪"
            case .noteDouble: symbol = "♫"
            case .sparkle: symbol = "✦"
            case .heart: symbol = "♥"
            case .sleepZ: symbol = "z"
            case .scratchMark: symbol = ""
            }

            let fontSize = 15.0 * p.scale
            let font = NSFont.systemFont(ofSize: fontSize, weight: .bold)
            let nsColor = NSColor(cgColor: p.color) ?? .white
            let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: nsColor]
            let attrStr = NSAttributedString(string: symbol, attributes: attrs)

            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: true)
            attrStr.draw(at: CGPoint(x: p.x - fontSize * 0.35, y: p.y - fontSize * 0.5))
            NSGraphicsContext.restoreGraphicsState()

            ctx.restoreGState()
        }
    }

    private func smoothOpenPath(through points: [CGPoint]) -> CGPath {
        let path = CGMutablePath()
        guard points.count >= 2 else { return path }

        path.move(to: points[0])
        if points.count == 2 {
            path.addLine(to: points[1])
            return path
        }
        for i in 1..<(points.count - 1) {
            let mid = CGPoint(x: (points[i].x + points[i + 1].x) * 0.5, y: (points[i].y + points[i + 1].y) * 0.5)
            path.addQuadCurve(to: mid, control: points[i])
        }
        path.addLine(to: points[points.count - 1])
        return path
    }
}

private func lerp(_ a: CGFloat, _ b: CGFloat, _ t: CGFloat) -> CGFloat {
    a + (b - a) * t
}
