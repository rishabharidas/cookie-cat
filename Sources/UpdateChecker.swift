import AppKit
import Foundation

/// Lightweight GitHub Releases auto-updater for Cookie (downloads, replaces .app, and relaunches).
enum UpdateChecker {
    private static let latestReleaseAPI = URL(string: "https://api.github.com/repos/rishabharidas/cookie-cat/releases/latest")!
    private static let releasesPageURL = URL(string: "https://github.com/rishabharidas/cookie-cat/releases")!
    private static let lastCheckKey = "cookie.lastUpdateCheck"
    private static let checkIntervalSeconds: TimeInterval = 86_400 // 24 hours
    private static var isInstalling = false

    static var currentVersion: String {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "2.1.0"
    }

    static func checkInBackgroundIfNeeded() {
        let now = Date().timeIntervalSince1970
        let last = UserDefaults.standard.double(forKey: lastCheckKey)
        guard now - last >= checkIntervalSeconds else { return }

        DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) {
            performCheck(silent: true)
        }
    }

    static func checkManually() {
        guard !isInstalling else { return }
        performCheck(silent: false)
    }

    private static func performCheck(silent: Bool) {
        var req = URLRequest(url: latestReleaseAPI)
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        req.setValue("Cookie/\(currentVersion)", forHTTPHeaderField: "User-Agent")
        req.timeoutInterval = 10

        URLSession.shared.dataTask(with: req) { data, response, error in
            if let error {
                if !silent {
                    DispatchQueue.main.async { showErrorAlert(message: error.localizedDescription) }
                }
                return
            }

            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                if !silent {
                    DispatchQueue.main.async { showErrorAlert(message: "GitHub returned status \(http.statusCode).") }
                }
                return
            }

            guard let data,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let tagName = json["tag_name"] as? String else {
                if !silent {
                    DispatchQueue.main.async { showErrorAlert(message: "Unexpected response from GitHub Releases.") }
                }
                return
            }

            UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: lastCheckKey)

            let latest = normalizedVersion(tagName)
            let current = normalizedVersion(currentVersion)
            let pageURL = (json["html_url"] as? String).flatMap(URL.init(string:)) ?? releasesPageURL
            let zipURL = preferredZipAssetURL(from: json)
            let notes = (json["body"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

            DispatchQueue.main.async {
                if isVersion(latest, newerThan: current) {
                    showUpdateAvailableAlert(latestVersion: latest, notes: notes, zipURL: zipURL, pageURL: pageURL)
                } else if !silent {
                    showUpToDateAlert(currentVersion: current)
                }
            }
        }.resume()
    }

    private static func preferredZipAssetURL(from json: [String: Any]) -> URL? {
        guard let assets = json["assets"] as? [[String: Any]] else { return nil }
        for asset in assets {
            if let name = asset["name"] as? String,
               name.lowercased().hasSuffix(".zip"),
               let urlStr = asset["browser_download_url"] as? String,
               let url = URL(string: urlStr) {
                return url
            }
        }
        return nil
    }

    private static func normalizedVersion(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("v") || s.hasPrefix("V") {
            s.removeFirst()
        }
        if let dashIdx = s.firstIndex(of: "-") {
            s = String(s[..<dashIdx])
        }
        return s
    }

    private static func isVersion(_ candidate: String, newerThan current: String) -> Bool {
        let a = candidate.split(separator: ".").compactMap { Int($0) }
        let b = current.split(separator: ".").compactMap { Int($0) }
        let count = max(a.count, b.count)
        for i in 0..<count {
            let av = i < a.count ? a[i] : 0
            let bv = i < b.count ? b[i] : 0
            if av != bv { return av > bv }
        }
        return false
    }

    private static func showUpdateAvailableAlert(latestVersion: String, notes: String, zipURL: URL?, pageURL: URL) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.alertStyle = .informational
        alert.messageText = "Cookie v\(latestVersion) is available!"
        let summary = notes.isEmpty
            ? "You are currently running Cookie v\(normalizedVersion(currentVersion))."
            : "You are on v\(normalizedVersion(currentVersion)).\n\n\(String(notes.prefix(360)))"
        alert.informativeText = summary

        let canAutoUpdate = (zipURL != nil) && canReplaceCurrentBundle()
        alert.addButton(withTitle: canAutoUpdate ? "Update & Relaunch" : "Download Update")
        alert.addButton(withTitle: "Later")

        if alert.runModal() == .alertFirstButtonReturn {
            if canAutoUpdate, let zipURL {
                downloadAndInstall(from: zipURL, fallbackPage: pageURL)
            } else {
                NSWorkspace.shared.open(pageURL)
            }
        }
    }

    private static func canReplaceCurrentBundle() -> Bool {
        let bundleURL = Bundle.main.bundleURL
        guard bundleURL.pathExtension == "app" else { return false }
        let parentPath = bundleURL.deletingLastPathComponent().path
        return FileManager.default.isWritableFile(atPath: bundleURL.path)
            && FileManager.default.isWritableFile(atPath: parentPath)
    }

    private static func downloadAndInstall(from zipURL: URL, fallbackPage: URL) {
        isInstalling = true
        var req = URLRequest(url: zipURL)
        req.setValue("Cookie/\(currentVersion)", forHTTPHeaderField: "User-Agent")
        req.timeoutInterval = 60

        URLSession.shared.downloadTask(with: req) { tempFileURL, response, error in
            if let error {
                DispatchQueue.main.async {
                    isInstalling = false
                    showInstallFailedAlert(message: error.localizedDescription, fallbackPage: fallbackPage)
                }
                return
            }
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                DispatchQueue.main.async {
                    isInstalling = false
                    showInstallFailedAlert(message: "Download failed (HTTP \(http.statusCode)).", fallbackPage: fallbackPage)
                }
                return
            }
            guard let tempFileURL else {
                DispatchQueue.main.async {
                    isInstalling = false
                    showInstallFailedAlert(message: "Downloaded file was missing.", fallbackPage: fallbackPage)
                }
                return
            }

            let workDir = FileManager.default.temporaryDirectory
                .appendingPathComponent("cookie-update-\(UUID().uuidString)", isDirectory: true)
            let localZip = workDir.appendingPathComponent("CookieUpdate.zip")
            let extractDir = workDir.appendingPathComponent("extracted", isDirectory: true)

            do {
                try FileManager.default.createDirectory(at: extractDir, withIntermediateDirectories: true)
                try FileManager.default.moveItem(at: tempFileURL, to: localZip)

                let unzip = Process()
                unzip.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
                unzip.arguments = ["-x", "-k", localZip.path, extractDir.path]
                try unzip.run()
                unzip.waitUntilExit()

                guard unzip.terminationStatus == 0,
                      let newAppURL = findAppBundle(in: extractDir) else {
                    throw NSError(domain: "CookieUpdater", code: 1, userInfo: [
                        NSLocalizedDescriptionKey: "Could not unpack Cookie.app from the update archive.",
                    ])
                }

                // Clear quarantine attribute if present
                let xattr = Process()
                xattr.executableURL = URL(fileURLWithPath: "/usr/bin/xattr")
                xattr.arguments = ["-dr", "com.apple.quarantine", newAppURL.path]
                try? xattr.run()
                xattr.waitUntilExit()

                let currentAppPath = Bundle.main.bundleURL.path
                let pid = ProcessInfo.processInfo.processIdentifier

                // Detached updater script: wait for current process exit, swap .app atomically, relaunch
                let script = """
                PID=\(pid)
                for _ in $(seq 1 50); do
                    if ! kill -0 "$PID" 2>/dev/null; then break; fi
                    sleep 0.1
                done
                BACKUP="\(currentAppPath).bak"
                rm -rf "$BACKUP"
                if mv "\(currentAppPath)" "$BACKUP" && mv "\(newAppURL.path)" "\(currentAppPath)"; then
                    rm -rf "$BACKUP"
                    /usr/bin/open -n "\(currentAppPath)"
                else
                    [ -d "$BACKUP" ] && mv "$BACKUP" "\(currentAppPath)"
                fi
                rm -rf "\(workDir.path)"
                """

                let helper = Process()
                helper.executableURL = URL(fileURLWithPath: "/bin/sh")
                helper.arguments = ["-c", script]
                try helper.run()

                DispatchQueue.main.async {
                    NSApp.terminate(nil)
                }
            } catch {
                try? FileManager.default.removeItem(at: workDir)
                DispatchQueue.main.async {
                    isInstalling = false
                    showInstallFailedAlert(message: error.localizedDescription, fallbackPage: fallbackPage)
                }
            }
        }.resume()
    }

    private static func findAppBundle(in directory: URL) -> URL? {
        let direct = directory.appendingPathComponent("Cookie.app")
        let exec = direct.appendingPathComponent("Contents/MacOS/Cookie")
        if FileManager.default.isExecutableFile(atPath: exec.path) {
            return direct
        }
        if let items = try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) {
            for item in items where item.pathExtension == "app" {
                let candidateExec = item.appendingPathComponent("Contents/MacOS/Cookie")
                if FileManager.default.isExecutableFile(atPath: candidateExec.path) {
                    return item
                }
            }
        }
        return nil
    }

    private static func showUpToDateAlert(currentVersion: String) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.alertStyle = .informational
        alert.messageText = "You're up to date!"
        alert.informativeText = "Cookie v\(currentVersion) is the latest version."
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }

    private static func showErrorAlert(message: String) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Could not check for updates"
        alert.informativeText = message
        alert.addButton(withTitle: "OK")
        alert.addButton(withTitle: "Open Releases Page")
        if alert.runModal() == .alertSecondButtonReturn {
            NSWorkspace.shared.open(releasesPageURL)
        }
    }

    private static func showInstallFailedAlert(message: String, fallbackPage: URL) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Automatic update failed"
        alert.informativeText = "\(message)\n\nYou can still download the update manually from GitHub."
        alert.addButton(withTitle: "Open Releases Page")
        alert.addButton(withTitle: "Cancel")
        if alert.runModal() == .alertFirstButtonReturn {
            NSWorkspace.shared.open(fallbackPage)
        }
    }
}
