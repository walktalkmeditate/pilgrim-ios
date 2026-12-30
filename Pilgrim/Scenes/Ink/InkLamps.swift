import UIKit

private let glowing = UIColor(red: 1, green: 0.81, blue: 0.44, alpha: 1)
private let spoken = UIColor(red: 1, green: 0.955, blue: 0.83, alpha: 1)

private func glow(_ radius: CGFloat, _ strength: CGFloat) -> CAGradientLayer {
    let light = CAGradientLayer()
    light.type = .radial
    light.colors = [(0.75, 0.0), (0.27, 0.35), (0.0, 1.0)].map { glowing.withAlphaComponent($0.0 * strength).cgColor }
    light.locations = [0, 0.35, 1]
    (light.startPoint, light.endPoint) = (CGPoint(x: 0.5, y: 0.5), CGPoint(x: 1, y: 1))
    light.bounds = CGRect(x: 0, y: 0, width: radius * 2, height: radius * 2)
    return light
}

/// Lies over the land, and only what is on it takes a touch.
final class InkGlass: UIView {
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        let hit = super.hitTest(point, with: event)
        return hit === self ? nil : hit
    }
}

/// A small lantern at a walk where the word was said, with the sentence under it. Touched, it opens the walk.
final class InkLamp: UIControl {
    static let flame: CGFloat = 30
    let walk: UUID
    var flameX: CGFloat = 0
    private let light = glow(64, 1), lantern = CAShapeLayer(), sentence = UILabel(), day = UILabel(), isOnWater: Bool

    init(_ found: InkAsking.Light, isOnWater: Bool, onOpen: @escaping () -> Void) {
        (walk, self.isOnWater) = (found.place.walk.id, isOnWater)
        super.init(frame: .zero)
        layer.addSublayer(light)
        lantern.path = UIBezierPath(roundedRect: CGRect(x: -6.5, y: -9, width: 13, height: 18), cornerRadius: 3.5).cgPath
        (lantern.fillColor, lantern.strokeColor, lantern.lineWidth) = (UIColor(red: 1, green: 0.89, blue: 0.63, alpha: 1).cgColor, UIColor(red: 0.29, green: 0.2, blue: 0.13, alpha: 1).cgColor, 1)
        layer.addSublayer(lantern)
        let font = UIFontMetrics(forTextStyle: .body).scaledFont(for: UIFont(name: "CormorantGaramond-SemiBold", size: 18) ?? .systemFont(ofSize: 18), maximumPointSize: 30)
        let text = NSMutableAttributedString(string: found.sentence, attributes: [.font: font, .foregroundColor: spoken])
        text.addAttribute(.foregroundColor, value: glowing, range: NSRange(found.word, in: found.sentence))
        sentence.attributedText = text
        sentence.numberOfLines = 4
        day.text = found.place.walk.start.formatted(.dateTime.month(.wide).day().year())
        day.font = UIFontMetrics(forTextStyle: .caption1).scaledFont(for: UIFont(name: "Lato-Regular", size: 12) ?? .systemFont(ofSize: 12), maximumPointSize: 20)
        day.textColor = spoken.withAlphaComponent(0.8)
        for label in [sentence, day] {
            label.textAlignment = .center
            addSubview(label)
        }
        isAccessibilityElement = true
        accessibilityTraits = .button
        accessibilityLabel = "\(EmakiWords.day(found.place.walk.start)). \(found.sentence)"
        accessibilityIdentifier = "ink_lamp"
        addAction(UIAction { _ in
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            onOpen()
        }, for: .touchUpInside)
    }

    required init?(coder: NSCoder) { nil }

    /// Clear of the lantern, and of the water that it stands on.
    private var top: CGFloat { Self.flame + (isOnWater ? 26 : 16) }

    func height(for width: CGFloat) -> CGFloat {
        let room = CGSize(width: width, height: .greatestFiniteMagnitude)
        return top + sentence.sizeThatFits(room).height + 3 + day.sizeThatFits(room).height
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        light.position = CGPoint(x: flameX, y: Self.flame)
        lantern.position = light.position
        CATransaction.commit()
        let room = CGSize(width: bounds.width, height: .greatestFiniteMagnitude), tall = sentence.sizeThatFits(room).height
        sentence.frame = CGRect(x: 0, y: top, width: bounds.width, height: tall)
        day.frame = CGRect(x: 0, y: top + tall + 3, width: bounds.width, height: day.sizeThatFits(room).height)
    }
}

/// The line where the word is written, what may be asked, and the lights at the edge of the page.
final class InkAskFront: UIView {
    let field = UITextField(), onward = UIButton(type: .system)
    var onWord: (String) -> Void = { _ in }
    private let line = UIView(), answer = UILabel(), offers = UIStackView(), column = UIStackView(), edge = UIView(), above = CAGradientLayer()

    /// Deep blue and nearly black, or the white of the paper would lie over everything like milk.
    static func dark(_ paper: InkPaper) -> UIColor {
        paper == .light ? UIColor(red: 0, green: 0.055, blue: 0.27, alpha: 1) : UIColor(red: 0.02, green: 0.03, blue: 0.1, alpha: 1)
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        field.font = UIFontMetrics(forTextStyle: .title2).scaledFont(for: UIFont(name: "CormorantGaramond-SemiBold", size: 26) ?? .systemFont(ofSize: 26), maximumPointSize: 40)
        (field.textColor, field.tintColor, field.textAlignment) = (spoken, glowing, .center)
        (field.autocapitalizationType, field.returnKeyType, field.clearButtonMode) = (.none, .search, .never)
        (field.autocorrectionType, field.spellCheckingType) = (.no, .no)
        field.attributedPlaceholder = NSAttributedString(string: "Ask the land", attributes: [.foregroundColor: spoken.withAlphaComponent(0.6)])
        (field.accessibilityLabel, field.accessibilityHint) = ("Ask the land", "A word that you wrote or said on a walk")
        field.accessibilityIdentifier = "ink_ask"
        line.backgroundColor = spoken.withAlphaComponent(0.45)
        let small = UIFontMetrics(forTextStyle: .body).scaledFont(for: UIFont(name: "CormorantGaramond-SemiBold", size: 19) ?? .systemFont(ofSize: 19), maximumPointSize: 30)
        (answer.font, answer.textColor, answer.textAlignment) = (small, spoken, .center)
        onward.configuration = .plain()
        onward.configuration?.attributedTitle = AttributedString("Next light", attributes: .init([.font: small, .foregroundColor: glowing]))
        onward.accessibilityIdentifier = "ink_next_light"
        (offers.axis, offers.distribution, offers.spacing) = (.horizontal, .equalSpacing, 6)
        (column.axis, column.alignment, column.spacing) = (.vertical, .center, 4)
        [field, line, offers, answer, onward].forEach(column.addArrangedSubview)
        column.setCustomSpacing(6, after: line)
        column.translatesAutoresizingMaskIntoConstraints = false
        edge.isUserInteractionEnabled = false
        edge.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        // What is written on the land goes into the dark before it reaches the line.
        above.locations = [0, 0.14, 0.74, 1]
        layer.addSublayer(above)
        addSubview(edge)
        addSubview(column)
        NSLayoutConstraint.activate([
            column.topAnchor.constraint(equalTo: safeAreaLayoutGuide.topAnchor, constant: 10), column.centerXAnchor.constraint(equalTo: centerXAnchor),
            column.widthAnchor.constraint(equalTo: widthAnchor, multiplier: 0.8), field.widthAnchor.constraint(equalTo: column.widthAnchor),
            field.heightAnchor.constraint(greaterThanOrEqualToConstant: 44), line.widthAnchor.constraint(equalTo: column.widthAnchor), line.heightAnchor.constraint(equalToConstant: 1),
            onward.heightAnchor.constraint(greaterThanOrEqualToConstant: 44)
        ])
        dress(.light)
    }

    required init?(coder: NSCoder) { nil }

    /// Only what can be used takes a touch, and the land under it moves.
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        let hit = super.hitTest(point, with: event)
        return hit === self || hit === column || hit === offers || hit === answer ? nil : hit
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        above.frame = CGRect(x: 0, y: 0, width: bounds.width, height: column.frame.maxY + 56)
        CATransaction.commit()
    }

    func dress(_ paper: InkPaper) {
        // Clear behind the clock, which is dark on light paper.
        above.colors = [0, 0.5, 0.86, 0].map { Self.dark(paper).withAlphaComponent($0).cgColor }
        offer([])
        tell(nil, hasNext: false)
        mark([])
    }

    func offer(_ words: [String]) {
        offers.arrangedSubviews.forEach { $0.removeFromSuperview() }
        let font = UIFontMetrics(forTextStyle: .body).scaledFont(for: UIFont(name: "CormorantGaramond-SemiBold", size: 19) ?? .systemFont(ofSize: 19), maximumPointSize: 26)
        for word in words {
            let button = UIButton(type: .system, primaryAction: UIAction { [weak self] _ in self?.onWord(word) })
            button.configuration = .plain()
            button.configuration?.attributedTitle = AttributedString(word, attributes: .init([.font: font, .foregroundColor: spoken]))
            button.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
            button.accessibilityHint = "Asks the land for this word"
            offers.addArrangedSubview(button)
        }
        offers.isHidden = words.isEmpty
    }

    func tell(_ text: String?, hasNext: Bool) {
        answer.text = text
        answer.isHidden = text == nil
        onward.isHidden = !hasNext
    }

    /// Where on the screen's edge the lights are, for those that are too far away.
    func mark(_ heights: [CGFloat]) {
        edge.layer.sublayers?.forEach { $0.removeFromSuperlayer() }
        for y in Set(heights.map { ($0 / 3).rounded() * 3 }) {
            let light = glow(11, 1.2)
            light.position = CGPoint(x: edge.bounds.width - 10, y: y)
            edge.layer.addSublayer(light)
        }
    }
}
