import AVFoundation
import UIKit

/// One picture of the film of a year, for the screen and for the file alike.
final class InkFilmPainter: @unchecked Sendable {
    let film: InkFilm
    private let picture: CGImage
    private let figures: [UIImage]
    private let paper: InkPaper
    private let title: NSAttributedString
    private let words: NSAttributedString?
    private let motes: [InkAir: UIImage]

    /// `figures` are those of the Journal, with the greeting. `words` stand under the year at the end.
    init(film: InkFilm, picture: CGImage, figures: [CGImage], paper: InkPaper, title: String, words: String?) {
        (self.film, self.picture, self.paper) = (film, picture, paper)
        self.figures = figures.map { UIImage(cgImage: $0) }
        let halo = NSShadow()
        (halo.shadowColor, halo.shadowBlurRadius) = (InkColors.paper(paper), 26)
        func written(_ text: String, _ font: String, _ size: CGFloat, _ color: UIColor) -> NSAttributedString {
            NSAttributedString(string: text, attributes: [.font: UIFont(name: font, size: size) ?? .systemFont(ofSize: size), .foregroundColor: color, .shadow: halo])
        }
        self.title = written(title, "CormorantGaramond-SemiBold", 148, InkColors.ink(paper))
        self.words = words.map { written($0, "Lato-Regular", 36, InkColors.quiet(paper)) }
        motes = Dictionary(uniqueKeysWithValues: InkAir.allCases.map { ($0, InkLifeView.picture(of: $0, isDark: paper != .light)) })
    }

    /// Into the current context, whose upper left corner is that of the picture.
    func draw(at time: Double, in size: CGSize) {
        guard let context = UIGraphicsGetCurrentContext() else { return }
        let now = film.at(time), scale = size.width / now.width, top = now.bottom + now.height
        func y(_ up: Double) -> CGFloat { (top - up) * scale }
        InkColors.paper(paper).setFill()
        context.fill(CGRect(origin: .zero, size: size))
        context.interpolationQuality = .medium
        let whole = CGRect(x: -now.left * scale, y: y(film.height), width: CGFloat(picture.width) * scale, height: CGFloat(picture.height) * scale)
        context.saveGState()
        context.translateBy(x: 0, y: whole.midY * 2)
        context.scaleBy(x: 1, y: -1)
        context.draw(picture, in: whole)
        context.restoreGState()
        paintAir(now, time, scale: scale, context)
        paintWalker(now, x: (now.x - now.left) * scale, y: y(now.up), scale: scale, context)
        paint(title, alpha: now.opening, middle: size.width / 2, y: size.height * 0.2, width: size.width, context)
        guard now.closing > 0 else { return }
        paintMist(now.closing, size, context)
        paint(title, alpha: now.closing, middle: size.width / 2, y: size.height * (words == nil ? 0.86 : 0.83), width: size.width, context)
        if let words { paint(words, alpha: now.closing, middle: size.width / 2, y: size.height * 0.83 + size.width * 0.13, width: size.width, context) }
    }

    /// Between two seasons the air clears before the next comes.
    private func paintAir(_ now: InkFilm.Moment, _ time: Double, scale: CGFloat, _ context: CGContext) {
        guard let air = InkAir(day: now.day, isDark: paper != .light), let image = motes[air] else { return }
        let since = (0..<12).first { InkAir(day: film.at(time - Double($0) * 0.1).day, isDark: paper != .light) != air } ?? 12
        for index in 0..<air.count {
            // The land counts upward here, and what falls falls all the same.
            let mote = air.mote(index, at: time, top: -now.bottom, height: now.height), alpha = mote.alpha * Double(since) / 12
            guard alpha > 0.01 else { continue }
            let size = CGSize(width: image.size.width * mote.size * scale * 2.4, height: image.size.height * mote.size * scale * 2.4)
            context.saveGState()
            context.translateBy(x: (mote.x - now.left) * scale, y: (mote.y + now.bottom) * scale)
            context.rotate(by: mote.turn)
            image.draw(in: CGRect(x: -size.width / 2, y: -size.height / 2, width: size.width, height: size.height), blendMode: .normal, alpha: alpha)
            context.restoreGState()
        }
    }

    /// It rises from below, so that the year stands on paper and not on hills.
    private func paintMist(_ amount: Double, _ size: CGSize, _ context: CGContext) {
        let color = InkColors.paper(paper), colors = [0, 0.86, 0.96].map { color.withAlphaComponent($0 * amount).cgColor } as CFArray
        guard let mist = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors, locations: [0, 0.45, 1]) else { return }
        context.drawLinearGradient(mist, start: CGPoint(x: 0, y: size.height * 0.6), end: CGPoint(x: 0, y: size.height), options: [])
    }

    private func paintWalker(_ now: InkFilm.Moment, x: CGFloat, y: CGFloat, scale: CGFloat, _ context: CGContext) {
        guard figures.indices.contains(now.figure) else { return }
        let unit = 104 * scale / InkWalker.height
        context.saveGState()
        context.translateBy(x: x, y: y)
        if now.isTurned { context.scaleBy(x: -1, y: 1) }
        figures[now.figure].draw(in: CGRect(
            x: -InkWalker.feet.x * unit, y: -InkWalker.feet.y * unit, width: InkWalker.frame.width * unit, height: InkWalker.frame.height * unit))
        context.restoreGState()
    }

    /// Letters are measured for a page as wide as the file.
    private func paint(_ text: NSAttributedString, alpha: Double, middle: CGFloat, y: CGFloat, width: CGFloat, _ context: CGContext) {
        guard alpha > 0.01 else { return }
        let scale = width / CGFloat(InkFilm.wide), size = text.size()
        context.saveGState()
        context.setAlpha(alpha)
        context.beginTransparencyLayer(auxiliaryInfo: nil)
        context.translateBy(x: middle, y: y)
        context.scaleBy(x: scale, y: scale)
        text.draw(at: CGPoint(x: -size.width / 2, y: -size.height / 2))
        text.draw(at: CGPoint(x: -size.width / 2, y: -size.height / 2))
        context.endTransparencyLayer()
        context.restoreGState()
    }
}

/// The film as a file, painted as fast as the phone can. It has no sound.
enum InkFilmWriter {
    enum Failure: Error { case couldNotWrite }

    /// Cancelled, it leaves nothing behind. `seconds` is for tests.
    static func write(_ painter: InkFilmPainter, to url: URL, seconds: Double? = nil, onPart: @escaping @Sendable (Double) -> Void = { _ in }) async throws {
        let work = Task.detached(priority: .userInitiated) { try await paint(painter, to: url, seconds: seconds ?? painter.film.seconds, onPart: onPart) }
        do {
            try await withTaskCancellationHandler { try await work.value } onCancel: { work.cancel() }
        } catch {
            try? FileManager.default.removeItem(at: url)
            throw error
        }
    }

    private static func paint(_ painter: InkFilmPainter, to url: URL, seconds: Double, onPart: (Double) -> Void) async throws {
        let wide = InkFilm.wide, tall = InkFilm.tall, writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: wide, AVVideoHeightKey: tall,
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 6_000_000, AVVideoExpectedSourceFrameRateKey: InkFilm.rate]
        ])
        input.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: wide, kCVPixelBufferHeightKey as String: tall
        ])
        writer.add(input)
        guard let sheet = sheet(), writer.startWriting() else { throw writer.error ?? Failure.couldNotWrite }
        writer.startSession(atSourceTime: .zero)
        let count = Int((seconds * Double(InkFilm.rate)).rounded())
        do {
            for number in 0..<count {
                while !input.isReadyForMoreMediaData {
                    try await Task.sleep(for: .milliseconds(4))
                    if writer.status == .failed { throw writer.error ?? Failure.couldNotWrite }
                }
                try Task.checkCancellation()
                try autoreleasepool {
                    guard let pool = adaptor.pixelBufferPool, let buffer = frame(painter, Double(number) / Double(InkFilm.rate), on: sheet, pool),
                          adaptor.append(buffer, withPresentationTime: CMTime(value: CMTimeValue(number), timescale: CMTimeScale(InkFilm.rate)))
                    else { throw writer.error ?? Failure.couldNotWrite }
                }
                if number.isMultiple(of: 15) { onPart(Double(number) / Double(count)) }
            }
        } catch {
            writer.cancelWriting()
            throw error
        }
        input.markAsFinished()
        writer.endSession(atSourceTime: CMTime(value: CMTimeValue(count), timescale: CMTimeScale(InkFilm.rate)))
        await writer.finishWriting()
        guard writer.status == .completed else { throw writer.error ?? Failure.couldNotWrite }
    }

    /// Each picture is painted in memory of its own and then copied. That of the encoder is very slow to read on a phone, and
    /// whatever is painted over something else reads it: on an iPhone SE one picture took 400 ms there, and takes 5 here.
    private static func sheet() -> CGContext? {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB), let context = CGContext(
            data: nil, width: InkFilm.wide, height: InkFilm.tall, bitsPerComponent: 8, bytesPerRow: InkFilm.wide * 4,
            space: space, bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return nil }
        context.translateBy(x: 0, y: CGFloat(InkFilm.tall))
        context.scaleBy(x: 1, y: -1)
        return context
    }

    private static func frame(_ painter: InkFilmPainter, _ time: Double, on sheet: CGContext, _ pool: CVPixelBufferPool) -> CVPixelBuffer? {
        UIGraphicsPushContext(sheet)
        painter.draw(at: time, in: CGSize(width: InkFilm.wide, height: InkFilm.tall))
        UIGraphicsPopContext()
        var made: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, pool, &made)
        guard let buffer = made, let painted = sheet.data else { return nil }
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        guard let place = CVPixelBufferGetBaseAddress(buffer) else { return nil }
        let row = CVPixelBufferGetBytesPerRow(buffer)
        for line in 0..<InkFilm.tall { memcpy(place + line * row, painted + line * sheet.bytesPerRow, InkFilm.wide * 4) }
        return buffer
    }
}
