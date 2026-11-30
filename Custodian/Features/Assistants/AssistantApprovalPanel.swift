//
//  AssistantApprovalPanel.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  "Read, and make changes I approve": each change an assistant asks for
//  appears in a small floating panel showing exactly what would change.
//  A panel rather than a sheet, because Custodian may be running in the
//  background with no window open when the assistant asks. No answer
//  before the deadline counts as Don't Allow.
//

import AppKit
import SwiftUI

@MainActor
final class AssistantApprovalPresenter: AssistantChangeApprover {
    private var panels: [UUID: NSPanel] = [:]

    func approve(_ request: AssistantApprovalRequest) async -> Bool {
        let answer = PendingAnswer()
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 460, height: 320),
            styleMask: [.titled, .utilityWindow, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        panel.title = "Assistant Change"
        panel.titlebarAppearsTransparent = true
        panel.isReleasedWhenClosed = false
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.isMovableByWindowBackground = true
        panel.contentView = NSHostingView(rootView: AssistantApprovalView(request: request) { answer.give($0) })
        panel.setContentSize(panel.contentView?.fittingSize ?? NSSize(width: 460, height: 320))
        cascade(panel)
        panels[request.id] = panel
        panel.orderFrontRegardless()
        NSApp.requestUserAttention(.criticalRequest)

        let deadline = Task {
            try? await Task.sleep(for: .seconds(max(0, request.deadline.timeIntervalSinceNow)))
            answer.give(false)
        }
        let allowed = await answer.value()
        deadline.cancel()
        close(request.id)
        return allowed
    }

    private func close(_ id: UUID) {
        panels.removeValue(forKey: id)?.close()
    }

    private func cascade(_ panel: NSPanel) {
        guard let screen = NSScreen.main?.visibleFrame else { return panel.center() }
        let offset = CGFloat(panels.count) * 24
        panel.setFrameTopLeftPoint(NSPoint(x: screen.maxX - panel.frame.width - 20 - offset, y: screen.maxY - 20 - offset))
    }
}

/// The user's answer, whichever comes first: a button or the deadline.
@MainActor
private final class PendingAnswer {
    private var answer: Bool?
    private var continuation: CheckedContinuation<Bool, Never>?

    func give(_ allowed: Bool) {
        guard answer == nil else { return }
        answer = allowed
        continuation?.resume(returning: allowed)
        continuation = nil
    }

    func value() async -> Bool {
        if let answer { return answer }
        return await withCheckedContinuation { continuation = $0 }
    }
}

private struct AssistantApprovalView: View {
    let request: AssistantApprovalRequest
    let onAnswer: (Bool) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "sparkles")
                    .font(.title)
                    .foregroundStyle(.tint)
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(request.client.name) wants to change your records")
                        .font(.headline)
                    Text(request.summary)
                    if let title = request.requestTitle {
                        Text(title)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            if request.changes.isEmpty {
                Text("No field values change; the assistant adds a record to the request.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ScrollView {
                    AssistantChangeList(changes: request.changes)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 220)
            }

            HStack {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    let remaining = max(0, Int(request.deadline.timeIntervalSince(context.date)))
                    Text("Declines on its own in \(remaining) s")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                Spacer()
                Button("Don't Allow") { onAnswer(false) }
                    .keyboardShortcut(.cancelAction)
                Button("Allow") { onAnswer(true) }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 460)
    }
}
