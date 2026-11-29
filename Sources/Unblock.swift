// "Unblock downloaded Markdown files".
//
// macOS marks downloaded files with the com.apple.quarantine attribute and refuses to hand
// them to apps that are not notarized by Apple. When the user turns this option on, a small
// background agent (this same app, launched with --unblock-agent) removes that attribute from
// .md and .markdown files only, in Downloads, Documents and Desktop. Nothing else is touched.
import Foundation
import CoreServices

enum Unblock {
    static let label = "org.freemdstudio.unblock"
    static let agentFlag = "--unblock-agent"
    static let attribute = "com.apple.quarantine"

    static var plistURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents/\(label).plist")
    }
    static var isEnabled: Bool { FileManager.default.fileExists(atPath: plistURL.path) }

    static var watchedFolders: [URL] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return ["Downloads", "Documents", "Desktop"].map { home.appendingPathComponent($0) }
    }

    // MARK: Turning the agent on and off

    static func enable() {
        let exe = Bundle.main.executablePath ?? CommandLine.arguments[0]
        let plist: [String: Any] = [
            "Label": label,
            "ProgramArguments": [exe, agentFlag],
            "RunAtLoad": true,
            "KeepAlive": true,
            "ProcessType": "Background",
        ]
        try? FileManager.default.createDirectory(at: plistURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        (plist as NSDictionary).write(to: plistURL, atomically: true)
        launchctl(["bootout", "gui/\(getuid())/\(label)"])
        launchctl(["bootstrap", "gui/\(getuid())", plistURL.path])
    }

    static func disable() {
        launchctl(["bootout", "gui/\(getuid())/\(label)"])
        try? FileManager.default.removeItem(at: plistURL)
    }

    /// If the app was moved after the option was turned on, point the agent at the new location.
    static func repairIfMoved() {
        guard isEnabled, let exe = Bundle.main.executablePath,
              let dict = NSDictionary(contentsOf: plistURL),
              let args = dict["ProgramArguments"] as? [String], args.first != exe else { return }
        enable()
    }

    private static func launchctl(_ args: [String]) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        p.arguments = args
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        try? p.run()
        p.waitUntilExit()
    }

    // MARK: The agent itself

    static func clean(_ path: String) {
        let lower = path.lowercased()
        guard lower.hasSuffix(".md") || lower.hasSuffix(".markdown") else { return }
        if getxattr(path, attribute, nil, 0, 0, 0) >= 0 { removexattr(path, attribute, 0) }
    }

    private static var stream: FSEventStreamRef?

    static func runAgent() {
        let folders = watchedFolders.filter { FileManager.default.fileExists(atPath: $0.path) }
        DispatchQueue.global(qos: .utility).async {
            for folder in folders {
                let e = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil,
                                                       options: [.skipsHiddenFiles, .skipsPackageDescendants])
                while let f = e?.nextObject() as? URL { clean(f.path) }
            }
        }
        let callback: FSEventStreamCallback = { _, _, count, paths, _, _ in
            let list = unsafeBitCast(paths, to: NSArray.self) as! [String]
            for p in list.prefix(count) { Unblock.clean(p) }
        }
        let flags = FSEventStreamCreateFlags(kFSEventStreamCreateFlagFileEvents | kFSEventStreamCreateFlagUseCFTypes)
        guard let s = FSEventStreamCreate(nil, callback, nil, folders.map(\.path) as CFArray,
                                          FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 0.5, flags) else { return }
        FSEventStreamSetDispatchQueue(s, DispatchQueue.global(qos: .utility))
        FSEventStreamStart(s)
        stream = s
    }
}
