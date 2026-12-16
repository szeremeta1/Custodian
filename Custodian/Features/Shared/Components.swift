//
//  Components.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Small shared building blocks: status badges, deadline pills, tag chips,
//  stat cards, and labeled rows. One vocabulary across the whole app.
//

import SwiftUI

// MARK: - Status badge

struct StatusBadgeView: View {
    @Environment(AppEnvironment.self) private var environment
    let statusKey: String

    var body: some View {
        let catalog = environment.statusCatalog
        Label(catalog.name(for: statusKey), systemImage: catalog.systemImage(for: statusKey))
            .font(.caption.weight(.medium))
            .labelStyle(.titleAndIcon)
            .badgeCapsule(Color(hex: catalog.colorHex(for: statusKey)))
    }
}

// MARK: - Deadline badge

struct DeadlineBadgeView: View {
    let assessment: DeadlineAssessment

    var body: some View {
        if let text = assessment.countdownText {
            Label(text, systemImage: iconName)
                .font(.caption.weight(.medium))
                .badgeCapsule(color)
                .help(helpText)
        }
    }

    /// "The response is 601 business days overdue. Due Jul 2, 2024."
    private var helpText: String {
        let summary = assessment.summaryText ?? ""
        guard let due = assessment.dueDate, !assessment.isChasedWaiting else { return summary }
        return "\(summary) Due \(due.custodianDateText)."
    }

    private var iconName: String {
        if assessment.isChasedWaiting { return "hourglass" }
        if assessment.hasNoLegalDeadline { return "calendar.badge.minus" }
        return switch assessment.urgency {
        case .overdue: "exclamationmark.circle.fill"
        case .dueToday: "clock.badge.exclamationmark"
        case .approaching: "clock"
        default: "calendar"
        }
    }

    private var color: Color {
        switch assessment.urgency {
        case .overdue: .red
        case .dueToday: .orange
        case .approaching: .orange
        case .onTrack: .secondary
        case .none: .secondary
        }
    }
}

// MARK: - Badge capsule

extension View {
    /// The shared badge look: a tinted capsule that always stays on one
    /// line at its natural width. A badge never wraps mid-word or
    /// compresses — when a row runs out of room, `BadgeFlowLayout` moves
    /// the whole badge to the next line instead.
    func badgeCapsule(_ tint: Color) -> some View {
        self
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .foregroundStyle(tint)
            .background(Capsule().fill(tint.opacity(0.14)))
    }
}

// MARK: - Badge flow layout

/// Lays badges out left to right and wraps whole badges onto a new line
/// when the row is full — like tokens in a Mail address field.
struct BadgeFlowLayout: Layout {
    var horizontalSpacing: CGFloat = 6
    var verticalSpacing: CGFloat = 4

    /// Pure placement math, separate from SwiftUI so it can be tested:
    /// the origin of each item, and the total size used.
    nonisolated static func arrange(
        sizes: [CGSize],
        maxWidth: CGFloat,
        horizontalSpacing: CGFloat,
        verticalSpacing: CGFloat
    ) -> (origins: [CGPoint], size: CGSize) {
        var origins: [CGPoint] = []
        var x: CGFloat = 0
        var y: CGFloat = 0
        var lineHeight: CGFloat = 0
        var usedWidth: CGFloat = 0
        for size in sizes {
            if x > 0, x + size.width > maxWidth {
                x = 0
                y += lineHeight + verticalSpacing
                lineHeight = 0
            }
            origins.append(CGPoint(x: x, y: y))
            usedWidth = max(usedWidth, x + size.width)
            x += size.width + horizontalSpacing
            lineHeight = max(lineHeight, size.height)
        }
        return (origins, CGSize(width: usedWidth, height: sizes.isEmpty ? 0 : y + lineHeight))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        return Self.arrange(
            sizes: sizes,
            maxWidth: proposal.width ?? .infinity,
            horizontalSpacing: horizontalSpacing,
            verticalSpacing: verticalSpacing
        ).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        let origins = Self.arrange(
            sizes: sizes,
            maxWidth: bounds.width,
            horizontalSpacing: horizontalSpacing,
            verticalSpacing: verticalSpacing
        ).origins
        for (subview, origin) in zip(subviews, origins) {
            subview.place(
                at: CGPoint(x: bounds.minX + origin.x, y: bounds.minY + origin.y),
                proposal: .unspecified
            )
        }
    }
}

// MARK: - Tag chip

struct TagChipView: View {
    let tag: Tag

    var body: some View {
        Text(tag.displayName)
            .font(.caption)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .foregroundStyle(Color(hex: tag.colorHex))
            .background(Capsule().fill(Color(hex: tag.colorHex).opacity(0.15)))
    }
}

// MARK: - Stat card

struct StatCard: View {
    var title: String
    var value: String
    var systemImage: String
    var tint: Color = .accentColor
    var caption: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: systemImage)
                    .foregroundStyle(tint)
                Text(title)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .help(title)
            }
            .font(.callout)

            // One line at any window width: a long figure shrinks rather
            // than wrapping and making its card taller than its row.
            Text(value)
                .font(.system(.title, design: .rounded, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .contentTransition(.numericText())

            // The caption line is always laid out (blank when there's no
            // caption) so every card in a row is the same height.
            Text(caption ?? " ")
                .font(.caption)
                .foregroundStyle(.tertiary)
                .lineLimit(1)
                .accessibilityHidden(caption == nil)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Labeled row (inspector / detail metadata)

struct LabeledRow: View {
    var label: String
    var value: String

    var body: some View {
        if !value.isEmpty {
            LabeledContent(label) {
                Text(value)
                    .textSelection(.enabled)
                    .multilineTextAlignment(.trailing)
            }
        }
    }
}

// MARK: - Section header used inside detail scroll views

struct DetailSectionHeader: View {
    var title: String
    var systemImage: String? = nil

    var body: some View {
        HStack(spacing: 6) {
            if let systemImage {
                Image(systemName: systemImage)
                    .foregroundStyle(.secondary)
            }
            Text(title)
                .font(.headline)
            Spacer()
        }
    }
}
