import ActivityKit
import Foundation
import Metal
import SceneKit
import SwiftUI
import UIKit

/// The pictures of the Live Activity and of the printer list (0.9.20): "printed up to layer X" rendered from the G-code
/// preview with the 3D view's mesh, and camera pictures on request. Everything lands in the App Group
/// (`ActivityImages`), where the widget reads it - Live Activity pushes carry no pictures.
@MainActor
enum ActivityPictures {
    /// Pixel size of a layer picture (shown at 52-76 pt).
    static let size = CGSize(width: 228, height: 228)
    /// Above this many segments the thumbnails are drawn as lines (memory, speed).
    static let budget = 120_000
    private static var inFlight: Set<String> = []

    /// Renders the job's layer pictures once (no-op when they exist, or when the job has no preview, e.g. a print
    /// started at the printer). Returns true when the pictures are there.
    @discardableResult
    static func prepare(job: String, api: APIClient) async -> Bool {
        if ActivityImages.hasFrames(job) { return true }
        // iOS refuses GPU work from the background: SceneKit then hands back black pictures (0.9.20/0.9.21 saved them
        // and never tried again). Render only in the foreground; `appBecameActive` tries again.
        guard canRender else { return false }
        guard let folder = ActivityImages.folder(job), let none = ActivityImages.noPreviewURL(job),
              !FileManager.default.fileExists(atPath: none.path), !inFlight.contains(job) else { return false }
        inFlight.insert(job)
        defer { inFlight.remove(job) }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let preview: Preview
        do {
            preview = try await api.preview(job: job)
        } catch let e as APIError where [400, 404, 409].contains(e.status) {
            FileManager.default.createFile(atPath: none.path, contents: Data())
            return false
        } catch {
            return false        // offline for now: the next start of the app tries again
        }
        guard !preview.layers.isEmpty else {
            FileManager.default.createFile(atPath: none.path, contents: Data())
            return false
        }
        let colors = colors(preview)
        let budget = self.budget
        let mesh = await Task.detached(priority: .utility) {
            PlateMesh.build(preview, colors: colors, byTool: true, budget: budget)
        }.value
        return await render(mesh, job: job)
    }

    /// Filament colours (the model as it will look); without them the app's accent orange.
    nonisolated static func colors(_ p: Preview) -> [Int: SIMD3<Float>] {
        var out: [Int: SIMD3<Float>] = [:]
        for k in 0..<16 {
            let hex = (k < p.filamentColors.count ? Color.hexValue(p.filamentColors[k]) : nil)
                ?? (k == 0 ? 0xFF8A3D : PreviewColors.fallbackHex(k))
            out[k] = PreviewColors.rgb(hex)
        }
        return out
    }

    /// Preview layer index shown by picture `n` (-1 = nothing printed yet).
    nonisolated static func upTo(frame n: Int, layers: Int) -> Int {
        Int((Double(n) * Double(layers) / Double(ActivityImages.frames)).rounded(.up)) - 1
    }

    /// The GPU may only be used while the app is in the foreground.
    private static var canRender: Bool { UIApplication.shared.applicationState == .active }

    private static func render(_ mesh: PlateMesh, job: String) async -> Bool {
        guard canRender, let done = ActivityImages.doneURL(job) else { return false }
        try? FileManager.default.removeItem(at: done)
        let plate = PlateScene(mesh, thumbnail: true)
        let renderer = SCNRenderer(device: MTLCreateSystemDefaultDevice(), options: nil)
        renderer.scene = plate.scene
        renderer.pointOfView = plate.camera
        let count = mesh.layers.count
        // the full print last: it must show the model, not only the background
        for n in 0...ActivityImages.frames {
            // locked or switched away while rendering: stop, the pictures are made again in the foreground
            guard canRender, let url = ActivityImages.frameURL(job, n) else { return false }
            plate.show(upTo: upTo(frame: n, layers: count), ghost: true)
            let image = renderer.snapshot(atTime: 0, with: size, antialiasingMode: .multisampling4X)
            guard let cg = image.cgImage, looksRendered(cg, needsModel: n == ActivityImages.frames),
                  let png = image.pngData(), (try? png.write(to: url, options: .atomic)) != nil else { return false }
            await Task.yield()
        }
        return FileManager.default.createFile(atPath: done.path, contents: Data())
    }

    /// A real picture has the scene's grey background in its four corners - opaque, the same colour, not black (a
    /// picture the GPU refused is black or transparent) - and, with `needsModel`, some pixels that differ from it.
    nonisolated static func looksRendered(_ image: CGImage, needsModel: Bool) -> Bool {
        let side = 32
        var px = [UInt8](repeating: 0, count: side * side * 4)
        let drawn = px.withUnsafeMutableBytes { buf -> Bool in
            guard let ctx = CGContext(data: buf.baseAddress, width: side, height: side, bitsPerComponent: 8,
                                      bytesPerRow: side * 4, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            ctx.interpolationQuality = .low
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        guard drawn else { return false }
        let bg = (Int(px[0]), Int(px[1]), Int(px[2]))
        guard px[3] > 240, bg.0 + bg.1 + bg.2 > 30 else { return false }
        func isBackground(_ i: Int) -> Bool {
            let o = i * 4
            return px[o + 3] > 240 && abs(Int(px[o]) - bg.0) <= 8 && abs(Int(px[o + 1]) - bg.1) <= 8
                && abs(Int(px[o + 2]) - bg.2) <= 8
        }
        let corners = [0, side - 1, side * (side - 1), side * side - 1]
        guard corners.allSatisfy(isBackground) else { return false }
        guard needsModel else { return true }
        return (0..<side * side).filter { !isBackground($0) }.count >= 4
    }

    // MARK: camera

    /// One camera picture for the job's Live Activity, then the activity is redrawn. Also called by the Live
    /// Activity's button, with the app started in the background (`RefreshCameraIntent`).
    nonisolated static func refreshCamera(job: String, printer: String, api: APIClient) async {
        guard let url = ActivityImages.cameraURL(job), let folder = ActivityImages.folder(job) else { return }
        guard let jpeg = try? await api.cameraSnapshot(printer: printer, width: 320), !jpeg.isEmpty else { return }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        guard (try? jpeg.write(to: url, options: .atomic)) != nil else { return }
        await redraw(job: job)
    }

    /// iOS draws a Live Activity again only on an update: the same state with a new stale date.
    nonisolated static func redraw(job: String) async {
        for a in Activity<PrintActivityAttributes>.activities where a.attributes.job == job {
            await a.update(ActivityContent(state: a.content.state, staleDate: Date().addingTimeInterval(30 * 60)))
        }
    }

    /// The button in the Live Activity: the app may run without a scene, so it builds its own client from the stored
    /// server (keychain item readable after the first unlock).
    nonisolated static func installIntentHook() {
        ActivityIntentHooks.refreshCamera = { job, printer in
            guard let server: Server = Keychain().getJSON(StoreKey.server), !server.url.isEmpty else { return }
            let api = APIClient(server: server, l10n: L10n(pref: .auto))
            await refreshCamera(job: job, printer: printer, api: api)
        }
    }

    // MARK: cleanup

    /// Pictures of jobs without a Live Activity that are older than a day (the printer list renders them again when
    /// needed).
    static func purge(keep: Set<String>) {
        guard let root = ActivityImages.root,
              let items = try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: [.contentModificationDateKey])
        else { return }
        for dir in items where !keep.contains(dir.lastPathComponent) {
            let at = (try? dir.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
            if Date().timeIntervalSince(at) > 24 * 3600 { try? FileManager.default.removeItem(at: dir) }
        }
    }
}
