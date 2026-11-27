import AppKit
import Foundation
import SwiftUI

struct AIConfig {
    var baseURL: String
    var model: String
    var apiKey: String

    var isReady: Bool {
        !apiKey.trimmingCharacters(in: .whitespaces).isEmpty && !baseURL.trimmingCharacters(in: .whitespaces).isEmpty
    }
}

@MainActor
final class Preferences: ObservableObject {
    static let shared = Preferences()

    private let defaults = UserDefaults.standard
    private let aiKeyName = "summarizer.apiKey"

    @Published var aiBaseURL: String {
        didSet { defaults.set(aiBaseURL, forKey: "summarizer.baseURL") }
    }
    @Published var aiModel: String {
        didSet { defaults.set(aiModel, forKey: "summarizer.model") }
    }
    @Published var aiKey: String = ""
    @Published var asciiIntensity: Double {
        didSet { defaults.set(asciiIntensity, forKey: "appearance.asciiIntensity") }
    }
    @Published var showASCII: Bool {
        didSet { defaults.set(showASCII, forKey: "appearance.showASCII") }
    }
    @Published var backdropShape: String {
        didSet { defaults.set(backdropShape, forKey: "appearance.backdropShape") }
    }
    @Published var backdropPalette: String {
        didSet { defaults.set(backdropPalette, forKey: "appearance.backdropPalette") }
    }
    @Published var panelRadius: Double {
        didSet { defaults.set(panelRadius, forKey: "appearance.panelRadius") }
    }
    @Published var compactList: Bool {
        didSet { defaults.set(compactList, forKey: "appearance.compactList") }
    }
    @Published var readerTextSize: Double {
        didSet { defaults.set(readerTextSize, forKey: "appearance.readerTextSize") }
    }
    @Published var fetchLimit: Int {
        didSet { defaults.set(fetchLimit, forKey: "mail.fetchLimit") }
    }
    @Published var markReadOnOpen: Bool {
        didSet { defaults.set(markReadOnOpen, forKey: "mail.markReadOnOpen") }
    }
    @Published var autoRefreshMinutes: Int {
        didSet { defaults.set(autoRefreshMinutes, forKey: "mail.autoRefreshMinutes") }
    }
    @Published var confirmDelete: Bool {
        didSet { defaults.set(confirmDelete, forKey: "mail.confirmDelete") }
    }
    @Published var summaryStyle: String {
        didSet { defaults.set(summaryStyle, forKey: "summarizer.style") }
    }
    @Published var glassIntensity: Double {
        didSet { defaults.set(glassIntensity, forKey: "appearance.glassIntensity") }
    }
    @Published var sidebarTranslucent: Bool {
        didSet { defaults.set(sidebarTranslucent, forKey: "appearance.sidebarTranslucent") }
    }
    /// "system", "light" or "dark". Drives both the SwiftUI scheme and the
    /// window appearance that the adaptive Theme colours resolve against.
    @Published var appearance: String {
        didSet {
            defaults.set(appearance, forKey: "appearance.theme")
            applyAppearance()
        }
    }

    static let appearanceOptions: [(id: String, name: String, symbol: String)] = [
        ("system", "System", "monitor"),
        ("light", "Light", "sun"),
        ("dark", "Dark", "moon")
    ]

    var colorScheme: ColorScheme? {
        switch appearance {
        case "light": return .light
        case "dark": return .dark
        default: return nil
        }
    }

    func applyAppearance() {
        switch appearance {
        case "light": NSApp?.appearance = NSAppearance(named: .aqua)
        case "dark": NSApp?.appearance = NSAppearance(named: .darkAqua)
        default: NSApp?.appearance = nil
        }
    }

    struct BackdropShapeOption: Identifiable, Hashable {
        let id: String
        let name: String
    }

    struct BackdropPalette: Identifiable, Hashable {
        let id: String
        let name: String
        let colors: [String]
    }

    static let backdropShapes: [BackdropShapeOption] = [
        BackdropShapeOption(id: "horizon", name: "Horizon"),
        BackdropShapeOption(id: "pinch", name: "Pinch"),
        BackdropShapeOption(id: "rise", name: "Rise"),
        BackdropShapeOption(id: "eclipse", name: "Eclipse")
    ]

    static let backdropPalettes: [BackdropPalette] = [
        BackdropPalette(id: "aurora", name: "Aurora", colors: ["#1e3fd8", "#f6f8ff", "#a5d8ff", "#38bdf8"]),
        BackdropPalette(id: "ember", name: "Ember", colors: ["#7a1f00", "#ffd8b0", "#ff9d5c", "#ff5f3d"]),
        BackdropPalette(id: "moss", name: "Moss", colors: ["#0f3326", "#d8ffe9", "#8ef0c1", "#2dd4a5"]),
        BackdropPalette(id: "graphite", name: "Graphite", colors: ["#14161a", "#f2f4f8", "#aab2c0", "#6b7280"])
    ]

    static func palette(id: String) -> [String] {
        backdropPalettes.first { $0.id == id }?.colors
            ?? backdropPalettes[0].colors
    }

    init() {
        aiBaseURL = defaults.string(forKey: "summarizer.baseURL") ?? "https://api.openai.com/v1"
        aiModel = defaults.string(forKey: "summarizer.model") ?? "gpt-4o-mini"
        let storedIntensity = defaults.object(forKey: "appearance.asciiIntensity") as? Double
        asciiIntensity = storedIntensity ?? 0.62
        let storedASCII = defaults.object(forKey: "appearance.showASCII") as? Bool
        showASCII = storedASCII ?? true
        backdropShape = defaults.string(forKey: "appearance.backdropShape") ?? "horizon"
        backdropPalette = defaults.string(forKey: "appearance.backdropPalette") ?? "aurora"
        panelRadius = defaults.object(forKey: "appearance.panelRadius") as? Double ?? 18
        compactList = defaults.object(forKey: "appearance.compactList") as? Bool ?? false
        readerTextSize = defaults.object(forKey: "appearance.readerTextSize") as? Double ?? 13.5
        fetchLimit = defaults.object(forKey: "mail.fetchLimit") as? Int ?? 80
        markReadOnOpen = defaults.object(forKey: "mail.markReadOnOpen") as? Bool ?? true
        autoRefreshMinutes = defaults.object(forKey: "mail.autoRefreshMinutes") as? Int ?? 5
        confirmDelete = defaults.object(forKey: "mail.confirmDelete") as? Bool ?? true
        summaryStyle = defaults.string(forKey: "summarizer.style") ?? "bullets"
        glassIntensity = defaults.object(forKey: "appearance.glassIntensity") as? Double ?? 0.7
        sidebarTranslucent = defaults.object(forKey: "appearance.sidebarTranslucent") as? Bool ?? true
        appearance = defaults.string(forKey: "appearance.theme") ?? "dark"
        aiKey = Keychain.read(aiKeyName) ?? ""
        applyAppearance()
    }

    func saveAPIKey() {
        Keychain.write(aiKey.trimmingCharacters(in: .whitespacesAndNewlines), for: aiKeyName)
    }

    func aiConfig() -> AIConfig {
        AIConfig(
            baseURL: aiBaseURL.trimmingCharacters(in: .whitespacesAndNewlines),
            model: aiModel.trimmingCharacters(in: .whitespacesAndNewlines),
            apiKey: aiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        )
    }

    func clearAPIKey() {
        aiKey = ""
        Keychain.delete(aiKeyName)
    }
}

// MARK: - Account persistence

struct AccountStore {
    private var directory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory())
        let folder = base.appendingPathComponent("Papurus Mail", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    private var fileURL: URL {
        directory.appendingPathComponent("accounts.json")
    }

    private var legacyFileURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory())
        return base
            .appendingPathComponent("Corvid", isDirectory: true)
            .appendingPathComponent("accounts.json")
    }

    func load() -> [MailAccount] {
        if !FileManager.default.fileExists(atPath: fileURL.path),
           FileManager.default.fileExists(atPath: legacyFileURL.path) {
            try? FileManager.default.copyItem(at: legacyFileURL, to: fileURL)
        }
        guard let data = try? Data(contentsOf: fileURL) else { return [] }
        return (try? JSONDecoder().decode([MailAccount].self, from: data)) ?? []
    }

    func save(_ accounts: [MailAccount]) {
        guard let data = try? JSONEncoder().encode(accounts) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }
}
