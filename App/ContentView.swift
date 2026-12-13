import SwiftUI

struct ContentView: View {
    @StateObject private var store = VersionStore()
    @StateObject private var profiles = ProfileStore()
    @StateObject private var packs = ModpackStore()

    var body: some View {
        NavigationView {
            HomeView(store: store, profiles: profiles, packs: packs)
        }
        .navigationViewStyle(.stack)
        .tint(Theme.accent)
        .preferredColorScheme(.dark)
        .task { await store.load() }
    }
}

// MARK: - Home

struct HomeView: View {
    @ObservedObject var store: VersionStore
    @ObservedObject var profiles: ProfileStore
    @ObservedObject var packs: ModpackStore

    @AppStorage("username") private var username = "Player"
    @State private var status = ""
    @State private var busy = false
    @State private var showJavaAlert = false

    var body: some View {
        List {
            Section("Account") {
                NavigationLink {
                    AccountView()
                } label: {
                    HStack(spacing: 12) {
                        ZStack {
                            Circle().fill(Theme.accent.opacity(0.25))
                            Text(String(username.prefix(1)).uppercased())
                                .font(.headline)
                        }
                        .frame(width: 40, height: 40)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(username)
                            Text("Offline account")
                                .font(.caption)
                                .foregroundColor(Theme.muted)
                        }
                    }
                }
            }

            Section("Profiles") {
                if profiles.items.isEmpty {
                    Text("No profiles yet. Create one to start.")
                        .font(.footnote)
                        .foregroundColor(Theme.muted)
                }
                ForEach(profiles.items) { profile in
                    Button {
                        profiles.selectedID = profile.id
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(profile.name)
                                    .foregroundColor(.primary)
                                Text(profile.subtitle)
                                    .font(.caption)
                                    .foregroundColor(Theme.muted)
                            }
                            Spacer()
                            if !store.isReady(profile) {
                                Text("Not installed")
                                    .font(.caption2)
                                    .foregroundColor(.orange)
                            }
                            if profiles.selected?.id == profile.id {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundColor(Theme.accent)
                            }
                        }
                    }
                }
                .onDelete { profiles.remove(at: $0) }

                NavigationLink {
                    NewProfileView(store: store, profiles: profiles)
                } label: {
                    Label("New profile", systemImage: "plus.circle")
                }
            }

            Section("Explore") {
                NavigationLink {
                    ModpacksView(packs: packs)
                } label: {
                    Label("Modpacks", systemImage: "shippingbox")
                }
                NavigationLink {
                    SettingsView()
                } label: {
                    Label("Settings", systemImage: "gearshape")
                }
            }

            if let error = store.errorText {
                Section {
                    Text(error)
                        .font(.footnote)
                        .foregroundColor(.red)
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("MCLauncher")
        .safeAreaInset(edge: .bottom) { playBar }
        .alert("Game launch isn't built yet", isPresented: $showJavaAlert) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Your profile is installed. Running the game needs the Java runtime and the renderer, which are the next step.")
        }
    }

    private var playBar: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(profiles.selected?.name ?? "No profile")
                    .font(.subheadline.weight(.semibold))
                Text(status.isEmpty ? (profiles.selected?.subtitle ?? "Create a profile first") : status)
                    .font(.caption)
                    .foregroundColor(Theme.muted)
                    .lineLimit(1)
            }
            Spacer()
            Button {
                Task { await play() }
            } label: {
                if busy {
                    ProgressView().frame(width: 70)
                } else {
                    Text("Play")
                        .font(.headline)
                        .frame(width: 70)
                }
            }
            .buttonStyle(.borderedProminent)
            .disabled(busy)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(.ultraThinMaterial)
    }

    @MainActor
    private func play() async {
        guard OfflineAccount.isValid(username) else {
            status = "Set a valid player name in Account"
            return
        }
        guard let profile = profiles.selected else {
            status = "Create a profile first"
            return
        }
        busy = true
        defer { busy = false }

        if !store.installed.contains(profile.gameVersion) {
            status = "Installing \(profile.gameVersion)…"
            await store.installVanilla(profile.gameVersion)
        }
        if profile.loader == .fabric && !store.hasFabric(for: profile.gameVersion) {
            status = "Installing Fabric…"
            await store.installFabric(game: profile.gameVersion)
        }

        if store.isReady(profile) {
            status = "Installed"
            showJavaAlert = true
        } else {
            status = "Install failed"
        }
    }
}

// MARK: - New profile

struct NewProfileView: View {
    @ObservedObject var store: VersionStore
    @ObservedObject var profiles: ProfileStore
    @Environment(\.presentationMode) private var presentation

    @AppStorage("defaultRenderer") private var defaultRenderer = Renderer.mobileGlues.rawValue

    @State private var name = ""
    @State private var filter: VersionFilter = .release
    @State private var version = ""
    @State private var loader: ModLoader = .vanilla
    @State private var renderer: Renderer = .mobileGlues
    @State private var query = ""

    private var choices: [VersionManifest.Entry] {
        let all = store.manifest?.versions ?? []
        return all.filter { entry in
            guard entry.type == filter.mojangType else { return false }
            if loader == .fabric && !store.fabricGames.isEmpty && !store.fabricGames.contains(entry.id) {
                return false
            }
            return query.isEmpty || entry.id.lowercased().contains(query.lowercased())
        }
    }

    var body: some View {
        Form {
            Section("Name") {
                TextField("My profile", text: $name)
            }

            Section("Loader") {
                Picker("Loader", selection: $loader) {
                    ForEach(ModLoader.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
            }

            Section("Renderer") {
                Picker("Renderer", selection: $renderer) {
                    ForEach(Renderer.allCases) { Text($0.rawValue).tag($0) }
                }
                Text(renderer.detail)
                    .font(.caption)
                    .foregroundColor(Theme.muted)
            }

            Section("Version") {
                Picker("Type", selection: $filter) {
                    ForEach(VersionFilter.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)

                TextField("Search versions", text: $query)
                    .textInputAutocapitalization(.never)
                    .disableAutocorrection(true)

                if store.loading {
                    ProgressView()
                }

                ForEach(choices.prefix(80)) { entry in
                    Button {
                        version = entry.id
                    } label: {
                        HStack {
                            Text(entry.id).foregroundColor(.primary)
                            Spacer()
                            if version == entry.id {
                                Image(systemName: "checkmark").foregroundColor(Theme.accent)
                            }
                        }
                    }
                }
                if choices.count > 80 {
                    Text("Showing the first 80. Use search to narrow down.")
                        .font(.caption)
                        .foregroundColor(Theme.muted)
                }
            }

            Section {
                Button("Create profile") { create() }
                    .frame(maxWidth: .infinity)
            }
        }
        .navigationTitle("New profile")
        .onAppear {
            renderer = Renderer(rawValue: defaultRenderer) ?? .mobileGlues
            if version.isEmpty, let latest = store.manifest?.latest.release {
                version = latest
            }
        }
    }

    private func create() {
        guard !version.isEmpty else { return }
        let finalName = name.isEmpty ? "\(version) \(loader.rawValue)" : name
        profiles.add(Profile(name: finalName, gameVersion: version, loader: loader, renderer: renderer))
        presentation.wrappedValue.dismiss()
    }
}

// MARK: - Modpacks

struct ModpacksView: View {
    @ObservedObject var packs: ModpackStore
    @State private var query = ""

    var body: some View {
        List {
            if packs.loading {
                ProgressView()
            }
            if let error = packs.errorText {
                Text(error).font(.footnote).foregroundColor(.red)
            }
            ForEach(packs.hits) { hit in
                HStack(alignment: .top, spacing: 12) {
                    AsyncImage(url: URL(string: hit.icon_url ?? "")) { image in
                        image.resizable().scaledToFill()
                    } placeholder: {
                        Color.gray.opacity(0.25)
                    }
                    .frame(width: 48, height: 48)
                    .cornerRadius(10)

                    VStack(alignment: .leading, spacing: 3) {
                        Text(hit.title).font(.body.weight(.semibold))
                        Text(hit.description)
                            .font(.caption)
                            .foregroundColor(Theme.muted)
                            .lineLimit(2)
                        Text("\(hit.downloads) downloads")
                            .font(.caption2)
                            .foregroundColor(Theme.muted)
                    }
                    Spacer()

                    if packs.downloading.contains(hit.project_id) {
                        ProgressView()
                    } else if packs.downloaded.contains(hit.project_id) {
                        Image(systemName: "checkmark.circle.fill").foregroundColor(Theme.accent)
                    } else {
                        Button("Get") { Task { await packs.download(hit) } }
                            .buttonStyle(.bordered)
                    }
                }
                .padding(.vertical, 4)
            }
        }
        .listStyle(.plain)
        .navigationTitle("Modpacks")
        .searchable(text: $query, prompt: "Search Modrinth")
        .onSubmit(of: .search) { Task { await packs.search(query) } }
        .task { if packs.hits.isEmpty { await packs.search("") } }
    }
}

// MARK: - Settings

struct SettingsView: View {
    @AppStorage("ramMB") private var ramMB = 2048
    @AppStorage("defaultRenderer") private var defaultRenderer = Renderer.mobileGlues.rawValue

    var body: some View {
        Form {
            Section("Memory") {
                Text("\(ramMB) MB")
                    .font(.title3.weight(.semibold))
                Slider(
                    value: Binding(
                        get: { Double(ramMB) },
                        set: { ramMB = Int($0) }
                    ),
                    in: 1024...4096,
                    step: 256
                )
                Text("iOS limits how much memory an app can use, so keep this modest.")
                    .font(.caption)
                    .foregroundColor(Theme.muted)
            }

            Section("Default renderer") {
                Picker("Renderer", selection: $defaultRenderer) {
                    ForEach(Renderer.allCases) { Text($0.rawValue).tag($0.rawValue) }
                }
                ForEach(Renderer.allCases) { item in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.rawValue).font(.subheadline.weight(.semibold))
                        Text(item.detail).font(.caption).foregroundColor(Theme.muted)
                    }
                }
                Text("The renderer libraries aren't bundled in the app yet, so this only saves your choice for now.")
                    .font(.caption)
                    .foregroundColor(.orange)
            }

            Section("JIT") {
                Text("Enable JIT with StikDebug before launching the game.")
                    .font(.caption)
                    .foregroundColor(Theme.muted)
            }
        }
        .navigationTitle("Settings")
    }
}

// MARK: - Account

struct AccountView: View {
    @AppStorage("username") private var username = "Player"
    @State private var draft = ""
    @Environment(\.presentationMode) private var presentation

    private var valid: Bool { OfflineAccount.isValid(draft) }

    var body: some View {
        Form {
            Section {
                TextField("Player name", text: $draft)
                    .textInputAutocapitalization(.never)
                    .disableAutocorrection(true)
            } header: {
                Text("Offline account")
            } footer: {
                Text("3 to 16 letters, numbers or underscores.")
                    .foregroundColor(valid ? Theme.muted : .orange)
            }

            if valid {
                Section("Player ID") {
                    Text(OfflineAccount.uuid(for: draft))
                        .font(.system(.footnote, design: .monospaced))
                }
            }

            Section {
                Button("Save") {
                    guard valid else { return }
                    username = draft
                    presentation.wrappedValue.dismiss()
                }
                .frame(maxWidth: .infinity)
            }
        }
        .navigationTitle("Account")
        .onAppear { draft = username }
    }
}
