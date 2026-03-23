import SwiftUI

struct ContentView: View {
    var body: some View {
        TabView {
            CameraTabView()
                .tabItem { Label("拍照", systemImage: "camera.fill") }
            HistoryView()
                .tabItem { Label("记录", systemImage: "clock.fill") }
        }
    }
}
