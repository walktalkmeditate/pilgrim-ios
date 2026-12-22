import UIKit

/// The still image that leaves the phone: the painting on its paper, the moon's name, and a seal once the moon has ended.
enum EmakiPrint {
    static let margin = 60.0
    static let size = CGSize(width: EmakiCanvas.w + margin * 2, height: EmakiCanvas.h + margin + 150)
    static let paper = UIColor(red: 0.965, green: 0.945, blue: 0.905, alpha: 1)
    private static let ink = UIColor(red: 0.17, green: 0.15, blue: 0.14, alpha: 1)
    private static let vermilion = UIColor(red: 0.70, green: 0.22, blue: 0.16, alpha: 1)

    static func image(of painting: EmakiPainting, name: String, isFinished: Bool) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        format.preferredRange = .standard
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            paper.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            UIImage(cgImage: painting.image).draw(in: CGRect(x: margin, y: margin, width: EmakiCanvas.w, height: EmakiCanvas.h))
            let middle = margin + EmakiCanvas.h + 75
            draw(name, font("CormorantGaramond-Regular", 38), ink.withAlphaComponent(0.8)) { CGPoint(x: margin, y: middle - $0.height / 2) }
            if isFinished { stamp(context.cgContext, at: CGPoint(x: size.width - margin - 72, y: middle - 36)) }
        }
    }

    /// A walker's seal: 歩, to walk.
    private static func stamp(_ context: CGContext, at corner: CGPoint) {
        let box = CGRect(origin: corner, size: CGSize(width: 72, height: 72))
        vermilion.setFill()
        UIBezierPath(roundedRect: box, cornerRadius: 9).fill()
        draw("歩", font("HiraMinProN-W6", 50), paper) { CGPoint(x: box.midX - $0.width / 2, y: box.midY - $0.height / 2) }
    }

    private static func font(_ name: String, _ size: Double) -> UIFont { UIFont(name: name, size: size) ?? .systemFont(ofSize: size) }

    private static func draw(_ text: String, _ font: UIFont, _ color: UIColor, at place: (CGSize) -> CGPoint) {
        let text = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color])
        text.draw(at: place(text.size()))
    }
}
