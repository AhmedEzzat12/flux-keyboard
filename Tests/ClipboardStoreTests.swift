import XCTest

final class ClipboardStoreTests: XCTestCase {
    func testLargePhotoIsShrunkWithoutDecodingItWhole() throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let big = UIGraphicsImageRenderer(size: CGSize(width: 6000, height: 4000), format: format).image { ctx in
            UIColor.systemTeal.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 6000, height: 4000))
        }
        let data = try XCTUnwrap(big.jpegData(compressionQuality: 0.8))
        let small = try XCTUnwrap(ClipboardStore.shrunkImage(from: data))
        XCTAssertEqual(small.size.width * small.scale, 2048)
        XCTAssertEqual(small.size.height * small.scale, 1365, accuracy: 1)
    }

    func testDownscaleIsInPixels() {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 3
        let image = UIGraphicsImageRenderer(size: CGSize(width: 1000, height: 500), format: format).image { _ in }
        let small = image.downscaled(maxSide: 1200)
        XCTAssertEqual(small.size.width * small.scale, 1200)
    }

    func testHugeTextIsNotKept() {
        XCTAssertFalse(ClipboardStore.add(String(repeating: "a", count: ClipboardStore.maxTextLength + 1)))
        XCTAssertFalse(ClipboardStore.add("  \n "))
    }
}
