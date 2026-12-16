//
//  PrintJobOptionsView.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The options in the print panel: the Settings → Printing choices that
//  most often change from one print to the next, edited for this job only.
//

import SwiftUI

struct PrintJobOptionsView: View {
    @Bindable var model: PrintJobModel
    var changed: () -> Void

    var body: some View {
        Form {
            Picker("Confidentiality", selection: $model.profile.confidentiality) {
                ForEach(ConfidentialityPreset.allCases) { Text($0.displayName).tag($0) }
            }
            if model.profile.confidentiality == .custom {
                TextField("Banner text", text: $model.profile.customConfidentiality)
            }
            if model.profile.confidentiality != .none {
                Picker("Banner on", selection: $model.profile.confidentialityPlacement) {
                    ForEach(BannerPlacement.allCases) { Text($0.displayName).tag($0) }
                }
            }
            Toggle("Watermark", isOn: $model.profile.watermarkEnabled)
            if model.profile.watermarkEnabled {
                TextField("Watermark text", text: $model.profile.watermarkText)
            }
            Toggle("Page IDs (Bates)", isOn: $model.profile.batesEnabled)
            if model.profile.batesEnabled {
                HStack {
                    TextField("Prefix", text: $model.profile.batesPrefix)
                    TextField("Start at", value: $model.profile.batesStart, format: .number.grouping(.never))
                        .frame(width: 90)
                }
            }
            Picker("Page numbers", selection: $model.profile.pageNumbers) {
                ForEach(PageNumberStyle.allCases) { Text($0.displayName).tag($0) }
            }
            Picker("Date stamp", selection: $model.profile.dateStamp) {
                ForEach(PrintDateStyle.allCases) { Text($0.displayName).tag($0) }
            }
            Picker("Paper", selection: $model.profile.paper) {
                ForEach(PrintPaperSize.allCases) { Text($0.displayName).tag($0) }
            }
            Toggle("Letterhead", isOn: $model.profile.showLetterhead)
            if model.job.hasSections {
                Toggle("Include correspondence text", isOn: $model.profile.sections.correspondenceBodies)
                Toggle("Include my notes", isOn: $model.profile.sections.notes)
                Toggle("Withhold the text of private notes", isOn: $model.profile.redactPrivateNotes)
                    .disabled(!model.profile.sections.notes)
                Toggle("Include tags and assignee", isOn: $model.profile.sections.internalTags)
            }
        }
        .formStyle(.columns)
        .controlSize(.small)
        .padding(12)
        .onChange(of: model.profile) { changed() }
    }
}
