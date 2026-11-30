//
//  AssistantParityTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Keeps the promise in AssistantParity: reads the app's own sources and
//  fails when a menu item, button or toggle, or a workflow step a screen
//  calls, has no assistant tool and no reason why not. Add the new action
//  to AssistantParity.entries (and Docs/MCP-PARITY.md) to fix it.
//

import Foundation
import Testing
@testable import Custodian

@Suite("Assistants: parity with the app")
@MainActor
struct AssistantParityTests {
    /// The repository, found from this file's path.
    static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()

    /// Swift sources of the app's screens and commands, without the
    /// Assistants feature itself and the Setup Assistant (whose steps are
    /// listed as one entry).
    static func screenSources() throws -> [(name: String, text: String)] {
        var sources: [(String, String)] = []
        for folder in ["Custodian/Features", "Custodian/App"] {
            let base = root.appending(path: folder)
            guard let walker = FileManager.default.enumerator(at: base, includingPropertiesForKeys: nil) else { continue }
            for case let url as URL in walker where url.pathExtension == "swift" {
                let path = url.path
                if path.contains("/Features/Assistants/") || path.contains("/Features/Setup/") { continue }
                sources.append((url.lastPathComponent, try String(contentsOf: url, encoding: .utf8)))
            }
        }
        return sources
    }

    static func matches(_ pattern: String, in text: String) throws -> [String] {
        let regex = try NSRegularExpression(pattern: pattern)
        let range = NSRange(text.startIndex..., in: text)
        return regex.matches(in: text, range: range).compactMap { match in
            Range(match.range(at: 1), in: text).map { String(text[$0]) }
        }
    }

    @Test("The sources are where the test expects")
    func sourcesFound() throws {
        let sources = try Self.screenSources()
        #expect(sources.count > 20)
    }

    @Test("Every button, menu item and toggle has a tool or a reason")
    func everyLabelCovered() throws {
        let known = Set(AssistantParity.entries.flatMap(\.labels)).union(AssistantParity.dialogLabels)
        var missing: [String] = []
        for source in try Self.screenSources() {
            for label in try Self.matches(#"(?:Button|Toggle|Menu)\("([^"\\]*)"#, in: source.text) where !known.contains(label) {
                missing.append("\(source.name): “\(label)”")
            }
        }
        #expect(missing.isEmpty, "Add these to AssistantParity.entries with the tools that do the same (or why none does): \(missing.joined(separator: ", "))")
    }

    @Test("Every workflow step a screen calls has a tool or a reason")
    func everyWorkflowStepCovered() throws {
        var missing: Set<String> = []
        for source in try Self.screenSources() {
            for step in try Self.matches(#"workflow\.([a-zA-Z]+)\("#, in: source.text) where AssistantParity.workflowSteps[step] == nil {
                missing.insert("\(source.name): workflow.\(step)")
            }
        }
        #expect(missing.isEmpty, "Add these to AssistantParity.workflowSteps: \(missing.sorted().joined(separator: ", "))")
    }

    @Test("Every tool the parity list names exists")
    func namedToolsExist() {
        let names = Set(AssistantToolCatalog.tools.map(\.name)).union([AssistantHub.undoToolName])
        let unknown = AssistantParity.coveredTools.subtracting(names)
        #expect(unknown.isEmpty, "Unknown tools: \(unknown.sorted())")
        for entry in AssistantParity.entries {
            #expect(!entry.tools.isEmpty || entry.userOnly != nil, "\(entry.action) needs tools or a reason")
        }
    }

    @Test("Docs/MCP-PARITY.md lists every entry")
    func documented() throws {
        let doc = try String(contentsOf: Self.root.appending(path: "Docs/MCP-PARITY.md"), encoding: .utf8)
        for entry in AssistantParity.entries {
            #expect(doc.contains(entry.action), "Docs/MCP-PARITY.md is missing “\(entry.action)”")
        }
        for tool in AssistantToolCatalog.tools {
            #expect(doc.contains("`\(tool.name)`"), "Docs/MCP-PARITY.md is missing the tool \(tool.name)")
        }
    }
}
