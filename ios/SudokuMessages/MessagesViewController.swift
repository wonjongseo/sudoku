import UIKit
import Messages

/// Inserts an existing puzzle into the compose field; only the user sends it.
final class MessagesViewController: MSMessagesAppViewController {
    private let preview = UILabel()
    private let share = UIButton(type: .system)
    private var code: String?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        preview.numberOfLines = 0
        preview.textAlignment = .center
        preview.font = .preferredFont(forTextStyle: .body)
        share.setTitle(NSLocalizedString("native_message_compose", comment: ""), for: .normal)
        share.titleLabel?.numberOfLines = 0
        share.addTarget(self, action: #selector(compose), for: .touchUpInside)
        let stack = UIStackView(arrangedSubviews: [preview, share])
        stack.axis = .vertical
        stack.spacing = 20
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -20),
            stack.centerYAnchor.constraint(equalTo: view.safeAreaLayoutGuide.centerYAnchor)
        ])
        refresh()
    }

    override func willBecomeActive(with conversation: MSConversation) { refresh() }

    private func refresh() {
        let directory = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: "group.com.wonjongseo.sudoku")
        if let url = directory?.appendingPathComponent("surface-snapshot.json"),
           let data = try? Data(contentsOf: url), data.count <= 65536,
           let snapshot = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
           let candidate = snapshot["shareCode"] as? String,
           candidate.range(of: "^SDK1:(easy|medium|hard|expert):[0-9]{81}$", options: .regularExpression) != nil {
            code = candidate
        } else { code = nil }
        preview.text = NSLocalizedString(code == nil ? "native_message_empty" : "native_message_ready", comment: "")
        share.isEnabled = code != nil
    }

    @objc private func compose() {
        guard let code = code, let conversation = activeConversation else { return }
        share.isEnabled = false
        conversation.insertText(code) { [weak self] error in
            DispatchQueue.main.async {
                self?.share.isEnabled = true
                if error != nil { self?.preview.text = NSLocalizedString("native_retry", comment: "") }
            }
        }
    }
}
