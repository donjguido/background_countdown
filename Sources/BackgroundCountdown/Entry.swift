import AppKit
import CountdownCore

@main
struct BackgroundCountdownMain {
    static func main() {
        MainActor.assumeIsolated {
            let args = CommandLine.arguments

            // Used by the automated build: draws every style to PNG files so they can be checked without a Mac screen.
            if let i = args.firstIndex(of: "--snapshot") {
                let dir = i + 1 < args.count ? args[i + 1] : "previews"
                exit(Snapshotter.run(outputDirectory: dir))
            }

            // Lets the automated build run the app against a throwaway settings file.
            var fileURL = ConfigFile.defaultURL
            if let i = args.firstIndex(of: "--settings"), i + 1 < args.count {
                fileURL = URL(fileURLWithPath: args[i + 1])
            }

            let app = NSApplication.shared
            let delegate = AppDelegate(fileURL: fileURL, showWelcome: !args.contains("--no-welcome"))
            app.delegate = delegate
            app.setActivationPolicy(.accessory)
            app.run()
            withExtendedLifetime(delegate) {}
        }
    }
}
