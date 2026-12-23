// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright © 2026 Jia Liu

import AppKit

/// The mode the record button is currently set to.
enum RecordingMode: String {
    case fullScreen
    case window
    case region
}

/// How the record button behaves: A = pick mode then press, B = menu items start directly.
enum RecordingButtonStyle: String {
    case modePicker
    case directAction
}

/// App-wide settings backed by UserDefaults.
class Settings {
    static let shared = Settings()
    private let defaults = UserDefaults.standard

    private enum Key {
        static let recordingMode = "recordingMode"
        static let recordingButtonStyle = "recordingButtonStyle"
        static let dontHideWindow = "dontHideWindow"
        static let countdownSeconds = "countdownSeconds"
        static let quitAfterLastWindowClosed = "quitAfterLastWindowClosed"
        static let captureSystemAudio = "captureSystemAudio"
        static let captureMicrophone = "captureMicrophone"
        static let frameRate = "frameRate"
        static let videoCodec = "videoCodec"
        static let theme = "theme"
    }

    var recordingMode: RecordingMode {
        get {
            let raw = defaults.string(forKey: Key.recordingMode) ?? RecordingMode.fullScreen.rawValue
            return RecordingMode(rawValue: raw) ?? .fullScreen
        }
        set {
            defaults.set(newValue.rawValue, forKey: Key.recordingMode)
            NotificationCenter.default.post(name: .recordingModeChanged, object: nil)
        }
    }

    var recordingButtonStyle: RecordingButtonStyle {
        get {
            let raw = defaults.string(forKey: Key.recordingButtonStyle) ?? RecordingButtonStyle.modePicker.rawValue
            return RecordingButtonStyle(rawValue: raw) ?? .modePicker
        }
        set {
            defaults.set(newValue.rawValue, forKey: Key.recordingButtonStyle)
        }
    }

    var dontHideWindow: Bool {
        get { defaults.bool(forKey: Key.dontHideWindow) }
        set { defaults.set(newValue, forKey: Key.dontHideWindow) }
    }

    var countdownSeconds: Int {
        get {
            let v = defaults.integer(forKey: Key.countdownSeconds)
            return v > 0 ? v : 3   // default 3
        }
        set {
            defaults.set(newValue, forKey: Key.countdownSeconds)
        }
    }

    var quitAfterLastWindowClosed: Bool {
        get { defaults.bool(forKey: Key.quitAfterLastWindowClosed) }
        set { defaults.set(newValue, forKey: Key.quitAfterLastWindowClosed) }
    }

    var captureSystemAudio: Bool {
        get {
            if defaults.object(forKey: Key.captureSystemAudio) == nil { return true }
            return defaults.bool(forKey: Key.captureSystemAudio)
        }
        set { defaults.set(newValue, forKey: Key.captureSystemAudio) }
    }

    var captureMicrophone: Bool {
        get {
            if defaults.object(forKey: Key.captureMicrophone) == nil { return true }
            return defaults.bool(forKey: Key.captureMicrophone)
        }
        set { defaults.set(newValue, forKey: Key.captureMicrophone) }
    }

    var frameRate: Int {
        get {
            let v = defaults.integer(forKey: Key.frameRate)
            return v > 0 ? v : 30
        }
        set { defaults.set(newValue, forKey: Key.frameRate) }
    }

    var videoCodec: String {
        get { defaults.string(forKey: Key.videoCodec) ?? "h264" }
        set { defaults.set(newValue, forKey: Key.videoCodec) }
    }

    var theme: AppTheme {
        get {
            let raw = defaults.string(forKey: Key.theme) ?? AppTheme.system.rawValue
            return AppTheme(rawValue: raw) ?? .system
        }
        set {
            defaults.set(newValue.rawValue, forKey: Key.theme)
            NotificationCenter.default.post(name: .themeChanged, object: nil)
        }
    }

    var autoPlayOnOpen: Bool {
        get {
            if defaults.object(forKey: "autoPlayOnOpen") == nil { return false }
            return defaults.bool(forKey: "autoPlayOnOpen")
        }
        set { defaults.set(newValue, forKey: "autoPlayOnOpen") }
    }

    var volume: Float {
        get {
            if defaults.object(forKey: "volume") == nil { return 0.5 }
            return defaults.float(forKey: "volume")
        }
        set { defaults.set(newValue, forKey: "volume") }
    }

    var isMuted: Bool {
        get { defaults.bool(forKey: "isMuted") }
        set { defaults.set(newValue, forKey: "isMuted") }
    }

    var recordingOutputDirectory: URL {
        get {
            if let path = defaults.string(forKey: "recordingOutputDirectory") {
                return URL(fileURLWithPath: path)
            }
            // Default: ~/Movies/ClipForge/
            let movies = FileManager.default.urls(for: .moviesDirectory, in: .userDomainMask).first
                ?? FileManager.default.temporaryDirectory
            return movies.appendingPathComponent("ClipForge", isDirectory: true)
        }
        set {
            defaults.set(newValue.path, forKey: "recordingOutputDirectory")
        }
    }

    var exportResolution: String {
        get { defaults.string(forKey: "exportResolution") ?? "original" }
        set { defaults.set(newValue, forKey: "exportResolution") }
    }

    var exportFrameRate: String {
        get { defaults.string(forKey: "exportFrameRate") ?? "original" }
        set { defaults.set(newValue, forKey: "exportFrameRate") }
    }

    var videoBitRate: String {
        get { defaults.string(forKey: "videoBitRate") ?? "original" }
        set { defaults.set(newValue, forKey: "videoBitRate") }
    }

    var exportFormat: String {
        get { defaults.string(forKey: "exportFormat") ?? "passthrough" }
        set { defaults.set(newValue, forKey: "exportFormat") }
    }

    var microphoneGain: Float {
        get {
            if defaults.object(forKey: "microphoneGain") == nil { return 1.0 }
            return defaults.float(forKey: "microphoneGain")
        }
        set { defaults.set(newValue, forKey: "microphoneGain") }
    }

    var recordingFormat: String {
        get { defaults.string(forKey: "recordingFormat") ?? "mp4" }
        set { defaults.set(newValue, forKey: "recordingFormat") }
    }

    var showsCursor: Bool {
        get {
            if defaults.object(forKey: "showsCursor") == nil { return true }
            return defaults.bool(forKey: "showsCursor")
        }
        set { defaults.set(newValue, forKey: "showsCursor") }
    }

    var updateCheckFrequency: UpdateCheckFrequency {
        get {
            let raw = defaults.string(forKey: "updateCheckFrequency") ?? UpdateCheckFrequency.onLaunch.rawValue
            return UpdateCheckFrequency(rawValue: raw) ?? .onLaunch
        }
        set { defaults.set(newValue.rawValue, forKey: "updateCheckFrequency") }
    }

    var lastUpdateCheck: String {
        get { defaults.string(forKey: "lastUpdateCheck") ?? "" }
        set { defaults.set(newValue, forKey: "lastUpdateCheck") }
    }

    func recordUpdateCheck() {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        lastUpdateCheck = formatter.string(from: Date())
    }

    func shouldCheckForUpdates() -> Bool {
        let frequency = updateCheckFrequency
        if frequency == .never { return false }
        if frequency == .onLaunch { return true }

        let lastCheck = lastUpdateCheck
        guard !lastCheck.isEmpty else { return true }

        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        guard let lastDate = formatter.date(from: lastCheck) else { return true }

        let now = Date()
        let interval = now.timeIntervalSince(lastDate)
        let day: TimeInterval = 86400

        switch frequency {
        case .daily: return interval >= day
        case .weekly: return interval >= day * 7
        case .monthly: return interval >= day * 30
        default: return true
        }
    }

    var recentFileCount: Int {
        get {
            let v = defaults.integer(forKey: "recentFileCount")
            return v > 0 ? v : 20
        }
        set { defaults.set(newValue, forKey: "recentFileCount") }
    }

    var recentFiles: [URL] {
        get {
            guard let paths = defaults.array(forKey: "recentFiles") as? [String] else { return [] }
            return paths.map { URL(fileURLWithPath: $0) }
        }
        set {
            let paths = newValue.prefix(recentFileCount).map { $0.path }
            defaults.set(paths, forKey: "recentFiles")
            NotificationCenter.default.post(name: .recentFilesChanged, object: nil)
        }
    }

    func addRecentFile(_ url: URL) {
        var files = recentFiles
        files.removeAll { $0 == url }
        files.insert(url, at: 0)
        recentFiles = files
    }

    func clearRecentFiles() {
        defaults.removeObject(forKey: "recentFiles")
        NotificationCenter.default.post(name: .recentFilesChanged, object: nil)
    }

    // MARK: - Audio Export Settings

    var audioExportFormat: String {
        get { defaults.string(forKey: "audioExportFormat") ?? "aac" }
        set { defaults.set(newValue, forKey: "audioExportFormat") }
    }

    var audioBitRate: String {
        get { defaults.string(forKey: "audioBitRate") ?? "k256" }
        set { defaults.set(newValue, forKey: "audioBitRate") }
    }

    var audioSampleRate: String {
        get { defaults.string(forKey: "audioSampleRate") ?? "hz44100" }
        set { defaults.set(newValue, forKey: "audioSampleRate") }
    }

    // MARK: - Export Directory

    var exportDirectory: ExportDirectory {
        get {
            let raw = defaults.string(forKey: "exportDirectory") ?? ExportDirectory.sameAsSource.rawValue
            return ExportDirectory(rawValue: raw) ?? .sameAsSource
        }
        set { defaults.set(newValue.rawValue, forKey: "exportDirectory") }
    }

    var lastExportDirectory: URL? {
        get {
            if let path = defaults.string(forKey: "lastExportDirectory") {
                return URL(fileURLWithPath: path)
            }
            return nil
        }
        set {
            if let url = newValue {
                defaults.set(url.path, forKey: "lastExportDirectory")
            } else {
                defaults.removeObject(forKey: "lastExportDirectory")
            }
        }
    }

    // MARK: - Logging

    var logEnabled: Bool {
        get { defaults.bool(forKey: "logEnabled") }
        set { defaults.set(newValue, forKey: "logEnabled") }
    }
}

/// Update check frequency
enum UpdateCheckFrequency: String, CaseIterable {
    case onLaunch = "onLaunch"
    case daily = "daily"
    case weekly = "weekly"
    case monthly = "monthly"
    case never = "never"

    var sparkleInterval: Double? {
        switch self {
        case .onLaunch: return 0  // Sparkle treats 0 as check on launch
        case .daily: return 86400  // 1 day in seconds
        case .weekly: return 604800  // 1 week in seconds
        case .monthly: return 2592000  // 30 days in seconds
        case .never: return nil
        }
    }
}

/// App appearance theme
enum AppTheme: String, CaseIterable {
    case system = "system"
    case light = "light"
    case dark = "dark"

    var localizedName: String {
        switch self {
        case .system: return L("settings.theme.system")
        case .light: return L("settings.theme.light")
        case .dark: return L("settings.theme.dark")
        }
    }

    var appearance: NSAppearance? {
        switch self {
        case .system: return nil
        case .light: return NSAppearance(named: .aqua)
        case .dark: return NSAppearance(named: .darkAqua)
        }
    }
}

/// Export output directory options
enum ExportDirectory: String, CaseIterable {
    case sameAsSource = "sameAsSource"
    case lastUsed = "lastUsed"
    case desktop = "desktop"
    case documents = "documents"
    case downloads = "downloads"
    case movies = "movies"
    case home = "home"

    var localizedName: String {
        switch self {
        case .sameAsSource: return L("settings.exportDirectory.sameAsSource")
        case .lastUsed: return L("settings.exportDirectory.lastUsed")
        case .desktop: return L("settings.exportDirectory.desktop")
        case .documents: return L("settings.exportDirectory.documents")
        case .downloads: return L("settings.exportDirectory.downloads")
        case .movies: return L("settings.exportDirectory.movies")
        case .home: return L("settings.exportDirectory.home")
        }
    }

    func resolveURL(sourceURL: URL?, lastUsedURL: URL?) -> URL {
        switch self {
        case .sameAsSource:
            if let src = sourceURL {
                return src.deletingLastPathComponent()
            }
            return FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first!
        case .lastUsed:
            if let last = lastUsedURL {
                return last
            }
            return FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first!
        case .desktop:
            return FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first!
        case .documents:
            return FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        case .downloads:
            let home = FileManager.default.homeDirectoryForCurrentUser
            return home.appendingPathComponent("Downloads")
        case .movies:
            return FileManager.default.urls(for: .moviesDirectory, in: .userDomainMask).first!
        case .home:
            return FileManager.default.homeDirectoryForCurrentUser
        }
    }
}
