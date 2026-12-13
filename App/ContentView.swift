import SwiftUI

enum AppTab: String, CaseIterable, Identifiable {
    case home, versions, settings

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .home: return "house.fill"
        case .versions: return "square.stack.3d.up.fill"
        case .settings: return "gearshape.fill"
        }
    }
}

struct ContentView: View {
    @StateObject private var store = VersionStore()
    @State private var tab: AppTab = .home
    @AppStorage("selectedVersion") private var selectedVersion = ""
    @AppStorage("username") private var username = "Player"
    @AppStorage("ramMB") private var ramMB = 2048

    var body: some View {
        HStack(spacing: 0) {
            rail
            Group {
                switch tab {
                case .home:
                    HomeView(store: store, tab: $tab, selectedVersion: selectedVersion, username: $username)
                case .versions:
                    VersionsView(store: store, selectedVersion: $selectedVersion)
                case .settings:
                    SettingsView(ramMB: $ramMB)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Theme.background.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .task { await store.load() }
    }

    private var rail: some View {
        VStack(spacing: 22) {
            ForEach(AppTab.allCases) { item in
                Button {
                    tab = item
                } label: {
                    Image(systemName: item.icon)
                        .font(.system(size: 20))
                        .foregroundColor(tab == item ? Theme.green : Theme.muted)
                        .frame(width: 44, height: 44)
                        .background(tab == item ? Theme.green.opacity(0.15) : Color.clear)
                        .cornerRadius(12)
                }
            }
            Spacer()
        }
        .padding(.top, 24)
        .frame(width: 60)
        .frame(maxHeight: .infinity)
        .background(Theme.rail.ignoresSafeArea())
    }
}

struct Card<Content: View>: View {
    let content: Content
    init(@ViewBuilder content: () -> Content) { self.content = content() }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) { content }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card)
            .cornerRadius(14)
    }
}

struct HomeView: View {
    @ObservedObject var store: VersionStore
    @Binding var tab: AppTab
    let selectedVersion: String
    @Binding var username: String
    @State private var showJavaAlert = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("MCLauncher")
                    .font(.largeTitle.bold())
                    .padding(.top, 8)

                Card {
                    Text("Account")
                        .font(.footnote)
                        .foregroundColor(Theme.muted)
                    TextField("Player name", text: $username)
                        .textInputAutocapitalization(.never)
                        .disableAutocorrection(true)
                    Text("Offline mode")
                        .font(.caption)
                        .foregroundColor(Theme.muted)
                }

                Card {
                    Text("Version")
                        .font(.footnote)
                        .foregroundColor(Theme.muted)
                    Text(selectedVersion.isEmpty ? "No version selected" : selectedVersion)
                        .font(.title3.weight(.semibold))
                    Button("Choose version") { tab = .versions }
                        .font(.subheadline)
                }

                Button {
                    showJavaAlert = true
                } label: {
                    Text("Play")
                        .font(.title3.bold())
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(canPlay ? Theme.green : Theme.green.opacity(0.35))
                        .foregroundColor(.white)
                        .cornerRadius(14)
                }
                .padding(.top, 6)

                if let error = store.errorText {
                    Text(error)
                        .font(.footnote)
                        .foregroundColor(.red)
                }
            }
            .padding(16)
        }
        .alert("Java isn't set up yet", isPresented: $showJavaAlert) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("The version list and downloads work. Running the game needs the Java runtime, which is the next step.")
        }
    }

    private var canPlay: Bool {
        !selectedVersion.isEmpty && store.installed.contains(selectedVersion)
    }
}

struct VersionsView: View {
    @ObservedObject var store: VersionStore
    @Binding var selectedVersion: String
    @State private var filter: VersionFilter = .release
    @State private var query = ""

    private var rows: [VersionManifest.Entry] {
        let all = store.manifest?.versions ?? []
        return all.filter { entry in
            entry.type == filter.mojangType &&
            (query.isEmpty || entry.id.lowercased().contains(query.lowercased()))
        }
    }

    var body: some View {
        VStack(spacing: 10) {
            Text("Versions")
                .font(.title.bold())
                .frame(maxWidth: .infinity, alignment: .leading)

            Picker("Type", selection: $filter) {
                ForEach(VersionFilter.allCases) { f in
                    Text(f.rawValue).tag(f)
                }
            }
            .pickerStyle(.segmented)

            TextField("Search versions", text: $query)
                .textInputAutocapitalization(.never)
                .disableAutocorrection(true)
                .padding(10)
                .background(Theme.card)
                .cornerRadius(10)

            if store.loading {
                ProgressView().padding(.top, 30)
            } else if let error = store.errorText, store.manifest == nil {
                Text(error).foregroundColor(.red).font(.footnote)
                Button("Try again") { Task { await store.load() } }
            }

            ScrollView {
                LazyVStack(spacing: 8) {
                    ForEach(rows) { entry in
                        row(entry)
                    }
                }
            }
        }
        .padding(16)
    }

    private func row(_ entry: VersionManifest.Entry) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.id).font(.body.weight(.semibold))
                Text(String(entry.releaseTime.prefix(10)))
                    .font(.caption)
                    .foregroundColor(Theme.muted)
            }
            Spacer()
            if store.installing.contains(entry.id) {
                ProgressView()
            } else if store.installed.contains(entry.id) {
                if selectedVersion == entry.id {
                    Image(systemName: "checkmark.circle.fill").foregroundColor(Theme.green)
                } else {
                    Button("Use") { selectedVersion = entry.id }
                        .buttonStyle(.bordered)
                }
            } else {
                Button("Install") { Task { await store.install(entry) } }
                    .buttonStyle(.borderedProminent)
                    .tint(Theme.green)
            }
        }
        .padding(12)
        .background(Theme.card)
        .cornerRadius(12)
    }
}

struct SettingsView: View {
    @Binding var ramMB: Int

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Settings")
                    .font(.title.bold())

                Card {
                    Text("Memory for the game")
                        .font(.footnote)
                        .foregroundColor(Theme.muted)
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
                    .tint(Theme.green)
                    Text("iOS limits how much memory an app can use, so keep this modest.")
                        .font(.caption)
                        .foregroundColor(Theme.muted)
                }
            }
            .padding(16)
        }
    }
}
