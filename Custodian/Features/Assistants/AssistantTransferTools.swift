//
//  AssistantTransferTools.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  begin_upload, upload_chunk, finish_upload and cancel_upload: handing
//  Custodian a file of up to 200 MB in pieces (see AssistantUploadStore).
//  They change nothing in the library; the change is the attach_file,
//  file_correspondence, bulk_attach or import_requests call that names
//  the finished upload's upload_id.
//

import Foundation

extension AssistantToolCatalog {
    static let uploadIDArgument: (name: String, schema: JSONValue) = ("upload_id", [
        "type": "string",
        "description": "A finished upload's id (begin_upload, upload_chunk, finish_upload), instead of path or content_base64. Use it for anything over a few megabytes; files up to 200 MB.",
    ])

    static let transferTools: [AssistantTool] = [
        AssistantTool(
            name: "begin_upload",
            title: "Start an upload",
            description: "Starts handing Custodian a file of up to 200 MB in pieces: send it with upload_chunk (about 4 MB a piece, in order), end with finish_upload and its SHA-256, then pass the upload_id to attach_file, file_correspondence, bulk_attach, plan_import or import_requests. Nothing is added to the library until then; unused uploads are thrown away after a day. (Through custodian-mcp, a path on this Mac is uploaded for you.)",
            kind: .transfer,
            properties: [
                ("file_name", string("The file's name, with its extension (\"records.pdf\").")),
                ("size", integer("The file's size in bytes.", minimum: 1, maximum: Int(AssistantUploadStore.maximumFileBytes))),
                ("sha256", string("Optional here (required by finish_upload if not given): the file's SHA-256, 64 hex digits.")),
            ],
            required: ["file_name", "size"]
        ),
        AssistantTool(
            name: "upload_chunk",
            title: "Send part of an upload",
            description: "Sends the next piece of an upload: offset is the number of bytes sent so far (a piece sent twice or out of order is refused, never written twice). At most 8 MB a piece before base64; 4 MB is best. Returns received_bytes.",
            kind: .transfer,
            properties: [
                ("upload_id", string("The id begin_upload returned.")),
                ("offset", integer("Where this piece starts: the bytes sent so far.", minimum: 0, maximum: Int(AssistantUploadStore.maximumFileBytes))),
                ("content_base64", string("This piece's bytes, base64-encoded.")),
            ],
            required: ["upload_id", "offset", "content_base64"]
        ),
        AssistantTool(
            name: "finish_upload",
            title: "Finish an upload",
            description: "Ends an upload once every byte is sent, checking the file's SHA-256 (a mismatch throws the upload away). Returns the upload_id to pass to attach_file and the others, with the file's size and SHA-256.",
            kind: .transfer,
            properties: [
                ("upload_id", string("The id begin_upload returned.")),
                ("sha256", string("The file's SHA-256, 64 hex digits (unless begin_upload had it).")),
            ],
            required: ["upload_id"]
        ),
        AssistantTool(
            name: "cancel_upload",
            title: "Cancel an upload",
            description: "Throws an unfinished or unused upload away.",
            kind: .transfer,
            properties: [("upload_id", string("The id begin_upload returned."))],
            required: ["upload_id"]
        ),
    ]
}

extension CustodianAssistantToolbox {
    func transfer(_ name: String, arguments json: JSONValue, policy: AssistantAccessPolicy) async throws -> (result: JSONValue, summary: String?) {
        guard json.objectValue != nil else { throw AssistantToolError.invalid("Arguments must be an object.") }
        let arguments = AssistantArguments(json)
        if let tool = AssistantToolCatalog.tool(named: name) {
            try arguments.rejectUnknown(allowed: tool.argumentNames)
        }
        switch name {
        case "begin_upload":
            guard let size = try arguments.int("size", in: 0...Int.max) else {
                throw AssistantToolError.invalid("size is required: the file's size in bytes.")
            }
            let upload = try uploads.begin(
                fileName: try arguments.requiredString("file_name"),
                size: Int64(size),
                sha256: try arguments.string("sha256")
            )
            return ([
                "upload_id": .string(upload.id),
                "chunk_bytes": .int(AssistantUploadStore.suggestedChunkBytes),
                "expires_in_hours": .int(Int(AssistantUploadStore.lifetime / 3600)),
            ], "Started uploading “\(upload.fileName)” (\(AssistantUploadStore.text(upload.expectedBytes)))")
        case "upload_chunk":
            let id = try arguments.requiredString("upload_id")
            guard let offset = try arguments.int("offset", in: 0...Int.max) else {
                throw AssistantToolError.invalid("offset is required: the bytes sent so far.")
            }
            let encoded = try arguments.requiredString("content_base64")
            guard let data = Data(base64Encoded: encoded, options: .ignoreUnknownCharacters) else {
                throw AssistantToolError.invalid("content_base64 isn't valid base64.")
            }
            let upload = try uploads.append(data, at: Int64(offset), to: id)
            return ([
                "upload_id": .string(id),
                "received_bytes": .number(Double(upload.receivedBytes)),
                "remaining_bytes": .number(Double(upload.expectedBytes - upload.receivedBytes)),
            ], nil)
        case "finish_upload":
            let finished = try uploads.finish(try arguments.requiredString("upload_id"), sha256: try arguments.string("sha256"))
            return ([
                "upload_id": .string(finished.id),
                "file_name": .string(finished.fileName),
                "bytes": .number(Double(finished.bytes)),
                "sha256": .string(finished.sha256),
                "next": "Pass upload_id to attach_file, file_correspondence, bulk_attach (files[].upload_id), plan_import or import_requests.",
            ], "Received “\(finished.fileName)” (\(AssistantUploadStore.text(finished.bytes)), SHA-256 checked)")
        case "cancel_upload":
            let id = try arguments.requiredString("upload_id")
            uploads.cancel(id)
            return (["cancelled": .string(id)], nil)
        default:
            throw AssistantToolError.notFound("No upload tool named \(name).")
        }
    }

    /// A finished upload named by `upload_id`, checked but not taken.
    func finishedUpload(_ arguments: AssistantArguments, key: String = "upload_id") throws -> AssistantUploadStore.Finished? {
        guard let id = try arguments.string(key) else { return nil }
        return try uploads.finished(id)
    }
}
