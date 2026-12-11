import Foundation

extension DeviceProfile {
    /// Shared configuration rule, used by UI without embedding root policy inside a binding.
    public func settingWritableSystem(_ enabled: Bool, magiskInstalled: Bool) -> Self {
        var changed = self
        changed.writableSystem = enabled
        if enabled {
            if imageFlavor.supportsRoot { changed.rootEnabled = true }
            else {
                changed.automaticRoot = true
                changed.magiskEnabled = magiskInstalled
            }
        }
        return changed
    }
}
