// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright © 2026 Jia Liu

import AppKit

/// Manages the standalone Settings window.
class SettingsWindowController: NSWindowController {

    static let shared = SettingsWindowController()
    private var settingsWindow: SettingsWindow?

    convenience init() {
        self.init(window: nil)
    }

    func present() {
        if settingsWindow == nil {
            settingsWindow = SettingsWindow()
        }
        self.window = settingsWindow
        showWindow(nil)
        // If window has an attached sheet, only bring it front without making it key
        // to avoid breaking the sheet's modal state
        if window?.attachedSheet != nil {
            window?.orderFront(nil)
        } else {
            window?.makeKeyAndOrderFront(nil)
        }
        NSApp.activate(ignoringOtherApps: true)
        // If currently showing About tab, switch to General
        if settingsWindow?.currentTabIdentifier() == "about" {
            settingsWindow?.selectTab(withIdentifier: "general")
        }
        // Remove focus from any text field
        DispatchQueue.main.async {
            self.window?.makeFirstResponder(nil)
        }
    }

    /// Show the About tab when opening from menu.
    func showAboutTab() {
        present()
        settingsWindow?.selectTab(withIdentifier: "about")
    }
}
