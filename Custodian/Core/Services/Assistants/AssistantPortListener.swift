//
//  AssistantPortListener.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The app's end of the link to `custodian-mcp` (see AssistantWire): a
//  local Mach message port published under the App Group's name, served
//  on the main run loop in every mode (so a sheet or menu being open
//  doesn't stall an assistant). Each message is answered at once; the
//  work it starts runs as a task and its reply waits here, under a ticket,
//  until the helper collects it.
//

import CoreFoundation
import Foundation
import OSLog

@MainActor
final class AssistantPortListener {
    typealias Handler = @MainActor (_ message: Data, _ session: UUID) async -> Data?

    let portName: String
    private let handler: Handler
    private var port: CFMessagePort?
    private var source: CFRunLoopSource?
    private var replies: [UUID: PendingReply] = [:]
    private let logger = Logger(subsystem: "aszeremeta.CustodianApp", category: "Assistants")

    private struct PendingReply {
        var submittedAt: Date
        var isDone = false
        var response: Data?
    }

    /// Replies nobody collected are dropped after this long.
    private static let replyLifetime: TimeInterval = 15 * 60

    init(portName: String, handler: @escaping Handler) {
        self.portName = portName
        self.handler = handler
    }

    var isListening: Bool { port != nil }

    /// Publishes the port. False when it can't be: another copy of the app
    /// already serves it, or the sandbox refuses the name (a build without
    /// the App Group entitlement).
    @discardableResult
    func start() -> Bool {
        guard port == nil else { return true }
        var context = CFMessagePortContext(
            version: 0,
            info: Unmanaged.passUnretained(self).toOpaque(),
            retain: nil,
            release: nil,
            copyDescription: nil
        )
        guard let local = CFMessagePortCreateLocal(nil, portName as CFString, assistantPortCallback, &context, nil),
              let runLoopSource = CFMessagePortCreateRunLoopSource(nil, local, 0) else {
            logger.error("Couldn't publish the assistant port \(self.portName, privacy: .public)")
            return false
        }
        CFRunLoopAddSource(CFRunLoopGetMain(), runLoopSource, .commonModes)
        port = local
        source = runLoopSource
        logger.info("Assistants can connect")
        return true
    }

    /// Withdraws the port: from now on helpers find nothing to talk to.
    func stop() {
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        if let port { CFMessagePortInvalidate(port) }
        source = nil
        port = nil
        replies.removeAll()
    }

    fileprivate func receive(messageID: Int32, body: Data) -> Data {
        switch AssistantWire.MessageID(rawValue: messageID) {
        case .submit:
            guard let submission = try? AssistantWire.decoder.decode(AssistantWire.Submission.self, from: body) else {
                return Data()
            }
            dropExpiredReplies()
            let ticket = UUID()
            replies[ticket] = PendingReply(submittedAt: .now)
            let handler = handler
            Task {
                let response = await handler(submission.message, submission.session)
                // Gone if the port was withdrawn meanwhile.
                guard replies[ticket] != nil else { return }
                replies[ticket]?.isDone = true
                replies[ticket]?.response = response
            }
            return (try? AssistantWire.encoder.encode(AssistantWire.Ticket(ticket: ticket))) ?? Data()

        case .collect:
            guard let ticket = try? AssistantWire.decoder.decode(AssistantWire.Ticket.self, from: body) else {
                return Data()
            }
            let collection: AssistantWire.Collection
            switch replies[ticket.ticket] {
            case nil:
                collection = AssistantWire.Collection(state: .unknown)
            case let reply? where reply.isDone:
                replies[ticket.ticket] = nil
                collection = AssistantWire.Collection(state: .done, response: reply.response)
            default:
                collection = AssistantWire.Collection(state: .pending)
            }
            return (try? AssistantWire.encoder.encode(collection)) ?? Data()

        case nil:
            return Data()
        }
    }

    private func dropExpiredReplies() {
        let cutoff = Date.now.addingTimeInterval(-Self.replyLifetime)
        replies = replies.filter { $0.value.submittedAt > cutoff }
    }
}

/// The port's callback. The port's run loop source is on the main run
/// loop, so this always runs on the main thread.
private nonisolated func assistantPortCallback(
    _ port: CFMessagePort?,
    _ messageID: Int32,
    _ data: CFData?,
    _ info: UnsafeMutableRawPointer?
) -> Unmanaged<CFData>? {
    guard let info else { return nil }
    let body = data.map { $0 as Data } ?? Data()
    // The pointer crosses into the main actor as a plain address.
    let address = UInt(bitPattern: info)
    let reply = MainActor.assumeIsolated {
        guard let pointer = UnsafeMutableRawPointer(bitPattern: address) else { return Data() }
        return Unmanaged<AssistantPortListener>.fromOpaque(pointer).takeUnretainedValue()
            .receive(messageID: messageID, body: body)
    }
    return Unmanaged.passRetained(reply as CFData)
}
