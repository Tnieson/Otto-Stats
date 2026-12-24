import AppKit
import CoreGraphics
import Foundation

let size = 1024
let output = URL(fileURLWithPath: CommandLine.arguments[1])
let colorSpace = CGColorSpaceCreateDeviceRGB()
guard let context = CGContext(data: nil, width: size, height: size,
                              bitsPerComponent: 8, bytesPerRow: 0,
                              space: colorSpace,
                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
    fatalError("Could not create icon drawing context")
}

func color(_ hex: UInt32) -> CGColor {
    CGColor(red: CGFloat((hex >> 16) & 255) / 255,
            green: CGFloat((hex >> 8) & 255) / 255,
            blue: CGFloat(hex & 255) / 255, alpha: 1)
}
let navy = color(0x06183F)
let blue = color(0x55B8F0)
let cream = color(0xFFF3DE)

context.setFillColor(navy)
context.fill(CGRect(x: 0, y: 0, width: size, height: size))

// Bottle body, angled slightly for a distinctive silhouette.
context.saveGState()
context.translateBy(x: 510, y: 490)
context.rotate(by: -0.34)
context.translateBy(x: -510, y: -490)

let body = CGMutablePath()
body.move(to: CGPoint(x: 330, y: 235))
body.addCurve(to: CGPoint(x: 285, y: 300), control1: CGPoint(x: 285, y: 190), control2: CGPoint(x: 285, y: 215))
body.addLine(to: CGPoint(x: 285, y: 635))
body.addCurve(to: CGPoint(x: 365, y: 715), control1: CGPoint(x: 285, y: 680), control2: CGPoint(x: 320, y: 715))
body.addLine(to: CGPoint(x: 610, y: 715))
body.addCurve(to: CGPoint(x: 690, y: 635), control1: CGPoint(x: 655, y: 715), control2: CGPoint(x: 690, y: 680))
body.addLine(to: CGPoint(x: 690, y: 300))
body.addCurve(to: CGPoint(x: 645, y: 235), control1: CGPoint(x: 690, y: 215), control2: CGPoint(x: 690, y: 190))
body.closeSubpath()
context.addPath(body)
context.setFillColor(cream)
context.fillPath()

// Bottle neck and blue cap.
let neck = CGMutablePath()
neck.move(to: CGPoint(x: 365, y: 715))
neck.addLine(to: CGPoint(x: 610, y: 715))
neck.addLine(to: CGPoint(x: 610, y: 775))
neck.addLine(to: CGPoint(x: 365, y: 775))
neck.closeSubpath()
context.addPath(neck)
context.setFillColor(blue)
context.fillPath()

let cap = CGMutablePath()
cap.move(to: CGPoint(x: 365, y: 775))
cap.addLine(to: CGPoint(x: 610, y: 775))
cap.addCurve(to: CGPoint(x: 640, y: 820), control1: CGPoint(x: 640, y: 790), control2: CGPoint(x: 640, y: 810))
cap.addLine(to: CGPoint(x: 640, y: 855))
cap.addCurve(to: CGPoint(x: 585, y: 910), control1: CGPoint(x: 640, y: 885), control2: CGPoint(x: 615, y: 910))
cap.addLine(to: CGPoint(x: 390, y: 910))
cap.addCurve(to: CGPoint(x: 335, y: 855), control1: CGPoint(x: 360, y: 910), control2: CGPoint(x: 335, y: 885))
cap.addLine(to: CGPoint(x: 335, y: 820))
cap.addCurve(to: CGPoint(x: 365, y: 775), control1: CGPoint(x: 335, y: 810), control2: CGPoint(x: 335, y: 790))
cap.closeSubpath()
context.addPath(cap)
context.fillPath()

// Measurement marks.
context.setFillColor(navy)
for y in [570.0, 475.0, 380.0] {
    context.fill(CGRect(x: 365, y: y, width: 105, height: 22))
}
context.restoreGState()

// Tracking/check badge.
let badgeCenter = CGPoint(x: 700, y: 330)
let outer = CGRect(x: badgeCenter.x - 166, y: badgeCenter.y - 166, width: 332, height: 332)
context.setFillColor(blue)
context.fillEllipse(in: outer)
let inner = CGRect(x: badgeCenter.x - 126, y: badgeCenter.y - 126, width: 252, height: 252)
context.setFillColor(navy)
context.fillEllipse(in: inner)

// Cream checkmark.
let check = CGMutablePath()
check.move(to: CGPoint(x: 620, y: 330))
check.addLine(to: CGPoint(x: 675, y: 275))
check.addLine(to: CGPoint(x: 790, y: 395))
check.addLine(to: CGPoint(x: 755, y: 430))
check.addLine(to: CGPoint(x: 675, y: 350))
check.addLine(to: CGPoint(x: 650, y: 380))
check.closeSubpath()
context.addPath(check)
context.setFillColor(cream)
context.fillPath()

guard let cgImage = context.makeImage() else { fatalError("Could not render icon") }
let bitmap = NSBitmapImageRep(cgImage: cgImage)
guard let png = bitmap.representation(using: .png, properties: [:]) else {
    fatalError("Could not encode icon PNG")
}
try png.write(to: output)
print("Generated \(output.path)")
