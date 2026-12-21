import CoreImage
import Foundation

/// Green screen: makes one colour of a picture see-through. The decision for
/// every colour is worked out once into a small lookup cube, which the
/// graphics chip then applies to each frame.
enum ChromaKeyRenderer {
    /// Points along each side of the lookup cube.
    static let dimension = 32

    private static let lock = NSLock()
    private static var cubes: [String: Data] = [:]

    /// The lookup cube: for each colour, the colour to show instead, with
    /// removed colours fully see-through. Blue is the slowest-changing axis
    /// and red the fastest, as Core Image expects.
    static func cube(for key: ChromaKey) -> Data {
        let name = "\(key.hue)|\(key.tolerance)"
        lock.lock()
        defer { lock.unlock() }
        if let ready = cubes[name] { return ready }

        let steps = dimension
        var values = [Float](repeating: 0, count: steps * steps * steps * 4)
        var offset = 0
        for blueStep in 0..<steps {
            let blue = Double(blueStep) / Double(steps - 1)
            for greenStep in 0..<steps {
                let green = Double(greenStep) / Double(steps - 1)
                for redStep in 0..<steps {
                    let red = Double(redStep) / Double(steps - 1)
                    if !key.removes(red: red, green: green, blue: blue) {
                        values[offset] = Float(red)
                        values[offset + 1] = Float(green)
                        values[offset + 2] = Float(blue)
                        values[offset + 3] = 1
                    }
                    offset += 4
                }
            }
        }
        let data = values.withUnsafeBufferPointer { Data(buffer: $0) }
        if cubes.count > 16 { cubes.removeAll() }
        cubes[name] = data
        return data
    }

    static func apply(_ key: ChromaKey, to image: CIImage) -> CIImage {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB) else { return image }
        return image.applyingFilter("CIColorCubeWithColorSpace", parameters: [
            "inputCubeDimension": dimension,
            "inputCubeData": cube(for: key),
            "inputColorSpace": space,
        ]).cropped(to: image.extent)
    }
}
