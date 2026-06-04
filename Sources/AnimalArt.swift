import AppKit
import SpriteKit

/// Behaviors the companion can perform.
enum AnimalState: CaseIterable {
    case idle, walk, sit, stretch
}

/// A single frame's pose parameters. Frames are rendered procedurally with
/// Core Graphics so v1 needs no external sprite-sheet assets. Real artwork can
/// later replace `textures(for:state:)` with `SKTextureAtlas` lookups.
private struct Pose {
    var bodyBob: CGFloat = 0      // vertical body offset
    var bodyScaleX: CGFloat = 1   // horizontal stretch
    var bodyScaleY: CGFloat = 1   // vertical squash
    var legSwing: CGFloat = 0     // -1...1, gait phase
    var rearDown: CGFloat = 0     // points the rear lowers (sit)
    var headDown: CGFloat = 0     // points the head lowers (stretch/sit)
    var tailWag: CGFloat = 0      // -1...1
}

enum AnimalArt {
    /// Drawing canvas. The creature faces right; feet rest near y = 60.
    static let canvas = CGSize(width: 320, height: 240)
    private static let groundY: CGFloat = 60

    static func textures(for animal: Animal, state: AnimalState) -> [SKTexture] {
        poses(for: state).map { pose in
            let tex = SKTexture(image: render(animal: animal, pose: pose))
            tex.filteringMode = .linear
            return tex
        }
    }

    // MARK: - Pose sequences

    private static func poses(for state: AnimalState) -> [Pose] {
        switch state {
        case .idle:
            return (0..<8).map { i in
                let t = CGFloat(i) / 8 * 2 * .pi
                return Pose(bodyBob: sin(t) * 2.5, tailWag: sin(t))
            }
        case .walk:
            return (0..<8).map { i in
                let t = CGFloat(i) / 8 * 2 * .pi
                return Pose(bodyBob: abs(sin(t * 2)) * 4,
                            legSwing: sin(t),
                            tailWag: sin(t * 2))
            }
        case .sit:
            return (0..<6).map { i in
                let p = min(CGFloat(i) / 3, 1) // ease into the sit, then hold
                return Pose(rearDown: p * 36, headDown: p * 4, tailWag: sin(CGFloat(i)))
            }
        case .stretch:
            return (0..<8).map { i in
                let s = sin(CGFloat(i) / 7 * .pi) // 0 -> 1 -> 0
                return Pose(bodyBob: -s * 5,
                            bodyScaleX: 1 + s * 0.35,
                            bodyScaleY: 1 - s * 0.10,
                            headDown: s * 20)
            }
        }
    }

    // MARK: - Rendering

    private static func render(animal: Animal, pose: Pose) -> NSImage {
        let (fur, dark, belly) = palette(for: animal)
        let img = NSImage(size: canvas)
        img.lockFocus()
        guard let ctx = NSGraphicsContext.current?.cgContext else {
            img.unlockFocus()
            return img
        }
        ctx.setLineJoin(.round)
        ctx.setLineCap(.round)

        let cx = canvas.width / 2
        let bodyW = 170 * pose.bodyScaleX
        let bodyH = 92 * pose.bodyScaleY
        let bodyCY = groundY + 64 + pose.bodyBob - pose.rearDown * 0.45
        let bodyRect = CGRect(x: cx - bodyW / 2, y: bodyCY - bodyH / 2, width: bodyW, height: bodyH)

        // Legs (drawn behind the body).
        let frontX = bodyRect.maxX - 34
        let backX = bodyRect.minX + 34
        drawLeg(ctx, x: backX - 14, top: bodyRect.minY + 18, swing: -pose.legSwing, color: dark)
        drawLeg(ctx, x: frontX + 6, top: bodyRect.minY + 18, swing: pose.legSwing, color: dark)
        drawLeg(ctx, x: backX + 10, top: bodyRect.minY + 16, swing: pose.legSwing, color: fur)
        drawLeg(ctx, x: frontX - 14, top: bodyRect.minY + 16, swing: -pose.legSwing, color: fur)

        // Tail.
        drawTail(ctx, from: CGPoint(x: bodyRect.minX + 8, y: bodyCY + 6),
                 wag: pose.tailWag, pointy: animal == .cat, color: fur)

        // Body.
        ctx.setFillColor(fur.cgColor)
        ctx.fillEllipse(in: bodyRect)
        // Belly highlight.
        ctx.setFillColor(belly.cgColor)
        ctx.fillEllipse(in: bodyRect.insetBy(dx: bodyW * 0.18, dy: bodyH * 0.20)
            .offsetBy(dx: 0, dy: -bodyH * 0.12))

        // Head.
        let headR: CGFloat = 44
        let headC = CGPoint(x: bodyRect.maxX - 6, y: bodyCY + 24 - pose.headDown)
        drawEars(ctx, center: headC, radius: headR, pointy: animal == .cat, fur: fur, dark: dark)
        ctx.setFillColor(fur.cgColor)
        ctx.fillEllipse(in: CGRect(x: headC.x - headR, y: headC.y - headR,
                                   width: headR * 2, height: headR * 2))

        // Face: eye + nose.
        ctx.setFillColor(NSColor.black.cgColor)
        ctx.fillEllipse(in: CGRect(x: headC.x + 8, y: headC.y + 4, width: 9, height: 11))
        ctx.setFillColor(dark.cgColor)
        ctx.fillEllipse(in: CGRect(x: headC.x + headR - 16, y: headC.y - 10, width: 12, height: 9))

        img.unlockFocus()
        return img
    }

    private static func drawLeg(_ ctx: CGContext, x: CGFloat, top: CGFloat,
                                swing: CGFloat, color: NSColor) {
        let footY = groundY
        let dx = swing * 16
        ctx.setStrokeColor(color.cgColor)
        ctx.setLineWidth(17)
        ctx.move(to: CGPoint(x: x, y: top))
        ctx.addLine(to: CGPoint(x: x + dx, y: footY))
        ctx.strokePath()
    }

    private static func drawTail(_ ctx: CGContext, from: CGPoint, wag: CGFloat,
                                 pointy: Bool, color: NSColor) {
        ctx.setStrokeColor(color.cgColor)
        ctx.setLineWidth(pointy ? 14 : 18)
        let ctrl = CGPoint(x: from.x - 40, y: from.y + 30 + wag * 14)
        let end = CGPoint(x: from.x - 24, y: from.y + 70 + wag * 18)
        ctx.move(to: from)
        ctx.addQuadCurve(to: end, control: ctrl)
        ctx.strokePath()
    }

    private static func drawEars(_ ctx: CGContext, center: CGPoint, radius r: CGFloat,
                                 pointy: Bool, fur: NSColor, dark: NSColor) {
        ctx.setFillColor(fur.cgColor)
        if pointy {
            // Triangular cat ears.
            for sign in [CGFloat(-1), 1] {
                let baseX = center.x + sign * r * 0.45
                let baseY = center.y + r * 0.55
                ctx.move(to: CGPoint(x: baseX - 16, y: baseY))
                ctx.addLine(to: CGPoint(x: baseX + sign * 4, y: baseY + 40))
                ctx.addLine(to: CGPoint(x: baseX + 18, y: baseY))
                ctx.closePath()
                ctx.fillPath()
            }
        } else {
            // Floppy dog ears.
            for sign in [CGFloat(-1), 1] {
                let earX = center.x + sign * r * 0.7
                ctx.setFillColor((sign < 0 ? dark : fur).cgColor)
                ctx.fillEllipse(in: CGRect(x: earX - 16, y: center.y - 8,
                                           width: 28, height: 48))
            }
        }
    }

    private static func palette(for animal: Animal) -> (NSColor, NSColor, NSColor) {
        switch animal {
        case .cat:
            return (NSColor(srgbRed: 0.96, green: 0.58, blue: 0.22, alpha: 1),
                    NSColor(srgbRed: 0.82, green: 0.43, blue: 0.13, alpha: 1),
                    NSColor(srgbRed: 1.00, green: 0.82, blue: 0.62, alpha: 1))
        case .dog:
            return (NSColor(srgbRed: 0.64, green: 0.46, blue: 0.30, alpha: 1),
                    NSColor(srgbRed: 0.46, green: 0.31, blue: 0.19, alpha: 1),
                    NSColor(srgbRed: 0.86, green: 0.74, blue: 0.58, alpha: 1))
        }
    }
}
