import UIKit

/// The still picture of a year that leaves the phone: the painting on its paper, and words only when the walker wants them.
enum InkYearPrint {
    static let margin = 60.0, wordsHeight = 210.0

    static func image(of picture: CGImage, on paper: InkPaper, words: (title: String, line: String)?) -> UIImage {
        let size = CGSize(width: Double(picture.width) + margin * 2, height: Double(picture.height) + margin * 2 + (words == nil ? 0 : wordsHeight - margin))
        let format = UIGraphicsImageRendererFormat()
        (format.scale, format.opaque, format.preferredRange) = (1, true, .standard)
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            InkColors.paper(paper).setFill()
            context.fill(CGRect(origin: .zero, size: size))
            UIImage(cgImage: picture).draw(in: CGRect(x: margin, y: margin, width: Double(picture.width), height: Double(picture.height)))
            guard let words else { return }
            let top = margin + Double(picture.height)
            draw(words.title, "CormorantGaramond-SemiBold", 76, InkColors.ink(paper), middle: size.width / 2, y: top + 28)
            draw(words.line, "Lato-Regular", 30, InkColors.quiet(paper), middle: size.width / 2, y: top + 126)
        }
    }

    private static func draw(_ text: String, _ font: String, _ size: Double, _ color: UIColor, middle: Double, y: Double) {
        let text = NSAttributedString(string: text, attributes: [.font: UIFont(name: font, size: size) ?? .systemFont(ofSize: size), .foregroundColor: color])
        text.draw(at: CGPoint(x: middle - text.size().width / 2, y: y))
    }
}
