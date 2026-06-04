import SpriteKit

/// Animates the companion. Modes, in priority order:
///
/// 1. **Frames** — real walk/sit photo sequences (from the videos): the cat
///    walks in from a side with articulated legs, roams, sits to rest, and
///    occasionally wanders off and returns.
/// 2. **Photo** — a single cutout that ambles with a bob (if only one image).
/// 3. **Procedural** — a drawn fallback when no photo exists.
final class AnimalScene: SKScene {
    private let animal: Animal
    private let photo: SKTexture?

    private var container: SKNode?      // owns position + facing
    private var sprite: SKSpriteNode?   // owns texture animation / bob
    private var halfWidth: CGFloat = 0
    private var floorY: CGFloat = 0

    private var walkFrames: [SKTexture] = []
    private var sitFrames: [SKTexture] = []
    private var approachFrames: [SKTexture] = []
    private var idleFrames: [SKTexture] = []
    private var proceduralFrames: [AnimalState: [SKTexture]] = [:]

    private var yNear: CGFloat = 0   // bottom of screen = closest = biggest
    private var yFar: CGFloat = 0    // higher up = farthest = smallest
    private var walkNodeSize: CGSize = .zero // restore size after an approach

    init(size: CGSize, animal: Animal, photo: SKTexture?) {
        self.animal = animal
        self.photo = photo
        super.init(size: size)
        scaleMode = .resizeFill
        backgroundColor = .clear
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func didMove(to view: SKView) {
        guard sprite == nil else { return }

        let walk = AnimalImageProvider.shared.frames(for: animal, state: "walk")
        let sit = AnimalImageProvider.shared.frames(for: animal, state: "sit")
        let approach = AnimalImageProvider.shared.frames(for: animal, state: "approach")
        let idle = AnimalImageProvider.shared.frames(for: animal, state: "idle")

        if let walk, !walk.isEmpty {
            walkFrames = walk
            sitFrames = sit ?? []
            approachFrames = approach ?? []
            setupFrameLife(reference: walk[0])
        } else if let idle, !idle.isEmpty {
            idleFrames = idle
            setupStaticIdle(reference: idle[0])
        } else if let photo {
            setupPhotoLife(photo)
        } else {
            setupProcedural()
        }
    }

    // MARK: - Frame "life" mode (real walk/sit sequences, pseudo-3D roaming)

    private func setupFrameLife(reference: SKTexture) {
        // Depth band: the cat roams between yFar (back, small) and yNear (front, big).
        yNear = size.height * 0.05
        yFar  = size.height * 0.46

        // Bigger cat: this is the height when nearest the viewer.
        let baseHeight = size.height * 0.62
        let aspect = reference.size().width / max(reference.size().height, 1)
        halfWidth = baseHeight * aspect / 2

        let node = SKSpriteNode(texture: reference)
        node.size = CGSize(width: baseHeight * aspect, height: baseHeight)
        walkNodeSize = node.size
        node.anchorPoint = CGPoint(x: 0.5, y: 0.0) // feet on the floor line

        // Start already on-screen so there's no slow entrance.
        let startY = (yNear + yFar) / 2
        let box = SKNode()
        box.position = CGPoint(x: size.width * 0.5, y: startY)
        box.addChild(node)
        addChild(box)
        container = box
        sprite = node
        node.setScale(depthScale(forY: startY))

        liveFrames()
    }

    /// Perspective scale: lower on screen (nearer) is bigger.
    private func depthScale(forY y: CGFloat) -> CGFloat {
        let t = max(0, min(1, (y - yFar) / (yNear - yFar))) // 1 near, 0 far
        return 0.58 + t * 0.42                               // 0.58 ... 1.00
    }

    private func randomFloorPoint() -> CGPoint {
        // yNear (bottom) is numerically smaller than yFar (top); keep the range ordered.
        CGPoint(x: CGFloat.random(in: size.width * 0.12 ... size.width * 0.88),
                y: CGFloat.random(in: yNear ... yFar))
    }

    private func liveFrames() {
        let next: () -> Void = { [weak self] in self?.liveFrames() }
        switch Int.random(in: 0..<10) {
        case 0 where !approachFrames.isEmpty:
            approachMoment(then: next)
        case 1...3 where !sitFrames.isEmpty:
            sitRest(duration: Double.random(in: 3.5...6.5), then: next)
        default:
            roam(to: randomFloorPoint(), then: next)
        }
    }

    /// Occasionally the cat strolls to the middle and walks straight up toward
    /// the viewer (front-facing, growing), then backs off and resumes roaming.
    private func approachMoment(then completion: @escaping () -> Void) {
        let center = CGPoint(x: size.width * 0.5, y: (yNear + yFar) / 2)
        roam(to: center) { [weak self] in self?.beginApproach(then: completion) }
    }

    private func beginApproach(then completion: @escaping () -> Void) {
        guard let container, let sprite, let first = approachFrames.first else { return completion() }
        container.xScale = abs(container.xScale) // face forward
        let aspect = first.size().width / max(first.size().height, 1)
        let height = size.height * 0.62
        sprite.size = CGSize(width: height * aspect, height: height)
        sprite.setScale(1)
        sprite.position = .zero

        let play = SKAction.animate(with: approachFrames, timePerFrame: 0.09, resize: false, restore: false)
        sprite.run(.sequence([play, .wait(forDuration: 0.7), .fadeOut(withDuration: 0.25)])) { [weak self] in
            guard let self, let container = self.container, let sprite = self.sprite else { return completion() }
            sprite.size = self.walkNodeSize
            sprite.texture = self.walkFrames.first
            let p = self.randomFloorPoint()
            container.position = p
            sprite.setScale(self.depthScale(forY: p.y))
            sprite.run(.fadeIn(withDuration: 0.25)) { completion() }
        }
    }

    /// Walk to a point anywhere in the depth band, scaling with depth so the
    /// cat appears to move around the room in 3D. Speed is tuned to the gait.
    private func roam(to target: CGPoint, then completion: @escaping () -> Void) {
        guard let container, let sprite else { return completion() }
        let from = container.position
        let dx = target.x - from.x
        if abs(dx) > 2 { container.xScale = abs(container.xScale) * (dx >= 0 ? 1 : -1) }

        let distance = hypot(target.x - from.x, target.y - from.y)
        let speed: CGFloat = 165 // points/second — natural walking pace, low skating
        let duration = max(0.4, TimeInterval(distance / speed))

        sprite.run(.repeatForever(.animate(with: walkFrames, timePerFrame: 0.08,
                                           resize: false, restore: false)), withKey: "anim")
        let move = SKAction.move(to: target, duration: duration); move.timingMode = .easeInEaseOut
        let scale = SKAction.scale(to: depthScale(forY: target.y), duration: duration)
        scale.timingMode = .easeInEaseOut
        sprite.run(scale)
        container.run(move) { [weak self] in
            self?.sprite?.removeAction(forKey: "anim")
            self?.sprite?.texture = self?.walkFrames.first
            completion()
        }
    }

    private func sitRest(duration: TimeInterval, then completion: @escaping () -> Void) {
        guard let container, let sprite else { return completion() }
        container.xScale = abs(container.xScale) // face forward to sit
        sprite.run(.repeatForever(.animate(with: sitFrames, timePerFrame: 0.13,
                                           resize: false, restore: false)), withKey: "anim")
        container.run(.wait(forDuration: duration)) { [weak self] in
            self?.sprite?.removeAction(forKey: "anim")
            completion()
        }
    }

    // MARK: - Static idle mode (close-up resting animal, no roaming)

    private func setupStaticIdle(reference: SKTexture) {
        let aspect = reference.size().width / max(reference.size().height, 1)
        let width = size.width * 0.5
        let node = SKSpriteNode(texture: reference)
        node.size = CGSize(width: width, height: width / aspect)
        node.anchorPoint = CGPoint(x: 0.5, y: 0.5)

        let box = SKNode()
        box.position = CGPoint(x: size.width * 0.5, y: size.height * 0.46)
        box.addChild(node)
        addChild(box)
        container = box
        sprite = node

        node.run(.repeatForever(.animate(with: idleFrames, timePerFrame: 0.13,
                                         resize: false, restore: false)))
        let inhale = SKAction.scale(to: 1.02, duration: 1.9); inhale.timingMode = .easeInEaseOut
        let exhale = SKAction.scale(to: 1.0, duration: 1.9); exhale.timingMode = .easeInEaseOut
        node.run(.repeatForever(.sequence([inhale, exhale])))
    }

    // MARK: - Single-photo amble (fallback)

    private func setupPhotoLife(_ texture: SKTexture) {
        floorY = size.height * 0.14
        let height = size.height * 0.50
        let aspect = texture.size().width / max(texture.size().height, 1)
        let width = height * aspect
        halfWidth = width / 2

        let node = SKSpriteNode(texture: texture)
        node.size = CGSize(width: width, height: height)
        node.anchorPoint = CGPoint(x: 0.5, y: 0.0)
        node.position = .zero

        let box = SKNode()
        box.position = CGPoint(x: -halfWidth, y: floorY)
        box.addChild(node)
        addChild(box)
        container = box
        sprite = node

        ambleTo(CGFloat.random(in: size.width * 0.3 ... size.width * 0.6)) { [weak self] in
            self?.liveAmble()
        }
    }

    private func liveAmble() {
        let next: () -> Void = { [weak self] in self?.liveAmble() }
        if Int.random(in: 0..<10) < 6 {
            ambleTo(CGFloat.random(in: size.width * 0.12 ... size.width * 0.88), then: next)
        } else {
            restBreathing(duration: Double.random(in: 3...6), then: next)
        }
    }

    private func ambleTo(_ targetX: CGFloat, then completion: @escaping () -> Void) {
        guard let container, let sprite else { return completion() }
        let goingRight = targetX >= container.position.x
        container.xScale = abs(container.xScale) * (goingRight ? 1 : -1)
        let distance = abs(targetX - container.position.x)
        let duration = max(0.5, TimeInterval(distance / 130))

        let up = SKAction.moveBy(x: 0, y: 7, duration: 0.16); up.timingMode = .easeOut
        let down = SKAction.moveBy(x: 0, y: -7, duration: 0.16); down.timingMode = .easeIn
        sprite.run(.repeatForever(.sequence([up, down])), withKey: "bob")
        let move = SKAction.moveTo(x: targetX, duration: duration); move.timingMode = .easeInEaseOut
        container.run(move) { [weak self] in
            self?.sprite?.removeAction(forKey: "bob")
            self?.sprite?.run(.move(to: .zero, duration: 0.15))
            completion()
        }
    }

    private func restBreathing(duration: TimeInterval, then completion: @escaping () -> Void) {
        guard let container, let sprite else { return completion() }
        let inhale = SKAction.scale(to: 1.02, duration: 1.6); inhale.timingMode = .easeInEaseOut
        let exhale = SKAction.scale(to: 1.0, duration: 1.6); exhale.timingMode = .easeInEaseOut
        sprite.run(.repeatForever(.sequence([inhale, exhale])), withKey: "breathe")
        container.run(.wait(forDuration: duration)) { [weak sprite] in
            sprite?.removeAction(forKey: "breathe")
            sprite?.setScale(1)
            completion()
        }
    }

    // MARK: - Procedural mode (no photo at all)

    private func setupProcedural() {
        for state in AnimalState.allCases {
            proceduralFrames[state] = AnimalArt.textures(for: animal, state: state)
        }
        let node = SKSpriteNode(texture: proceduralFrames[.idle]?.first)
        let targetHeight = size.height * 0.42
        let scale = targetHeight / AnimalArt.canvas.height
        node.size = CGSize(width: AnimalArt.canvas.width * scale,
                           height: AnimalArt.canvas.height * scale)
        node.position = CGPoint(x: size.width * 0.5, y: size.height * 0.40)
        addChild(node)
        sprite = node
        runProceduralBehavior()
    }

    private func runProceduralBehavior() {
        let next: () -> Void = { [weak self] in self?.runProceduralBehavior() }
        switch Int.random(in: 0..<10) {
        case 0..<5: proceduralWalk(then: next)
        case 5..<7: proceduralPose(.idle, duration: 2.5, then: next)
        case 7..<9: proceduralPose(.sit, duration: 3.0, then: next)
        default:    proceduralPose(.stretch, duration: 2.2, then: next)
        }
    }

    private func proceduralWalk(then completion: @escaping () -> Void) {
        guard let sprite, let frames = proceduralFrames[.walk] else { return completion() }
        let targetX = CGFloat.random(in: size.width * 0.12 ... size.width * 0.88)
        let goingRight = targetX >= sprite.position.x
        sprite.xScale = abs(sprite.xScale) * (goingRight ? 1 : -1)
        let distance = abs(targetX - sprite.position.x)
        let duration = max(0.6, TimeInterval(distance / 150))
        sprite.run(.repeatForever(.animate(with: frames, timePerFrame: 0.09)), withKey: "anim")
        sprite.run(.moveTo(x: targetX, duration: duration)) { [weak sprite] in
            sprite?.removeAction(forKey: "anim")
            completion()
        }
    }

    private func proceduralPose(_ state: AnimalState, duration: TimeInterval,
                                then completion: @escaping () -> Void) {
        guard let sprite, let frames = proceduralFrames[state] else { return completion() }
        sprite.run(.repeatForever(.animate(with: frames, timePerFrame: 0.12)), withKey: "anim")
        sprite.run(.wait(forDuration: duration)) { [weak sprite] in
            sprite?.removeAction(forKey: "anim")
            completion()
        }
    }
}
