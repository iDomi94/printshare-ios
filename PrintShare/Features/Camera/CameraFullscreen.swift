import SwiftUI
import UIKit

/// The pictures of one printer camera, live (MJPEG) or still images. Shared by the camera screen and its full-screen
/// view: only the one on top runs a feed (the other one's task is off), and the last picture stays while the feed
/// changes hands, so opening or closing full screen shows no empty frame.
@MainActor @Observable
final class CameraFeed {
    var image: UIImage?
    var failed = false
    /// Whether `image` came from the live stream (a switch between live and still starts empty).
    private var imageIsLive: Bool?

    func run(api: APIClient, printer: String, live: Bool, width: Int?, interval: Double) async {
        if imageIsLive != live { image = nil; imageIsLive = live }
        failed = false
        if live { await stream(api: api, printer: printer) } else { await stills(api: api, printer: printer, width: width, interval: interval) }
    }

    private func stream(api: APIClient, printer: String) async {
        guard let req = await api.cameraRequest(printer: printer, kind: .stream, timeout: 10) else { failed = true; return }
        var got = false
        do {
            for try await frame in MJPEG.frames(req) {
                if let img = UIImage(data: frame) { image = img; got = true; failed = false }
            }
            if !Task.isCancelled && !got { failed = true }
        } catch {
            if !Task.isCancelled { failed = true }
        }
    }

    /// The old picture stays until the next one has loaded, so nothing flickers.
    private func stills(api: APIClient, printer: String, width: Int?, interval: Double) async {
        while !Task.isCancelled {
            do {
                let data = try await api.cameraSnapshot(printer: printer, width: width)
                if let img = UIImage(data: data) { image = img; failed = false } else if image == nil { failed = true }
            } catch {
                if !Task.isCancelled && image == nil { failed = true }
            }
            try? await Task.sleep(for: .seconds(interval))
        }
    }
}

/// The app runs in portrait on the iPhone; only the full-screen camera may turn to landscape. The app delegate answers
/// UIKit with `mask`.
@MainActor
enum OrientationLock {
    static var mask: UIInterfaceOrientationMask = UIDevice.current.userInterfaceIdiom == .pad ? .all : .portrait

    private static var isPhone: Bool { UIDevice.current.userInterfaceIdiom != .pad }

    /// Full screen open: portrait and landscape follow the phone (portrait only again when closed).
    static func allowLandscape(_ allow: Bool) {
        guard isPhone else { return }
        apply(allow ? .allButUpsideDown : .portrait, request: allow ? nil : .portrait)
    }

    /// The rotate button: turns the picture even with the rotation lock on, and keeps it there until pressed again.
    static func toggleLandscape() {
        guard isPhone else { return }
        let target: UIInterfaceOrientationMask = isLandscape ? .portrait : .landscapeRight
        apply(target, request: target)
    }

    static var isLandscape: Bool {
        guard let bounds = scenes.first?.windows.first?.bounds else { return false }
        return bounds.width > bounds.height
    }

    private static var scenes: [UIWindowScene] {
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    }

    private static func apply(_ newMask: UIInterfaceOrientationMask, request: UIInterfaceOrientationMask?) {
        mask = newMask
        for scene in scenes {
            for window in scene.windows {
                var vc = window.rootViewController
                while let current = vc {
                    current.setNeedsUpdateOfSupportedInterfaceOrientations()
                    vc = current.presentedViewController
                }
            }
            if let request { scene.requestGeometryUpdate(.iOS(interfaceOrientations: request)) }
        }
    }
}

/// The camera picture over the whole screen: pinch to zoom, double-tap for a close-up (again = back), drag to move
/// while zoomed, a single tap shows or hides the buttons. Landscape is allowed here. A camera mounted turned
/// (`#rotate=90` on the server) arrives already turned, so it stays the right way round here too.
struct CameraFullscreenView: View {
    let printer: String
    let title: String
    let live: Bool
    let feed: CameraFeed

    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var controls = true
    @State private var away = false
    @State private var showHint = true

    var body: some View {
        let t = app.l10n
        ZStack {
            Color.black.ignoresSafeArea()
            ZoomableImage(image: feed.image) {
                withAnimation(.easeInOut(duration: 0.2)) { controls.toggle() }
            }
            .ignoresSafeArea()
            .accessibilityLabel(t(.camera))

            if feed.image == nil {
                if feed.failed {
                    VStack(spacing: 10) {
                        Image(systemName: "video.slash").font(.largeTitle).foregroundStyle(.white.opacity(0.7))
                        Text(t(.cameraOffline)).font(.subheadline).foregroundStyle(.white.opacity(0.8))
                            .multilineTextAlignment(.center).padding(.horizontal, 24)
                    }
                    .allowsHitTesting(false)
                } else {
                    ProgressView().tint(.white).controlSize(.large).allowsHitTesting(false)
                }
            }

            if controls {
                VStack {
                    HStack(spacing: 12) {
                        Text(title).font(.headline).foregroundStyle(.white).lineLimit(1)
                            .shadow(color: .black.opacity(0.6), radius: 3)
                        Spacer(minLength: 0)
                        if UIDevice.current.userInterfaceIdiom != .pad {
                            roundButton("rectangle.portrait.rotate", label: t(.cameraRotate)) { OrientationLock.toggleLandscape() }
                        }
                        roundButton("arrow.down.right.and.arrow.up.left", label: t(.cameraExitFullscreen)) { dismiss() }
                    }
                    Spacer()
                    if showHint {
                        Text(t(.cameraZoomHint)).font(.footnote).foregroundStyle(.white)
                            .padding(.horizontal, 12).padding(.vertical, 6)
                            .background(.black.opacity(0.55), in: Capsule())
                            .allowsHitTesting(false)
                    }
                }
                .padding(Theme.space)
                .transition(.opacity)
            }
        }
        .statusBarHidden(!controls)
        .persistentSystemOverlays(.hidden)
        .onAppear { OrientationLock.allowLandscape(true) }
        .onDisappear { OrientationLock.allowLandscape(false) }
        .task {
            try? await Task.sleep(for: .seconds(4))
            withAnimation { showHint = false }
        }
        .task(id: scenePhase == .active) {
            guard scenePhase == .active, let api = app.api else { return }
            away = await api.route() == .remote
            // full resolution at home (worth it when zoomed in), smaller pictures away to save mobile data
            await feed.run(api: api, printer: printer, live: live, width: away ? 1280 : nil, interval: away ? 3 : 1)
        }
    }

    private func roundButton(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            Image(systemName: symbol).font(.system(size: 17, weight: .semibold)).foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .background(.black.opacity(0.55), in: Circle())
        }
        .accessibilityLabel(label)
    }
}

/// A picture in a `UIScrollView`: native pinch zoom with bounce, drag while zoomed, double-tap zoom to the tapped
/// spot. New pictures of the same size (every camera frame) keep the zoom and position.
struct ZoomableImage: UIViewRepresentable {
    let image: UIImage?
    var onSingleTap: () -> Void = {}

    func makeUIView(context: Context) -> ZoomScrollView {
        let view = ZoomScrollView()
        view.onSingleTap = onSingleTap
        view.setImage(image)
        return view
    }

    func updateUIView(_ view: ZoomScrollView, context: Context) {
        view.onSingleTap = onSingleTap
        view.setImage(image)
    }
}

final class ZoomScrollView: UIScrollView, UIScrollViewDelegate {
    var onSingleTap: (() -> Void)?
    /// Close-up of a double-tap.
    static let doubleTapScale: CGFloat = 3

    private let imageView = UIImageView()
    private var imageSize: CGSize = .zero
    private var laidOutFor: CGSize = .zero

    override init(frame: CGRect) {
        super.init(frame: frame)
        delegate = self
        minimumZoomScale = 1
        maximumZoomScale = 8
        bouncesZoom = true
        showsHorizontalScrollIndicator = false
        showsVerticalScrollIndicator = false
        contentInsetAdjustmentBehavior = .never
        decelerationRate = .fast
        backgroundColor = .black
        imageView.contentMode = .scaleAspectFit
        addSubview(imageView)

        let double = UITapGestureRecognizer(target: self, action: #selector(doubleTapped(_:)))
        double.numberOfTapsRequired = 2
        let single = UITapGestureRecognizer(target: self, action: #selector(singleTapped))
        single.require(toFail: double)
        addGestureRecognizer(double)
        addGestureRecognizer(single)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func setImage(_ image: UIImage?) {
        imageView.image = image
        let size = image?.size ?? .zero
        if size != imageSize {
            imageSize = size
            fitImage()
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        // a new screen size (turned to landscape and back): fit again
        if bounds.size != laidOutFor {
            laidOutFor = bounds.size
            fitImage()
        }
    }

    /// Back to zoom 1 with the picture fitted into the view and centred.
    private func fitImage() {
        zoomScale = minimumZoomScale
        guard imageSize.width > 0, imageSize.height > 0, bounds.width > 0, bounds.height > 0 else {
            imageView.frame = .zero
            contentSize = .zero
            return
        }
        let scale = min(bounds.width / imageSize.width, bounds.height / imageSize.height)
        let fitted = CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
        imageView.frame = CGRect(origin: .zero, size: fitted)
        contentSize = fitted
        centre()
        contentOffset = CGPoint(x: -contentInset.left, y: -contentInset.top)
    }

    /// Black bars around a picture smaller than the view, evenly on both sides.
    private func centre() {
        let dx = max(0, (bounds.width - contentSize.width) / 2)
        let dy = max(0, (bounds.height - contentSize.height) / 2)
        contentInset = UIEdgeInsets(top: dy, left: dx, bottom: dy, right: dx)
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? { imageView }

    func scrollViewDidZoom(_ scrollView: UIScrollView) { centre() }

    @objc private func doubleTapped(_ gesture: UITapGestureRecognizer) {
        guard imageSize != .zero else { return }
        if zoomScale > minimumZoomScale + 0.01 {
            setZoomScale(minimumZoomScale, animated: true)
            return
        }
        let point = gesture.location(in: imageView)
        let scale = min(Self.doubleTapScale, maximumZoomScale)
        let size = CGSize(width: bounds.width / scale, height: bounds.height / scale)
        zoom(to: CGRect(x: point.x - size.width / 2, y: point.y - size.height / 2, width: size.width, height: size.height),
             animated: true)
    }

    @objc private func singleTapped() { onSingleTap?() }
}
