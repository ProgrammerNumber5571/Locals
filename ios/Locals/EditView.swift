import PhotosUI
import SwiftUI

struct EditView: View {
    @Environment(Player.self) private var player
    @Environment(\.dismiss) private var dismiss

    let song: Song

    @State private var title: String
    @State private var artist: String
    @State private var album: String
    @State private var picked: PhotosPickerItem?
    @State private var newCover: UIImage?
    @State private var isSaving = false
    @State private var problem: String?

    init(song: Song) {
        self.song = song
        _title = State(initialValue: song.title)
        _artist = State(initialValue: song.artist)
        _album = State(initialValue: song.album)
    }

    private var isFilled: Bool {
        [title, artist, album].allSatisfy {
            !$0.trimmingCharacters(in: .whitespaces).isEmpty
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    PhotosPicker(selection: $picked, matching: .images) {
                        HStack(spacing: 16) {
                            preview
                                .frame(width: 88, height: 88)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                            Text("Change cover")
                        }
                    }
                }

                Section("Song") {
                    TextField("Title", text: $title)
                    TextField("Artist", text: $artist)
                }

                Section {
                    TextField("Album", text: $album)
                } header: {
                    Text("Album")
                } footer: {
                    Text("Album name and cover change for the whole album.")
                }

                if let problem {
                    Text(problem).foregroundStyle(.red)
                }
            }
            .disabled(isSaving)
            .navigationTitle("Edit song")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if isSaving {
                        ProgressView()
                    } else {
                        Button("Save", action: save).disabled(!isFilled)
                    }
                }
            }
            .onChange(of: picked) {
                Task { await loadPicked() }
            }
        }
        .interactiveDismissDisabled(isSaving)
    }

    @ViewBuilder
    private var preview: some View {
        if let newCover {
            Image(uiImage: newCover).resizable().scaledToFill()
        } else {
            CoverImage(url: player.coverURL(song.file))
        }
    }

    private func loadPicked() async {
        guard let picked else { return }
        if let data = try? await picked.loadTransferable(type: Data.self),
           let image = UIImage(data: data) {
            newCover = square(image)
            problem = nil
        } else {
            problem = "Can't open this image."
        }
    }

    // Вырезаем квадрат из середины и уменьшаем до 1000x1000
    private func square(_ image: UIImage) -> UIImage {
        let side = min(image.size.width, image.size.height)
        let result = min(side, 1000)
        let scale = result / side
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1

        let size = CGSize(width: result, height: result)
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(
                x: (result - image.size.width * scale) / 2,
                y: (result - image.size.height * scale) / 2,
                width: image.size.width * scale,
                height: image.size.height * scale
            ))
        }
    }

    private func save() {
        isSaving = true
        problem = nil
        Task {
            do {
                try await player.save(
                    song,
                    title: title,
                    artist: artist,
                    album: album,
                    cover: newCover?.jpegData(compressionQuality: 0.9)
                )
                dismiss()
            } catch {
                problem = "Not saved: \(error.localizedDescription)"
                isSaving = false
            }
        }
    }
}
