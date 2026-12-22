import CoreGraphics
import Foundation

/// Reads the small part of SVG path syntax the animals are drawn in.
enum EmakiSVGPath {
    static func path(_ data: String) -> CGPath? {
        let path = CGMutablePath()
        let scanner = Scanner(string: data)
        scanner.charactersToBeSkipped = CharacterSet(charactersIn: " ,")
        func numbers(_ count: Int) -> [Double]? {
            var values: [Double] = []
            for _ in 0..<count {
                guard let value = scanner.scanDouble() else { return nil }
                values.append(value)
            }
            return values
        }
        while !scanner.isAtEnd {
            guard let command = scanner.scanCharacter() else { return nil }
            if path.isEmpty, command != "M" { return nil }
            switch command {
            case "M":
                guard let n = numbers(2) else { return nil }
                path.move(to: CGPoint(x: n[0], y: n[1]))
            case "L":
                guard let n = numbers(2) else { return nil }
                path.addLine(to: CGPoint(x: n[0], y: n[1]))
            case "l":
                guard let n = numbers(2) else { return nil }
                path.addLine(to: CGPoint(x: path.currentPoint.x + n[0], y: path.currentPoint.y + n[1]))
            case "C":
                guard let n = numbers(6) else { return nil }
                path.addCurve(
                    to: CGPoint(x: n[4], y: n[5]), control1: CGPoint(x: n[0], y: n[1]), control2: CGPoint(x: n[2], y: n[3]))
            case "A":
                // Only full circles are drawn this way: they hang below their start point.
                guard let n = numbers(7) else { return nil }
                let start = path.currentPoint
                path.addEllipse(in: CGRect(x: start.x - n[0], y: start.y, width: n[0] * 2, height: n[1] * 2))
                path.move(to: start)
            case "Z":
                path.closeSubpath()
            default:
                return nil
            }
        }
        return path
    }
}
