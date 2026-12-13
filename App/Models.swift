import SwiftUI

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

enum Theme {
    static let background = Color(red: 0.07, green: 0.08, blue: 0.09)
    static let rail = Color(red: 0.10, green: 0.11, blue: 0.13)
    static let card = Color(red: 0.13, green: 0.14, blue: 0.17)
    static let green = Color(red: 0.30, green: 0.69, blue: 0.31)
    static let muted = Color.white.opacity(0.55)
}
