import Foundation
import AppKit

enum FinderService {
    /// Fallback when the app cannot read ~/.Trash directly (TCC).
    /// Finder performs the action with the user's own privileges.
    static func emptyTrash() -> (Bool, String) {
        let source = "tell application \"Finder\" to empty trash"
        guard let script = NSAppleScript(source: source) else {
            return (false, "Script Finder non disponibile")
        }
        var error: NSDictionary?
        _ = script.executeAndReturnError(&error)
        if let error {
            let message = error[NSAppleScript.errorMessage] as? String
                ?? "Autorizzazione Automazione negata per Finder"
            return (false, message)
        }
        return (true, "Cestino svuotato tramite Finder")
    }
}
