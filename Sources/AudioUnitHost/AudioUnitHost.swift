// The Swift Programming Language
// https://docs.swift.org/swift-book

import AppKit
import SwiftUI

@main
struct AudioUnitHostApp: App {
  @StateObject private var hostModel = AudioUnitHostModel()
  @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

  var body: some Scene {
    WindowGroup {
      ContentView()
        .environmentObject(hostModel)
        .onAppear {
          configureMainWindow()
        }
    }
    .defaultSize(width: 520, height: 600)
    .windowStyle(.automatic)
  }

  private func configureMainWindow() {
    DispatchQueue.main.async {
      if let window = NSApplication.shared.windows.first {
        window.styleMask.insert(.resizable)
      }
    }
  }
}

class AppDelegate: NSObject, NSApplicationDelegate {
  func applicationDidFinishLaunching(_ notification: Notification) {
    // Ensure windows are resizable
    for window in NSApplication.shared.windows {
      window.styleMask.insert(.resizable)
    }
  }

  func applicationDidBecomeActive(_ notification: Notification) {
    // Re-apply resizable style when app becomes active
    for window in NSApplication.shared.windows {
      window.styleMask.insert(.resizable)
    }
  }

  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return true
  }
}
