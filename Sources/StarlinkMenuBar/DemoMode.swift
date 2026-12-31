import AppKit
import AVFoundation
import Orbits
import SceneKit
import SwiftUI

/// `--demo [file.mp4]`: shows the popup's view in a window of its own, plays a 30-second tour of it with an artificial
/// mouse cursor, and records it to a video, then exits.
///
/// The view, its camera and its click handling are the app's own: the tour works them with synthesized mouse events.
/// The dish is simulated (so none is needed, and the video gives away nothing about the user's own); the satellites
/// are the real ones, now, seen from the default location. Each frame is a snapshot of the view with the HUD and the
/// cursor drawn over it, under a drawn menu bar (`DemoDesktop`), so there's no screen recording and no permission to
/// grant.
@MainActor
final class DemoMode {
    static let seconds: TimeInterval = 30
    static let framesPerSecond = 30             // what snapshots can keep up with evenly

    private let sky = SkyScene()
    private let dish = DemoDish()
    private let window: NSWindow
    private let recorder: DemoRecorder
    private var view: OrbitingSCNView!
    private var start: TimeInterval = 0
    private var lastFrame = -1
    private var cursor = CGPoint(x: PopupView.width - 40, y: -30)       // comes in from below the window
    private var pressed = false
    private var releasedAt: TimeInterval = -.infinity
    private var hud: CGImage?
    private var desktop: CGImage?
    private var desktopBars: Int?
    private var hudVersion = -1

    static func run(output: URL) {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        Task { @MainActor in
            do {
                print("Loading the satellites…")
                var constellation = await SatelliteCatalog.buildFromCache(at: Date())
                if constellation == nil, await SatelliteCatalog.download() {
                    constellation = await SatelliteCatalog.buildFromCache(at: Date())
                }
                if constellation == nil { print("Couldn't get the satellites' orbits: there will be no beams.") }
                let demo = try DemoMode(output: output, constellation: constellation)
                print("Recording \(Int(seconds)) seconds; keep the demo's window uncovered…")
                let dropped = try await demo.record()
                print("Wrote \(output.path)" + (dropped > 0 ? " (\(dropped) of \(Int(seconds) * framesPerSecond) frames skipped)" : ""))
                exit(0)
            } catch {
                print("error:", error.localizedDescription)
                exit(1)
            }
        }
        app.run()
    }

    private init(output: URL, constellation: Constellation?) throws {
        let size = CGSize(width: PopupView.width, height: PopupView.skyHeight)
        recorder = try DemoRecorder(output: output, size: DemoDesktop.size, popup: DemoDesktop.popup)
        window = NSWindow(contentRect: CGRect(origin: .zero, size: size), styleMask: .borderless, backing: .buffered, defer: false)
        window.contentView = NSHostingView(rootView: DemoView(sky: sky, dish: dish, constellation: constellation))
        window.level = .floating
        window.ignoresMouseEvents = true                // the real mouse; synthesized events still arrive
        window.center()
        window.orderFrontRegardless()
    }

    // MARK: The tour

    private func record() async throws -> Int {
        let activity = ProcessInfo.processInfo.beginActivity(options: [.userInitiated, .idleDisplaySleepDisabled], reason: "Recording the demo")
        defer { ProcessInfo.processInfo.endActivity(activity) }
        try await Task.sleep(for: .seconds(1))              // for the view to appear and draw
        guard let v = Self.sceneView(in: window.contentView) else { throw DemoError.noView }
        view = v
        // Draw the Earth view once, so that loading it doesn't hold up the first zoom.
        sky.earth.set(1)
        for _ in 0..<5 { _ = v.snapshot(); try await Task.sleep(for: .milliseconds(50)) }
        sky.earth.set(0)
        _ = v.snapshot()
        v.restartAutoOrbit()
        start = now

        // Straight on to the antenna, and turn it to its ideal azimuth.
        await wait(until: 0.9)
        await move(to: antenna, over: 1.2)
        await click(at: 2.4)
        await move(to: { CGPoint(x: 325, y: 170) }, over: 0.7)
        await wait(until: 3.7)
        await turnDish(azimuthDeg: DemoDish.idealAzimuthDeg, over: 2.3)
        await wait(until: 6.6)
        await move(to: antenna, over: 0.6)
        await click(at: 7.3)                                 // and back to the orbit

        // Drag round to the side of the antenna, look at it from there, and correct its tilt.
        await move(to: { CGPoint(x: 90, y: 120) }, over: 0.8)
        await wait(until: 8.4)
        await drag(by: CGVector(dx: 165, dy: 8), over: 1.3)
        await move(to: antenna, over: 0.6)
        await click(at: 10.9)
        await move(to: { CGPoint(x: 325, y: 170) }, over: 0.6)
        await wait(until: 12.2)
        await turnDish(elevationDeg: DemoDish.idealElevationDeg, over: 1.8)
        await wait(until: 14.5)
        await move(to: antenna, over: 0.5)
        await click(at: 15.1)

        // Overhead, north up; hide and show the obstruction map.
        await wait(until: 15.6)
        await move(to: nearestLetter(), over: 0.7)
        await click(at: 16.5)
        await move(to: { CGPoint(x: 285, y: 290) }, over: 0.8)
        await click(at: 17.8)
        await click(at: 18.9)
        await move(to: letter(azimuthDeg: 90), over: 0.6)
        await click(at: 20.0)

        // Out to the Earth view with the satellite button, round the globe, and back with a double-click.
        await move(to: { CGPoint(x: 38, y: PopupView.skyHeight - 26) }, over: 0.8)
        await click(at: 21.1)
        await wait(until: 21.7)
        await move(to: { CGPoint(x: 130, y: 200) }, over: 0.6)
        await wait(until: 22.6)
        await drag(by: CGVector(dx: 150, dy: -25), over: 2.2)
        await move(to: { CGPoint(x: 215, y: 225) }, over: 0.5)
        await click(at: 26.2, count: 2)
        await wait(until: 27.0)
        await move(to: { CGPoint(x: PopupView.width - 40, y: -30) }, over: 1.0)
        await wait(until: Self.seconds)
        return try await recorder.finish(frames: Int(Self.seconds) * Self.framesPerSecond)
    }

    private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }
    private var time: TimeInterval { now - start }

    private func wait(until t: TimeInterval) async {
        while time < t { await nextFrame() }
    }

    /// Moves the cursor to a target, which may itself be moving.
    private func move(to target: () -> CGPoint, over seconds: TimeInterval) async {
        let from = cursor, begun = time
        while time < begun + seconds {
            let k = CGFloat(AutoOrbit.smootherstep(Float((time - begun) / seconds))), to = target()
            cursor = CGPoint(x: from.x + (to.x - from.x) * k, y: from.y + (to.y - from.y) * k)
            await nextFrame()
        }
        cursor = target()
    }

    private func click(at t: TimeInterval, count: Int = 1) async {
        await wait(until: t)
        for i in 1...count {
            press(count: i)
            await wait(until: time + 0.13)
            release(count: i)
            if i < count { await wait(until: time + 0.1) }
        }
    }

    private func drag(by d: CGVector, over seconds: TimeInterval) async {
        press()
        await wait(until: time + 0.2)
        let from = cursor, begun = time
        while time < begun + seconds {
            let k = CGFloat(AutoOrbit.smootherstep(Float((time - begun) / seconds)))
            cursor = CGPoint(x: from.x + d.dx * k, y: from.y + d.dy * k)
            post(.leftMouseDragged)
            await nextFrame()
        }
        await wait(until: time + 0.3)                        // held still, so the view doesn't coast on
        release()
    }

    private func press(count: Int = 1) { pressed = true; post(.leftMouseDown, count: count) }
    private func release(count: Int = 1) { pressed = false; releasedAt = time; post(.leftMouseUp, count: count) }

    private func post(_ type: NSEvent.EventType, count: Int = 1) {
        guard let e = NSEvent.mouseEvent(with: type, location: cursor, modifierFlags: [], timestamp: now,
                                         windowNumber: window.windowNumber, context: nil, eventNumber: 0,
                                         clickCount: count, pressure: type == .leftMouseUp ? 0 : 1) else { return }
        NSApp.postEvent(e, atStart: false)
    }

    /// Turns the simulated dish, as someone aligning it by hand would.
    private func turnDish(azimuthDeg az: Float? = nil, elevationDeg el: Float? = nil, over seconds: TimeInterval) async {
        let begun = time, fromAz = dish.azimuthDeg, fromEl = dish.elevationDeg
        while true {
            let t = min(1, Float((time - begun) / seconds)), k = AutoOrbit.smootherstep(t)
            if let az { dish.azimuthDeg = fromAz + (az - fromAz) * k }
            if let el { dish.elevationDeg = fromEl + (el - fromEl) * k }
            if t >= 1 { return }
            await wait(until: time + 0.1)
        }
    }

    // MARK: Targets

    private func antenna() -> CGPoint { project(SkyScene.terminalCenter) ?? cursor }

    private func letter(azimuthDeg az: Float) -> () -> CGPoint {
        { [self] in project(sky.onCompass(SkyScene.cardinalPosition(azDeg: az))) ?? cursor }
    }

    /// The compass letter nearest the camera.
    private func nearestLetter() -> () -> CGPoint {
        letter(azimuthDeg: [0, 90, 180, 270].min { letter(azimuthDeg: $0)().y < letter(azimuthDeg: $1)().y } ?? 0)
    }

    private func project(_ p: SIMD3<Float>) -> CGPoint? {
        guard let cam = view.pointOfView, let lens = cam.camera else { return nil }
        let c = simd_float4x4(lens.projectionTransform) * simd_inverse(cam.simdWorldTransform) * SIMD4(p, 1)
        guard c.w > 1e-4 else { return nil }
        return CGPoint(x: CGFloat((c.x / c.w + 1) / 2) * view.bounds.width, y: CGFloat((c.y / c.w + 1) / 2) * view.bounds.height)
    }

    // MARK: Frames

    /// Waits for the next frame's time and records it. Frames there's no time for are skipped, not delayed: the
    /// view runs on the clock.
    private func nextFrame() async {
        let due = start + Double(lastFrame + 1) / Double(Self.framesPerSecond)
        // At least a moment, for the events just posted and the view's own work.
        try? await Task.sleep(for: .seconds(max(0.001, due - now)), tolerance: .zero)
        let frame = Int((time * Double(Self.framesPerSecond)).rounded(.down))
        guard frame > lastFrame, time < Self.seconds else { return }
        lastFrame = frame
        dish.tick(time)
        if hudVersion != dish.readoutVersion {
            hudVersion = dish.readoutVersion
            let r = ImageRenderer(content: SkyHUD(status: dish.status, history: dish.history, location: dish.location)
                .frame(width: PopupView.width, height: PopupView.skyHeight).environment(\.colorScheme, .dark))
            r.scale = DemoRecorder.scale
            hud = r.cgImage
            // From the same status as the HUD, so the menu bar's signal strength always matches the popup's.
            let bars = Assessment.bars(dish.status)
            if bars != desktopBars {
                desktopBars = bars
                let d = ImageRenderer(content: DemoDesktop(bars: bars))
                d.scale = DemoRecorder.scale
                desktop = d.cgImage
            }
        }
        guard let scene = view.snapshot().cgImage(forProposedRect: nil, context: nil, hints: nil) else { return }
        // The circle fades and spreads as the button comes up.
        let fade = pressed ? 0 : CGFloat(min(1, (time - releasedAt) / 0.3))
        recorder.add(frame: frame, desktop: desktop, popup: [scene, hud].compactMap { $0 }, cursor: cursor, press: 1 - fade, spread: fade)
    }

    private static func sceneView(in v: NSView?) -> OrbitingSCNView? {
        guard let v else { return nil }
        return (v as? OrbitingSCNView) ?? v.subviews.lazy.compactMap { sceneView(in: $0) }.first
    }
}

enum DemoError: LocalizedError {
    case noView, noEncoder
    var errorDescription: String? {
        switch self {
        case .noView: "The 3D view didn't open."
        case .noEncoder: "The video couldn't be written."
        }
    }
}

/// The popup's content with a dish, as `PopupView` lays it out, with the default display settings.
private struct DemoView: View {
    let sky: SkyScene
    let dish: DemoDish
    let constellation: Constellation?

    var body: some View {
        ZStack {
            SkySceneView(sky: sky, status: dish.status, map: dish.map, constellation: constellation,
                         observer: dish.location.observer, beamOptions: .init(primary: true, secondary: false),
                         showsObstructions: true)
            SkyHUD(status: dish.status, history: dish.history, location: dish.location, onToggleZoom: { sky.toggleZoom?() })
        }
        .frame(width: PopupView.width, height: PopupView.skyHeight)
        .environment(\.colorScheme, .dark)
    }
}

/// What's round the popup in the video: a plain desktop and the right-hand end of a menu bar, with the app's icon
/// (pressed, as its popup is open), Wi-Fi and Control Center.
private struct DemoDesktop: View {
    let bars: Int

    static let menuBarHeight: CGFloat = 28, gap: CGFloat = 5, margin: CGFloat = 8
    static let size = CGSize(width: PopupView.width + 2 * margin, height: menuBarHeight + gap + PopupView.skyHeight + margin)
    /// The popup's place (origin bottom left).
    static let popup = CGRect(x: margin, y: margin, width: PopupView.width, height: PopupView.skyHeight)

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Spacer()
                Image(nsImage: StatusIcon.image(for: .bars(bars)))
                    .padding(.horizontal, 7)
                    .frame(height: 22)
                    .background(.white.opacity(0.22), in: RoundedRectangle(cornerRadius: 6))
                Image(systemName: "wifi").padding(.horizontal, 4)
                Image(systemName: "switch.2").padding(.horizontal, 4)
            }
            .font(.system(size: 14, weight: .medium))
            .foregroundStyle(.white)
            .padding(.trailing, 10)
            .frame(height: Self.menuBarHeight)
            .background(.black.opacity(0.28))
            Spacer(minLength: 0)
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .background(LinearGradient(colors: [Color(red: 0.20, green: 0.31, blue: 0.47), Color(red: 0.10, green: 0.14, blue: 0.25)],
                                   startPoint: .top, endPoint: .bottom))
        .environment(\.colorScheme, .dark)
    }
}

/// A made-up dish, a little out of alignment, with trees to one side. The same every time.
@MainActor @Observable
final class DemoDish {
    static let idealAzimuthDeg: Float = -47, idealElevationDeg: Float = 64

    let location = ObserverLocation(latitude: ObserverLocation.defaultLatitude, longitude: ObserverLocation.defaultLongitude)
    let map = DemoDish.trees()
    private(set) var status = DishStatus()
    private(set) var history: [DishMonitor.Sample] = []
    var azimuthDeg = idealAzimuthDeg - 8.5 { didSet { status.alignment.azimuthDeg = azimuthDeg } }
    var elevationDeg = idealElevationDeg + 5.5 { didSet { status.alignment.elevationDeg = elevationDeg } }
    /// Counts the changes to what the HUD shows.
    @ObservationIgnored private(set) var readoutVersion = 0
    @ObservationIgnored private let began = Date()

    private static let samples = 150, interval: TimeInterval = 2

    init() {
        status.signalQuality = 1
        status.isSnrAboveNoiseFloor = true
        status.alignment.azimuthDeg = azimuthDeg
        status.alignment.elevationDeg = elevationDeg
        status.alignment.desiredAzimuthDeg = Self.idealAzimuthDeg
        status.alignment.desiredElevationDeg = Self.idealElevationDeg
        for i in 0..<Self.samples { poll(i) }
    }

    /// New readings every couple of seconds, as from a real dish.
    func tick(_ time: TimeInterval) {
        while readoutVersion - Self.samples < Int(time / Self.interval) { poll(readoutVersion) }
    }

    private func poll(_ i: Int) {
        let x = Float(i)
        func noise(_ k: Float) -> Float { let s = sin((x + 1) * k) * 43758.547; return s - s.rounded(.down) }
        let loss: Float = (52..<56).contains(i) || i == 108 ? 0.04 : 0
        status.popPingLatencyMs = 31 + 5 * sin(x / 9) + 5 * noise(12.9898) + (loss > 0 ? 24 : 0)
        status.popPingDropRate = loss
        status.downlinkBps = (120 + 70 * sin(x / 5) + 40 * noise(78.233)) * 1e6
        status.uplinkBps = (14 + 5 * sin(x / 7) + 4 * noise(39.425)) * 1e6
        history.append(.init(date: began.addingTimeInterval(Double(i - Self.samples) * Self.interval), latencyMs: status.popPingLatencyMs,
                             dropRate: loss, downBps: status.downlinkBps, upBps: status.uplinkBps, obstructed: false, broken: false))
        if history.count > Self.samples { history.removeFirst() }
        readoutVersion += 1
    }

    /// An obstruction map in the Earth's frame (see `SkyScene.sample`), with a ragged skyline.
    private static func trees() -> ObstructionMap {
        var map = ObstructionMap()
        map.rows = 123; map.cols = 123; map.maxThetaDeg = 80; map.referenceFrame = 1
        let half = Float(map.rows) / 2
        let clumps: [(az: Float, width: Float, height: Float)] = [(38, 16, 47), (72, 11, 38), (118, 9, 31), (205, 13, 41), (262, 8, 30)]
        for row in 0..<map.rows {
            for col in 0..<map.cols {
                let x = Float(col) + 0.5 - half, y = half - Float(row) - 0.5
                let el = 90 - simd_length(SIMD2(x, y)) / half * map.maxThetaDeg, az = atan2(x, y) * 180 / .pi
                let top = clumps.map { $0.height * exp(-pow(remainder(az - $0.az, 360) / $0.width, 2) / 2) }.max() ?? 0
                let ragged = 3 * sin(az * 0.9) + 2 * sin(az * 2.3 + 1)
                map.snr.append(el < 21 + ragged / 3 ? -1 : el < top + ragged ? 0 : 1)
            }
        }
        return map
    }
}

/// Draws the frames and encodes them as H.264.
@MainActor
final class DemoRecorder {
    static let scale: CGFloat = 2
    private static let bitsPerSecond = 2_200_000             // about 8 MB: GitHub takes 10
    /// The circle under the cursor while the button is down (points).
    private static let pressRadius: CGFloat = 13

    private let output: URL, folder: URL, partial: URL        // written to a temporary folder, then moved into place
    private let size: CGSize, popup: CGRect
    private let writer: AVAssetWriter
    private let input: AVAssetWriterInput
    private let adaptor: AVAssetWriterInputPixelBufferAdaptor
    private var written = 0

    init(output: URL, size: CGSize, popup: CGRect) throws {
        self.output = output
        self.size = size
        self.popup = popup
        folder = try FileManager.default.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: output, create: true)
        partial = folder.appendingPathComponent("demo.mp4")
        writer = try AVAssetWriter(outputURL: partial, fileType: .mp4)
        writer.shouldOptimizeForNetworkUse = true
        let w = Int(size.width * Self.scale), h = Int(size.height * Self.scale)
        input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: w, AVVideoHeightKey: h,
            AVVideoColorPropertiesKey: [AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
                                        AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
                                        AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2],
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: Self.bitsPerSecond,
                                              AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
                                              AVVideoExpectedSourceFrameRateKey: DemoMode.framesPerSecond],
        ])
        input.expectsMediaDataInRealTime = true
        adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: w, kCVPixelBufferHeightKey as String: h,
        ])
        writer.add(input)
        guard writer.startWriting() else { throw writer.error ?? DemoError.noEncoder }
        writer.startSession(atSourceTime: .zero)
    }

    /// `popup`: images to draw in the popup's place; `cursor`: relative to it. `press`: how visible the circle under the cursor is; `spread`: how far it has grown, both 0…1.
    func add(frame: Int, desktop: CGImage?, popup layers: [CGImage], cursor: CGPoint, press: CGFloat, spread: CGFloat) {
        guard input.isReadyForMoreMediaData, let pool = adaptor.pixelBufferPool else { return }
        var made: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, pool, &made)
        guard let buffer = made else { return }
        CVPixelBufferLockBaseAddress(buffer, [])
        let drawn: Bool = {
            defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
            guard let cg = CGContext(data: CVPixelBufferGetBaseAddress(buffer), width: CVPixelBufferGetWidth(buffer),
                                     height: CVPixelBufferGetHeight(buffer), bitsPerComponent: 8,
                                     bytesPerRow: CVPixelBufferGetBytesPerRow(buffer), space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                     bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
            else { return false }
            cg.scaleBy(x: Self.scale, y: Self.scale)
            if let desktop { cg.draw(desktop, in: CGRect(origin: .zero, size: size)) }
            let outline = CGPath(roundedRect: popup, cornerWidth: PopupView.cornerRadius, cornerHeight: PopupView.cornerRadius, transform: nil)
            cg.saveGState()
            cg.addPath(outline)
            cg.clip()
            for l in layers { cg.draw(l, in: popup) }
            cg.restoreGState()
            cg.addPath(outline)
            cg.setStrokeColor(CGColor(gray: 1, alpha: 0.18))
            cg.setLineWidth(0.5)
            cg.strokePath()
            cg.translateBy(x: popup.minX, y: popup.minY)
            if press > 0 {
                let r = Self.pressRadius * (1 + 0.6 * spread), circle = CGRect(x: cursor.x - r, y: cursor.y - r, width: 2 * r, height: 2 * r)
                cg.setFillColor(CGColor(srgbRed: 0.45, green: 0.72, blue: 1, alpha: 0.4 * press))
                cg.fillEllipse(in: circle)
                cg.setStrokeColor(CGColor(srgbRed: 0.75, green: 0.88, blue: 1, alpha: 0.95 * press))
                cg.setLineWidth(1.5)
                cg.strokeEllipse(in: circle)
            }
            let arrow = NSCursor.arrow, s = arrow.image.size
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: cg, flipped: false)
            arrow.image.draw(in: CGRect(x: cursor.x - arrow.hotSpot.x, y: cursor.y - s.height + arrow.hotSpot.y, width: s.width, height: s.height))
            NSGraphicsContext.restoreGraphicsState()
            return true
        }()
        if drawn, adaptor.append(buffer, withPresentationTime: Self.time(frame)) { written += 1 }
    }

    /// Finishes the file and puts it in place. Returns how many of the `frames` it should have had are missing.
    func finish(frames: Int) async throws -> Int {
        defer { try? FileManager.default.removeItem(at: folder) }
        input.markAsFinished()
        writer.endSession(atSourceTime: Self.time(frames))
        await writer.finishWriting()
        guard writer.status == .completed, written > 0 else { throw writer.error ?? DemoError.noEncoder }
        _ = try FileManager.default.replaceItemAt(output, withItemAt: partial)
        return frames - written
    }

    private static func time(_ frame: Int) -> CMTime { CMTime(value: CMTimeValue(frame), timescale: CMTimeScale(DemoMode.framesPerSecond)) }
}
