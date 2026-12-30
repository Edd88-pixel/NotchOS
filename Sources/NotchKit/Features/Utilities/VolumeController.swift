import AudioToolbox
import CoreAudio
import Observation

/// System output volume through Core Audio, kept in sync with property
/// listeners (keyboard keys, Control Center, device changes) — no polling.
@Observable
final class VolumeController {
    private(set) var volume: Float = 0
    private(set) var isMuted = false
    /// False when the current output (e.g. some HDMI displays) exposes no volume.
    private(set) var isAdjustable = false

    private var device = AudioObjectID(kAudioObjectUnknown)
    private let queue = DispatchQueue.main

    func start() {
        var address = Self.address(kAudioHardwarePropertyDefaultOutputDevice, scope: kAudioObjectPropertyScopeGlobal)
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, queue) { [weak self] _, _ in
            MainActor.assumeIsolated { self?.attachToDefaultDevice() }
        }
        attachToDefaultDevice()
    }

    func setVolume(_ value: Float) {
        var newValue = min(max(value, 0), 1)
        var address = Self.address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume)
        guard AudioObjectHasProperty(device, &address) else { return }
        let status = AudioObjectSetPropertyData(device, &address, 0, nil, UInt32(MemoryLayout<Float32>.size), &newValue)
        if status == noErr {
            volume = newValue
            if isMuted && newValue > 0 { setMuted(false) }
        }
    }

    func setMuted(_ muted: Bool) {
        var value: UInt32 = muted ? 1 : 0
        var address = Self.address(kAudioDevicePropertyMute)
        guard AudioObjectHasProperty(device, &address) else { return }
        if AudioObjectSetPropertyData(device, &address, 0, nil, UInt32(MemoryLayout<UInt32>.size), &value) == noErr {
            isMuted = muted
        }
    }

    private func attachToDefaultDevice() {
        var id = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        var address = Self.address(kAudioHardwarePropertyDefaultOutputDevice, scope: kAudioObjectPropertyScopeGlobal)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &id) == noErr,
              id != device else { return }
        device = id
        for selector in [kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioDevicePropertyMute] {
            var property = Self.address(selector)
            AudioObjectAddPropertyListenerBlock(id, &property, queue) { [weak self] _, _ in
                MainActor.assumeIsolated {
                    guard let self, self.device == id else { return }
                    self.read()
                }
            }
        }
        read()
    }

    private func read() {
        var address = Self.address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume)
        isAdjustable = AudioObjectHasProperty(device, &address)
        var value = Float32(0)
        var size = UInt32(MemoryLayout<Float32>.size)
        if isAdjustable, AudioObjectGetPropertyData(device, &address, 0, nil, &size, &value) == noErr {
            volume = value
        }
        var muteAddress = Self.address(kAudioDevicePropertyMute)
        var muted: UInt32 = 0
        size = UInt32(MemoryLayout<UInt32>.size)
        if AudioObjectHasProperty(device, &muteAddress),
           AudioObjectGetPropertyData(device, &muteAddress, 0, nil, &size, &muted) == noErr {
            isMuted = muted != 0
        }
    }

    private static func address(
        _ selector: AudioObjectPropertySelector,
        scope: AudioObjectPropertyScope = kAudioDevicePropertyScopeOutput
    ) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }
}
