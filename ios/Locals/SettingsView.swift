import AuthenticationServices
import SwiftUI

struct SettingsView: View {
    @Environment(Player.self) private var player
    @Environment(Spotify.self) private var spotify
    @Environment(Downloads.self) private var downloads
    @Environment(\.webAuthenticationSession) private var browser
    @Environment(\.dismiss) private var dismiss

    @AppStorage("server") private var address = ""
    @State private var showCustomize = false
    @State private var isDeleting = false

    private var saved: [Song] { player.songs.filter(downloads.contains) }

    var body: some View {
        NavigationStack {
            Form {
                Section("Spotify") {
                    if let profile = spotify.profile {
                        HStack(spacing: 14) {
                            CoverImage(url: profile.images.first?.url)
                                .frame(width: 48, height: 48)
                                .clipShape(Circle())
                            Text(profile.displayName ?? "Connected")
                        }
                    } else {
                        Button("Connect Spotify") {
                            Task { await spotify.connect(with: browser) }
                        }
                    }
                    if let problem = spotify.problem {
                        Text(problem).font(.footnote).foregroundStyle(.red)
                    }
                }

                Section {
                    TextField("192.168.1.25:8080", text: $address)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button(player.isLoading ? "Connecting…" : "Connect") {
                        Task { await player.connect(to: address) }
                    }
                    .disabled(address.isEmpty || player.isLoading)
                } header: {
                    Text("Computer")
                } footer: {
                    if let problem = player.problem {
                        Text(problem).foregroundStyle(.red)
                    } else {
                        Text(player.isOnline ? "Connected · \(Song.summary(player.songs))" : "Not connected")
                    }
                }

                Section {
                    Button("Customize player", systemImage: "slider.horizontal.3") { showCustomize = true }
                }

                Section {
                    Text(saved.isEmpty ? "No downloaded songs" : Song.summary(saved))
                    if !saved.isEmpty {
                        Button("Remove all downloads", role: .destructive) { isDeleting = true }
                    }
                } header: {
                    Text("Downloads")
                } footer: {
                    if let problem = downloads.problem { Text(problem).foregroundStyle(.red) }
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .sheet(isPresented: $showCustomize) { CustomizeView() }
            .confirmationDialog("Remove all downloads?", isPresented: $isDeleting, titleVisibility: .visible) {
                Button("Remove", role: .destructive) { downloads.remove(saved) }
            } message: {
                Text("The songs stay on your computer.")
            }
        }
    }
}
