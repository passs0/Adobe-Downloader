import Cocoa
import SwiftUI

class AppDelegate: NSObject, NSApplicationDelegate {
    static var shouldTerminateImmediately = false

    private var eventMonitor: Any?
    private var isPreparingTermination = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        if HDPIMHeadlessInstallRunner.isActive {
            return
        }

        if let window = NSApp.windows.first {
            window.minSize = NSSize(width: 820, height: 580)
        }

        eventMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.modifierFlags.contains(.command) && event.characters?.lowercased() == "q" {
                if let mainWindow = NSApp.mainWindow,
                   mainWindow.sheets.isEmpty && !mainWindow.isSheet {
                    NSApp.terminate(nil)
                    return nil
                }
            }
            return event
        }

        PrivilegedHelperAdapter.shared.executeCommand("id -u") { _ in }
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        guard !HDPIMHeadlessInstallRunner.isActive else { return }
        PrivilegedHelperAdapter.shared.checkInstall()
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if Self.shouldTerminateImmediately || HDPIMHeadlessInstallRunner.isActive {
            return .terminateNow
        }

        if isPreparingTermination { return .terminateLater }
        let activeTasks = globalNetworkManager.downloadTasks.filter { $0.status.isActive }
        guard !activeTasks.isEmpty else { return .terminateNow }
        isPreparingTermination = true

        Task { @MainActor in
            for task in activeTasks {
                await globalNewDownloadUtils.pauseDownloadTask(
                    taskId: task.id, reason: .other("App is quitting")
                )
                await globalNetworkManager.saveTask(task)
            }
            let alert = NSAlert()
            alert.messageText = "Quit Adobe Downloader?"
            alert.informativeText = "Active downloads have been paused and saved. You can resume them the next time you open the app."
            alert.alertStyle = .warning
            alert.addButton(withTitle: "Quit")
            alert.addButton(withTitle: "Cancel")
            let shouldExit = alert.runModal() != .alertSecondButtonReturn
            isPreparingTermination = false
            sender.reply(toApplicationShouldTerminate: shouldExit)
            if !shouldExit {
                for task in activeTasks {
                    if case .paused = task.status {
                        Task { await globalNewDownloadUtils.resumeDownloadTask(taskId: task.id) }
                    }
                }
            }
        }
        return .terminateLater
    }

    deinit {
        if let monitor = eventMonitor {
            NSEvent.removeMonitor(monitor)
        }
    }
}
