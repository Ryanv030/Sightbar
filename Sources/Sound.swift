import AudioToolbox
import Foundation

struct Sound {
    private static let volumeKey = kAudioHardwareServiceDeviceProperty_VirtualMainVolume
    let device: AudioDeviceID
    let level: Float?
    let muted: Bool?
    let name: String
    let canAdjust: Bool
    let canMute: Bool

    private static func address(_ key: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector:key,mScope:kAudioObjectPropertyScopeOutput,mElement:0)
    }

    static func read() -> Sound {
        var device: AudioDeviceID = 0
        var size: UInt32 = 4
        var key = AudioObjectPropertyAddress(mSelector:kAudioHardwarePropertyDefaultOutputDevice,mScope:kAudioObjectPropertyScopeGlobal,mElement:0)
        AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject),&key,0,nil,&size,&device)
        func value(_ selector: AudioObjectPropertySelector) -> UInt32? {
            var address = address(selector)
            var bits: UInt32 = 0
            guard device != 0, AudioObjectGetPropertyData(device,&address,0,nil,&size,&bits) == noErr else { return nil }
            return bits
        }
        func writable(_ selector: AudioObjectPropertySelector) -> Bool {
            var address = address(selector)
            var writable: DarwinBoolean = false
            return device != 0 && AudioObjectIsPropertySettable(device,&address,&writable) == noErr && writable.boolValue
        }
        key.mSelector = kAudioObjectPropertyName
        var label: Unmanaged<CFString>?
        var length = UInt32(MemoryLayout.size(ofValue:label))
        if device != 0 { AudioObjectGetPropertyData(device,&key,0,nil,&length,&label) }
        let level = value(volumeKey).map(Float.init(bitPattern:)).flatMap { (0...1).contains($0) ? $0 : nil }
        let mute = value(kAudioDevicePropertyMute).map { $0 != 0 }
        return Sound(device:device,level:level,muted:mute,name:label?.takeRetainedValue() as String? ?? "Audio output",
                     canAdjust:level != nil && writable(volumeKey),canMute:mute != nil && writable(kAudioDevicePropertyMute))
    }

    private func write(_ selector: AudioObjectPropertySelector, _ bits: UInt32) -> Bool {
        var key = Self.address(selector)
        var value = bits
        return AudioObjectSetPropertyData(device,&key,0,nil,4,&value) == noErr
    }

    func setVolume(_ value: Float) -> Bool {
        canAdjust && (0...1).contains(value) && write(Self.volumeKey,value.bitPattern)
    }
    func toggleMute() -> Bool {
        canMute && write(kAudioDevicePropertyMute,muted == true ? 0 : 1)
    }
}
