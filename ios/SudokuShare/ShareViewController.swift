import UIKit
import UniformTypeIdentifiers
import Vision
import ImageIO
import CoreImage

final class ShareViewController: UIViewController {
    private let label = UILabel()
    private let apply = UIButton(type: .system)
    private var candidate: String?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        label.numberOfLines = 0
        label.font = UIFont.preferredFont(forTextStyle: .body)
        label.adjustsFontForContentSizeCategory = true
        label.text = SurfaceStore.localized("native_share_reading")
        apply.setTitle(SurfaceStore.localized("native_share_send"), for: .normal)
        apply.titleLabel?.numberOfLines = 0
        apply.titleLabel?.textAlignment = .center
        apply.isEnabled = false
        apply.addTarget(self, action: #selector(save), for: .touchUpInside)
        let cancel = UIButton(type: .system)
        cancel.setTitle(SurfaceStore.localized("native_cancel"), for: .normal)
        cancel.addTarget(self, action: #selector(close), for: .touchUpInside)
        let stack = UIStackView(arrangedSubviews: [label, apply, cancel])
        stack.axis = .vertical
        stack.spacing = 20
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -20),
            stack.centerYAnchor.constraint(equalTo: view.safeAreaLayoutGuide.centerYAnchor)
        ])
        let providers = (extensionContext?.inputItems as? [NSExtensionItem] ?? []).flatMap { $0.attachments ?? [] }
        if let text = providers.first(where: { $0.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) }) {
            text.loadItem(forTypeIdentifier: UTType.plainText.identifier, options: nil) { item, _ in
                self.review(item as? String)
            }
        } else if let image = providers.first(where: { $0.hasItemConformingToTypeIdentifier(UTType.image.identifier) }) {
            image.loadFileRepresentation(forTypeIdentifier: UTType.image.identifier) { url, _ in
                guard let url = url,
                      let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize,
                      size <= 20 * 1024 * 1024,
                      let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                      let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                        kCGImageSourceCreateThumbnailFromImageAlways: true,
                        kCGImageSourceCreateThumbnailWithTransform: true,
                        kCGImageSourceThumbnailMaxPixelSize: 2048
                      ] as CFDictionary) else { self.review(nil); return }
                let qr = VNDetectBarcodesRequest()
                qr.symbologies = [.qr]
                let text = VNRecognizeTextRequest()
                text.recognitionLevel = .accurate
                text.usesLanguageCorrection = false
                try? VNImageRequestHandler(cgImage: thumbnail).perform([qr, text])
                if let code = qr.results?.compactMap({ $0.payloadStringValue }).first(where: { $0.hasPrefix("SDK1:") }) {
                    self.review(code)
                } else {
                    self.review(self.bestGrid(thumbnail, initial: text.results ?? []) ??
                        text.results?.compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n"))
                }
            }
        } else { review(nil) }
    }

    // Geometry only: no Sudoku solution or inferred digits are inserted.
    // Candidate scoring rejects duplicate givens and rewards recognized cells.
    private func score(_ grid: String?) -> Int {
        guard let grid = grid, grid.hasPrefix("GRID1:") else { return -1 }
        let cells = grid.dropFirst(6).compactMap { $0.wholeNumberValue }
        guard cells.count == 81 else { return -1 }
        var conflicts = 0
        for i in 0..<81 where cells[i] > 0 {
            for j in 0..<i where cells[j] == cells[i] {
                if i/9 == j/9 || i%9 == j%9 || (i/27 == j/27 && i%9/3 == j%9/3) { conflicts += 1 }
            }
        }
        return cells.filter { $0 > 0 }.count - conflicts * 5
    }

    private func bestGrid(_ original: CGImage, initial: [VNRecognizedTextObservation]) -> String? {
        var best = gridCandidate(original, observations: initial)
        var bestScore = score(best)
        if bestScore >= 25 { return best }
        let source = CIImage(cgImage: original)
        let ci = CIContext(options: [.cacheIntermediates: false])
        let rectangles = VNDetectRectanglesRequest()
        rectangles.maximumObservations = 2
        rectangles.minimumConfidence = 0.6
        rectangles.minimumSize = 0.30
        rectangles.minimumAspectRatio = 0.50
        rectangles.quadratureTolerance = 35
        try? VNImageRequestHandler(cgImage: original).perform([rectangles])

        func recognize(_ image: CIImage) {
            let extent = image.extent
            guard !extent.isEmpty, !extent.isInfinite, extent.width >= 150, extent.height >= 150 else { return }
            let scale = min(1.0, 1080.0 / max(extent.width, extent.height))
            let normalized = image.transformed(by: CGAffineTransform(translationX: -extent.minX, y: -extent.minY))
                .transformed(by: CGAffineTransform(scaleX: scale, y: scale))
            guard let raster = ci.createCGImage(normalized, from: normalized.extent.integral) else { return }
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = false
            do {
                try VNImageRequestHandler(cgImage: raster).perform([request])
                let candidate = gridCandidate(raster, observations: request.results ?? [])
                let rank = score(candidate)
                if rank > bestScore { best = candidate; bestScore = rank }
            } catch { return }
        }

        if let rectangle = rectangles.results?.first {
            let w = CGFloat(original.width), h = CGFloat(original.height)
            func vector(_ p: CGPoint) -> CIVector { CIVector(x: p.x*w, y: p.y*h) }
            if let corrected = CIFilter(name: "CIPerspectiveCorrection", parameters: [
                kCIInputImageKey: source, "inputTopLeft": vector(rectangle.topLeft),
                "inputTopRight": vector(rectangle.topRight), "inputBottomLeft": vector(rectangle.bottomLeft),
                "inputBottomRight": vector(rectangle.bottomRight)
            ])?.outputImage {
                recognize(corrected)
                if bestScore < 20 {
                    for orientation: CGImagePropertyOrientation in [.right,.down,.left] {
                        recognize(corrected.oriented(orientation))
                        if bestScore >= 25 { break }
                    }
                }
            }
        } else if bestScore < 15 {
            for orientation: CGImagePropertyOrientation in [.right,.down,.left] {
                recognize(source.oriented(orientation))
                if bestScore >= 25 { break }
            }
        }
        return bestScore >= 8 ? best : nil
    }

    private func lines(_ counts: [Int], across: Int) -> [Int]? {
        var peaks: [Int] = [], i = 0
        let cutoff = Double(across) * 0.36
        while i < counts.count {
            if Double(counts[i]) < cutoff { i += 1; continue }
            let start = i
            while i < counts.count && Double(counts[i]) >= cutoff { i += 1 }
            peaks.append((start + i - 1) / 2)
        }
        guard (10...80).contains(peaks.count) else { return nil }
        var best: [Int]?, bestError = Double.greatestFiniteMagnitude
        for a in 0..<(peaks.count - 9) {
            for b in (a+9)..<peaks.count {
                let spacing = Double(peaks[b]-peaks[a])/9
                if spacing < 12 || spacing*9 < Double(counts.count)*0.35 { continue }
                var candidate: [Int] = [], error = 0.0
                for n in 0...9 {
                    let target = Double(peaks[a])+Double(n)*spacing
                    guard let closest = peaks.min(by: { abs(Double($0)-target) < abs(Double($1)-target) }) else { break }
                    let delta = abs(Double(closest)-target)/spacing
                    if delta > 0.13 || (candidate.last.map { closest <= $0 } ?? false) { break }
                    candidate.append(closest); error += delta
                }
                if candidate.count == 10 && error < bestError { best = candidate; bestError = error }
            }
        }
        return best
    }

    private func gridCandidate(_ image: CGImage, observations: [VNRecognizedTextObservation]) -> String? {
        let w = image.width, h = image.height
        guard w > 0, h > 0, w <= 2048, h <= 2048 else { return nil }
        var pixels = [UInt8](repeating: 255, count: w*h)
        let drew = pixels.withUnsafeMutableBytes { bytes -> Bool in
            guard let context = CGContext(data: bytes.baseAddress, width: w, height: h, bitsPerComponent: 8,
                  bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            context.setFillColor(gray: 1, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: w, height: h))
            context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard drew else { return nil }
        var rows = [Int](repeating: 0, count: h), cols = [Int](repeating: 0, count: w)
        for y in 0..<h { for x in 0..<w where pixels[y*w+x] < 115 { rows[y]+=1; cols[x]+=1 } }
        guard let ys = lines(rows, across: w), let xs = lines(cols, across: h) else { return nil }
        let dx = Double(xs[9]-xs[0])/9, dy = Double(ys[9]-ys[0])/9
        guard (0.75...1.33).contains(dx/dy) else { return nil }
        var cells = [Int](repeating: 0, count: 81), conflicts = Set<Int>()
        for observation in observations {
            guard let candidate = observation.topCandidates(1).first else { continue }
            let string = candidate.string
            for i in string.indices {
                let next = string.index(after: i)
                guard let digit = string[i].wholeNumberValue, (1...9).contains(digit),
                      let rect = try? candidate.boundingBox(for: i..<next) else { continue }
                let b = rect.boundingBox
                let x = Double(b.midX)*Double(w), y = (1-Double(b.midY))*Double(h)
                let height = Double(b.height)*Double(h), width = Double(b.width)*Double(w)
                guard height >= dy*0.28, height <= dy*0.90, width <= dx*0.90,
                      let c = (0..<9).first(where: { x > Double(xs[$0]) && x < Double(xs[$0+1]) }),
                      let r = (0..<9).first(where: { y > Double(ys[$0]) && y < Double(ys[$0+1]) }) else { continue }
                let target = r*9+c
                if cells[target] != 0 && cells[target] != digit { conflicts.insert(target) }
                cells[target] = digit
            }
        }
        for j in conflicts { cells[j] = 0 }
        return "GRID1:" + cells.map(String.init).joined()
    }

    private func review(_ value: String?) {
        DispatchQueue.main.async {
            guard let value = value, !value.isEmpty, value.count <= 4096 else {
                self.label.text = SurfaceStore.localized("native_share_error")
                return
            }
            self.candidate = value
            self.label.text = SurfaceStore.localized("native_share_review") + "\n\n" + String(value.prefix(200))
            self.apply.isEnabled = true
        }
    }

    @objc private func save() {
        guard let candidate = candidate else { return }
        do {
            try SurfaceStore.enqueue(["route": "import", "payload": candidate])
            extensionContext?.completeRequest(returningItems: nil)
        } catch {
            label.text = SurfaceStore.localized("native_share_save_error")
        }
    }

    @objc private func close() {
        extensionContext?.cancelRequest(withError: CocoaError(.userCancelled))
    }
}
