import Foundation

final class ProfileStore: ObservableObject {
    @Published var items: [Profile] = [] {
        didSet { save() }
    }
    @Published var selectedID: UUID? {
        didSet { UserDefaults.standard.set(selectedID?.uuidString, forKey: "selectedProfile") }
    }

    init() {
        if let data = UserDefaults.standard.data(forKey: "profiles"),
           let decoded = try? JSONDecoder().decode([Profile].self, from: data) {
            items = decoded
        }
        if let text = UserDefaults.standard.string(forKey: "selectedProfile") {
            selectedID = UUID(uuidString: text)
        }
    }

    var selected: Profile? {
        items.first { $0.id == selectedID } ?? items.first
    }

    func add(_ profile: Profile) {
        items.append(profile)
        selectedID = profile.id
    }

    func remove(at offsets: IndexSet) {
        items.remove(atOffsets: offsets)
    }

    private func save() {
        if let data = try? JSONEncoder().encode(items) {
            UserDefaults.standard.set(data, forKey: "profiles")
        }
    }
}

final class ModpackStore: ObservableObject {
    @Published var hits: [ModrinthHit] = []
    @Published var loading = false
    @Published var errorText: String?
    @Published var downloading: Set<String> = []
    @Published var downloaded: Set<String> = Set(UserDefaults.standard.stringArray(forKey: "downloadedPacks") ?? [])

    var folder: URL {
        FileManager.default
            .urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("minecraft/modpacks")
    }

    @MainActor
    func search(_ query: String) async {
        loading = true
        errorText = nil
        defer { loading = false }

        var components = URLComponents(string: "https://api.modrinth.com/v2/search")
        components?.queryItems = [
            URLQueryItem(name: "query", value: query),
            URLQueryItem(name: "facets", value: "[[\"project_type:modpack\"]]"),
            URLQueryItem(name: "limit", value: "30"),
            URLQueryItem(name: "index", value: query.isEmpty ? "downloads" : "relevance")
        ]
        guard let url = components?.url else { return }

        do {
            let (data, _) = try await URLSession.shared.data(for: apiRequest(url))
            hits = try JSONDecoder().decode(ModrinthSearch.self, from: data).hits
        } catch {
            errorText = "Couldn't load modpacks: \(error.localizedDescription)"
        }
    }

    /// Saves the latest .mrpack of a modpack into the app's modpacks folder.
    @MainActor
    func download(_ hit: ModrinthHit) async {
        if downloading.contains(hit.project_id) { return }
        downloading.insert(hit.project_id)
        defer { downloading.remove(hit.project_id) }

        do {
            guard let versionsURL = URL(string: "https://api.modrinth.com/v2/project/\(hit.project_id)/version") else { return }
            let (data, _) = try await URLSession.shared.data(for: apiRequest(versionsURL))
            let versions = try JSONDecoder().decode([ModrinthVersion].self, from: data)

            guard let latest = versions.first,
                  let file = latest.files.first(where: { $0.primary }) ?? latest.files.first,
                  let fileURL = URL(string: file.url) else {
                errorText = "No download found for \(hit.title)."
                return
            }

            let (temp, _) = try await URLSession.shared.download(from: fileURL)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let destination = folder.appendingPathComponent(file.filename)
            try? FileManager.default.removeItem(at: destination)
            try FileManager.default.moveItem(at: temp, to: destination)

            downloaded.insert(hit.project_id)
            UserDefaults.standard.set(Array(downloaded), forKey: "downloadedPacks")
        } catch {
            errorText = "Couldn't download \(hit.title): \(error.localizedDescription)"
        }
    }
}
