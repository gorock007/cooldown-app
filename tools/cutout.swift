// Background-removal helper using Apple's Vision framework (macOS 14+).
// Usage: cutout <input> <output.png> [cropX cropY cropW cropH]
import AppKit
import Vision
import CoreImage

let args = CommandLine.arguments
guard args.count >= 3 else { fputs("usage: cutout in out [x y w h]\n", stderr); exit(2) }
let inPath = args[1], outPath = args[2]

guard let nsimg = NSImage(contentsOfFile: inPath),
      let full = nsimg.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
    fputs("cannot load \(inPath)\n", stderr); exit(1)
}

var cg = full
if args.count >= 7, let x = Double(args[3]), let y = Double(args[4]),
   let w = Double(args[5]), let h = Double(args[6]) {
    cg = full.cropping(to: CGRect(x: x, y: y, width: w, height: h)) ?? full
}

let request = VNGenerateForegroundInstanceMaskRequest()
let handler = VNImageRequestHandler(cgImage: cg, options: [:])
do {
    try handler.perform([request])
    guard let result = request.results?.first else { fputs("no foreground found\n", stderr); exit(1) }
    // Pick the single largest instance (the main subject), dropping stray bits.
    var best: (idx: Int, area: Int)?
    for idx in result.allInstances {
        let b = try result.generateMaskedImage(ofInstances: IndexSet(integer: idx),
                                               from: handler, croppedToInstancesExtent: true)
        let area = CVPixelBufferGetWidth(b) * CVPixelBufferGetHeight(b)
        if best == nil || area > best!.area { best = (idx, area) }
    }
    let chosen = best.map { IndexSet(integer: $0.idx) } ?? result.allInstances
    let buffer = try result.generateMaskedImage(ofInstances: chosen,
                                                from: handler,
                                                croppedToInstancesExtent: true)
    let ci = CIImage(cvPixelBuffer: buffer)
    let ctx = CIContext()
    guard let outCG = ctx.createCGImage(ci, from: ci.extent) else { fputs("render failed\n", stderr); exit(1) }
    let rep = NSBitmapImageRep(cgImage: outCG)
    guard let png = rep.representation(using: .png, properties: [:]) else { fputs("encode failed\n", stderr); exit(1) }
    try png.write(to: URL(fileURLWithPath: outPath))
    print("wrote \(outPath) (\(outCG.width)x\(outCG.height))")
} catch {
    fputs("vision error: \(error)\n", stderr); exit(1)
}
