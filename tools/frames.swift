// Extracts animation frames from green-screen videos, cuts out the animal with
// Vision, and normalizes every frame onto a shared canvas (feet bottom-centered)
// so the frames play as an in-place cycle.
//
// Usage:
//   frames <outDir> <job> [<job> ...]
//   job = "videoPath::label::startFrame::endFrame::step"
//
// Output: <outDir>/<label>/<label>_000.png ...
import AVFoundation
import AppKit
import CoreImage
import Vision

struct Job { let url: URL; let label: String; let start: Int; let end: Int; let step: Int }

let argv = CommandLine.arguments
guard argv.count >= 3 else { fputs("usage: frames outDir job...\n", stderr); exit(2) }
let outDir = URL(fileURLWithPath: argv[1], isDirectory: true)

var jobs: [Job] = []
for raw in argv.dropFirst(2) {
    let p = raw.components(separatedBy: "::")
    guard p.count == 5, let s = Int(p[2]), let e = Int(p[3]), let st = Int(p[4]) else {
        fputs("bad job: \(raw)\n", stderr); exit(2)
    }
    jobs.append(Job(url: URL(fileURLWithPath: p[0]), label: p[1], start: s, end: e, step: st))
}

let ciContext = CIContext()

// Extract an exact frame as CGImage.
func frame(_ url: URL, _ index: Int) -> CGImage? {
    let asset = AVURLAsset(url: url)
    guard let track = asset.tracks(withMediaType: .video).first else { return nil }
    let fps = track.nominalFrameRate > 0 ? Double(track.nominalFrameRate) : 24
    let gen = AVAssetImageGenerator(asset: asset)
    gen.appliesPreferredTrackTransform = true
    gen.requestedTimeToleranceBefore = .zero
    gen.requestedTimeToleranceAfter = .zero
    let time = CMTime(seconds: Double(index) / fps, preferredTimescale: 600)
    return try? gen.copyCGImage(at: time, actualTime: nil)
}

// Cut out the largest foreground subject; returns a full-frame transparent image.
func cutout(_ cg: CGImage) -> CGImage? {
    let request = VNGenerateForegroundInstanceMaskRequest()
    let handler = VNImageRequestHandler(cgImage: cg, options: [:])
    guard (try? handler.perform([request])) != nil, let result = request.results?.first else { return nil }
    var best: (idx: Int, area: Int)?
    for idx in result.allInstances {
        if let b = try? result.generateMaskedImage(ofInstances: IndexSet(integer: idx),
                                                    from: handler, croppedToInstancesExtent: true) {
            let area = CVPixelBufferGetWidth(b) * CVPixelBufferGetHeight(b)
            if best == nil || area > best!.area { best = (idx, area) }
        }
    }
    let chosen = best.map { IndexSet(integer: $0.idx) } ?? result.allInstances
    guard let buffer = try? result.generateMaskedImage(ofInstances: chosen, from: handler,
                                                       croppedToInstancesExtent: false) else { return nil }
    return ciContext.createCGImage(CIImage(cvPixelBuffer: buffer),
                                   from: CIImage(cvPixelBuffer: buffer).extent)
}

// Alpha geometry in bottom-left pixel coordinates (y up).
struct Geo { let minX, maxX, minY, maxY: Int; let centroidX: Double; let w, h: Int }

func geometry(_ cg: CGImage) -> Geo? {
    let w = cg.width, h = cg.height
    var data = [UInt8](repeating: 0, count: w * h * 4)
    guard let ctx = CGContext(data: &data, width: w, height: h, bitsPerComponent: 8,
                              bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(),
                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
    ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
    var minX = w, maxX = 0, minY = h, maxY = 0, count = 0
    var sumX = 0.0
    for y in 0..<h {
        for x in 0..<w {
            if data[(y * w + x) * 4 + 3] > 40 {
                if x < minX { minX = x }; if x > maxX { maxX = x }
                if y < minY { minY = y }; if y > maxY { maxY = y }
                sumX += Double(x); count += 1
            }
        }
    }
    guard count > 0 else { return nil }
    return Geo(minX: minX, maxX: maxX, minY: minY, maxY: maxY,
              centroidX: sumX / Double(count), w: w, h: h)
}

// Pass 1: extract + cut out + measure.
struct Prepared { let label: String; let index: Int; let image: CGImage; let geo: Geo }
var prepared: [Prepared] = []
for job in jobs {
    var n = 0
    var i = job.start
    while i <= job.end {
        if let f = frame(job.url, i), let cut = cutout(f), let g = geometry(cut) {
            prepared.append(Prepared(label: job.label, index: n, image: cut, geo: g))
            n += 1
        } else {
            fputs("  skip \(job.label) frame \(i)\n", stderr)
        }
        i += job.step
    }
    print("\(job.label): prepared \(n) frames")
}
guard !prepared.isEmpty else { fputs("no frames\n", stderr); exit(1) }

// Shared canvas across ALL jobs so the animal keeps a consistent real size.
let pad = 24
let canvasW = (prepared.map { $0.geo.maxX - $0.geo.minX }.max() ?? 0) + pad * 2
let canvasH = (prepared.map { $0.geo.maxY - $0.geo.minY }.max() ?? 0) + pad * 2
print("canvas: \(canvasW)x\(canvasH)")

// Pass 2: render each onto the shared canvas, feet at bottom-center.
for p in prepared {
    guard let ctx = CGContext(data: nil, width: canvasW, height: canvasH, bitsPerComponent: 8,
                              bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { continue }
    ctx.clear(CGRect(x: 0, y: 0, width: canvasW, height: canvasH))
    let ox = Double(canvasW) / 2 - p.geo.centroidX        // centroid -> horizontal center
    let oy = Double(pad) - Double(p.geo.minY)             // feet -> bottom + pad
    ctx.draw(p.image, in: CGRect(x: ox, y: oy, width: Double(p.geo.w), height: Double(p.geo.h)))
    guard let out = ctx.makeImage() else { continue }

    let dir = outDir.appendingPathComponent(p.label, isDirectory: true)
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let name = String(format: "%@_%03d.png", p.label, p.index)
    let rep = NSBitmapImageRep(cgImage: out)
    if let png = rep.representation(using: .png, properties: [:]) {
        try? png.write(to: dir.appendingPathComponent(name))
    }
}
print("done -> \(outDir.path)")
