//
//  PlaceHoursRow.swift
//  loc
//
//  Hours row on place detail: today's status line with a status dot; tapping expands the full week inline.
//

import SwiftUI

struct PlaceHoursRow: View {
    let hours: PlaceDetailInfoRows.Hours
    let isExpanded: Bool
    let week: [DayHours]
    let onToggle: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PlaceInfoRowView(
                text: hours.summary,
                trailingSystemImage: hours.canExpand ? (isExpanded ? "chevron.up" : "chevron.down") : nil,
                onTap: hours.canExpand ? onToggle : nil
            ) {
                Circle().fill(dotColor).frame(width: 8, height: 8)
            }
            .accessibilityIdentifier("place.detail.hours")
            if isExpanded {
                weekList
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: isExpanded)
    }

    /// Day names with their hours, today in bold.
    private var weekList: some View {
        VStack(spacing: 4) {
            ForEach(Array(week.enumerated()), id: \.offset) { _, day in
                HStack {
                    Text(day.day)
                    Spacer(minLength: 8)
                    Text(day.hours)
                }
                .font(.system(size: 12, weight: day.isToday ? .semibold : .regular))
                .foregroundColor(day.isClosed ? .gray : .primary)
            }
        }
        .padding(.leading, 28)
        .padding(.bottom, 8)
        .accessibilityIdentifier("place.detail.hours.week")
    }

    private var dotColor: Color {
        switch hours.tone {
        case .open: return .green
        case .caution: return .orange
        case .closed: return .red
        case .neutral: return .gray
        }
    }
}
