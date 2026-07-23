import Foundation
import ServiceManagement

enum LoginItem {
    static func setEnabled(_ enabled: Bool) {
        let service = SMAppService.mainApp
        do {
            if enabled {
                if service.status != .enabled { try service.register() }
            } else {
                if service.status == .enabled { try service.unregister() }
            }
        } catch {
            NSLog("[Remote-bug] login item error: \(error)")
        }
    }
}
