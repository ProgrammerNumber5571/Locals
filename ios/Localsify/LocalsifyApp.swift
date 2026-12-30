import SwiftUI

@main
struct LocalsifyApp: App {
    @State private var player = Player()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(player)
                .preferredColorScheme(.dark)
                .tint(.orange)
        }
    }
}

// Пока сервер не ответил, показываем экран подключения, потом список песен
struct RootView: View {
    @Environment(Player.self) private var player
    @AppStorage("server") private var address = ""

    var body: some View {
        Group {
            if player.songs.isEmpty {
                ConnectView(address: $address)
            } else {
                LibraryView(address: address)
            }
        }
        .task {
            if !address.isEmpty { await player.connect(to: address) }
        }
    }
}

struct ConnectView: View {
    @Environment(Player.self) private var player
    @Binding var address: String

    var body: some View {
        VStack(spacing: 20) {
            Text("Localsify")
                .font(.largeTitle.bold())
            Text("Start the server on your computer and enter the address it shows.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)

            TextField("192.168.1.25:8080", text: $address)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .padding()
                .glassEffect()
                .onSubmit(connect)

            Button(action: connect) {
                Text(player.isLoading ? "Connecting…" : "Connect")
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.glassProminent)
            .disabled(address.isEmpty || player.isLoading)

            if let problem = player.problem {
                Text(problem)
                    .font(.callout)
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(28)
    }

    private func connect() {
        Task { await player.connect(to: address) }
    }
}
