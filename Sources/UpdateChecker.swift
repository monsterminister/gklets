// UpdateChecker – asks GitHub at launch and once a day whether a newer release exists.
// No framework, no background agent: one small HTTPS request to the public releases API.
// A new version is announced once (alert), then stays visible in the menu and in Settings.

import AppKit

@MainActor
final class UpdateChecker {
    struct Release { let version: String; let page: URL }

    nonisolated static let latestURL = URL(string: "https://api.github.com/repos/monsterminister/gklets/releases/latest")!
    nonisolated static let releasesPage = URL(string: "https://github.com/monsterminister/gklets/releases/latest")!

    private let defaults = UserDefaults.standard
    private let autoKey = "checkForUpdates"
    private let lastCheckKey = "lastUpdateCheck"
    private let announcedKey = "announcedUpdateVersion"
    private var timer: Timer?

    /// Newer release found by the last check, nil if up to date or not checked yet.
    private(set) var available: Release?
    /// Called after every check (e.g. to refresh the Settings window).
    var onChange: (() -> Void)?

    var current: String { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0" }

    var automatic: Bool {
        get { defaults.object(forKey: autoKey) as? Bool ?? true }
        set { defaults.set(newValue, forKey: autoKey); if newValue { checkIfDue() } }
    }

    /// Installed through Homebrew? Then updating works with `brew upgrade`.
    var installedWithHomebrew: Bool {
        ["/opt/homebrew/Caskroom/gklets", "/usr/local/Caskroom/gklets"]
            .contains { FileManager.default.fileExists(atPath: $0) }
    }

    func start() {
        // check once shortly after every launch (so the menu knows about a new version),
        // then look every few hours whether a day has passed
        DispatchQueue.main.asyncAfter(deadline: .now() + 10) { [weak self] in
            MainActor.assumeIsolated { if self?.automatic == true { self?.check(manual: false) } }
        }
        timer = Timer.scheduledTimer(withTimeInterval: 3 * 3600, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkIfDue() }
        }
    }

    private func checkIfDue() {
        guard automatic else { return }
        let last = defaults.object(forKey: lastCheckKey) as? Date ?? .distantPast
        guard Date().timeIntervalSince(last) > 23 * 3600 else { return }
        check(manual: false)
    }

    /// manual = from the "Check Now" button: always reports the result.
    func check(manual: Bool) {
        var request = URLRequest(url: Self.latestURL, timeoutInterval: 15)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        URLSession.shared.dataTask(with: request) { data, response, _ in
            let ok = (response as? HTTPURLResponse)?.statusCode == 200
            var release: Release?
            if ok, let data,
               let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let tag = json["tag_name"] as? String {
                let page = (json["html_url"] as? String).flatMap(URL.init(string:)) ?? Self.releasesPage
                release = Release(version: tag.hasPrefix("v") ? String(tag.dropFirst()) : tag, page: page)
            }
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self.finish(release, manual: manual) }
            }
        }.resume()
    }

    private func finish(_ release: Release?, manual: Bool) {
        guard let release else {
            if manual { alert(L("Could not check for updates"), L("GitHub could not be reached. Please try again later.")) }
            return
        }
        defaults.set(Date(), forKey: lastCheckKey)
        available = Self.isNewer(release.version, than: current) ? release : nil
        onChange?()

        if let new = available {
            // announce each new version only once on its own; the menu keeps showing it
            if manual || defaults.string(forKey: announcedKey) != new.version {
                defaults.set(new.version, forKey: announcedKey)
                announce(new)
            }
        } else if manual {
            alert(L("Gklets is up to date"), String(format: L("Version %@ is the newest version."), current))
        }
    }

    func announce(_ release: Release) {
        let a = NSAlert()
        a.messageText = String(format: L("Gklets %@ is available"), release.version)
        a.informativeText = installedWithHomebrew
            ? String(format: L("You have version %@. Update in Terminal with: brew upgrade gklets"), current)
            : String(format: L("You have version %@. Download the new version and replace the app in your Applications folder."), current)
        a.addButton(withTitle: installedWithHomebrew ? L("Show Release Notes") : L("Download"))
        a.addButton(withTitle: L("Later"))
        NSApp.activate(ignoringOtherApps: true)
        keepInFront(a.window)
        if a.runModal() == .alertFirstButtonReturn { NSWorkspace.shared.open(release.page) }
    }

    private func alert(_ title: String, _ text: String) {
        let a = NSAlert()
        a.messageText = title
        a.informativeText = text
        NSApp.activate(ignoringOtherApps: true)
        keepInFront(a.window)
        a.runModal()
    }

    /// Compares dotted version numbers: 1.0.1 > 1.0, 1.10 > 1.9.
    static func isNewer(_ a: String, than b: String) -> Bool {
        let x = a.split(separator: ".").map { Int($0) ?? 0 }
        let y = b.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(x.count, y.count) {
            let l = i < x.count ? x[i] : 0, r = i < y.count ? y[i] : 0
            if l != r { return l > r }
        }
        return false
    }
}
