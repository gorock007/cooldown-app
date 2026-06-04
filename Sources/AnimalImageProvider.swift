import AppKit
import CoreImage
import SpriteKit
import Vision

/// Supplies a photorealistic, transparent-background texture for an animal.
///
/// Lookup order for each animal (e.g. "cat"):
///   1. ~/Library/Application Support/CoolDown/Animals/cat.{png,jpg,jpeg}  (user override)
///   2. bundled  Resources/Animals/cat.{png,jpg,jpeg}
///
/// If the source already has an alpha channel it is used as-is. If it's a plain
/// photo (e.g. a JPEG), the background is removed on-device with Vision
/// (`VNGenerateForegroundInstanceMaskRequest`, macOS 14+) so any pet photo works.
///
/// Returns `nil` when no image exists, letting `AnimalScene` fall back to the
/// procedural drawing.
final class AnimalImageProvider {
    static let shared = AnimalImageProvider()

    private var cache: [Animal: SKTexture] = [:]
    private var checked: Set<Animal> = []
    private var frameCache: [String: [SKTexture]] = [:]

    /// An ordered animation sequence for a state (e.g. "walk", "sit"), loaded
    /// from `Animals/<animal>/<state>/*.png` in the user override dir or bundle.
    /// Returns `nil` when no frames exist.
    func frames(for animal: Animal, state: String) -> [SKTexture]? {
        let key = "\(animal.rawValue)/\(state)"
        if let cached = frameCache[key] { return cached.isEmpty ? nil : cached }

        var urls: [URL] = []
        if let appSupport = FileManager.default.urls(for: .applicationSupportDirectory,
                                                     in: .userDomainMask).first {
            let dir = appSupport.appendingPathComponent("CoolDown/Animals/\(key)", isDirectory: true)
            if let items = try? FileManager.default.contentsOfDirectory(at: dir,
                                                                        includingPropertiesForKeys: nil) {
                urls = items.filter { $0.pathExtension.lowercased() == "png" }
            }
        }
        if urls.isEmpty {
            urls = Bundle.main.urls(forResourcesWithExtension: "png",
                                    subdirectory: "Animals/\(key)") ?? []
        }

        let textures = urls
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
            .compactMap { url -> SKTexture? in
                guard let image = NSImage(contentsOf: url),
                      let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
                let tex = SKTexture(cgImage: cg)
                tex.filteringMode = .linear
                return tex
            }
        frameCache[key] = textures
        return textures.isEmpty ? nil : textures
    }

    func texture(for animal: Animal) -> SKTexture? {
        if let cached = cache[animal] { return cached }
        if checked.contains(animal) { return nil }
        checked.insert(animal)

        guard let cg = loadCutout(for: animal) else { return nil }
        let texture = SKTexture(cgImage: cg)
        texture.filteringMode = .linear
        cache[animal] = texture
        return texture
    }

    // MARK: - Source resolution

    private func sourceURL(for animal: Animal) -> URL? {
        let name = animal.rawValue
        let exts = ["png", "jpg", "jpeg"]

        if let appSupport = FileManager.default.urls(for: .applicationSupportDirectory,
                                                     in: .userDomainMask).first {
            let dir = appSupport.appendingPathComponent("CoolDown/Animals", isDirectory: true)
            for ext in exts {
                let url = dir.appendingPathComponent("\(name).\(ext)")
                if FileManager.default.fileExists(atPath: url.path) { return url }
            }
        }
        for ext in exts {
            if let url = Bundle.main.url(forResource: name, withExtension: ext, subdirectory: "Animals") {
                return url
            }
        }
        return nil
    }

    private func loadCutout(for animal: Animal) -> CGImage? {
        guard let url = sourceURL(for: animal),
              let image = NSImage(contentsOf: url),
              let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            return nil
        }
        if hasAlpha(cg) { return cg }              // already a cutout
        return removeBackground(cg) ?? cg          // plain photo -> auto-cut
    }

    private func hasAlpha(_ cg: CGImage) -> Bool {
        switch cg.alphaInfo {
        case .first, .last, .premultipliedFirst, .premultipliedLast:
            return true
        default:
            return false
        }
    }

    // MARK: - Vision background removal

    private func removeBackground(_ cg: CGImage) -> CGImage? {
        let request = VNGenerateForegroundInstanceMaskRequest()
        let handler = VNImageRequestHandler(cgImage: cg, options: [:])
        do {
            try handler.perform([request])
            guard let result = request.results?.first else { return nil }

            // Keep only the largest subject, dropping stray instances.
            var best: (idx: Int, area: Int)?
            for idx in result.allInstances {
                let buf = try result.generateMaskedImage(ofInstances: IndexSet(integer: idx),
                                                         from: handler,
                                                         croppedToInstancesExtent: true)
                let area = CVPixelBufferGetWidth(buf) * CVPixelBufferGetHeight(buf)
                if best == nil || area > best!.area { best = (idx, area) }
            }
            let chosen = best.map { IndexSet(integer: $0.idx) } ?? result.allInstances

            let buffer = try result.generateMaskedImage(ofInstances: chosen,
                                                        from: handler,
                                                        croppedToInstancesExtent: true)
            let ci = CIImage(cvPixelBuffer: buffer)
            return CIContext().createCGImage(ci, from: ci.extent)
        } catch {
            NSLog("CoolDown: background removal failed: \(error.localizedDescription)")
            return nil
        }
    }
}
