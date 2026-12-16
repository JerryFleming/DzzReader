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

    /// Every line of a sentence that fills several lines has the highlight behind it.
    @Test(arguments: [(14.0, 1.2), (20.0, 1.6), (20.0, 2.2), (28.0, 1.6), (40.0, 1.2)], [2, 3, 5, 8, 12])
    func everyLineOfALongSentenceIsHighlighted(style: (size: Double, spacing: Double), lines: Int) throws {
        let view = ChapterTextView.ReaderTextView(usingTextLayoutManager: false)
        view.layoutManager.delegate = view
        view.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
        view.textContainer.lineFragmentPadding = 0
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = (style.spacing - 1) * style.size
        let perLine = Int((390 - 40) / style.size)
        let text = String(repeating: "佛", count: perLine * (lines - 1) + 3)
        view.attributedText = NSAttributedString(string: "　　" + text, attributes: [
            .font: UIFont.systemFont(ofSize: style.size), .paragraphStyle: paragraph,
        ])
        view.horizontalMargin = 20
        view.spokenRange = NSRange(location: 2, length: (text as NSString).length)
        view.layoutIfNeeded()
        let path = try #require(view.spokenHighlightPath)
        var missing: [Int] = [], count = 0
        let glyphs = NSRange(location: 0, length: view.layoutManager.numberOfGlyphs)
        view.layoutManager.enumerateLineFragments(forGlyphRange: glyphs) { _, used, _, range, _ in
            let last = view.layoutManager.boundingRect(forGlyphRange: NSRange(location: NSMaxRange(range) - 1, length: 1), in: view.textContainer)
            let point = CGPoint(x: last.midX + view.textContainerInset.left, y: used.midY + view.textContainerInset.top)
            if !path.contains(point) { missing.append(count) }
            count += 1
        }
        #expect(count >= lines - 1)   // about: the font decides how many characters fit
        #expect(missing.isEmpty, "of \(count) lines")
    }
}
