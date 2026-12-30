import SwiftUI

struct WelcomeView: View {
    @AppStorage("welcomed") private var welcomed = false
    @State private var appeared = false

    var body: some View {
        ZStack {
            LinearGradient (
                colors: [.green, .blue, .red],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            VStack(spacing: 16) {
                Spacer()
                Image(systemName: "music.note").font(.system(size: 72))
                Text("Locals").font(.largeTitle.bold())
                Text("Welcome.")
                Spacer()

                Button {
                   withAnimation { welcomed = true }
                } label:
                {
                    Text("Let's go!").frame(maxWidth: .infinity)
                }
                .buttonStyle(.glassProminent)
            }
            .padding(28)
            .opacity(appeared ? 1 : 0)
        }
        .onAppear {
            withAnimation(.easeOut(duration: 0.8)) {appeared = true}
        }
    }
}