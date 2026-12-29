import SwiftUI

@main
struct LocalsifyApp: App {
    var body: some Scene {
        WindowGroup {
            PlayerView()
        }
    }
}

// Проверочный экран: настоящее стекло Apple на ярком фоне.
// Музыку подключим, когда приложение установится на телефон.
struct PlayerView: View {
    @State private var playing = false

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [.orange, .pink, .indigo],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            VStack(spacing: 24) {
                Text("Localsify")
                    .font(.largeTitle.bold())

                Spacer()

                Text(playing ? "Playing" : "Paused")
                    .padding(.horizontal, 24)
                    .padding(.vertical, 12)
                    .glassEffect()

                GlassEffectContainer(spacing: 20) {
                    HStack(spacing: 20) {
                        glassButton("backward.fill", label: "Previous", size: 60) {}
                        glassButton(playing ? "pause.fill" : "play.fill",
                                    label: playing ? "Pause" : "Play", size: 80) {
                            playing.toggle()
                        }
                        glassButton("forward.fill", label: "Next", size: 60) {}
                    }
                }
            }
            .foregroundStyle(.white)
            .padding(32)
        }
    }

    private func glassButton(
        _ icon: String,
        label: String,
        size: CGFloat,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.title)
                .frame(width: size, height: size)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: Circle())
        .accessibilityLabel(label)
    }
}
