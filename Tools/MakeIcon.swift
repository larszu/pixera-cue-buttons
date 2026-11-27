import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let size = 1024
let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
let context = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                        space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
context.setAllowsAntialiasing(true)
context.setShouldAntialias(true)

func color(_ hex: UInt32) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255,
            blue: CGFloat(hex & 255) / 255, alpha: 1)
}

func rounded(_ rect: CGRect, _ radius: CGFloat, _ fill: UInt32) {
    context.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
    context.setFillColor(color(fill))
    context.fillPath()
}

context.saveGState()
context.setShadow(offset: CGSize(width: 0, height: -16), blur: 29, color: CGColor(gray: 0, alpha: 0.22))
rounded(CGRect(x: 94, y: 106, width: 836, height: 836), 185, 0x1D324F)
context.restoreGState()

let tile = 165.0
let gap = 34.0
for row in 0..<3 {
    for col in 0..<3 {
        let isCue = row == 1 && col == 1
        let rect = CGRect(x: 230 + Double(col) * (tile + gap), y: 242 + Double(row) * (tile + gap),
                          width: tile, height: tile)
        rounded(rect, 32, isCue ? 0x2F7D5C : 0x3C5270)
    }
}

context.setFillColor(color(0xF6F5F0))
context.move(to: CGPoint(x: 491, y: 486))
context.addLine(to: CGPoint(x: 491, y: 563))
context.addLine(to: CGPoint(x: 552, y: 524.5))
context.closePath()
context.fillPath()

func bigEndianBytes(_ value: Int) -> Data {
    var encoded = UInt32(value).bigEndian
    return withUnsafeBytes(of: &encoded) { Data($0) }
}

let original = context.makeImage()!
var entries = Data()
for (edge, kind) in [(16, "icp4"), (32, "icp5"), (64, "icp6"), (128, "ic07"), (256, "ic08"),
                     (512, "ic09"), (1024, "ic10")] {
    let scaled = CGContext(data: nil, width: edge, height: edge, bitsPerComponent: 8, bytesPerRow: 0,
                           space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    scaled.interpolationQuality = .high
    scaled.draw(original, in: CGRect(x: 0, y: 0, width: edge, height: edge))
    let png = NSMutableData()
    let encoder = CGImageDestinationCreateWithData(png, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(encoder, scaled.makeImage()!, nil)
    guard CGImageDestinationFinalize(encoder) else { throw CocoaError(.fileWriteUnknown) }
    entries.append(Data(kind.utf8))
    entries.append(bigEndianBytes(png.length + 8))
    entries.append(png as Data)
}
let icon = Data("icns".utf8) + bigEndianBytes(entries.count + 8) + entries
try icon.write(to: URL(fileURLWithPath: CommandLine.arguments[1]), options: .atomic)
