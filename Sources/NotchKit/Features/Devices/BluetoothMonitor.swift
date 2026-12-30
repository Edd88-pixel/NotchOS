import Foundation
import IOBluetooth

/// A Bluetooth device as shown on the notch.
nonisolated struct BluetoothDeviceInfo: Equatable, Sendable {
    let name: String
    let symbol: String

    /// SF Symbol from the device name (Apple accessories) or its Bluetooth class.
    static func symbol(name: String, major: UInt32, minor: UInt32) -> String {
        let lowered = name.lowercased()
        if lowered.contains("airpods max") { return "airpodsmax" }
        if lowered.contains("airpods pro") { return "airpodspro" }
        if lowered.contains("airpods") { return "airpods" }
        if lowered.contains("beats") { return "beats.headphones" }
        if lowered.contains("magic mouse") { return "magicmouse" }
        if lowered.contains("magic keyboard") { return "keyboard" }
        switch major {
        case 0x02: return "iphone"                                   // Phone
        case 0x04: return "headphones"                               // Audio/Video
        case 0x05:                                                   // Peripheral
            switch minor & 0x30 {
            case 0x10: return "keyboard"
            case 0x20: return "computermouse"
            default: return minor & 0x0F == 0x02 ? "gamecontroller" : "keyboard"
            }
        default: return "antenna.radiowaves.left.and.right"
        }
    }
}

/// Bluetooth connections and disconnections, from IOBluetooth notifications
/// only: nothing runs until a device connects.
final class BluetoothMonitor: NSObject {
    var onConnect: ((BluetoothDeviceInfo) -> Void)?
    var onDisconnect: ((BluetoothDeviceInfo) -> Void)?

    private var connectNotification: IOBluetoothUserNotification?
    /// Devices already connected when NotchOS starts: their first notification
    /// is not news, so it is not shown.
    private var connectedAtLaunch: Set<String> = []

    func start() {
        let paired = IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice] ?? []
        connectedAtLaunch = Set(paired.filter { $0.isConnected() }.compactMap(\.addressString))
        connectNotification = IOBluetoothDevice.register(
            forConnectNotifications: self, selector: #selector(deviceConnected(_:device:))
        )
    }

    // IOBluetooth delivers these on its own queue (coordinatorQueue on macOS 27),
    // not the main thread: read the device there, then hop to the main actor.

    @objc nonisolated private func deviceConnected(_ notification: IOBluetoothUserNotification, device: IOBluetoothDevice) {
        device.register(forDisconnectNotification: self, selector: #selector(deviceDisconnected(_:device:)))
        let address = device.addressString
        let info = Self.info(for: device)
        Task { @MainActor [weak self] in self?.connected(info, address: address) }
    }

    @objc nonisolated private func deviceDisconnected(_ notification: IOBluetoothUserNotification, device: IOBluetoothDevice) {
        notification.unregister()
        let info = Self.info(for: device)
        Task { @MainActor [weak self] in self?.onDisconnect?(info) }
    }

    private func connected(_ info: BluetoothDeviceInfo, address: String?) {
        if let address, connectedAtLaunch.remove(address) != nil { return }
        onConnect?(info)
    }

    nonisolated private static func info(for device: IOBluetoothDevice) -> BluetoothDeviceInfo {
        let name = device.name ?? "Appareil Bluetooth"
        return BluetoothDeviceInfo(
            name: name,
            symbol: BluetoothDeviceInfo.symbol(name: name, major: device.deviceClassMajor, minor: device.deviceClassMinor)
        )
    }
}
