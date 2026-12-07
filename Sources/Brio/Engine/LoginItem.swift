import Foundation
import ServiceManagement

/// Opens Brio at login with the system's login items.
@MainActor
enum LoginItem {
    static var isEnabled: Bool { SMAppService.mainApp.status == .enabled }

    static func apply(_ behavior: LaunchBehavior) {
        do {
            if behavior == .doNotLaunch {
                if SMAppService.mainApp.status != .notRegistered { try SMAppService.mainApp.unregister() }
            } else if SMAppService.mainApp.status != .enabled {
                try SMAppService.mainApp.register()
            }
        } catch {
            NSLog("Brio: login item: \(error.localizedDescription)")
        }
    }
}
