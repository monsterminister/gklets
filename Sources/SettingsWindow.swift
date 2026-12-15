// SettingsWindow – the small "Settings" window: launch at login, updates, config file, about & credits.
// Everything else is set in config.json, which explains itself.

import AppKit

@MainActor
final class SettingsWindow: NSWindow {
    var onEditConfig: (() -> Void)?
    var onRevealConfig: (() -> Void)?
    var onToggleLogin: (() -> Void)?
    var updater: UpdateChecker? { didSet { refreshUpdates() } }
    private let loginBox = NSButton(checkboxWithTitle: L("Launch at Login"), target: nil, action: nil)
    private let updateBox = NSButton(checkboxWithTitle: L("Check for Updates Automatically"), target: nil, action: nil)
    private let updateStatus = NSTextField(labelWithString: "")
    static let repoURL = URL(string: "https://github.com/monsterminister/gklets")!

    init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 440, height: 400),
                   styleMask: [.titled, .closable], backing: .buffered, defer: false)
        title = L("Settings")
        isReleasedWhenClosed = false
        contentView = buildContent()
        setContentSize(contentView!.fittingSize)
        center()
    }

    func refresh(loginEnabled: Bool) {
        loginBox.state = loginEnabled ? .on : .off
        refreshUpdates()
    }

    func refreshUpdates() {
        guard let updater else { return }
        updateBox.state = updater.automatic ? .on : .off
        if let new = updater.available {
            updateStatus.stringValue = String(format: L("Gklets %@ is available"), new.version)
            updateStatus.textColor = .systemOrange
            updateStatus.isHidden = false
        } else {
            updateStatus.isHidden = true
        }
    }

    // MARK: Layout

    private func buildContent() -> NSView {
        func heading(_ text: String) -> NSTextField {
            let t = NSTextField(labelWithString: text)
            t.font = .boldSystemFont(ofSize: 13)
            return t
        }
        func note(_ text: String, size: CGFloat = 11, width: CGFloat = 390) -> NSTextField {
            let t = NSTextField(wrappingLabelWithString: text)
            t.font = .systemFont(ofSize: size)
            t.textColor = .secondaryLabelColor
            t.preferredMaxLayoutWidth = width
            return t
        }
        func button(_ title: String, _ action: Selector) -> NSButton {
            let b = NSButton(title: title, target: self, action: action)
            b.bezelStyle = .rounded
            return b
        }

        // General
        loginBox.target = self
        loginBox.action = #selector(loginToggled)
        updateBox.target = self
        updateBox.action = #selector(updateToggled)
        updateStatus.font = .systemFont(ofSize: 12)
        let updateRow = NSStackView(views: [updateBox, button(L("Check Now"), #selector(checkNow))])
        updateRow.orientation = .horizontal
        updateRow.spacing = 10
        let general = NSStackView(views: [heading(L("General")), loginBox,
                                          note(L("Starts Gklets when you log in and restarts it if it ever quits unexpectedly.")),
                                          updateRow,
                                          updateStatus,
                                          note(L("At launch and once a day, Gklets asks GitHub whether a new version exists. Nothing else is sent."))])

        // Configuration
        let buttons = NSStackView(views: [button(L("Edit config.json …"), #selector(editConfig)),
                                          button(L("Config Folder"), #selector(revealConfig))])
        buttons.orientation = .horizontal
        let config = NSStackView(views: [heading(L("Configuration")),
                                         note(L("Everything else – the Gklets themselves, the peek and the shortcut – is set in config.json. The file explains each setting; changes apply about 2 seconds after you save."), size: 12),
                                         buttons])

        // About & credits
        let icon = NSImageView(image: NSApp.applicationIconImage)
        icon.translatesAutoresizingMaskIntoConstraints = false
        icon.widthAnchor.constraint(equalToConstant: 64).isActive = true
        icon.heightAnchor.constraint(equalToConstant: 64).isActive = true
        let name = NSTextField(labelWithString: "Gklets")
        name.font = .boldSystemFont(ofSize: 16)
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "–"
        let link = NSButton(title: "github.com/monsterminister/gklets", target: self, action: #selector(openRepo))
        link.isBordered = false
        link.contentTintColor = .linkColor
        link.font = .systemFont(ofSize: 12)
        let about = NSStackView(views: [
            name,
            note(String(format: L("Version %@ – shell output on your Mac desktop"), version), size: 12, width: 300),
            note(L("© 2026 Martin Schenk · MIT License"), size: 12, width: 300),
            link,
            note(L("Credits: weather data from wttr.in · Earth picture: NOAA/NESDIS (public domain) · inspired by GeekTool · developed with Claude Code"), width: 300),
        ])
        about.alignment = .leading
        about.spacing = 4
        let aboutRow = NSStackView(views: [icon, about])
        aboutRow.orientation = .horizontal
        aboutRow.alignment = .top
        aboutRow.spacing = 14

        let separator = NSBox()
        separator.boxType = .separator

        for s in [general, config] {
            s.orientation = .vertical
            s.alignment = .leading
            s.spacing = 8
        }
        let all = NSStackView(views: [general, config, separator, aboutRow])
        all.orientation = .vertical
        all.alignment = .leading
        all.spacing = 20
        all.edgeInsets = NSEdgeInsets(top: 22, left: 24, bottom: 24, right: 24)
        separator.translatesAutoresizingMaskIntoConstraints = false
        separator.widthAnchor.constraint(equalTo: all.widthAnchor, constant: -48).isActive = true
        all.translatesAutoresizingMaskIntoConstraints = false
        all.widthAnchor.constraint(equalToConstant: 440).isActive = true
        return all
    }

    // MARK: Actions

    @objc private func loginToggled() { onToggleLogin?() }
    @objc private func updateToggled() { updater?.automatic = updateBox.state == .on }
    @objc private func checkNow() { updater?.check(manual: true) }
    @objc private func editConfig() { onEditConfig?() }
    @objc private func revealConfig() { onRevealConfig?() }
    @objc private func openRepo() { NSWorkspace.shared.open(SettingsWindow.repoURL) }
}
