import TinyCrewCore
import Foundation
import IOKit.ps

/// Tells the island when the charger goes in or out, or the charge changes.
/// Driven by a notification from the power system: no timer and no polling.
@MainActor
final class PowerSource {
    var onChange: ((PowerReading) -> Void)?
    private var source: CFRunLoopSource?

    func start() {
        guard source == nil else { return }
        let context = Unmanaged.passUnretained(self).toOpaque()
        source = IOPSNotificationCreateRunLoopSource({ context in
            guard let context else { return }
            // Delivered on the main run loop, which is where the source is added below.
            MainActor.assumeIsolated {
                let me = Unmanaged<PowerSource>.fromOpaque(context).takeUnretainedValue()
                if let reading = PowerSource.read() { me.onChange?(reading) }
            }
        }, context)?.takeRetainedValue()
        if let source { CFRunLoopAddSource(CFRunLoopGetMain(), source, .defaultMode) }
    }

    /// The internal battery's state, or nil on a Mac without one.
    static func read() -> PowerReading? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for item in list {
            guard let source = IOPSGetPowerSourceDescription(info, item)?.takeUnretainedValue() as? [String: Any],
                  source[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                  let charge = source[kIOPSCurrentCapacityKey] as? Int,
                  let full = source[kIOPSMaxCapacityKey] as? Int, full > 0 else { continue }
            return PowerReading(onBattery: source[kIOPSPowerSourceStateKey] as? String == kIOPSBatteryPowerValue,
                                percent: charge * 100 / full)
        }
        return nil
    }
}
