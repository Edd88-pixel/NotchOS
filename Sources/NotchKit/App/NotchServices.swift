import SwiftUI

/// Every long-lived service of the app, created once and injected into SwiftUI.
final class NotchServices {
    let settings: AppSettings
    let music: NowPlayingService
    let timer = QuickTimer()
    let battery = BatteryMonitor()
    let volume = VolumeController()
    let shelf = ShelfStore()
    let capture = CaptureService()
    let captures: CaptureLibrary
    let bluetooth = BluetoothMonitor()

    init(settings: AppSettings = AppSettings(), resources: Bundle = .main,
         captureFolder: URL = CaptureLibrary.defaultFolder) {
        self.settings = settings
        captures = CaptureLibrary(folder: captureFolder)
        music = NowPlayingService(resources: resources)
    }

    func start() {
        music.start()
        battery.start()
        volume.start()
        bluetooth.start()
    }

    func inject<Content: View>(_ content: Content, state: NotchState, actions: NotchActions) -> some View {
        content
            .environment(state)
            .environment(actions)
            .environment(settings)
            .environment(music)
            .environment(timer)
            .environment(battery)
            .environment(volume)
            .environment(shelf)
            .environment(capture)
            .environment(captures)
    }
}
