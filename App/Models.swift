import SwiftUI
import CryptoKit

// MARK: - Mojang

struct VersionManifest: Codable {
    struct Latest: Codable {
        let release: String
        let snapshot: String
    }

    struct Entry: Codable, Identifiable, Hashable {
        let id: String
        let type: String
        let url: String
        let releaseTime: String
    }

    let latest: Latest
    let versions: [Entry]
}

struct VersionMeta: Codable {
    struct Download: Codable {
        let sha1: String
        let size: Int
        let url: String
    }

    struct Downloads: Codable {
        let client: Download
    }

    struct JavaVersion: Codable {
        let majorVersion: Int
    }

    let id: String
    let downloads: Downloads
    let javaVersion: JavaVersion?
}

enum VersionFilter: String, CaseIterable, Identifiable {
    case release = "Release"
    case snapshot = "Snapshot"
    case beta = "Beta"
    case alpha = "Alpha"

    var id: String { rawValue }

    var mojangType: String {
        switch self {
        case .release: return "release"
        case .snapshot: return "snapshot"
        case .beta: return "old_beta"
        case .alpha: return "old_alpha"
        }
    }
}

// MARK: - Fabric

struct FabricGame: Codable {
    let version: String
    let stable: Bool
}

struct FabricLoaderEntry: Codable {
    struct Info: Codable {
        let version: String
        let stable: Bool
    }

    let loader: Info
}

// MARK: - Modrinth

struct ModrinthSearch: Codable {
    let hits: [ModrinthHit]
}

struct ModrinthHit: Codable, Identifiable {
    let project_id: String
    let title: String
    let description: String
    let icon_url: String?
    let downloads: Int

    var id: String { project_id }
}

struct ModrinthVersion: Codable {
    struct File: Codable {
        let url: String
        let filename: String
        let primary: Bool
    }

    let files: [File]
}

// MARK: - Profiles

enum ModLoader: String, Codable, CaseIterable, Identifiable {
    case vanilla = "Vanilla"
    case fabric = "Fabric"

    var id: String { rawValue }
}

enum Renderer: String, Codable, CaseIterable, Identifiable {
    case auto = "Auto"
    case mobileGlues = "MobileGlues"
    case zink = "Zink"

    var id: String { rawValue }

    var detail: String {
        switch self {
        case .auto: return "Let the launcher pick for each version."
        case .mobileGlues: return "OpenGL translated through Metal. The usual choice for 1.17 and newer."
        case .zink: return "OpenGL on top of Vulkan (MoltenVK). Experimental."
        }
    }
}

struct Profile: Codable, Identifiable, Hashable {
    var id = UUID()
    var name: String
    var gameVersion: String
    var loader: ModLoader
    var renderer: Renderer

    var subtitle: String {
        "\(gameVersion) · \(loader.rawValue) · \(renderer.rawValue)"
    }
}

// MARK: - Look

enum Theme {
    static let accent = Color(red: 0.58, green: 0.40, blue: 0.88)
    static let muted = Color.white.opacity(0.55)
}

func apiRequest(_ url: URL) -> URLRequest {
    var request = URLRequest(url: url)
    request.setValue("MCLauncher/0.1 (github.com/omar12hjxj-alt/mc-launcher)", forHTTPHeaderField: "User-Agent")
    return request
}

// MARK: - Offline account

enum OfflineAccount {
    /// Minecraft names: 3 to 16 letters, digits or underscores.
    static func isValid(_ name: String) -> Bool {
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_")
        return (3...16).contains(name.count) && name.unicodeScalars.allSatisfy { allowed.contains($0) }
    }

    /// Same ID a server in offline mode gives this name: MD5 of "OfflinePlayer:<name>" marked as a version 3 UUID.
    static func uuid(for name: String) -> String {
        var bytes = Array(Insecure.MD5.hash(data: Data("OfflinePlayer:\(name)".utf8)))
        bytes[6] = (bytes[6] & 0x0f) | 0x30
        bytes[8] = (bytes[8] & 0x3f) | 0x80
        let hex = bytes.map { String(format: "%02x", $0) }.joined()
        let parts = [
            String(hex.prefix(8)),
            String(hex.dropFirst(8).prefix(4)),
            String(hex.dropFirst(12).prefix(4)),
            String(hex.dropFirst(16).prefix(4)),
            String(hex.dropFirst(20))
        ]
        return parts.joined(separator: "-")
    }
}
