//
//  DockProgressIndicator.swift
//  Adobe Downloader
//
//  Dock icon progress display
//

import Cocoa

class DockProgressIndicator {
    static let shared = DockProgressIndicator()

    private var progressView: DockProgressView?
    var taskCount: Int = 0

    private init() {}

    func update(progress: Double, taskCount: Int, speed: Double, isCompleted: Bool) {
        DispatchQueue.main.async {
            self.taskCount = taskCount
            NSApp.dockTile.badgeLabel = nil

            if taskCount > 0 {
                self.updateCustomProgress(
                    progress,
                    taskCount: taskCount,
                    isCompleted: false
                )
                return
            }

            self.clearNow()
        }
    }

    func updateProgress(_ progress: Double) {
        DispatchQueue.main.async {
            NSApp.dockTile.badgeLabel = nil
            guard self.taskCount > 0 else {
                if progress >= 0.999 {
                    self.clearNow()
                }
                return
            }
            self.updateCustomProgress(
                progress,
                taskCount: self.taskCount,
                isCompleted: false
            )
        }
    }

    private func updateCustomProgress(
        _ progress: Double,
        taskCount: Int,
        isCompleted: Bool
    ) {
        if progressView == nil {
            let iconSize = NSApp.dockTile.size
            progressView = DockProgressView(frame: NSRect(x: 0, y: 0, width: iconSize.width, height: iconSize.height))
            NSApp.dockTile.contentView = progressView
        }

        progressView?.progress = min(max(progress, 0), 1)
        progressView?.taskCount = taskCount
        progressView?.isCompleted = isCompleted
        NSApp.dockTile.display()
    }

    func clear() {
        DispatchQueue.main.async {
            self.clearNow()
        }
    }

    private func clearNow() {
        taskCount = 0
        NSApp.dockTile.badgeLabel = nil
        NSApp.dockTile.contentView = nil
        progressView = nil
        NSApp.dockTile.display()
    }
}

private class DockProgressView: NSView {
    var progress: Double = 0 {
        didSet {
            needsDisplay = true
        }
    }

    var taskCount: Int = 0 {
        didSet {
            needsDisplay = true
        }
    }

    var isCompleted: Bool = false {
        didSet {
            needsDisplay = true
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)

        if let appIcon = NSApp.applicationIconImage {
            appIcon.draw(in: bounds)
        }

        let scale = bounds.width / 128.0
        let margin: CGFloat = 12 * scale
        let barHeight: CGFloat = 12 * scale
        let trackRect = NSRect(
            x: margin,
            y: 10 * scale,
            width: bounds.width - (margin * 2),
            height: barHeight
        )

        let trackPath = NSBezierPath(roundedRect: trackRect, xRadius: barHeight / 2, yRadius: barHeight / 2)
        NSColor.black.withAlphaComponent(0.68).setFill()
        trackPath.fill()

        NSColor.white.withAlphaComponent(0.32).setStroke()
        trackPath.lineWidth = max(1.0, scale)
        trackPath.stroke()

        let inset: CGFloat = 2.0 * scale
        let maxFillWidth = max(0, trackRect.width - (inset * 2))
        let fillHeight = trackRect.height - (inset * 2)
        let clamped = min(max(progress, 0.04), 1.0)
        let fillWidth = max(fillHeight, maxFillWidth * CGFloat(clamped))

        let fillRect = NSRect(
            x: trackRect.minX + inset,
            y: trackRect.minY + inset,
            width: min(fillWidth, maxFillWidth),
            height: fillHeight
        )
        let fillPath = NSBezierPath(roundedRect: fillRect, xRadius: fillHeight / 2, yRadius: fillHeight / 2)
        NSColor.white.withAlphaComponent(0.95).setFill()
        fillPath.fill()
    }
}
