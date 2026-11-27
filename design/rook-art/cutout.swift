// Lifts the subject out of each image with macOS Vision (same as Photos "Copy Subject").
import Vision
import CoreImage
import AppKit

for path in CommandLine.arguments.dropFirst() {
    let url = URL(fileURLWithPath: path)
    guard let ci = CIImage(contentsOf: url) else { print("skip", path); continue }
    let req = VNGenerateForegroundInstanceMaskRequest()
    let handler = VNImageRequestHandler(ciImage: ci)
    do {
        try handler.perform([req])
        guard let obs = req.results?.first else { print("no subject", path); continue }
        let buf = try obs.generateMaskedImage(ofInstances: obs.allInstances, from: handler, croppedToInstancesExtent: false)
        let out = CIImage(cvPixelBuffer: buf)
        let ctx = CIContext()
        let dest = url.deletingPathExtension().appendingPathExtension("cut.png")
        try ctx.writePNGRepresentation(of: out, to: dest, format: .RGBA8, colorSpace: CGColorSpaceCreateDeviceRGB())
        print("cut", dest.lastPathComponent, obs.allInstances.count, "instance(s)")
    } catch { print("error", path, error) }
}
