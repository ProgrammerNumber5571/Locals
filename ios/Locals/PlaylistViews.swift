import PhotosUI
import SwiftUI

// Готовые обложки
struct PlaylistCover: View {
    @Environment(Playlists.self) private var playlists
    let playlist: Playlist

    static let styles: [[Color]] = [
        [.orange, .red], [.pink, .purple], [.indigo, .blue], [.teal, .green],
        [.yellow, .orange, .brown], [.purple, .black], [.gray, .black],
    ]

    var body: some View {
        if let photo = playlists.photo(playlist) {
            Color.clear
                .aspectRatio(1, contentMode: .fit)
                .overlay { Image(uiImage: photo).resizable().scaledToFill() }
                .clipShape(RoundedRectangle(cornerRadius: 12))
        } else {
            Self.ready(playlist.style, title: playlist.title)
        }
    }

    static func ready(_ style: Int, title: String) -> some View {
        LinearGradient(colors: styles[style % styles.count], startPoint: .topLeading, endPoint: .bottomTrailing)
            .aspectRatio(1, contentMode: .fit)
            .overlay(alignment: .topLeading) {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(.white)
                    .lineLimit(3)
                    .minimumScaleFactor(0.5)
                    .padding(10)
            }
            .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

struct PlaylistCard: View {
    let playlist: Playlist

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            PlaylistCover(playlist: playlist)
            Text(playlist.title).font(.headline)
            Text(playlist.files.count == 1 ? "1 song" : "\(playlist.files.count) songs")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .lineLimit(1)
    }
}

struct PlaylistsView: View {
    @Environment(Playlists.self) private var playlists
    @State private var isCreating = false

    var body: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 16), GridItem(.flexible())], spacing: 20) {
                ForEach(playlists.all) { playlist in
                    NavigationLink { PlaylistView(id: playlist.id) } label: {
                        PlaylistCard(playlist: playlist)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(16)
        }
        .overlay {
            if playlists.all.isEmpty {
                ContentUnavailableView("No playlists yet", systemImage: "music.note.list",
                                       description: Text("Tap + to make the first one."))
            }
        }
        .navigationTitle("Playlists")
        .toolbar {
            Button("New playlist", systemImage: "plus") { isCreating = true }
        }
        .sheet(isPresented: $isCreating) { PlaylistEditor() }
    }
}

struct PlaylistView: View {
    @Environment(Player.self) private var player
    @Environment(Playlists.self) private var playlists
    @Environment(\.dismiss) private var dismiss
    let id: UUID

    @State private var isEditing = false
    @State private var isDeleting = false

    var body: some View {
        if let playlist = playlists.all.first(where: { $0.id == id }) {
            page(playlist)
        }
    }

    private func page(_ playlist: Playlist) -> some View {
        let songs = playlist.files.compactMap { file in player.songs.first { $0.file == file } }

        return List {
            VStack(spacing: 8) {
                PlaylistCover(playlist: playlist).frame(width: 220, height: 220).shadow(radius: 20)
                Text(playlist.title).font(.title.bold()).multilineTextAlignment(.center)
                Text(Song.summary(songs)).font(.subheadline).foregroundStyle(.secondary)
                PlayButtons(songs: songs)
            }
            .frame(maxWidth: .infinity)
            .listRowSeparator(.hidden)

            ForEach(songs) { song in
                SongRow(song: song, list: songs, showsCover: true) {
                    playlists.toggle(song, in: playlist)
                }
            }
            .onDelete { rows in
                for song in rows.map({ songs[$0] }) { playlists.toggle(song, in: playlist) }
            }
            .onMove { from, to in
                // Песни, которых сейчас нет на сервере, остаются в конце списка
                var order = songs.map { $0.file }
                order.move(fromOffsets: from, toOffset: to)
                var changed = playlist
                changed.files = order + playlist.files.filter { !order.contains($0) }
                playlists.save(changed)
            }
        }
        .listStyle(.plain)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !songs.isEmpty {
                ToolbarItem(placement: .topBarTrailing) { DownloadButton(songs: songs) }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu("Playlist", systemImage: "ellipsis") {
                    Button("Edit playlist", systemImage: "pencil") { isEditing = true }
                    Button("Delete playlist", systemImage: "trash", role: .destructive) { isDeleting = true }
                }
            }
        }
        .sheet(isPresented: $isEditing) { PlaylistEditor(playlist: playlist) }
        .confirmationDialog("Delete this playlist?", isPresented: $isDeleting, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                dismiss()
                playlists.delete(playlist)
            }
        } message: {
            Text("The songs stay in your library.")
        }
    }
}

// Новый плейлист или правка старого
struct PlaylistEditor: View {
    @Environment(Playlists.self) private var playlists
    @Environment(\.dismiss) private var dismiss

    private let isNew: Bool
    @State private var draft: Playlist
    @State private var style: Int?
    @State private var picked: PhotosPickerItem?
    @State private var photo: UIImage?

    init(playlist: Playlist? = nil, song: Song? = nil) {
        isNew = playlist == nil
        let draft = playlist ?? Playlist(title: "", files: song.map { [$0.file] } ?? [])
        _draft = State(initialValue: draft)
        _style = State(initialValue: draft.style)
    }

    private var title: String { draft.title.trimmingCharacters(in: .whitespaces) }

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                if let photo = photo ?? playlists.photo(draft) {
                    Image(uiImage: photo)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 220, height: 220)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                } else {
                    covers
                }

                HStack {
                    PhotosPicker(selection: $picked, matching: .images) {
                        Label("Use a photo", systemImage: "camera")
                    }
                    if photo != nil || draft.hasPhoto {
                        Button("Remove photo", role: .destructive) {
                            photo = nil
                            picked = nil
                            draft.hasPhoto = false
                        }
                    }
                }
                .buttonStyle(.glass)

                TextField("Title", text: $draft.title)
                    .font(.title3)
                    .multilineTextAlignment(.center)
                    .submitLabel(.done)
                    .padding(.horizontal, 32)
                Divider().padding(.horizontal, 32)
                Spacer()
            }
            .padding(.top, 16)
            .navigationTitle(isNew ? "New Playlist" : "Edit Playlist")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", systemImage: "xmark") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", systemImage: "checkmark", action: save).disabled(title.isEmpty)
                }
            }
            .onChange(of: picked) {
                guard let picked else { return }
                Task {
                    if let data = try? await picked.loadTransferable(type: Data.self) {
                        photo = UIImage(data: data)?.square()
                    }
                }
            }
        }
    }

    private var covers: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 16) {
                ForEach(PlaylistCover.styles.indices, id: \.self) { i in
                    PlaylistCover.ready(i, title: title.isEmpty ? "Title" : title)
                        .frame(width: 220, height: 220)
                        .scrollTransition { view, phase in
                            view.scaleEffect(phase.isIdentity ? 1 : 0.9).opacity(phase.isIdentity ? 1 : 0.6)
                        }
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.viewAligned)
        .scrollPosition(id: $style, anchor: .center)
        .contentMargins(.horizontal, 80, for: .scrollContent)
        .scrollIndicators(.hidden)
        .frame(height: 220)
    }

    private func save() {
        draft.title = title
        draft.style = style ?? 0
        playlists.save(draft, photo: photo)
        dismiss()
    }
}

// Окно выбора: в какие плейлисты добавить песню
struct AddToPlaylistView: View {
    @Environment(Playlists.self) private var playlists
    @Environment(\.dismiss) private var dismiss
    let song: Song
    @State private var isCreating = false

    var body: some View {
        NavigationStack {
            List {
                Button("New playlist", systemImage: "plus") { isCreating = true }

                ForEach(playlists.all) { playlist in
                    let isInside = playlist.files.contains(song.file)
                    Button {
                        withAnimation { playlists.toggle(song, in: playlist) }
                    } label: {
                        HStack(spacing: 14) {
                            PlaylistCover(playlist: playlist).frame(width: 48, height: 48)
                            Text(playlist.title)
                            Spacer()
                            Image(systemName: isInside ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(isInside ? Color.orange : Color.secondary)
                                .contentTransition(.symbolEffect(.replace))
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isInside ? .isSelected : [])
                }
            }
            .navigationTitle("Add to playlist")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .sheet(isPresented: $isCreating) { PlaylistEditor(song: song) }
        }
        .presentationDetents([.medium, .large])
    }
}
