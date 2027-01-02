import AppKit

/// Renders the menu bar image, the app's own symbol: a Starlink dish on its kickstand with the signal bars on its
/// face, struck through without a dish, or with an exclamation mark for anything that needs attention. It's drawn from `Design/signal-icon.svg` (via `SignalIconShapes`) as a
/// vector template image, so it's sharp at any scale and follows the menu bar's appearance.
enum StatusIcon {
    static func image(for state: IconState) -> NSImage {
        switch state {
        case .bars(let n):
            return signal(bars: n, label: "Starlink: \(n) of 4 bars")
        case .searching:                         // the dish is there, but no service or connection yet
            return signal(bars: 0, label: "Starlink: no service")
        case .obstructed:
            return alert(label: "Starlink obstructed")
        case .misaligned:
            return alert(label: "Starlink misaligned")
        case .disabled:
            return alert(label: "Starlink service disabled")
        case .hardwareFault(let key):
            return alert(label: key.hasPrefix("thermal") ? "Starlink thermal shutdown" : "Starlink hardware fault")
        case .notOnStarlink:                     // no dish found
            return signal(bars: nil, label: "No Starlink dish found")
        }
    }

    /// The dish symbol with `bars` of 4 bars lit (0: dish there, no service), or (nil) struck through: no dish.
    static func signal(bars: Int?, label: String) -> NSImage {
        draw(label: label) { fill, erase in
            fill("frame")
            fill("stand")
            if let bars {
                for i in 0..<max(0, min(4, bars)) { fill("bar-\(i + 1)") }
            } else {
                fill("none-edge")
                erase("none-cut")                // the gap round the slash
                fill("none-slash")
            }
        }
    }

    /// The dish symbol, hollow, with an exclamation mark: it needs attention.
    static func alert(label: String) -> NSImage {
        draw(label: label) { fill, erase in
            fill("frame")
            fill("stand")
            fill("none-edge")
            erase("alert-cut")                   // the gap round the mark
            fill("alert-mark")
        }
    }

    /// A template image composed of `SignalIconShapes` layers, each filled over or erased from those before it.
    private static func draw(label: String, _ compose: @escaping (_ fill: (String) -> Void, _ erase: (String) -> Void) -> Void) -> NSImage {
        let L = SignalIconShapes.layers
        let img = NSImage(size: SignalIconShapes.size, flipped: true) { _ in
            guard let cg = NSGraphicsContext.current?.cgContext else { return false }
            func fill(_ id: String) {
                guard let layer = L[id] else { return }
                // A partly transparent layer is drawn whole, then faded, so its overlapping shapes don't darken.
                let faded = layer.opacity < 1
                if faded { cg.setAlpha(layer.opacity); cg.beginTransparencyLayer(auxiliaryInfo: nil) }
                for shape in layer.shapes {
                    let p = CGMutablePath()
                    for ring in shape.outlines { p.addLines(between: ring); p.closeSubpath() }
                    cg.addPath(p)
                    cg.fillPath(using: shape.evenOdd ? .evenOdd : .winding)
                }
                if faded { cg.endTransparencyLayer(); cg.setAlpha(1) }
            }
            cg.setFillColor(.black)
            compose(fill) { id in
                cg.setBlendMode(.clear)
                fill(id)
                cg.setBlendMode(.normal)
            }
            return true
        }
        img.isTemplate = true
        img.accessibilityDescription = label
        return img
    }
}
