import Carbon.HIToolbox

/// Window actions. Raw values match `action_of` in core/lib.blood.
enum Action: UInt32, CaseIterable {
    case left = 1, right, top, bottom
    case topLeft, topRight, bottomLeft, bottomRight
    case maximize, center, nextDisplay, previousDisplay

    var title: String {
        switch self {
        case .left: "Left Half"
        case .right: "Right Half"
        case .top: "Top Half"
        case .bottom: "Bottom Half"
        case .topLeft: "Top Left Quarter"
        case .topRight: "Top Right Quarter"
        case .bottomLeft: "Bottom Left Quarter"
        case .bottomRight: "Bottom Right Quarter"
        case .maximize: "Maximize"
        case .center: "Center at 60%"
        case .nextDisplay: "Next Display"
        case .previousDisplay: "Previous Display"
        }
    }

    /// Key code and label. Every shortcut also uses `Shortcut.modifiers`.
    var key: (code: Int, label: String) {
        switch self {
        case .left: (kVK_LeftArrow, "←")
        case .right: (kVK_RightArrow, "→")
        case .top: (kVK_UpArrow, "↑")
        case .bottom: (kVK_DownArrow, "↓")
        case .topLeft: (kVK_ANSI_U, "U")
        case .topRight: (kVK_ANSI_I, "I")
        case .bottomLeft: (kVK_ANSI_J, "J")
        case .bottomRight: (kVK_ANSI_K, "K")
        case .maximize: (kVK_ANSI_M, "M")
        case .center: (kVK_ANSI_C, "C")
        case .nextDisplay: (kVK_ANSI_RightBracket, "]")
        case .previousDisplay: (kVK_ANSI_LeftBracket, "[")
        }
    }
}

enum Shortcut {
    /// Hammerspoon uses ⌃⌥⌘, ⌃⌥⇧ and ⌃⌥, so all four together stay clear of it.
    static let modifiers = controlKey | optionKey | shiftKey | cmdKey
    static let label = "⌃⌥⇧⌘"
    static let undoKey = (code: kVK_ANSI_Z, label: "Z")
}
