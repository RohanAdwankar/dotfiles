import Foundation
import CoreFoundation

let root = URL(fileURLWithPath: CommandLine.arguments[1])
for host in ["any-host", "current-host"] {
    let directory = root.appendingPathComponent(host)
    let files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
    for file in files.sorted(by: { $0.path < $1.path }) where file.pathExtension == "plist" {
        let domain = file.deletingPathExtension().lastPathComponent
        let data = try Data(contentsOf: file)
        guard let values = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else {
            fatalError("Invalid preferences: \(file.path)")
        }
        let application = domain == ".GlobalPreferences" ? kCFPreferencesAnyApplication : domain as CFString
        let scope = host == "current-host" ? kCFPreferencesCurrentHost : kCFPreferencesAnyHost
        CFPreferencesSetMultiple(values as CFDictionary, nil, application, kCFPreferencesCurrentUser, scope)
        guard CFPreferencesSynchronize(application, kCFPreferencesCurrentUser, scope) else {
            fatalError("Could not save preferences for \(domain)")
        }
        print("Restored \(domain) (\(host))")
    }
}
