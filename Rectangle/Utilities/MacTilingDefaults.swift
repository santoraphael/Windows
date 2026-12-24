/// MacTilingDefaults.swift

import Foundation

/// Read / disable the user defaults values for the macOS built-in window tiling, added in macOS 15 Sequoia.
/// These are toggled in the Desktop & Dock System Settings Pane:
enum MacTilingDefaults: String {
    case tilingByEdgeDrag = "EnableTilingByEdgeDrag"
    case tilingOptionAccelerator = "EnableTilingOptionAccelerator"
    case tiledWindowMargins = "EnableTiledWindowMargins"
    case topTilingByEdgeDrag = "EnableTopTilingByEdgeDrag"
    
    var enabled: Bool {
        guard #available(macOS 15, *), let defaults = UserDefaults(suiteName: "com.apple.WindowManager")
        else {
            return false
        }
        
        if defaults.object(forKey: self.rawValue) == nil { // These are enabled by default
            return true
        }
        return defaults.bool(forKey: self.rawValue)
    }
    
    static func openSystemSettings() {
        NSWorkspace.shared.open(URL(string:"x-apple.systempreferences:com.apple.preference.Desktop-Settings.extension")!)
    }
    
    static func checkForBuiltInTiling(skipIfAlreadyNotified: Bool) {
        guard #available(macOS 15, *), !Defaults.windowSnapping.userDisabled
        else { return }

        let isStandardTilingConflicting = (tilingByEdgeDrag.enabled || tilingOptionAccelerator.enabled)
        
        let shouldSkipStandardCheck = skipIfAlreadyNotified && Defaults.internalTilingNotified.enabled
        
        guard !shouldSkipStandardCheck, isStandardTilingConflicting || topTilingByEdgeDrag.enabled else { return }
        Defaults.internalTilingNotified.enabled = true
        let answer = AlertUtil.threeButtonAlert(
            question: String(localized: "Conflict with macOS tiling"),
            text: String(localized: "To adjust macOS tiling, go to System Settings → Desktop & Dock → Windows"),
            buttonOneText: String(localized: "Open System Settings"),
            buttonTwoText: String(localized: "Disable in Windows"),
            buttonThreeText: String(localized: "Dismiss"))
        if answer == .alertFirstButtonReturn { openSystemSettings() }
        if answer == .alertSecondButtonReturn {
            Defaults.windowSnapping.enabled = false
            Notification.Name.windowSnapping.post(object: false)
        }
    }
}
