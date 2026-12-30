import Foundation
import IOKit.ps
import Observation

/// Battery state from IOKit power sources, updated by system notification only.
@Observable
final class BatteryMonitor {
    private(set) var hasBattery = false
    private(set) var level = 0
    private(set) var isCharging = false
    private(set) var isPluggedIn = false
    private(set) var isLowPowerMode = ProcessInfo.processInfo.isLowPowerModeEnabled

    /// Fired when the charger is connected or when the level crosses a low threshold.
    var onEvent: ((TransientActivity) -> Void)?

    private var runLoopSource: CFRunLoopSource?
    private var powerObserver: NSObjectProtocol?

    func start() {
        refresh(notify: false)
        let context = Unmanaged.passUnretained(self).toOpaque()
        if let source = IOPSNotificationCreateRunLoopSource({ context in
            guard let context else { return }
            let monitor = Unmanaged<BatteryMonitor>.fromOpaque(context).takeUnretainedValue()
            MainActor.assumeIsolated { monitor.refresh(notify: true) }
        }, context)?.takeRetainedValue() {
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .defaultMode)
            runLoopSource = source
        }
        powerObserver = NotificationCenter.default.addObserver(
            forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.isLowPowerMode = ProcessInfo.processInfo.isLowPowerModeEnabled }
        }
    }

    private func refresh(notify: Bool) {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef],
              let battery = list.lazy
                .compactMap({ IOPSGetPowerSourceDescription(info, $0)?.takeUnretainedValue() as? [String: Any] })
                .first(where: { $0[kIOPSTypeKey] as? String == kIOPSInternalBatteryType })
        else {
            hasBattery = false
            return
        }

        let current = battery[kIOPSCurrentCapacityKey] as? Int ?? 0
        let maximum = max(battery[kIOPSMaxCapacityKey] as? Int ?? 100, 1)
        let newLevel = Int((Double(current) / Double(maximum) * 100).rounded())
        let pluggedIn = battery[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue
        let charging = battery[kIOPSIsChargingKey] as? Bool ?? false

        if notify {
            if pluggedIn && !isPluggedIn {
                onEvent?(.charging(level: newLevel))
            } else if !pluggedIn, newLevel < level, [20, 10, 5].contains(where: { newLevel <= $0 && level > $0 }) {
                onEvent?(.lowBattery(level: newLevel))
            }
        }
        hasBattery = true
        level = newLevel
        isPluggedIn = pluggedIn
        isCharging = charging
    }
}
