import AppKit

@main
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var controller: AnyObject?

    static func main() {
        if CommandLine.arguments.contains("--dump-audio") {
            for app in ProcessCatalog.snapshot() {
                let state = app.isPlaying ? "PLAY" : "idle"
                print("\(state)\t\(app.name)\t\(app.id)\tobjects=\(app.processObjectIDs)")
            }
            return
        }
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.run()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard #available(macOS 14.2, *) else {
            let alert = NSAlert()
            alert.messageText = "NotchPanel needs macOS 14.4 or later"
            alert.informativeText = "Per-app volume uses an audio API that is not on this version of macOS."
            alert.runModal()
            NSApp.terminate(nil)
            return
        }

        NSApp.setActivationPolicy(.accessory)
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "Quit NotchPanel", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let appItem = NSMenuItem()
        appItem.submenu = appMenu
        let main = NSMenu()
        main.addItem(appItem)
        NSApp.mainMenu = main

        if let url = Bundle.main.url(forResource: "ShareSecret", withExtension: "txt"),
           let secret = try? String(contentsOf: url, encoding: .utf8) {
            CloudShare.setEmbeddedSecret(secret.trimmingCharacters(in: .whitespacesAndNewlines))
        }

        let controller = AppController()
        controller.start()
        self.controller = controller
    }

    func applicationWillTerminate(_ notification: Notification) {
        if #available(macOS 14.2, *) {
            (controller as? AppController)?.stop()
        }
    }
}
