import Testing
import UIKit
@testable import DzzReader

@Suite @MainActor struct SpokenHighlightTests {
    /// Darkest pixel (0...1) of a strip of the rendered view; the text itself is clear, so only the highlight shows.
    private func darkest(_ view: UIView, _ rect: CGRect) -> CGFloat {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(bounds: rect, format: format).image { _ in
            view.drawHierarchy(in: view.bounds, afterScreenUpdates: true)
        }
        var pixels = [UInt8](repeating: 255, count: Int(rect.width * rect.height) * 4)
        let context = CGContext(data: &pixels, width: Int(rect.width), height: Int(rect.height), bitsPerComponent: 8,
                                bytesPerRow: Int(rect.width) * 4, space: CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.draw(image.cgImage!, in: CGRect(origin: .zero, size: rect.size))
        return CGFloat(stride(from: 0, to: pixels.count, by: 4).map { pixels[$0] }.min()!) / 255
    }

    @Test func highlightShowsOnTheSpokenLinesOnly() throws {
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 320, height: 480)
        let view = ChapterTextView.ReaderTextView(usingTextLayoutManager: false)
        view.frame = window.bounds
        view.backgroundColor = .white
        view.tintColor = .black
        view.attributedText = NSAttributedString(string: "一\n二\n三", attributes: [
            .font: UIFont.systemFont(ofSize: 40), .foregroundColor: UIColor.clear,
        ])
        window.addSubview(view)
        window.isHidden = false
        view.spokenRange = NSRange(location: 2, length: 1)
        view.layoutIfNeeded()
        func strip(_ character: Int) -> CGRect {
            let glyph = view.layoutManager.glyphIndexForCharacter(at: character)
            let rect = view.layoutManager.boundingRect(forGlyphRange: NSRange(location: glyph, length: 1), in: view.textContainer)
            return rect.offsetBy(dx: view.textContainerInset.left, dy: view.textContainerInset.top).insetBy(dx: 10, dy: 15).integral
        }
        #expect(darkest(view, strip(2)) < 0.95)
        #expect(darkest(view, strip(0)) > 0.99)
        view.spokenRange = nil
        view.layoutIfNeeded()
        #expect(darkest(view, strip(2)) > 0.99)
    }
}
