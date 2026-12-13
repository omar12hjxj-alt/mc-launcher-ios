import SwiftUI

struct ContentView: View {
    @State private var log = "Ready.\n"

    var body: some View {
        NavigationView {
            VStack(spacing: 16) {
                Text("MCLauncher")
                    .font(.largeTitle.bold())
                Text("Step 1: prove the build pipeline works")
                    .foregroundColor(.secondary)

                Button("Run test") {
                    log += "Device: \(UIDevice.current.model), iOS \(UIDevice.current.systemVersion)\n"
                    log += "Documents: \(documentsPath())\n"
                }
                .buttonStyle(.borderedProminent)

                ScrollView {
                    Text(log)
                        .font(.system(.footnote, design: .monospaced))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding()
                .background(Color(.secondarySystemBackground))
                .cornerRadius(8)
            }
            .padding()
            .navigationBarHidden(true)
        }
    }

    private func documentsPath() -> String {
        FileManager.default
            .urls(for: .documentDirectory, in: .userDomainMask)
            .first?.path ?? "?"
    }
}
