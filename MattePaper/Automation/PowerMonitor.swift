import IOKit.ps
import Foundation

/// Monitors AC vs. battery power via IOKit power-source notifications (event
/// driven — no polling, so it doesn't affect idle CPU). Used for the
/// "pause on battery" feature.
@MainActor
final class PowerMonitor {

    /// Called when the power source changes.
    var onChange: (() -> Void)?

    /// True only on a laptop currently running on its internal battery.
    /// Desktops (no internal battery) are always considered "on AC".
    private(set) var isOnBattery: Bool = false

    private var runLoopSource: CFRunLoopSource?

    init() {
        refresh()
    }

    func start() {
        guard runLoopSource == nil else { return }
        refresh()
        let context = Unmanaged.passUnretained(self).toOpaque()
        guard let source = IOPSNotificationCreateRunLoopSource({ ctx in
            guard let ctx = ctx else { return }
            // Delivered on the run loop this source is attached to (main).
            let monitor = Unmanaged<PowerMonitor>.fromOpaque(ctx).takeUnretainedValue()
            monitor.refresh()
            monitor.onChange?()
        }, context)?.takeRetainedValue() else { return }
        runLoopSource = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .defaultMode)
    }

    func stop() {
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .defaultMode)
            runLoopSource = nil
        }
    }

    /// Recompute `isOnBattery` from the current power-source snapshot.
    func refresh() {
        let info = IOPSCopyPowerSourcesInfo().takeRetainedValue()
        let sources = IOPSCopyPowerSourcesList(info).takeRetainedValue() as [CFTypeRef]

        var hasInternalBattery = false
        var onBattery = false
        for source in sources {
            guard let desc = IOPSGetPowerSourceDescription(info, source)?
                .takeUnretainedValue() as? [String: Any] else { continue }
            if let type = desc[kIOPSTypeKey] as? String, type == kIOPSInternalBatteryType {
                hasInternalBattery = true
                if let state = desc[kIOPSPowerSourceStateKey] as? String {
                    onBattery = (state == kIOPSBatteryPowerValue)
                }
            }
        }
        isOnBattery = hasInternalBattery && onBattery
    }
}
