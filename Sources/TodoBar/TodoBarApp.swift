import AppKit
import SwiftUI

@main
struct TodoBarApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var model = AppModel()

    var body: some Scene {
        MenuBarExtra {
            SignalPopoverView(model: model)
        } label: {
            Image(systemName: "checklist")
        }
        .menuBarExtraStyle(.window)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        #if DEBUG
        if writeSnapshotIfRequested() { return }
        #endif
        // Belt and braces alongside LSUIElement: no Dock icon.
        NSApp.setActivationPolicy(.accessory)
    }

    #if DEBUG
    /// Developer helper: `TodoBar --snapshot <folder> <output.png>` renders
    /// the popover against a demo workspace for the README.
    private func writeSnapshotIfRequested() -> Bool {
        let arguments = CommandLine.arguments
        guard let flag = arguments.firstIndex(of: "--snapshot"),
              arguments.count > flag + 2
        else { return false }

        let folder = URL(fileURLWithPath: arguments[flag + 1])
        let output = URL(fileURLWithPath: arguments[flag + 2])

        NSApp.setActivationPolicy(.accessory)
        NSApp.appearance = NSAppearance(named: .darkAqua)

        let model = AppModel(snapshotWorkspace: folder)
        let startsInSettings = arguments.contains("--settings")

        // ImageRenderer cannot draw AppKit-backed controls (TextField, Menu,
        // Picker), so render a real hosting view in an offscreen window.
        let hosting = NSHostingView(
            rootView: SignalPopoverView(model: model, startsInSettings: startsInSettings)
        )
        hosting.frame = NSRect(x: 0, y: 0, width: 360, height: 520)

        let window = NSWindow(
            contentRect: hosting.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.appearance = NSAppearance(named: .darkAqua)
        window.contentView = hosting
        window.setFrameOrigin(NSPoint(x: 80, y: 80))
        window.orderFront(nil)

        RunLoop.main.run(until: Date().addingTimeInterval(0.4))
        hosting.layoutSubtreeIfNeeded()

        guard let representation = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds) else {
            print("snapshot: capture failed")
            window.close()
            NSApp.terminate(nil)
            return true
        }
        hosting.cacheDisplay(in: hosting.bounds, to: representation)

        guard let png = representation.representation(using: .png, properties: [:]) else {
            print("snapshot: PNG failed")
            window.close()
            NSApp.terminate(nil)
            return true
        }

        do {
            try FileManager.default.createDirectory(
                at: output.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try png.write(to: output)
            print("snapshot: \(output.path)")
        } catch {
            print("snapshot: \(error)")
        }
        window.close()
        NSApp.terminate(nil)
        return true
    }
    #endif
}
