import Foundation
import CryptoKit

final class VersionStore: ObservableObject {
    @Published var manifest: VersionManifest?
    @Published var errorText: String?
    @Published var loading = false
    @Published var installed: Set<String> = []
    @Published var fabricInstalled: Set<String> = []
    @Published var fabricGames: Set<String> = []

    static let manifestURL = URL(string: "https://piston-meta.mojang.com/mc/game/version_manifest_v2.json")!

    var root: URL {
        FileManager.default
            .urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("minecraft")
    }

    init() {
        refreshInstalled()
    }

    func refreshInstalled() {
        let dir = root.appendingPathComponent("versions")
        let names = (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []
        installed = Set(names.filter { name in
            let jar = dir.appendingPathComponent(name).appendingPathComponent("\(name).jar")
            return FileManager.default.fileExists(atPath: jar.path)
        })
        fabricInstalled = Set(names.filter { name in
            let json = dir.appendingPathComponent(name).appendingPathComponent("\(name).json")
            return name.hasPrefix("fabric-loader-") && FileManager.default.fileExists(atPath: json.path)
        })
    }

    func hasFabric(for game: String) -> Bool {
        fabricInstalled.contains { $0.hasSuffix("-\(game)") }
    }

    func isReady(_ profile: Profile) -> Bool {
        guard installed.contains(profile.gameVersion) else { return false }
        return profile.loader == .vanilla || hasFabric(for: profile.gameVersion)
    }

    @MainActor
    func load() async {
        loading = true
        errorText = nil
        defer { loading = false }
        do {
            let (data, _) = try await URLSession.shared.data(from: Self.manifestURL)
            manifest = try JSONDecoder().decode(VersionManifest.self, from: data)
        } catch {
            errorText = "Couldn't load versions: \(error.localizedDescription)"
        }
        await loadFabricGames()
    }

    @MainActor
    func loadFabricGames() async {
        guard let url = URL(string: "https://meta.fabricmc.net/v2/versions/game") else { return }
        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            let games = try JSONDecoder().decode([FabricGame].self, from: data)
            fabricGames = Set(games.map { $0.version })
        } catch {
            // Fabric list is optional. Without it the picker just shows every version.
        }
    }

    /// Downloads the version json and the client jar. Libraries and assets come later.
    @MainActor
    @discardableResult
    func installVanilla(_ id: String) async -> Bool {
        guard let entry = manifest?.versions.first(where: { $0.id == id }),
              let metaURL = URL(string: entry.url) else {
            errorText = "Version \(id) isn't in the list yet. Check your connection."
            return false
        }
        do {
            let (metaData, _) = try await URLSession.shared.data(from: metaURL)
            let meta = try JSONDecoder().decode(VersionMeta.self, from: metaData)

            let dir = root.appendingPathComponent("versions/\(id)")
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try metaData.write(to: dir.appendingPathComponent("\(id).json"))

            guard let jarURL = URL(string: meta.downloads.client.url) else { return false }
            let (jarData, _) = try await URLSession.shared.data(from: jarURL)

            let digest = Insecure.SHA1.hash(data: jarData)
                .map { String(format: "%02x", $0) }
                .joined()
            guard digest == meta.downloads.client.sha1 else {
                errorText = "Download of \(id) was corrupted. Try again."
                return false
            }

            try jarData.write(to: dir.appendingPathComponent("\(id).jar"))
            installed.insert(id)
            return true
        } catch {
            errorText = "Couldn't install \(id): \(error.localizedDescription)"
            return false
        }
    }

    /// Fetches the latest stable Fabric loader profile for a game version.
    @MainActor
    @discardableResult
    func installFabric(game: String) async -> Bool {
        do {
            guard let listURL = URL(string: "https://meta.fabricmc.net/v2/versions/loader/\(game)") else { return false }
            let (listData, _) = try await URLSession.shared.data(from: listURL)
            let entries = try JSONDecoder().decode([FabricLoaderEntry].self, from: listData)
            guard let pick = entries.first(where: { $0.loader.stable }) ?? entries.first else {
                errorText = "Fabric doesn't support \(game)."
                return false
            }

            let loaderVersion = pick.loader.version
            guard let profileURL = URL(string: "https://meta.fabricmc.net/v2/versions/loader/\(game)/\(loaderVersion)/profile/json") else { return false }
            let (profileData, _) = try await URLSession.shared.data(from: profileURL)

            let id = "fabric-loader-\(loaderVersion)-\(game)"
            let dir = root.appendingPathComponent("versions/\(id)")
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try profileData.write(to: dir.appendingPathComponent("\(id).json"))
            fabricInstalled.insert(id)
            return true
        } catch {
            errorText = "Couldn't install Fabric: \(error.localizedDescription)"
            return false
        }
    }
}
