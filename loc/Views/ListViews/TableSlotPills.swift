//
//  TableSlotPills.swift
//  loc
//
//  DUMB Component: a horizontally scrolling row of bookable time pills under a place tile.
//  When multiple seating types exist at the same time, shows the seating type so options stay distinct.
//  Tapping a pill hands off to the booking page; nothing is booked in-app.
//

import SwiftUI

struct TableSlotPills: View {
    let slots: [TableSlot]
    let timeText: (Int) -> String
    let onTap: () -> Void

    private var duplicateTimes: Set<String> {
        var counts: [String: Int] = [:]
        for slot in slots {
            counts[slot.time, default: 0] += 1
        }
        return Set(counts.filter { $0.value > 1 }.keys)
    }

    var body: some View {
        let multi = duplicateTimes
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(slots) { slot in
                    Button(action: onTap) {
                        HStack(spacing: 4) {
                            Text(slot.minutes.map(timeText) ?? slot.time)
                                .font(.caption.weight(.semibold))
                                .foregroundColor(Color.mesaAccent)
                            if multi.contains(slot.time), !slot.normalizedType.isEmpty {
                                Text(slot.normalizedType)
                                    .font(.caption2.weight(.medium))
                                    .foregroundColor(.secondary)
                                    .lineLimit(1)
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(Color.mesaAccent.opacity(0.12)))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("list.tile.tableTime")
                }
            }
        }
    }
}
