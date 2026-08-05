import SwiftUI

struct ContentView: View {
    var body: some View {
        VStack(spacing: 12) {
            Text("Systemwide AI Keyboard")
                .font(.title2)
                .fontWeight(.semibold)
            Text("Enable the keyboard in Settings to use it in eligible writing apps.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
            Text("Swipe left or right across Space to switch between English and Hebrew.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
        }
        .padding()
    }
}
