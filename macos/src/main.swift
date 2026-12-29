import AppKit
import AVFoundation
import UniformTypeIdentifiers

final class Assistant: NSObject, NSApplicationDelegate, AVAudioRecorderDelegate, AVAudioPlayerDelegate {
    private let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 630, height: 655),
                                  styleMask: [.titled, .closable, .miniaturizable, .resizable],
                                  backing: .buffered, defer: false)
    private let orb = VoiceOrb()
    private let status = NSTextField(labelWithString: "Uruchamiam modele lokalne…")
    private let chat = NSTextView()
    private var speaker: AVAudioPlayer?
    private let stopVoice = NSButton()
    private let volume = NSSlider()
    private let volumeLabel = NSTextField(labelWithString: "")
    @objc private func changeVolume() {
        let value = volume.integerValue
        volumeLabel.stringValue = "Głos " + String(value) + "%"
        UserDefaults.standard.set(value, forKey: "speechVolume")
        speaker?.volume = Float(value) / 100
    }
    @objc private func stopSpeaking() {
        speaker?.stop()
        speaker = nil
        stopVoice.isEnabled = false
        orb.phase = .idle
        send(["action":"speechFinished"])
    }
    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        if player === speaker { stopSpeaking() }
    }
    private let record = NSButton()
    private let file = NSButton()
    private let command = NSTextField()
    private let submit = NSButton()
    private let settingsButton = NSButton()
    private let settingsPanel = VoiceSettings()
    private var choices: [String: [String]] = [:]
    private var selected: [String: String] = [:]
    private var openSettingsAfterRefresh = false
    private var worker: Process?
    private let input = Pipe()
    private var recorder: AVAudioRecorder?
    private var recordingFile: URL?
    private var pendingFile: URL?
    private var ready = false
    private var terminating = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        let menu = NSMenu()
        let appMenuItem = NSMenuItem()
        menu.addItem(appMenuItem)
        let appMenu = NSMenu()
        let preferences = appMenu.addItem(withTitle: "Ustawienia…", action: #selector(showSettings), keyEquivalent: ",")
        preferences.target = self
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Zakończ Wektora", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appMenuItem.submenu = appMenu
        let helpRoot = NSMenuItem()
        menu.addItem(helpRoot)
        let helpMenu = NSMenu(title:"Pomoc")
        helpRoot.submenu = helpMenu
        helpMenu.addItem(withTitle:"Pomoc Wektora", action:#selector(showGuide), keyEquivalent:"?").target = self
        let themeRoot = NSMenuItem()
        menu.insertItem(themeRoot, at:1)
        themeRoot.submenu = themeMenu
        for (index, palette) in palettes.enumerated() {
            let item = themeMenu.addItem(withTitle:palette.name, action:#selector(selectTheme(_:)), keyEquivalent:"")
            item.target = self
            item.tag = index
        }
        NSApp.mainMenu = menu

        NSApp.appearance = NSAppearance(named: .aqua)
        window.title = "Wektor"
        window.titlebarAppearsTransparent = true
        window.backgroundColor = NSColor(srgbRed: 0.965, green: 0.978, blue: 0.981, alpha: 1)
        window.minSize = NSSize(width: 530, height: 540)
        window.isReleasedWhenClosed = false
        let header = NSTextField(labelWithString: "Rozmowa")
        header.font = .systemFont(ofSize: 20, weight: .semibold)
        status.alignment = .center
        status.font = .systemFont(ofSize: 13, weight: .medium)
        status.textColor = .secondaryLabelColor
        orb.inputLevel = { [weak self] in
            guard let recorder = self?.recorder else { return 0 }
            recorder.updateMeters()
            let rms = pow(10, Double(recorder.averagePower(forChannel: 0)) / 20)
            return CGFloat(min(1, sqrt(rms) * 2.1))
        }
        status.lineBreakMode = .byWordWrapping
        status.maximumNumberOfLines = 3
        status.setAccessibilityIdentifier("stan")
        chat.isEditable = false
        chat.isSelectable = true
        chat.textContainerInset = NSSize(width: 12, height: 10)
        chat.isVerticallyResizable = true
        chat.autoresizingMask = [.width]
        chat.textContainer?.widthTracksTextView = true
        chat.setAccessibilityIdentifier("rozmowa")
        scroll.borderType = .noBorder
        scroll.wantsLayer = true
        scroll.layer?.cornerRadius = 13
        scroll.layer?.borderWidth = 1
        scroll.layer?.borderColor = NSColor(srgbRed: 0.86, green: 0.9, blue: 0.90, alpha: 1).cgColor
        scroll.drawsBackground = true
        scroll.backgroundColor = .white
        chat.backgroundColor = .white
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.documentView = chat
        record.title = "Nagraj pytanie"
        record.image = NSImage(systemSymbolName: "mic.fill", accessibilityDescription: nil)
        record.imagePosition = .imageLeading
        record.bezelStyle = .rounded
        record.controlSize = .large
        record.bezelColor = NSColor(srgbRed: 0.12, green: 0.43, blue: 0.46, alpha: 1)
        record.keyEquivalent = ""
        record.target = self
        record.action = #selector(microphone)
        record.setAccessibilityIdentifier("mikrofon")
        file.title = "Otwórz nagranie…"
        file.bezelStyle = .rounded
        file.target = self
        file.action = #selector(chooseFile)
        settingsButton.title = "Ustawienia…"
        settingsButton.bezelStyle = .rounded
        settingsButton.target = self
        settingsButton.action = #selector(showSettings)
        let buttons = NSStackView(views: [record, stopVoice])
        buttons.spacing = 12
        command.placeholderString = "Wpisz pytanie lub polecenie…"
        command.setAccessibilityLabel("Pytanie lub polecenie")
        command.target = self
        command.action = #selector(submitText)
        submit.title = "Wyślij"
        submit.bezelStyle = .rounded
        submit.target = self
        submit.action = #selector(submitText)
        stopVoice.title = "Stop"
        stopVoice.keyEquivalent = "\u{1b}"
        stopVoice.target = self
        stopVoice.action = #selector(stopSpeaking)
        stopVoice.isEnabled = false
        volume.minValue = 0
        volume.maxValue = 100
        UserDefaults.standard.register(defaults: ["speechVolume":100])
        volume.integerValue = UserDefaults.standard.integer(forKey:"speechVolume")
        volume.target = self
        volume.action = #selector(changeVolume)
        volume.isContinuous = true
        volume.setAccessibilityLabel("Głośność Wektora")
        changeVolume()
        let speech = NSStackView(views:[volumeLabel,volume])
        let guide = NSButton(title:"Pomoc", target:self, action:#selector(showGuide))
        guide.bezelStyle = .rounded
        settingsButton.image = NSImage(systemSymbolName:"gearshape", accessibilityDescription:nil)
        settingsButton.imagePosition = .imageLeading
        let tools = NSStackView(views:[file, guide, settingsButton])
        volume.widthAnchor.constraint(equalToConstant:130).isActive = true
        let compose = NSStackView(views: [command, submit])
        command.setContentHuggingPriority(.defaultLow, for: .horizontal)
        submit.setContentHuggingPriority(.required, for: .horizontal)
        guard let view = window.contentView else { return }
        surface.wantsLayer = true
        surface.layer?.cornerRadius = 20
        surface.layer?.backgroundColor = NSColor(srgbRed:0.88,green:0.95,blue:0.94,alpha:1).cgColor
        surface.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(surface)
        command.controlSize = .large
        command.bezelStyle = .roundedBezel
        submit.controlSize = .large
        for item in [orb, header, scroll, status, buttons, speech, tools, compose] as [NSView] {
            item.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(item)
        }
        NSLayoutConstraint.activate([surface.topAnchor.constraint(equalTo:view.topAnchor,constant:8),surface.leadingAnchor.constraint(equalTo:view.leadingAnchor,constant:12),surface.trailingAnchor.constraint(equalTo:view.trailingAnchor,constant:-12),surface.bottomAnchor.constraint(equalTo:buttons.bottomAnchor,constant:13)])
        NSLayoutConstraint.activate([
            orb.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            orb.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            orb.topAnchor.constraint(equalTo: view.topAnchor, constant: 12),
            orb.heightAnchor.constraint(equalToConstant: 172),
            status.topAnchor.constraint(equalTo: orb.bottomAnchor),
            status.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            status.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            buttons.leadingAnchor.constraint(equalTo: header.leadingAnchor),
            buttons.topAnchor.constraint(equalTo: status.bottomAnchor, constant: 11),
            header.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 23),
            speech.centerYAnchor.constraint(equalTo: buttons.centerYAnchor), speech.trailingAnchor.constraint(equalTo: scroll.trailingAnchor), header.topAnchor.constraint(equalTo: buttons.bottomAnchor, constant: 32), tools.centerYAnchor.constraint(equalTo: header.centerYAnchor), tools.trailingAnchor.constraint(equalTo: scroll.trailingAnchor),
            scroll.topAnchor.constraint(equalTo: header.bottomAnchor, constant: 9),
            scroll.leadingAnchor.constraint(equalTo: header.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -23),
            scroll.bottomAnchor.constraint(equalTo: compose.topAnchor, constant: -9),
            compose.leadingAnchor.constraint(equalTo: scroll.leadingAnchor),
            compose.trailingAnchor.constraint(equalTo: scroll.trailingAnchor),
            compose.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -22)])
        controls(false)
        window.center()
        applyTheme(UserDefaults.standard.string(forKey:"motyw") ?? "Jasny")
        showLaunchWindow()
        NSApp.activate(ignoringOtherApps: true)
        startWorker()
    }

    private let surface = NSView()
    private let scroll = NSScrollView()
    private let themeMenu = NSMenu(title:"Motyw")
    private let palettes: [(name:String, dark:Bool, background:Int, panel:Int, chat:Int, accent:Int)] = [
        ("Jasny", false, 0xF6F9FA, 0xE0F2EF, 0xFFFFFF, 0x216E75),
        ("Ciemny", true, 0x191C21, 0x262D33, 0x202429, 0x336875),
        ("Bałtyk", true, 0x0C2032, 0x153950, 0x112A3F, 0x156F83),
        ("Wrzos", false, 0xF6F1F8, 0xEADDF0, 0xFFFBFF, 0x79578D)
    ]
    @objc private func selectTheme(_ sender:NSMenuItem) {
        let name = palettes[sender.tag].name
        UserDefaults.standard.set(name, forKey:"motyw")
        applyTheme(name)
    }
    private func applyTheme(_ name:String) {
        let palette = palettes.first { $0.name == name } ?? palettes[0]
        func color(_ rgb:Int) -> NSColor {
            NSColor(srgbRed:CGFloat(rgb >> 16)/255, green:CGFloat((rgb >> 8) & 255)/255, blue:CGFloat(rgb & 255)/255, alpha:1)
        }
        NSApp.appearance = NSAppearance(named:palette.dark ? .darkAqua : .aqua)
        window.backgroundColor = color(palette.background)
        surface.layer?.backgroundColor = color(palette.panel).cgColor
        scroll.layer?.borderColor = color(palette.panel).cgColor
        scroll.backgroundColor = color(palette.chat)
        chat.backgroundColor = color(palette.chat)
        record.bezelColor = color(palette.accent)
        volume.trackFillColor = color(palette.accent)
        for item in themeMenu.items { item.state = item.title == palette.name ? .on : .off }
    }

    @objc private func showGuide() {
        guard window.attachedSheet == nil else { return }
        let guide = NSAlert()
        guide.messageText = "Jak korzystać z Wektora"
        guide.informativeText = """
        Rozmowa głosowa
        Kliknij „Nagraj pytanie”, powiedz polecenie i zakończ nagranie. Podczas odpowiedzi możesz ustawić głośność albo nacisnąć Esc, żeby przerwać czytanie.

        Agenci i kod
        Powiedz „Zrób mi agenta, który ogarnia programowanie”. Potem dodaj „Niech napisze funkcję liczącą pole koła i zapisze ją jako kolo.py”.

        Ustawienia
        Wciśnij ⌘, aby wybrać folder projektu, lokalny model rozmowy, rozpoznawanie mowy i głos odpowiedzi.
        """
        guide.addButton(withTitle:"Zamknij")
        guide.beginSheetModal(for:window)
    }

    private var launchWindow: NSWindow?
    private func showLaunchWindow() {
        let panel = NSWindow(contentRect: NSRect(x:0,y:0,width:350,height:235), styleMask:[.titled], backing:.buffered, defer:false)
        panel.title = "Uruchamianie Wektora"
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.backgroundColor = window.backgroundColor
        panel.isReleasedWhenClosed = false
        let logo = NSImageView(image:NSApp.applicationIconImage)
        logo.translatesAutoresizingMaskIntoConstraints = false
        logo.imageScaling = .scaleProportionallyUpOrDown
        let title = NSTextField(labelWithString:"Wektor")
        title.font = .systemFont(ofSize:26,weight:.semibold)
        let progress = NSProgressIndicator()
        progress.style = .spinning
        progress.controlSize = .small
        progress.startAnimation(nil)
        let line = NSStackView(views:[progress,NSTextField(labelWithString:"Uruchamiam lokalny silnik…")])
        let group = NSStackView(views:[logo,title,line])
        group.orientation = .vertical
        group.spacing = 12
        group.translatesAutoresizingMaskIntoConstraints = false
        let view = panel.contentView!
        view.addSubview(group)
        NSLayoutConstraint.activate([logo.widthAnchor.constraint(equalToConstant:72),logo.heightAnchor.constraint(equalToConstant:72),group.centerXAnchor.constraint(equalTo:view.centerXAnchor),group.centerYAnchor.constraint(equalTo:view.centerYAnchor)])
        launchWindow = panel
        panel.center()
        panel.makeKeyAndOrderFront(nil)
    }

    private func finishLaunch() {
        guard let panel = launchWindow else { return }
        window.makeKeyAndOrderFront(nil)
        panel.orderOut(nil)
        launchWindow = nil
    }

    private func controls(_ enabled: Bool) {
        ready = enabled
        let usable = enabled && ["model", "whisper", "voice"].allSatisfy { !(selected[$0] ?? "").isEmpty }
        record.isEnabled = usable || recorder != nil
        command.isEnabled = usable
        submit.isEnabled = usable
        file.isEnabled = usable
        settingsButton.isEnabled = enabled
    }

    private func startWorker() {
        let support = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Wektor Release/jarvis.py")
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
        process.arguments = ["-u", support.path, "--gui"]
        let output = Pipe()
        process.standardOutput = output
        process.standardInput = input
        let errors = Pipe()
        process.standardError = errors
        errors.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            if data.isEmpty { handle.readabilityHandler = nil; return }
            if let message = String(data: data, encoding: .utf8), message.hasPrefix("Błąd:") {
                DispatchQueue.main.async { self.status.stringValue = message.trimmingCharacters(in: .whitespacesAndNewlines) }
            }
        }
        process.terminationHandler = { _ in
            DispatchQueue.main.async {
                if !self.terminating {
                    self.finishLaunch()
                    self.controls(false)
                    if !self.status.stringValue.hasPrefix("Błąd:") {
                        self.status.stringValue = "Silnik zakończył pracę. Uruchom aplikację ponownie."
                    }
                }
            }
        }
        do {
            try process.run()
            worker = process
        } catch {
            finishLaunch()
            status.stringValue = error.localizedDescription
            return
        }
        DispatchQueue.global(qos: .userInitiated).async {
            var buffer = Data()
            while true {
                let part = output.fileHandleForReading.availableData
                if part.isEmpty { break }
                buffer.append(part)
                while let newline = buffer.firstIndex(of: 10) {
                    let line = Data(buffer[..<newline])
                    buffer.removeSubrange(...newline)
                    guard let event = try? JSONDecoder().decode(WorkerEvent.self, from: line) else { continue }
                    DispatchQueue.main.async { self.receive(event) }
                }
            }
        }
    }

    private func receive(_ event: WorkerEvent) {
        let message = event.message ?? ""
        switch event.kind {
        case "catalog":
            choices = event.choices ?? [:]
            selected = event.selected ?? [:]
            settingsPanel.update(choices: choices, selected: selected)
        case "ready":
            finishLaunch()
            orb.phase = .idle
            removeRecording()
            status.stringValue = message
            controls(true)
            if openSettingsAfterRefresh {
                openSettingsAfterRefresh = false
                settingsPanel.show(on: window) { values in
                    self.send(["action": "configure", "selected": values])
                }
            } else if let url = pendingFile, file.isEnabled {
                pendingFile = nil
                ask(url)
            }
        case "status":
            if message.hasPrefix("Trwa instalacja") { orb.phase = .idle }
            else { orb.phase = .thinking }
            status.stringValue = message
        case "preview":
            let alert = NSAlert()
            alert.messageText = "Zapisać zmiany w pliku " + (event.filename ?? "") + "?"
            alert.addButton(withTitle: "Zapisz zmianę")
            alert.addButton(withTitle: "Anuluj")
            let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 470, height: 240))
            scroll.hasVerticalScroller = true
            let diff = NSTextView(frame: scroll.bounds)
            diff.isEditable = false
            diff.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
            diff.isVerticallyResizable = true
            diff.autoresizingMask = .width
            diff.string = message
            scroll.documentView = diff
            alert.accessoryView = scroll
            status.stringValue = "Sprawdź proponowaną zmianę kodu."
            alert.beginSheetModal(for: window) { response in
                self.send(["action": "decision", "allow": response == .alertFirstButtonReturn])
            }
        case "speechFile":
            do {
                let player = try AVAudioPlayer(contentsOf:URL(fileURLWithPath:message))
                speaker = player
                player.delegate = self
                player.volume = Float(volume.integerValue)/100
                stopVoice.isEnabled = player.play()
                if !stopVoice.isEnabled { stopSpeaking() }
            } catch { stopSpeaking() }
        case "playback":
            status.stringValue = "Wektor odpowiada…"
            orb.playback(message.split(separator: ",").compactMap { Double($0).map { CGFloat($0) } })
        case "user", "answer":
            let label = event.kind == "user" ? "Ty" : "Wektor"
            let text = NSMutableAttributedString(string: label + "\n", attributes: [
                .font: NSFont.systemFont(ofSize: 13, weight: .semibold), .foregroundColor: NSColor.secondaryLabelColor])
            text.append(NSAttributedString(string: message + "\n\n", attributes: [
                .font: NSFont.systemFont(ofSize: 16), .foregroundColor: NSColor.textColor]))
            chat.textStorage?.append(text)
            chat.scrollToEndOfDocument(nil)
        default: break
        }
    }

    func application(_ sender: NSApplication, openFile filename: String) -> Bool {
        let url = URL(fileURLWithPath: filename)
        if ready && file.isEnabled && window.attachedSheet == nil { ask(url); return true }
        if pendingFile == nil { pendingFile = url; return true }
        return false
    }

    @objc private func chooseFile() {
        guard ready else { return }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.audio]
        panel.beginSheetModal(for: window) { response in
            if response == .OK, let url = panel.url { self.ask(url) }
        }
    }

    private func ask(_ url: URL) {
        guard ready && file.isEnabled else { return }
        orb.phase = .thinking
        status.stringValue = "Rozpoznaję mowę…"
        sendQuestion(["action": "ask", "path": url.path])
    }

    @objc private func submitText() {
        let text = command.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard ready, submit.isEnabled, !text.isEmpty else { return }
        command.stringValue = ""
        orb.phase = .thinking
        status.stringValue = "Przygotowuję odpowiedź…"
        sendQuestion(["action": "ask", "text": text])
    }

    private func sendQuestion(_ request: [String: Any]) {
        var request = request
        if let folder = UserDefaults.standard.string(forKey: VoiceSettings.projectKey) {
            request["project"] = folder
        }
        send(request)
    }

    @objc private func showSettings() {
        guard ready, window.attachedSheet == nil else { return }
        openSettingsAfterRefresh = true
        send(["action": "refresh"])
    }

    private func send(_ request: [String: Any]) {
        controls(false)
        do {
            var data = try JSONSerialization.data(withJSONObject: request)
            data.append(10)
            try input.fileHandleForWriting.write(contentsOf: data)
        } catch {
            status.stringValue = "Błąd połączenia z lokalnym silnikiem."
        }
    }

    @objc private func microphone() {
        if let recorder = recorder, let url = recordingFile {
            recorder.stop()
            self.recorder = nil
            resetButton()
            controls(true)
            ask(url)
            return
        }
        guard ready else { return }
        controls(false)
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized: startRecording()
        case .notDetermined:
            status.stringValue = "Zezwól aplikacji na użycie mikrofonu."
            AVCaptureDevice.requestAccess(for: .audio) { granted in
                DispatchQueue.main.async { granted ? self.startRecording() : self.permissionDenied() }
            }
        default: permissionDenied()
        }
    }

    private func permissionDenied() {
        status.stringValue = "Włącz dostęp aplikacji Wektor w Ustawieniach systemowych › Prywatność i ochrona › Mikrofon."
        controls(true)
    }

    private func startRecording() {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("asystent-pl-" + UUID().uuidString + ".wav")
        recordingFile = url
        do {
            let sound = try AVAudioRecorder(url: url, settings: [AVFormatIDKey: kAudioFormatLinearPCM,
                AVSampleRateKey: 16000, AVNumberOfChannelsKey: 1, AVLinearPCMBitDepthKey: 16,
                AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false])
            sound.isMeteringEnabled = true
            sound.delegate = self
            guard sound.record() else { throw NSError(domain: "AsystentPL", code: 1) }
            recorder = sound
            orb.phase = .listening
            record.title = "Zakończ nagranie"
            record.image = NSImage(systemSymbolName: "stop.fill", accessibilityDescription: nil)
            status.stringValue = "Nagrywam. Kliknij ponownie, gdy skończysz mówić."
            controls(false)
        } catch {
            removeRecording()
            status.stringValue = "Nagrywanie nie powiodło się. Sprawdź wejście w ustawieniach dźwięku."
            controls(true)
        }
    }

    private func resetButton() {
        orb.phase = .idle
        record.title = "Nagraj pytanie"
        record.image = NSImage(systemSymbolName: "mic.fill", accessibilityDescription: nil)
    }

    func audioRecorderEncodeErrorDidOccur(_ recorder: AVAudioRecorder, error: Error?) {
        self.recorder = nil
        resetButton()
        removeRecording()
        status.stringValue = "Błąd nagrywania. Sprawdź mikrofon i spróbuj ponownie."
        controls(true)
    }

    private func removeRecording() {
        if let url = recordingFile { try? FileManager.default.removeItem(at: url) }
        recordingFile = nil
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    func applicationWillTerminate(_ notification: Notification) {
        orb.phase = .idle
        terminating = true
        recorder?.stop()
        try? input.fileHandleForWriting.close()
        if let worker = worker, worker.isRunning { worker.terminate() }
        removeRecording()
    }
}

let app = NSApplication.shared
let assistant = Assistant()
app.setActivationPolicy(.regular)
app.delegate = assistant
app.run()
