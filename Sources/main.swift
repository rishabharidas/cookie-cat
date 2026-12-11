import AppKit
import CoreGraphics
import Foundation

if CommandLine.arguments.contains("--render-preview") {
    let outDir = "/tmp/cookie_preview"
    try? FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)

    let renderer = CatRenderer()

    let scenarios: [(String, CatSkinId, (CatPhysics) -> Void)] = [
        ("idle", .black, { p in
            p.headYaw = 0.0; p.headPitch = 0.0
        }),
        ("orange_white", .orangeWhite, { p in
            p.headYaw = 0.20; p.headPitch = 0.05; p.eyeLookX = 0.2
        }),
        ("shorthair", .shorthair, { p in
            p.headYaw = -0.20; p.headPitch = 0.05; p.eyeLookX = -0.2
        }),
        ("british_blue", .britishBlue, { p in
            p.headYaw = -0.95; p.headPitch = -0.95; p.eyeLookX = -0.8; p.eyeLookY = -0.8
        }),
        ("british_blue_sleep", .britishBlue, { p in
            p.sleepLevel = 1.0
            p.squashY = 0.68
            p.headBobY = 47.5
            p.headYaw = -0.15
            p.headTilt = -0.16
            p.headPitch = 0.22
        }),
        ("look_left", .black, { p in
            p.headYaw = -0.80; p.headPitch = -0.50; p.eyeLookX = -0.6; p.eyeLookY = -0.5; p.musicLevel = 1.0
            p.particles = [
                FloatingParticle(kind: .noteDouble, x: 215, y: 78, vx: 0, vy: 0, age: 0.4, lifetime: 1.6, scale: 1.1, phase: 0, color: CGColor(red: 0.4, green: 0.85, blue: 1.0, alpha: 1.0)),
                FloatingParticle(kind: .noteSingle, x: 205, y: 60, vx: 0, vy: 0, age: 0.6, lifetime: 1.6, scale: 1.0, phase: 0, color: CGColor(red: 1.0, green: 0.52, blue: 0.76, alpha: 1.0)),
            ]
        }),
        ("look_right", .black, { p in
            p.headYaw = 0.85; p.headPitch = 0.35; p.eyeLookX = 0.6; p.musicLevel = 1.0
        }),
        ("look_down", .black, { p in
            p.headYaw = 0.0; p.headPitch = 1.0; p.eyeLookY = 0.9; p.musicLevel = 1.0
        }),
        ("speaker", .black, { p in
            p.headYaw = -0.25; p.headPitch = 0.05; p.eyeLookX = -0.2; p.musicLevel = 1.0; p.musicBeatPhase = 1.6
            p.particles = [
                FloatingParticle(kind: .noteDouble, x: 72, y: 175, vx: 0, vy: 0, age: 0.35, lifetime: 1.6, scale: 1.1, phase: 0, color: CGColor(red: 0.4, green: 0.85, blue: 1.0, alpha: 1.0)),
                FloatingParticle(kind: .noteSingle, x: 88, y: 158, vx: 0, vy: 0, age: 0.5, lifetime: 1.6, scale: 1.0, phase: 0, color: CGColor(red: 1.0, green: 0.52, blue: 0.76, alpha: 1.0)),
            ]
        }),
        ("yawning", .black, { p in
            p.yawnLevel = 1.0
            p.headPitch = -0.25
        }),
        ("paw_swat", .black, { p in
            p.huntingLevel = 1.0
            p.headYaw = 0.28
            p.idleAction = .pawSwat
            p.pawSwatSide = 1.0
            p.idleActionBlend = 1.0
            p.idleActionPhase = 0.2
        }),
        ("licking", .black, { p in
            p.idleAction = .lickingPaw
            p.idleActionBlend = 1.0
            p.idleActionPhase = 0.25
        }),
        ("angry_scratch", .black, { p in
            p.angryLevel = 1.0
            p.angryCursorLocal = CGPoint(x: 162, y: 186)
            p.idleAction = .bellyScratch
            p.pawSwatSide = 1.0
            p.idleActionBlend = 1.0
            p.idleActionPhase = 0.15
            p.particles = [
                FloatingParticle(kind: .scratchMark, x: 162, y: 186, vx: 0, vy: 0, age: 0.4, lifetime: 2.6, scale: 1.0, phase: 0.0, color: CGColor(red: 1.0, green: 0.36, blue: 0.42, alpha: 1.0)),
            ]
        }),
        ("sleeping", .black, { p in
            p.sleepLevel = 1.0
            p.squashY = 0.68
            p.headBobY = 47.5
            p.headYaw = -0.15
            p.headTilt = -0.16
            p.headPitch = 0.22
            p.particles = [
                FloatingParticle(kind: .sleepZ, x: 175, y: 122, vx: 0, vy: 0, age: 0.4, lifetime: 2.0, scale: 1.0, phase: 0, color: CGColor(red: 0.78, green: 0.86, blue: 1.0, alpha: 1.0)),
            ]
        }),
    ]

    for (name, skinId, configure) in scenarios {
        let skin = SkinSpec.builtIn(skinId)
        let physics = CatPhysics()
        configure(physics)

        let scale: CGFloat = 2.0
        let w = Int(CatRenderer.logicalSize.width * scale)
        let h = Int(CatRenderer.logicalSize.height * scale)

        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: w,
            pixelsHigh: h,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        )!
        let nsCtx = NSGraphicsContext(bitmapImageRep: rep)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = nsCtx
        let ctx = nsCtx.cgContext
        // Flip for CatRenderer coordinates
        ctx.translateBy(x: 0, y: CGFloat(h))
        ctx.scaleBy(x: scale, y: -scale)

        // Subtle dark slate background
        ctx.setFillColor(CGColor(red: 0.14, green: 0.15, blue: 0.18, alpha: 1.0))
        ctx.fill(CGRect(origin: .zero, size: CatRenderer.logicalSize))

        renderer.draw(
            in: ctx,
            skin: skin,
            physics: physics,
            eyeTheme: skinId == .orangeWhite ? .amber : .chartreuse,
            showBorder: true,
            musicDevice: name == "speaker" ? .speaker : .headphones
        )
        NSGraphicsContext.restoreGraphicsState()

        if let png = rep.representation(using: .png, properties: [:]) {
            let path = "\(outDir)/\(name).png"
            try? png.write(to: URL(fileURLWithPath: path))
            print("Saved \(path)")
        }
    }
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
