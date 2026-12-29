import AppKit

struct WorkerEvent: Decodable {
    let kind: String
    let message: String?
    let filename: String?
    let choices: [String: [String]]?
    let selected: [String: String]?
}

final class VoiceSettings {
    private let keys = ["model", "whisper", "voice"]
    private let labels = ["Model rozmowy (Ollama)", "Rozpoznawanie mowy (Whisper)", "Głos odpowiedzi"]
    private let selectors = [NSPopUpButton(), NSPopUpButton(), NSPopUpButton()]
    private let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 460, height: 410),
                                styleMask: [.titled], backing: .buffered, defer: false)
    static let projectKey = "folderProjektu"
    private var draftProject: String?
    private let folderName = NSTextField(labelWithString: "")
    private let save = NSButton(title: "Zapisz", target: nil, action: nil)
    private var commit: (([String: String]) -> Void)?

    init() {
        panel.title = "Ustawienia Wektora"
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 4
        let title = NSTextField(labelWithString:"Modele i głos")
        title.font = .systemFont(ofSize:20,weight:.semibold)
        stack.addArrangedSubview(title)
        stack.setCustomSpacing(14,after:title)
        for (index, key) in keys.enumerated() {
            let label = NSTextField(labelWithString: labels[index])
            label.font = .systemFont(ofSize: 13, weight: .semibold)
            let selector = selectors[index]
            selector.setAccessibilityIdentifier(key)
            selector.setAccessibilityLabel(labels[index])
            stack.addArrangedSubview(label)
            stack.addArrangedSubview(selector)
            selector.widthAnchor.constraint(equalToConstant: 410).isActive = true
            stack.setCustomSpacing(13, after: selector)
        }
        let projectLabel = NSTextField(labelWithString: "Folder projektu do zapisu kodu")
        projectLabel.font = .systemFont(ofSize: 13, weight: .semibold)
        stack.addArrangedSubview(projectLabel)
        folderName.lineBreakMode = .byTruncatingMiddle
        folderName.textColor = .secondaryLabelColor
        folderName.widthAnchor.constraint(equalToConstant: 410).isActive = true
        stack.addArrangedSubview(folderName)
        let choose = NSButton(title: "Wybierz folder…", target: self, action: #selector(chooseFolder))
        let clear = NSButton(title: "Odłącz folder", target: self, action: #selector(clearFolder))
        stack.addArrangedSubview(NSStackView(views: [choose, clear]))
        let cancel = NSButton(title: "Anuluj", target: self, action: #selector(close))
        cancel.keyEquivalent = "\u{1b}"
        save.keyEquivalent = "\r"
        save.target = self
        save.action = #selector(apply)
        let buttons = NSStackView(views: [cancel, save])
        let content = panel.contentView!
        for item in [stack, buttons] {
            item.translatesAutoresizingMaskIntoConstraints = false
            content.addSubview(item)
        }
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 25),
            stack.topAnchor.constraint(equalTo: content.topAnchor, constant: 18),
            buttons.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -25),
            buttons.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -18)])
    }

    func update(choices: [String: [String]], selected: [String: String]) {
        for (index, key) in keys.enumerated() {
            let popup = selectors[index]
            popup.removeAllItems()
            let options = choices[key] ?? []
            popup.addItems(withTitles: options)
            if let value = selected[key] { popup.selectItem(withTitle: value) }
            popup.isEnabled = !options.isEmpty
            if options.isEmpty { popup.addItem(withTitle: "Brak zainstalowanych opcji") }
        }
        save.isEnabled = selectors.allSatisfy { $0.isEnabled }
    }

    func show(on parent: NSWindow, commit: @escaping ([String: String]) -> Void) {
        draftProject = UserDefaults.standard.string(forKey: Self.projectKey)
        updateFolderLabel()
        self.commit = commit
        parent.beginSheet(panel)
    }

    private func updateFolderLabel() {
        folderName.stringValue = draftProject ?? "Nie wybrano folderu"
        folderName.toolTip = draftProject
    }

    @objc private func chooseFolder() {
        let picker = NSOpenPanel()
        picker.canChooseFiles = false
        picker.canChooseDirectories = true
        picker.allowsMultipleSelection = false
        picker.prompt = "Wybierz"
        picker.beginSheetModal(for: panel) { response in
            if response == .OK, let url = picker.url {
                self.draftProject = url.resolvingSymlinksInPath().path
                self.updateFolderLabel()
            }
        }
    }

    @objc private func clearFolder() {
        draftProject = nil
        updateFolderLabel()
    }

    @objc private func close() { panel.sheetParent?.endSheet(panel) }

    @objc private func apply() {
        var selected: [String: String] = [:]
        for (index, key) in keys.enumerated() { selected[key] = selectors[index].titleOfSelectedItem }
        UserDefaults.standard.set(draftProject, forKey: Self.projectKey)
        close()
        commit?(selected)
    }
}
