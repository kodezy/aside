import Foundation

enum Place: String, CaseIterable {
    case left
    case right
    case topLeft = "top-left"
    case topRight = "top-right"
    case bottomLeft = "bottom-left"
    case bottomRight = "bottom-right"

    var label: String {
        switch self {
        case .left: return "Left"
        case .right: return "Right"
        case .topLeft: return "Top Left"
        case .topRight: return "Top Right"
        case .bottomLeft: return "Bottom Left"
        case .bottomRight: return "Bottom Right"
        }
    }
}

struct Config {
    var hotkey: String?
    var place: Place
    var widthRatio: Double
    /// Absolute path to the `.app` bundle.
    var targetApp: String?

    var appName: String? {
        targetApp.map { URL(fileURLWithPath: $0).deletingPathExtension().lastPathComponent }
    }
}

enum ConfigStore {
    static var path: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".config/aside/config.toml")
    }

    static func load() -> Config {
        let defaults = Config(
            hotkey: nil,
            place: .right,
            widthRatio: 0.33,
            targetApp: nil
        )

        let url = path
        guard FileManager.default.fileExists(atPath: url.path),
              let text = try? String(contentsOf: url, encoding: .utf8),
              let config = try? parse(text, defaults: defaults)
        else {
            return defaults
        }
        return config
    }

    static func save(_ config: Config) throws {
        let url = path
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )

        var lines = [
            "place = \"\(config.place.rawValue)\"",
            "width_ratio = \(String(format: "%.2f", config.widthRatio))",
        ]
        if let hotkey = config.hotkey {
            lines.insert("hotkey = \"\(hotkey)\"", at: 0)
        }
        if let targetApp = config.targetApp {
            lines.append("target_app = \"\(targetApp)\"")
        }
        try (lines.joined(separator: "\n") + "\n").write(to: url, atomically: true, encoding: .utf8)
    }
}

private func parse(_ text: String, defaults: Config) throws -> Config {
    var hotkey = defaults.hotkey
    var place = defaults.place
    var widthRatio = defaults.widthRatio
    var targetApp = defaults.targetApp

    for rawLine in text.split(whereSeparator: \.isNewline) {
        let line = rawLine.trimmingCharacters(in: .whitespaces)
        if line.isEmpty || line.hasPrefix("#") {
            continue
        }

        let parts = line.split(separator: "=", maxSplits: 1).map {
            $0.trimmingCharacters(in: .whitespaces)
        }
        guard parts.count == 2 else {
            throw ConfigError.invalid
        }

        let key = parts[0]
        let rawValue = parts[1]

        switch key {
        case "hotkey":
            let value = stripQuotes(rawValue)
            hotkey = value.isEmpty ? nil : value
        case "place":
            guard let parsed = Place(rawValue: stripQuotes(rawValue)) else {
                throw ConfigError.invalid
            }
            place = parsed
        case "width_ratio":
            guard let parsed = Double(stripQuotes(rawValue)) else {
                throw ConfigError.invalid
            }
            widthRatio = min(0.5, max(0.2, parsed))
        case "target_app":
            let value = stripQuotes(rawValue)
            targetApp = value.isEmpty ? nil : resolveApp(value)
        default:
            continue
        }
    }

    return Config(
        hotkey: hotkey,
        place: place,
        widthRatio: widthRatio,
        targetApp: targetApp
    )
}

/// Accepts a full `.app` path, or a bare name resolved under Applications.
private func resolveApp(_ value: String) -> String? {
    if value.hasSuffix(".app") {
        return value
    }
    let home = FileManager.default.homeDirectoryForCurrentUser.path
    for path in ["/Applications/\(value).app", "\(home)/Applications/\(value).app"] {
        if FileManager.default.fileExists(atPath: path) {
            return path
        }
    }
    return nil
}

private func stripQuotes(_ value: String) -> String {
    guard value.count >= 2, value.hasPrefix("\""), value.hasSuffix("\"") else {
        return value
    }
    return String(value.dropFirst().dropLast())
}

private enum ConfigError: Error {
    case invalid
}
