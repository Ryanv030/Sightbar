import AppKit

struct ReleaseVersion:Comparable {
    let numbers:[Int]
    let beta:Int?
    // Apple requires a numeric short version. Keep the prerelease sequence
    // separate so a beta can discover both the next beta and the final build.
    static func installed(_ info:[String:Any] = Bundle.main.infoDictionary ?? [:]) -> String {
        guard let base = info["CFBundleShortVersionString"] as? String,
              let version = Self(base),version.beta == nil,!base.hasPrefix("v") else { return "" }
        guard let sequence = info["SightbarBeta"] else { return base }
        guard let number = sequence as? Int,number > 0 else { return "" }
        return "\(base)-beta.\(number)"
    }

    init?(_ tag:String) {
        let raw = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
        let parts = raw.components(separatedBy:"-beta.")
        guard parts.count <= 2 else { return nil }
        func number(_ value:String) -> Int? {
            guard let n = Int(value), n >= 0, String(n) == value else { return nil }
            return n
        }
        let fields = parts[0].components(separatedBy:".")
        let digits = fields.compactMap(number)
        guard digits.count == 3, fields.count == 3 else { return nil }
        numbers = digits
        if parts.count == 2 {
            guard let n = number(parts[1]) else { return nil }
            beta = n
        } else { beta = nil }
    }
    static func < (lhs:Self,rhs:Self) -> Bool {
        if lhs.numbers != rhs.numbers { return lhs.numbers.lexicographicallyPrecedes(rhs.numbers) }
        guard let a = lhs.beta else { return false }
        guard let b = rhs.beta else { return true }
        return a < b
    }
}

struct PublicRelease:Decodable {
    let tag_name:String
    let draft:Bool
    let prerelease:Bool

    static func latest(_ data:Data,installed:String,includeBetas:Bool) throws -> String? {
        guard let current = ReleaseVersion(installed) else { throw StudioError("Unknown installed version.") }
        let releases = try JSONDecoder().decode([Self].self,from:data)
        var latest = current
        var result:String?
        var recognized = false
        for release in releases where !release.draft {
            guard let version = ReleaseVersion(release.tag_name) else { continue }
            recognized = true
            guard includeBetas || (!release.prerelease && version.beta == nil), version > latest else { continue }
            latest = version
            result = release.tag_name
        }
        guard recognized else { throw StudioError("No supported releases found.") }
        return result
    }
}

@MainActor final class ReleaseChecker:NSObject {
    private let defaults:UserDefaults
    private let installed:String
    private let endpoint = URL(string:"https://api.github.com/repos/Ryanv030/Sightbar/releases?per_page=30")!
    private var checking = false
    private var daily:Bool { defaults.bool(forKey:"dailyReleaseCheck") }
    private var betas:Bool {
        defaults.object(forKey:"betaReleases") as? Bool ?? (ReleaseVersion(installed)?.beta != nil)
    }
    private(set) var available:String?
    var changed:(() -> Void)?

    init(defaults:UserDefaults = .standard,installed:String = ReleaseVersion.installed()) {
        self.defaults = defaults
        self.installed = installed
        super.init()
        if let saved = defaults.string(forKey:"availableRelease"), let next = ReleaseVersion(saved),
           let current = ReleaseVersion(installed), next > current, next.beta == nil || betas { available = saved }
    }

    func due(_ now:Date) -> Bool {
        guard daily, !checking else { return false }
        guard let last = defaults.object(forKey:"lastReleaseCheck") as? Date else { return true }
        return now.timeIntervalSince(last) >= 86400 || now < last
    }
    func checkIfDue() {
        if due(Date()) { check(manual:false) }
    }
    func addItems(to menu:NSMenu) {
        func item(_ title:String,_ selector:Selector,enabled:Bool = true,checked:Bool = false) {
            let entry = menu.addItem(withTitle:title,action:selector,keyEquivalent:"")
            entry.target = self
            entry.isEnabled = enabled
            entry.state = checked ? .on : .off
        }
        menu.autoenablesItems = false
        if let available { item("View Sightbar \(available)…",#selector(viewRelease)) }
        item(checking ? "Checking…" : "Check for Updates…",#selector(checkNow),enabled:!checking)
        menu.addItem(.separator())
        item("Check GitHub daily",#selector(toggleDaily),enabled:!checking,checked:daily)
        item("Include beta releases",#selector(toggleBetas),enabled:!checking,checked:betas)
    }
    @objc private func toggleDaily() {
        defaults.set(!daily,forKey:"dailyReleaseCheck")
        checkIfDue()
    }
    @objc private func toggleBetas() {
        defaults.set(!betas,forKey:"betaReleases")
        defaults.removeObject(forKey:"lastReleaseCheck")
        save(nil)
        checkIfDue()
    }
    @objc private func viewRelease() {
        guard let available, ReleaseVersion(available) != nil else { return }
        let base = URL(string:"https://github.com/Ryanv030/Sightbar/releases/tag")!
        NSWorkspace.shared.open(base.appendingPathComponent(available))
    }
    @objc private func checkNow() { check(manual:true) }
    private func save(_ tag:String?) {
        defaults.set(tag,forKey:"availableRelease")
        available = tag
        changed?()
    }
    private func check(manual:Bool) {
        guard !checking else { return }
        checking = true
        defaults.set(Date(),forKey:"lastReleaseCheck")
        Task {
            defer { checking = false }
            let alert = NSAlert()
            do {
                var request = URLRequest(url:endpoint,timeoutInterval:15)
                request.setValue("Sightbar-Release-Check",forHTTPHeaderField:"User-Agent")
                let (data,response) = try await NetworkSession.session.data(for:request)
                guard (response as? HTTPURLResponse)?.statusCode == 200, data.count <= 2_000_000 else {
                    throw StudioError("Unexpected release response.")
                }
                save(try PublicRelease.latest(data,installed:installed,includeBetas:betas))
                guard manual else { return }
                if let available {
                    alert.messageText = "Sightbar \(available) is available"
                    alert.informativeText = "You have \(installed). Review the changes and installation instructions on GitHub."
                    alert.addButton(withTitle:"View release")
                    alert.addButton(withTitle:"Later")
                    if alert.runModal() == .alertFirstButtonReturn { viewRelease() }
                    return
                }
                alert.messageText = "Sightbar is up to date"
                alert.informativeText = "You’re running \(installed)."
            } catch {
                guard manual else { return }
                alert.messageText = "Couldn’t check for updates"
                alert.informativeText = "The GitHub releases list was unavailable or unreadable. Try again later."
            }
            alert.runModal()
        }
    }
}
