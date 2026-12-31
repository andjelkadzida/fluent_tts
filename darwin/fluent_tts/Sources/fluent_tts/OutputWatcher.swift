#if os(macOS)
import CoreAudio
import Foundation

/// Tells when headphones, or whatever else the Mac was playing through, are
/// unplugged or disconnected. macOS has no audio session to report it, so this
/// follows the default output device. Choosing another output by hand while
/// the old one stays connected is not reported.
///
/// Confined to the main thread. Made once and never torn down.
final class OutputWatcher {
  private struct Output {
    let device: AudioObjectID
    /// Some Macs keep one device for the speakers and the headphone jack, and
    /// only say through its data source which of the two is in use.
    let headphones: Bool
  }

  private static let system = AudioObjectID(kAudioObjectSystemObject)

  private let onUnplugged: () -> Void
  private var output: Output?
  /// The default output before this one, and when it stopped being that: it
  /// may be reported as gone only a moment after it was replaced.
  private var replaced: (device: AudioObjectID, at: Date)?
  /// Devices whose data source is being listened to.
  private var listened: Set<AudioObjectID> = []

  init(onUnplugged: @escaping () -> Void) {
    self.onUnplugged = onUnplugged
    listen(Self.system, kAudioHardwarePropertyDefaultOutputDevice)
    listen(Self.system, kAudioHardwarePropertyDevices)
    output = Self.currentOutput()
    listenToDataSource()
  }

  private func outputChanged() {
    guard let devices = Self.devices() else { return }
    let before = output
    let now = Self.currentOutput()
    output = now
    listened.formIntersection(devices)
    listenToDataSource()

    if let before = before, before.device != now?.device {
      replaced = (before.device, Date())
    }
    if let old = replaced, !devices.contains(old.device), Date().timeIntervalSince(old.at) < 2 {
      replaced = nil
      onUnplugged()
    } else if let before = before, let now = now, before.device == now.device,
      before.headphones, !now.headphones
    {
      onUnplugged()
    }
  }

  private func listenToDataSource() {
    guard let device = output?.device, listened.insert(device).inserted else { return }
    listen(device, kAudioDevicePropertyDataSource, scope: kAudioObjectPropertyScopeOutput)
  }

  private func listen(
    _ object: AudioObjectID, _ selector: AudioObjectPropertySelector,
    scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
  ) {
    var address = Self.property(selector, scope)
    AudioObjectAddPropertyListenerBlock(object, &address, DispatchQueue.main) { [weak self] _, _ in
      self?.outputChanged()
    }
  }

  private static func property(
    _ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope
  ) -> AudioObjectPropertyAddress {
    // Element 0 is the main one; its named constant needs macOS 12.
    AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: 0)
  }

  private static func currentOutput() -> Output? {
    guard let device = number(system, kAudioHardwarePropertyDefaultOutputDevice),
      device != AudioObjectID(kAudioObjectUnknown)
    else { return nil }
    let source = number(
      device, kAudioDevicePropertyDataSource, scope: kAudioObjectPropertyScopeOutput)
    return Output(device: device, headphones: source == 0x6864_706E)  // 'hdpn'
  }

  /// A property that is one 32-bit number, such as a device identifier.
  private static func number(
    _ object: AudioObjectID, _ selector: AudioObjectPropertySelector,
    scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
  ) -> UInt32? {
    var address = property(selector, scope)
    var value: UInt32 = 0
    var size = UInt32(MemoryLayout<UInt32>.size)
    let status = AudioObjectGetPropertyData(object, &address, 0, nil, &size, &value)
    return status == noErr ? value : nil
  }

  private static func devices() -> [AudioObjectID]? {
    var address = property(
      kAudioHardwarePropertyDevices, kAudioObjectPropertyScopeGlobal)
    var size: UInt32 = 0
    guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr else {
      return nil
    }
    var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
    guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &ids) == noErr else {
      return nil
    }
    return Array(ids.prefix(Int(size) / MemoryLayout<AudioObjectID>.size))
  }
}
#endif
