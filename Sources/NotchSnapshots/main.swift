// Renders each state of the notch with the real services to PNG files, over a
// light menu bar with the hardware notch drawn in, for design review.
// Usage: swift run NotchSnapshots <output-folder> <path/to/NotchOS.app>
import AppKit
import SwiftUI
@testable import NotchKit

let arguments = CommandLine.arguments
guard arguments.count == 3, let appBundle = Bundle(path: arguments[2]) else {
    print("usage: NotchSnapshots <output-folder> <NotchOS.app>")
    exit(2)
}
let output = URL(fileURLWithPath: arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)

let application = NSApplication.shared
application.setActivationPolicy(.accessory)

let defaults = UserDefaults(suiteName: "NotchSnapshots")!
defaults.removePersistentDomain(forName: "NotchSnapshots")
// Sample captures in a scratch library: the real one in Application Support is never touched.
let captureFolder = FileManager.default.temporaryDirectory.appendingPathComponent("NotchSnapshots-captures-\(UUID().uuidString)")
try FileManager.default.createDirectory(at: captureFolder, withIntermediateDirectories: true)
for (index, name) in ["14-settings-light.png", "03-music-playing.png", "09-utilities.png"].enumerated() {
    let source = output.appendingPathComponent(name)
    if FileManager.default.fileExists(atPath: source.path) {
        try? FileManager.default.copyItem(at: source, to: captureFolder.appendingPathComponent("Capture \(index).png"))
    }
}
let services = NotchServices(settings: AppSettings(defaults: defaults), resources: appBundle, captureFolder: captureFolder)
let screen = NSScreen.screens.first { $0.safeAreaInsets.top > 0 } ?? NSScreen.main!
let state = NotchState(geometry: NotchGeometry(screen: screen), settings: services.settings,
                       music: services.music, timer: services.timer)
let frame = state.geometry.windowFrame
let window = NotchWindow(frame: frame.offsetBy(dx: 0, dy: -600))
let hover = HoverCoordinator(state: state, settings: services.settings, window: window)
let actions = NotchActions(hover: hover, state: state, capture: services.capture, library: services.captures,
                           timer: services.timer,
                           settings: services.settings) {}

/// Light menu bar and the hardware notch behind the surface, as on the real screen.
struct Backdrop<Content: View>: View {
    let geometry: NotchGeometry
    let content: Content

    var body: some View {
        ZStack(alignment: .top) {
            LinearGradient(colors: [Color(white: 0.86), Color(white: 0.74)], startPoint: .top, endPoint: .bottom)
            Rectangle().fill(Color(white: 0.95)).frame(height: geometry.notchSize.height)
            UnevenRoundedRectangle(bottomLeadingRadius: 10, bottomTrailingRadius: 10)
                .fill(.black)
                .frame(width: geometry.notchSize.width, height: geometry.notchSize.height)
            content
        }
    }
}

let root = services.inject(Backdrop(geometry: state.geometry, content: NotchRootView()), state: state, actions: actions)
let hosting = NotchHostingView(rootView: root)
hosting.frame = CGRect(origin: .zero, size: frame.size)
window.contentView = hosting
window.orderFrontRegardless()
// Bluetooth stays off: this tool has no usage description, macOS would stop it.
services.music.start()
services.battery.start()
services.volume.start()

func snapshot(_ name: String) {
    hosting.layoutSubtreeIfNeeded()
    guard let rep = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds) else { return }
    hosting.cacheDisplay(in: hosting.bounds, to: rep)
    try? rep.representation(using: .png, properties: [:])?.write(to: output.appendingPathComponent("\(name).png"))
    print("wrote \(name).png")
}

func step(_ name: String, _ change: @escaping () -> Void) async {
    var transaction = Transaction()
    transaction.disablesAnimations = true
    withTransaction(transaction, change)
    try? await Task.sleep(for: .milliseconds(900))
    snapshot(name)
}

let sampleFiles = ["Package.swift", "build/AppIcon.iconset/icon_512x512.png", "Support/Info.plist"]
    .map { URL(fileURLWithPath: arguments[2]).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent($0) }

func snapshotSettings(_ name: String, appearance: NSAppearance.Name) async {
    let view = SettingsView().environment(services.settings).environment(services.capture)
    let host = NSHostingView(rootView: view)
    let settingsWindow = NSWindow(contentRect: CGRect(x: -3000, y: 0, width: 460, height: 700),
                                  styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false)
    settingsWindow.titlebarAppearsTransparent = true
    settingsWindow.appearance = NSAppearance(named: appearance)
    settingsWindow.contentView = host
    settingsWindow.setContentSize(host.fittingSize)
    settingsWindow.orderFrontRegardless()
    try? await Task.sleep(for: .milliseconds(600))
    guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return }
    host.cacheDisplay(in: host.bounds, to: rep)
    try? rep.representation(using: .png, properties: [:])?.write(to: output.appendingPathComponent("\(name).png"))
    settingsWindow.orderOut(nil)
    print("wrote \(name).png")
}

Task {
    try? await Task.sleep(for: .seconds(1.5))
    await step("01-closed") { state.close() }
    if let track = services.music.track {
        let playing = #"{"title":"\#(track.title)","artist":"\#(track.artist)","duration":\#(track.duration),"elapsed":\#(track.elapsed),"rate":1,"playing":true,"timestamp":\#(Date.now.timeIntervalSince1970),"bundle":"\#(track.sourceBundleID ?? "")"}"#
        services.music.history.record(bundleID: "com.brave.Browser", title: "Vidéo")
        services.music.history.record(bundleID: track.sourceBundleID, title: track.title)
        await step("02-compact-music") { NowPlayingUpdate(line: playing).map(services.music.apply) }
        await step("03-music-playing") { state.open(page: .music) }
    }
    await step("05-shelf-empty") { state.page = .shelf }
    await step("06-shelf-items") {
        _ = services.shelf.add(sampleFiles.compactMap { NSItemProvider(contentsOf: $0) })
    }
    await step("07-video") { state.open(page: .video, pinned: true) }
    await step("08-capture") { state.page = .capture }
    await step("09-utilities") { state.page = .utilities }
    await step("10-utilities-timer") { services.timer.start(25 * 60) }
    await step("12-compact-timer") { state.close() }
    await step("13-compact-charging") {
        services.timer.stop()
        state.show(.charging(level: 82), for: .seconds(30))
    }
    await step("16-bluetooth-banner") {
        state.show(.device(BluetoothDeviceInfo(name: "AirPods Pro de Eddy", symbol: "airpodspro"), connected: true),
                   for: .seconds(30))
    }
    await step("18-timer-finished") { state.show(.timerFinished, for: .seconds(30)) }
    await step("20-compact-copied") { state.show(.captureCopied, for: .seconds(30)) }
    await step("21-compact-saved") { state.show(.captureSaved, for: .seconds(30)) }
    if let sample = services.captures.selected {
        let model = AnnotationModel(image: sample.image, sourceURL: sample.url)
        for (x, y) in stride(from: 0.0, through: 6.3, by: 0.3).map({ (0.5 + 0.18 * cos($0), 0.42 + 0.16 * sin($0)) }) {
            model.draw(to: CGPoint(x: x, y: y), displayWidth: 700)
        }
        model.endStroke()
        let editor = NSHostingView(rootView: AnnotationEditor(model: model, onCopy: {}, onSave: {}, onClose: {}))
        let editorWindow = NSWindow(contentRect: CGRect(x: -3000, y: 0, width: 760, height: 640),
                                    styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false)
        editorWindow.titlebarAppearsTransparent = true
        editorWindow.appearance = NSAppearance(named: .darkAqua)
        editorWindow.contentView = editor
        editorWindow.orderFrontRegardless()
        try? await Task.sleep(for: .milliseconds(600))
        if let rep = editor.bitmapImageRepForCachingDisplay(in: editor.bounds) {
            editor.cacheDisplay(in: editor.bounds, to: rep)
            try? rep.representation(using: .png, properties: [:])?.write(to: output.appendingPathComponent("19-annotation-editor.png"))
            print("wrote 19-annotation-editor.png")
        }
        editorWindow.orderOut(nil)
    }
    await snapshotSettings("14-settings-light", appearance: .aqua)
    await snapshotSettings("15-settings-dark", appearance: .darkAqua)
    services.music.stop()
    exit(0)
}
application.run()
