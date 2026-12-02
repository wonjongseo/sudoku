import UIKit
import UniformTypeIdentifiers
import Vision
import ImageIO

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
                    self.review(text.results?.compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n"))
                }
            }
        } else { review(nil) }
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
