import SwiftUI
import AppKit

final class SonoraAppDelegate: NSObject, NSApplicationDelegate {
    weak var controller: AudioEngineController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.appearance = NSAppearance(named: .darkAqua)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationWillTerminate(_ notification: Notification) {
        MainActor.assumeIsolated {
            controller?.shutdownCleanly()
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        // Keep running quietly in macOS menu bar when window is closed
        false
    }
}

@main
struct SonoraApp: App {
    @NSApplicationDelegateAdaptor(SonoraAppDelegate.self) private var appDelegate
    @StateObject private var controller = AudioEngineController()

    var body: some Scene {
        Window("SONORA — Audio Experience", id: "main") {
            MainShellView(controller: controller)
                .frame(minWidth: 1020, minHeight: 670)
                .onAppear {
                    appDelegate.controller = controller
                }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1220, height: 790)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandMenu("SONORA") {
                Button(controller.settings.masterEnabled ? "Выключить обработку" : "Включить обработку") {
                    controller.toggleMaster()
                }
                .keyboardShortcut("p", modifiers: [.command, .shift])

                Button("Открыть аудиофайл...") {
                    controller.pickAndLoadAudioFile()
                }
                .keyboardShortcut("o", modifiers: [.command])

                Divider()

                Button("Сбросить все настройки") {
                    controller.resetAll()
                }
                .keyboardShortcut("r", modifiers: [.command, .shift])
            }
        }

        MenuBarExtra {
            MenuBarPopoverView(controller: controller)
        } label: {
            Image(systemName: controller.settings.masterEnabled ? "waveform.circle.fill" : "waveform.circle")
                .symbolRenderingMode(.hierarchical)
        }
        .menuBarExtraStyle(.window)
    }
}
