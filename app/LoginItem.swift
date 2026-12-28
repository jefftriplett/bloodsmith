import ServiceManagement

/// Starting at login, through macOS's own login items list.
enum LoginItem {
    static var isOn: Bool { SMAppService.mainApp.status == .enabled }

    static var isWaiting: Bool { SMAppService.mainApp.status == .requiresApproval }

    static func set(_ on: Bool) throws {
        if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
    }

    static var state: String {
        switch SMAppService.mainApp.status {
        case .enabled: "on"
        case .requiresApproval: "waiting for approval in System Settings > General > Login Items"
        default: "off"
        }
    }
}

/// `Bloodsmith --start-at-login on|off|status`
func startAtLogin(_ choice: String) -> Int32 {
    do {
        switch choice {
        case "on": try LoginItem.set(true)
        case "off": try LoginItem.set(false)
        case "status": break
        default:
            print("use on, off or status")
            return 2
        }
    } catch {
        print("could not change it: \(error.localizedDescription)")
        return 1
    }
    print("start at login: \(LoginItem.state)")
    return choice == "on" && !LoginItem.isOn ? 1 : 0
}
