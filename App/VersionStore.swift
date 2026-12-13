import Foundation
import CryptoKit

final class VersionStore: ObservableObject {
    @Published var manifest: VersionManifest?
    @Published var errorText: String?
    @Published var loading = false
    @Published var installing: Set<String> = []
    @Published var installed: Set<String> = []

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
    }

    /// Step 1 of installing: version json + client jar. Libraries and assets come later.
    @MainActor
    func install(_ entry: VersionManifest.Entry) async {
        if installing.contains(entry.id) { return }
        installing.insert(entry.id)
        defer { installing.remove(entry.id) }

        do {
            guard let metaURL = URL(string: entry.url) else { return }
            let (metaData, _) = try await URLSession.shared.data(from: metaURL)
            let meta = try JSONDecoder().decode(VersionMeta.self, from: metaData)

            let dir = root.appendingPathComponent("versions/\(entry.id)")
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try metaData.write(to: dir.appendingPathComponent("\(entry.id).json"))

            guard let jarURL = URL(string: meta.downloads.client.url) else { return }
            let (jarData, _) = try await URLSession.shared.data(from: jarURL)

            let digest = Insecure.SHA1.hash(data: jarData)
                .map { String(format: "%02x", $0) }
                .joined()
            guard digest == meta.downloads.client.sha1 else {
                errorText = "Download of \(entry.id) was corrupted. Try again."
                return
            }

            try jarData.write(to: dir.appendingPathComponent("\(entry.id).jar"))
            installed.insert(entry.id)
        } catch {
            errorText = "Couldn't install \(entry.id): \(error.localizedDescription)"
        }
    }
}
