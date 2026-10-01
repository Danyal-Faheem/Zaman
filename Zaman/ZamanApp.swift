//
//  ZamanApp.swift
//  Zaman
//
//  Created by Danyal Faheem on 25/01/2026.
//

import SwiftUI
import AppKit

@main
struct ZamanApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    
    var body: some Scene {
        Settings {
            if AppDelegate.isUITesting {
                ContentView()
            } else {
                EmptyView()
            }
        }
    }
}

// MARK: - App Delegate
class AppDelegate: NSObject, NSApplicationDelegate {
    static var isUITesting: Bool {
        let environment = ProcessInfo.processInfo.environment
        return ProcessInfo.processInfo.arguments.contains("--uitesting") || environment["UITESTING"] == "1"
    }
    static var isUnitTesting: Bool {
        !isUITesting && ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }
    private var statusItem: NSStatusItem!
    private var popover: NSPopover!
    private var viewModel: PrayerTimesViewModel?
    private var eventMonitor: EventMonitor?
    
    func applicationDidFinishLaunching(_ notification: Notification) {
        guard !Self.isUITesting && !Self.isUnitTesting else { return }
        // Hide dock icon
        NSApp.setActivationPolicy(.accessory)

        viewModel = PrayerTimesViewModel()
        
        // Create status item
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.isVisible = true
        
        if let button = statusItem.button {
            button.image = NSImage(named: "MenuBarIcon")
                ?? NSImage(systemSymbolName: "moon.stars.fill", accessibilityDescription: "Zaman")
            button.image?.isTemplate = true // Makes it adapt to light/dark mode
            button.imagePosition = .imageLeading
            button.imageScaling = .scaleProportionallyDown
            button.toolTip = "Zaman"
            button.setAccessibilityLabel("Zaman")
            button.action = #selector(togglePopover)
            button.target = self
        }
        
        // Create popover
        popover = NSPopover()
        popover.contentSize = NSSize(width: 320, height: 500)
        popover.behavior = .transient
        popover.animates = true
        popover.contentViewController = NSHostingController(rootView: MenuBarPopupView(viewModel: viewModel!))
        
        // Setup event monitor to close popover when clicking outside
        eventMonitor = EventMonitor(mask: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            if let popover = self?.popover, popover.isShown {
                self?.closePopover()
            }
        }
        
        // Start observing view model for menu bar updates
        setupMenuBarObserver()
        
        // Load initial data
        Task {
            await viewModel?.loadData()
        }
    }
    
    private func setupMenuBarObserver() {
        // Use a timer to update the menu bar title
        Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            DispatchQueue.main.async {
                if let button = self.statusItem.button, let viewModel = self.viewModel {
                    if viewModel.showCountdown && !viewModel.menuBarTitle.isEmpty {
                        button.title = " \(viewModel.menuBarTitle)"
                    } else {
                        button.title = ""
                    }
                }
            }
        }
    }
    
    @objc func togglePopover() {
        if popover.isShown {
            closePopover()
        } else {
            showPopover()
        }
    }
    
    func showPopover() {
        if let button = statusItem.button {
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            eventMonitor?.start()
        }
    }
    
    func closePopover() {
        popover.performClose(nil)
        eventMonitor?.stop()
    }
}

// MARK: - Event Monitor
class EventMonitor {
    private var monitor: Any?
    private let mask: NSEvent.EventTypeMask
    private let handler: (NSEvent?) -> Void
    
    init(mask: NSEvent.EventTypeMask, handler: @escaping (NSEvent?) -> Void) {
        self.mask = mask
        self.handler = handler
    }
    
    deinit {
        stop()
    }
    
    func start() {
        monitor = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: handler)
    }
    
    func stop() {
        if let monitor = monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
    }
}
