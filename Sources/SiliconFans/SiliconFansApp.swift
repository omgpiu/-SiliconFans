import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    var model: FanModel?

    func applicationWillTerminate(_ notification: Notification) {
        model?.restoreAutomaticBeforeQuit()
    }
}

@main
struct SiliconFansApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var model = FanModel()

    var body: some Scene {
        Window("SiliconFans", id: "main") {
            ContentView(model: model)
                .onAppear { delegate.model = model }
        }
        .windowResizability(.contentSize)

        MenuBarExtra {
            VStack(spacing: 0) {
                ContentView(model: model)
                Divider()
                HStack {
                    Spacer()
                    Button("Quit SiliconFans") { NSApp.terminate(nil) }
                        .keyboardShortcut("q")
                }
                .padding(12)
            }
            .onAppear { delegate.model = model }
        } label: {
            MenuBarLabel(model: model)
        }
        .menuBarExtraStyle(.window)
    }
}

private struct MenuBarLabel: View {
    @ObservedObject var model: FanModel

    var body: some View {
        Image(systemName: model.isManual ? "fan.fill" : "fan")
        Text(model.temperatures.cpu.map { String(format: "%.0f°", $0) } ?? "")
    }
}
