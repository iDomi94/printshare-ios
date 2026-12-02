import XCTest
import UIKit
@testable import PrintShare

/// The full-screen camera's zoom view (0.9.21): picture fitted and centred, zoom kept across camera frames.
@MainActor
final class CameraZoomTests: XCTestCase {
    private func picture(_ width: CGFloat, _ height: CGFloat) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format).image { ctx in
            UIColor.gray.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        }
    }

    func testLandscapePictureIsFittedAndCentredInPortrait() {
        let view = ZoomScrollView(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        view.setImage(picture(1600, 900))
        view.layoutIfNeeded()
        XCTAssertEqual(view.zoomScale, 1)
        XCTAssertEqual(view.contentSize.width, 400, accuracy: 0.01)
        XCTAssertEqual(view.contentSize.height, 225, accuracy: 0.01)
        XCTAssertEqual(view.contentInset.top, (800 - 225) / 2, accuracy: 0.01)
        XCTAssertEqual(view.contentInset.left, 0, accuracy: 0.01)
    }

    func testTurningTheScreenFitsAgain() {
        let view = ZoomScrollView(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        view.setImage(picture(1600, 900))
        view.layoutIfNeeded()
        view.frame = CGRect(x: 0, y: 0, width: 800, height: 400)
        view.layoutIfNeeded()
        XCTAssertEqual(view.contentSize.width, 711.11, accuracy: 0.01)
        XCTAssertEqual(view.contentSize.height, 400, accuracy: 0.01)
        XCTAssertEqual(view.contentInset.left, (800 - 711.11) / 2, accuracy: 0.01)
    }

    func testNextFrameOfTheSameSizeKeepsTheZoom() {
        let view = ZoomScrollView(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        view.setImage(picture(1600, 900))
        view.layoutIfNeeded()
        view.setZoomScale(3, animated: false)
        view.setImage(picture(1600, 900))
        XCTAssertEqual(view.zoomScale, 3, accuracy: 0.01)
        // another size (switch from live to still images) starts fitted again
        view.setImage(picture(640, 360))
        XCTAssertEqual(view.zoomScale, 1, accuracy: 0.01)
    }
}
