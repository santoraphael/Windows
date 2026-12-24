/// Config.swift

import Foundation
import MASShortcut

extension Defaults {
    static func encoded() -> String? {
        guard let version = Bundle.main.infoDictionary?["CFBundleVersion"] as? String else { return nil }
        
        var shortcuts = [String: Shortcut]()
        for action in WindowAction.active {
            if let masShortcut = ShortcutCycle.shortcut(for: action) {
                shortcuts[action.name] = Shortcut(masShortcut: masShortcut)
            }
        }
        for defaultsKey in TodoManager.defaultsKeys + StackBadgeManager.defaultsKeys {
            guard
                let shortcutDict = UserDefaults.standard.dictionary(forKey: defaultsKey),
                let dictTransformer = ValueTransformer(forName: NSValueTransformerName(rawValue: MASDictionaryTransformerName)),
                let shortcut = dictTransformer.transformedValue(shortcutDict) as? MASShortcut
            else {
                continue
            }
            shortcuts[defaultsKey] = Shortcut(masShortcut: shortcut)
        }
        
        var codableDefaults = [String: CodableDefault]()
        for exportableDefault in Defaults.array {
            codableDefaults[exportableDefault.key] = exportableDefault.toCodable()
        }
        // An untouched material preference must still allow Glass on the first explicit blur enable.
        if !blurMaterial.hasSelection {
            codableDefaults.removeValue(forKey: blurMaterial.key)
        }
        // An unset opacity follows the active preview style after import.
        if UserDefaults.standard.object(forKey: footprintAlpha.key) == nil {
            codableDefaults.removeValue(forKey: footprintAlpha.key)
        }
                
        let config = Config(bundleId: "local.janelinhas.windows",
                            version: version,
                            shortcuts: shortcuts,
                            defaults: codableDefaults)
        
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let encodedJson = try? encoder.encode(config) {
            if let jsonString = String(data: encodedJson, encoding: .utf8) {
                return jsonString
            }
        }
        return nil
    }
    
    static func convert(jsonString: String) -> Config? {
        guard let jsonData = jsonString.data(using: .utf8) else { return nil }
        let decoder = JSONDecoder()
        return try? decoder.decode(Config.self, from: jsonData)
    }
    
    static func load(fileUrl: URL, notificationCenter: NotificationCenter = .default) {
        guard let dictTransformer = ValueTransformer(forName: NSValueTransformerName(rawValue: MASDictionaryTransformerName)) else { return }
        
        // Size cap: legitimate configs are ~tens of KB; refuse anything that
        // looks abusive (defense against OOM via a giant config file).
        if let attrs = try? FileManager.default.attributesOfItem(atPath: fileUrl.path),
           let size = attrs[.size] as? NSNumber, size.intValue > 1_048_576 {
            return
        }
        
        guard let jsonString = try? String(contentsOf: fileUrl, encoding: .utf8),
              let config = convert(jsonString: jsonString) else { return }

        for availableDefault in Defaults.array {
            if let codedDefault = config.defaults[availableDefault.key] {
                availableDefault.load(from: codedDefault)
            }
        }
        
        for action in WindowAction.active {
            let importedShortcut = config.shortcuts[action.name] ?? action.aliasName.flatMap { config.shortcuts[$0] }
            if let importedShortcut, importedShortcut.keyCode >= 0 {
                let shortcut = importedShortcut.toMASSHortcut()
                let dictValue = dictTransformer.reverseTransformedValue(shortcut)
                UserDefaults.standard.setValue(dictValue, forKey: action.name)
            } else {
                UserDefaults.standard.removeObject(forKey: action.name)
            }
        }
        for defaultsKey in TodoManager.defaultsKeys + StackBadgeManager.defaultsKeys {
            if let importedShortcut = config.shortcuts[defaultsKey], importedShortcut.keyCode >= 0 {
                let shortcut = importedShortcut.toMASSHortcut()
                let dictValue = dictTransformer.reverseTransformedValue(shortcut)
                UserDefaults.standard.setValue(dictValue, forKey: defaultsKey)
            } else {
                UserDefaults.standard.removeObject(forKey: defaultsKey)
            }
        }
        
        Notification.Name.configImported.post(center: notificationCenter)
    }
    
}

struct Config: Codable {
    var schemaVersion: Int? = 1
    let bundleId: String
    let version: String
    let shortcuts: [String: Shortcut]
    let defaults: [String: CodableDefault]
}
