//
//  AssistantWire.swift
//  Custodian · custodian-mcp
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The private link between the `custodian-mcp` helper and the running
//  app, compiled into both. The app publishes one local Mach message port
//  under its App Group name (a sandboxed app may publish no other); the
//  helper forwards each MCP message from its assistant through it. There
//  is no network listener: only processes on this Mac that can look the
//  port up can reach it, and the app answers only while Settings →
//  Assistants allows it.
//
//  Every exchange is short, so the app's run loop is never blocked: the
//  helper submits a message and gets a ticket back at once, then collects
//  the answer with the ticket. An answer that waits on the user (a change
//  to approve) simply stays pending until they decide.
//

import CoreFoundation
import Foundation

nonisolated enum AssistantWire {
    /// Info.plist key naming the App Group, `$(TeamIdentifierPrefix)aszeremeta.CustodianApp`.
    static let appGroupInfoKey = "CustodianAppGroup"

    /// The port's name: the App Group identifier plus a fixed suffix.
    static func portName(appGroup: String) -> String {
        "\(appGroup).assistants"
    }

    /// Message identifiers on the port.
    enum MessageID: Int32 {
        /// Body: `Submission`. Reply: `Ticket`.
        case submit = 1
        /// Body: `Ticket`. Reply: `Collection`.
        case collect = 2
    }

    /// One MCP message from one helper process (a "session": one
    /// assistant connection, which can make many calls).
    struct Submission: Codable, Sendable {
        var session: UUID
        /// The JSON-RPC message, exactly as the assistant sent it (or with
        /// a file's bytes inlined; see the helper).
        var message: Data
    }

    struct Ticket: Codable, Sendable {
        var ticket: UUID
    }

    struct Collection: Codable, Sendable {
        enum State: String, Codable, Sendable {
            /// Still working, or waiting for the user to approve a change.
            case pending
            /// `response` holds the JSON-RPC reply (nil for notifications).
            case done
            /// The app doesn't know the ticket (it was restarted).
            case unknown
        }

        var state: State
        var response: Data?
    }

    static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return encoder
    }()

    static let decoder = JSONDecoder()
}

/// The helper's side of the port. Each call looks the port up afresh, so
/// an app that quit and relaunched is found again; nothing is shared
/// between calls, which keeps the client a plain value.
nonisolated struct AssistantPortClient: Sendable {
    enum Failure: Error, Equatable {
        /// No process publishes the port: the app isn't running, or
        /// assistant access is off.
        case unreachable
        /// The app took the message but didn't answer in time.
        case noReply(Int32)
        case malformedReply
    }

    let portName: String
    var timeout: TimeInterval = 10

    var isReachable: Bool {
        CFMessagePortCreateRemote(nil, portName as CFString) != nil
    }

    func submit(_ submission: AssistantWire.Submission) throws -> AssistantWire.Ticket {
        let body = try AssistantWire.encoder.encode(submission)
        let reply = try send(.submit, body)
        guard let ticket = try? AssistantWire.decoder.decode(AssistantWire.Ticket.self, from: reply) else {
            throw Failure.malformedReply
        }
        return ticket
    }

    func collect(_ ticket: AssistantWire.Ticket) throws -> AssistantWire.Collection {
        let body = try AssistantWire.encoder.encode(ticket)
        let reply = try send(.collect, body)
        guard let collection = try? AssistantWire.decoder.decode(AssistantWire.Collection.self, from: reply) else {
            throw Failure.malformedReply
        }
        return collection
    }

    /// Submits a message and polls until the app answers. `poll` is the
    /// pause between collections; the wait itself has no limit, because a
    /// change can sit waiting for the user's approval (the app rejects it
    /// on its own after a timeout).
    func exchange(_ submission: AssistantWire.Submission, poll: TimeInterval = 0.05) throws -> Data? {
        let ticket = try submit(submission)
        while true {
            let collection = try collect(ticket)
            switch collection.state {
            case .done: return collection.response
            case .unknown: throw Failure.unreachable
            case .pending: Thread.sleep(forTimeInterval: poll)
            }
        }
    }

    /// Core Foundation hands every caller the same remote port for a name,
    /// and `CFMessagePortSendRequest` is not safe to run from several
    /// threads on one port: the bridge answers every request on its own
    /// thread, and overlapping sends corrupted Core Foundation's bookkeeping
    /// (traps in CFRetain/CFRelease/CFDictionaryRemoveValue, heap aborts,
    /// bad-access crashes, occasionally a hang) as soon as a client sent
    /// more than one request at a time. Only the send itself is serialized:
    /// the polling pause between collections and the wait for the user's
    /// approval happen outside it, so exchanges still overlap.
    static let sendGate = SendGate()

    final class SendGate: @unchecked Sendable {
        private let lock = NSLock()
        func run<T>(_ body: () throws -> T) rethrows -> T {
            lock.lock()
            defer { lock.unlock() }
            return try body()
        }
    }

    private func send(_ id: AssistantWire.MessageID, _ body: Data) throws -> Data {
        // Not invalidated afterwards: Core Foundation hands every caller the
        // same remote port for a name, so invalidating it would cut off any
        // other exchange in flight on another thread.
        guard let port = CFMessagePortCreateRemote(nil, portName as CFString) else {
            throw Failure.unreachable
        }
        var reply: Unmanaged<CFData>?
        let status = Self.sendGate.run {
            CFMessagePortSendRequest(
                port, id.rawValue, body as CFData, timeout, timeout,
                CFRunLoopMode.defaultMode.rawValue, &reply
            )
        }
        guard status == kCFMessagePortSuccess else {
            throw status == kCFMessagePortIsInvalid ? Failure.unreachable : Failure.noReply(status)
        }
        guard let data = reply?.takeRetainedValue() else { throw Failure.malformedReply }
        return data as Data
    }
}
