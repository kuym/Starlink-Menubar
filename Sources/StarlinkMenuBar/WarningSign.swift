import AppKit

/// The red triangular signs that float beside the antenna when something is wrong with the dish itself.
enum WarningSign {
    case hotSurface, service

    /// The drawing's own units; the image is square-ish, filling its width.
    static let size = CGSize(width: 390, height: 350)

    func image(pixelsWide: Int = 780) -> CGImage? {
        let scale = CGFloat(pixelsWide) / Self.size.width
        guard let cg = CGContext(data: nil, width: pixelsWide, height: Int(Self.size.height * scale), bitsPerComponent: 8, bytesPerRow: 0,
                                 space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        cg.translateBy(x: 0, y: CGFloat(cg.height))
        cg.scaleBy(x: scale, y: -scale)                          // y down
        let red = CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1)
        cg.setStrokeColor(red)
        cg.setFillColor(red)

        cg.setLineJoin(.round)
        cg.setLineWidth(20)
        cg.addLines(between: [CGPoint(x: 195, y: 24), CGPoint(x: 372, y: 330), CGPoint(x: 18, y: 330)])
        cg.closePath()
        cg.strokePath()

        switch self {
        case .hotSurface:                                        // three wisps of heat over a surface (ISO 7010 W017)
            cg.setLineWidth(19)
            for x: CGFloat in [150, 190, 230] {
                cg.move(to: CGPoint(x: x + 3, y: 158))
                cg.addCurve(to: CGPoint(x: x + 5, y: 220), control1: CGPoint(x: x - 14, y: 186), control2: CGPoint(x: x - 6, y: 205))
                cg.addCurve(to: CGPoint(x: x + 3, y: 285), control1: CGPoint(x: x + 18, y: 238), control2: CGPoint(x: x + 20, y: 258))
                cg.strokePath()
            }
            cg.fill(CGRect(x: 116, y: 296, width: 158, height: 14))
        case .service:                                           // a tapered exclamation mark
            cg.setLineWidth(16)
            cg.addLines(between: [CGPoint(x: 183, y: 116), CGPoint(x: 207, y: 116), CGPoint(x: 202, y: 228), CGPoint(x: 188, y: 228)])
            cg.closePath()
            cg.drawPath(using: .fillStroke)
            cg.fillEllipse(in: CGRect(x: 176, y: 255, width: 38, height: 38))
        }
        return cg.makeImage()
    }
}
