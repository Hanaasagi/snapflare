import SwiftUI

struct ContentView: View {
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "camera.viewfinder")
                .font(.system(size: 48))
                .foregroundStyle(.secondary)

            Text("SnapFlare")
                .font(.title2)
                .fontWeight(.semibold)

            Text("Screenshot capture for macOS")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(minWidth: 280, minHeight: 160)
        .padding()
    }
}
