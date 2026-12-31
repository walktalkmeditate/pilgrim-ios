import UIKit

/// The colors of words and bare paper, by the paper and not by the phone's own light or dark.
enum InkColors {
    static func paper(_ paper: InkPaper) -> UIColor {
        switch paper {
        case .light: UIColor(red: 0.953, green: 0.943, blue: 0.913, alpha: 1)
        case .dark: UIColor(red: 0.18, green: 0.25, blue: 0.31, alpha: 1)
        case .constellation: UIColor(red: 0.12, green: 0.16, blue: 0.3, alpha: 1)
        }
    }

    /// A card on that paper, for the pages that are read.
    static func card(_ paper: InkPaper) -> UIColor {
        switch paper {
        case .light: UIColor(red: 0.918, green: 0.903, blue: 0.862, alpha: 1)
        case .dark: UIColor(red: 0.13, green: 0.185, blue: 0.235, alpha: 1)
        case .constellation: UIColor(red: 0.085, green: 0.115, blue: 0.225, alpha: 1)
        }
    }

    static func ink(_ paper: InkPaper) -> UIColor {
        paper == .light ? UIColor(red: 0.17, green: 0.14, blue: 0.12, alpha: 1) : UIColor(red: 0.96, green: 0.94, blue: 0.88, alpha: 1)
    }

    static func quiet(_ paper: InkPaper) -> UIColor {
        paper == .light ? UIColor(red: 0.33, green: 0.3, blue: 0.27, alpha: 1) : UIColor(red: 0.83, green: 0.84, blue: 0.84, alpha: 1)
    }
}

private extension UILabel {
    static func words(_ text: String, _ font: String, _ size: CGFloat, _ style: UIFont.TextStyle, _ color: UIColor) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = UIFontMetrics(forTextStyle: style).scaledFont(for: UIFont(name: font, size: size) ?? .systemFont(ofSize: size))
        label.textColor = color
        label.numberOfLines = 0
        return label
    }

    func height(for width: CGFloat) -> CGFloat { sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude)).height.rounded(.up) }
}

/// Words that can grow faint. How much depends on how far their own top is from the clock.
protocol InkFading: UIView {
    var wordsTop: CGFloat { get }
    func show(_ amount: CGFloat)
}

/// A moon's name in its own sky.
final class InkTitle: UIView, InkFading {
    var wordsTop: CGFloat { 0 }
    func show(_ amount: CGFloat) { alpha = amount }

    private let name, below: UILabel

    init(_ moon: InkLand.Moon, count: Int, paper: InkPaper) {
        // Over a night sky the words are light on every paper.
        let isNight = moon.hasSky && moon.sunElevation < -3, light = InkColors.ink(.dark)
        let month = EmakiWords.month(of: moon.index), walks = EmakiWords.count(count)
        name = .words(EmakiWords.name(of: moon.index), "CormorantGaramond-SemiBold", 23, .title2, isNight ? light : InkColors.ink(paper))
        below = .words(moon.hasSky ? "\(month) · \(walks)" : TurningDayService.turningForToday()?.bannerText ?? "Still being painted", "Lato-Regular", 12, .caption1,
                       isNight ? light : InkColors.quiet(paper))
        super.init(frame: .zero)
        let isRight = moon.hasSky && !moon.isMoonLeft
        if UIApplication.shared.preferredContentSizeCategory.isAccessibilityCategory {
            // One word on each line, and no word broken.
            name.text = name.text?.replacingOccurrences(of: " ", with: "\n")
            name.numberOfLines = name.text?.components(separatedBy: "\n").count ?? 1
            name.adjustsFontSizeToFitWidth = true
            name.minimumScaleFactor = 0.4
        }
        for label in [name, below] {
            label.textAlignment = isRight ? .right : .left
            addSubview(label)
        }
        isAccessibilityElement = true
        accessibilityTraits = .header
        accessibilityLabel = [EmakiWords.name(of: moon.index), below.text].compactMap(\.self).joined(separator: ", ")
    }

    required init?(coder: NSCoder) { nil }

    func height(for width: CGFloat) -> CGFloat { name.height(for: width) + 3 + below.height(for: width) }

    override func layoutSubviews() {
        super.layoutSubviews()
        let first = name.height(for: bounds.width)
        name.frame = CGRect(x: 0, y: 0, width: bounds.width, height: first)
        below.frame = CGRect(x: 0, y: first + 3, width: bounds.width, height: bounds.height - first - 3)
    }
}

/// The sign of a solstice or an equinox, one above the other as they are written. It is spoken with the walk.
final class InkTurningSign: UIView, InkFading {
    var wordsTop: CGFloat { 0 }
    func show(_ amount: CGFloat) { alpha = amount }
    private let letters: [UILabel]

    init(_ turning: SeasonalMarker, height: CGFloat, paper: InkPaper) {
        let color = EmakiAlmanac.turningColor(turning) ?? [0, 0, 0], light = paper == .light ? 0 : 0.5
        let ink = UIColor(red: EmakiMath.mix(color[0] / 255, 1, light), green: EmakiMath.mix(color[1] / 255, 1, light), blue: EmakiMath.mix(color[2] / 255, 1, light), alpha: 1)
        letters = (turning.kanji ?? "").map { letter in
            let label = UILabel()
            // It is part of the picture, and does not grow with the text.
            (label.text, label.font, label.textColor) = (String(letter), UIFont(name: "HiraMinProN-W6", size: height * 0.45) ?? .systemFont(ofSize: height * 0.45), ink)
            label.textAlignment = .center
            return label
        }
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        isAccessibilityElement = false
        letters.forEach(addSubview)
    }

    required init?(coder: NSCoder) { nil }

    override func layoutSubviews() {
        super.layoutSubviews()
        for (index, letter) in letters.enumerated() {
            letter.frame = CGRect(x: 0, y: CGFloat(index) * bounds.height / 2, width: bounds.width, height: bounds.height / 2)
        }
    }
}

/// Under the house: when it all began. Touching the house opens the years.
final class InkDoorSign: UIControl, InkFading {
    var houseHeight: CGFloat = 0
    var wordsTop: CGFloat { houseHeight }
    private let name, day: UILabel

    func show(_ amount: CGFloat) { [name, day].forEach { $0.alpha = amount } }

    init(_ start: Date, paper: InkPaper, onOpen: @escaping () -> Void) {
        name = .words("Where it began", "CormorantGaramond-SemiBold", 20, .title3, InkColors.ink(paper))
        day = .words(start.formatted(.dateTime.month(.wide).day().year()), "Lato-Regular", 12, .caption1, InkColors.quiet(paper))
        super.init(frame: .zero)
        for label in [name, day] {
            label.textAlignment = .center
            label.numberOfLines = 1
            label.adjustsFontSizeToFitWidth = true
            label.minimumScaleFactor = 0.4
            addSubview(label)
        }
        isAccessibilityElement = true
        accessibilityTraits = .button
        accessibilityLabel = "Where it began, \(day.text ?? "")"
        accessibilityHint = "Shows your years as pictures"
        accessibilityIdentifier = "ink_doorstep"
        addAction(UIAction { _ in
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            onOpen()
        }, for: .touchUpInside)
    }

    required init?(coder: NSCoder) { nil }

    func wordsHeight(for width: CGFloat) -> CGFloat { name.height(for: width) + 2 + day.height(for: width) }

    override func layoutSubviews() {
        super.layoutSubviews()
        let first = name.height(for: bounds.width)
        name.frame = CGRect(x: 0, y: houseHeight, width: bounds.width, height: first)
        day.frame = CGRect(x: 0, y: houseHeight + first + 2, width: bounds.width, height: day.height(for: bounds.width))
    }
}

/// One walk: its water, which is in the painting, and the words under it: why they set out, when and how far. All of it can be
/// touched, and the water answers with a ring.
final class InkWalkSign: UIControl, InkFading {
    var waterHeight: CGFloat = 0
    var wordsTop: CGFloat { waterHeight }
    /// The water stays, and so does the touch.
    func show(_ amount: CGFloat) {
        words.alpha = amount * strength
        intention?.alpha = amount * strength
    }
    private let strength: CGFloat
    private let words: UILabel
    private let intention: UILabel?
    private let ripple = CAShapeLayer()

    init(_ place: InkLand.Place, paper: InkPaper, onOpen: @escaping (UUID) -> Void) {
        let walk = place.walk, unit = UserPreferences.distanceMeasurementType.safeValue
        let distance = EmakiWords.distance(walk.km, in: unit)
        // Large words stand on two short lines.
        let isLarge = UIApplication.shared.preferredContentSizeCategory.isAccessibilityCategory
        let text = isLarge ? "\(walk.start.formatted(.dateTime.month().day()))\n\(distance)" : "\(walk.start.formatted(.dateTime.month(.wide).day())) · \(distance)"
        words = .words(text, "Lato-Regular", 12, .caption1, InkColors.quiet(paper))
        intention = place.intention.map { .words($0, "CormorantGaramond-Regular", 17, .body, InkColors.ink(paper)) }
        strength = walk.isReleased ? 0.75 : 1
        super.init(frame: .zero)
        words.alpha = strength
        words.textAlignment = .center
        words.adjustsFontSizeToFitWidth = true
        words.minimumScaleFactor = 0.6
        if isLarge { words.numberOfLines = 2 }
        addSubview(words)
        if let intention {
            intention.textAlignment = .center
            intention.numberOfLines = 2
            intention.lineBreakMode = .byTruncatingTail
            addSubview(intention)
        }
        ripple.fillColor = nil
        ripple.strokeColor = (paper == .light ? UIColor(red: 0.16, green: 0.33, blue: 0.45, alpha: 1) : InkColors.ink(paper)).cgColor
        ripple.lineWidth = 1.5
        ripple.opacity = 0
        layer.addSublayer(ripple)
        isAccessibilityElement = true
        accessibilityLabel = "\(EmakiWords.day(walk.start)), \(distance)" + (walk.isReleased ? ", released" : "") + (place.turning.map { ", \($0.name)" } ?? "")
        // Spoken in full, also where there was no room to write it.
        accessibilityValue = walk.intention
        accessibilityIdentifier = "ink_walk_\(walk.id.uuidString.prefix(8))"
        if walk.isReleased {
            isUserInteractionEnabled = false
            accessibilityTraits = .staticText
        } else {
            accessibilityTraits = .button
            addAction(UIAction { [weak self] _ in
                self?.ring()
                onOpen(walk.id)
            }, for: .touchUpInside)
        }
    }

    required init?(coder: NSCoder) { nil }

    /// A ring goes out over the water, or from the words where there is none.
    private func ring() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        let middle = CGPoint(x: bounds.midX, y: waterHeight > 0 ? waterHeight / 2 : bounds.midY)
        let small = CGRect(x: middle.x - 6, y: middle.y - 3, width: 12, height: 6), large = small.insetBy(dx: -bounds.width * 0.32, dy: -bounds.width * 0.14)
        let spread = CABasicAnimation(keyPath: "path"), fade = CABasicAnimation(keyPath: "opacity"), both = CAAnimationGroup()
        (spread.fromValue, spread.toValue) = (UIBezierPath(ovalIn: small).cgPath, UIBezierPath(ovalIn: large).cgPath)
        (fade.fromValue, fade.toValue) = (0.8, 0)
        both.animations = [spread, fade]
        both.duration = 0.9
        both.timingFunction = CAMediaTimingFunction(name: .easeOut)
        ripple.add(both, forKey: "ring")
    }

    private func intentionHeight(for width: CGFloat) -> CGFloat { intention?.height(for: width) ?? 0 }

    func wordsHeight(for width: CGFloat) -> CGFloat { intentionHeight(for: width) + words.height(for: width) + 6 }

    override func layoutSubviews() {
        super.layoutSubviews()
        let first = intentionHeight(for: bounds.width)
        intention?.frame = CGRect(x: 0, y: waterHeight, width: bounds.width, height: first)
        words.frame = CGRect(x: 0, y: waterHeight + first, width: bounds.width, height: words.height(for: bounds.width))
    }
}
