//
//  PlaceTimesSection.swift
//  loc
//
//  DUMB view: prominent "Tables" section for a place with a Resy or OpenTable entry.
//  Header row pairs the "Tables" title with party-size and day menus; below sits a scrollable row
//  of bookable time chips (showing seating type when provided). Tapping any time opens the provider's
//  booking page. Loading is shimmer chips only; a failure is one quiet line with Retry.
//

import SwiftUI

struct PlaceTimesSection: View {
    @ObservedObject var viewModel: PlaceTimesViewModel
    /// Set to false when embedded inside a sheet whose own header already titles the section.
    var showsTitle: Bool = true

    private let compactChipHeight: CGFloat = 38
    private let detailedChipHeight: CGFloat = 48

    var body: some View {
        if viewModel.isVisible {
            VStack(alignment: .leading, spacing: 10) {
                headerRow
                content
            }
            .padding(.bottom, 16)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("place.times")
        }
    }

    // MARK: - Header & Controls

    private var headerRow: some View {
        HStack(spacing: 8) {
            if showsTitle {
                Text("Tables")
                    .font(.headline.weight(.bold))
                    .foregroundColor(.primary)
                Spacer(minLength: 4)
            }

            Menu {
                Picker("Party size", selection: Binding(get: { viewModel.selection.partySize },
                                                        set: { viewModel.setPartySize($0) })) {
                    ForEach(Array(PlaceTimesSelection.partySizeRange), id: \.self) { size in
                        Text(PlaceTimesSelection.partyLabel(size)).tag(size)
                    }
                }
            } label: {
                menuLabel(icon: "person.2.fill", text: viewModel.selectedPartyLabel)
            }
            .accessibilityIdentifier("place.times.party")

            Menu {
                Picker("Day", selection: Binding(get: { viewModel.selection.day },
                                                 set: { viewModel.setDay($0) })) {
                    ForEach(viewModel.dayOptions, id: \.self) { day in
                        Text(viewModel.dayLabel(day)).tag(day)
                    }
                }
            } label: {
                menuLabel(icon: "calendar", text: viewModel.selectedDayLabel)
            }
            .accessibilityIdentifier("place.times.date")

            if !showsTitle {
                Spacer(minLength: 0)
            }
        }
    }

    /// A compact pill showing a menu's current choice.
    private func menuLabel(icon: String, text: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .medium))
            Text(text)
                .font(.system(size: 13, weight: .semibold))
                .lineLimit(1)
            Image(systemName: "chevron.down")
                .font(.system(size: 9, weight: .bold))
                .foregroundColor(.secondary)
        }
        .foregroundColor(.primary)
        .padding(.horizontal, 10)
        .frame(height: 32)
        .background(RoundedRectangle(cornerRadius: 9).fill(Color(.systemGray6)))
        .overlay(RoundedRectangle(cornerRadius: 9).stroke(Color(.systemGray4), lineWidth: 0.5))
    }

    // MARK: - Content

    @ViewBuilder
    private var content: some View {
        switch viewModel.phase {
        case .hidden:
            EmptyView()
        case .loading:
            loadingChips
        case .times(let providers):
            VStack(alignment: .leading, spacing: 8) {
                ForEach(providers) { providerTimes in
                    providerRow(providerTimes)
                }
            }
        case .passed, .none:
            VStack(alignment: .leading, spacing: 6) {
                Text(viewModel.emptyText)
                    .font(.footnote)
                    .foregroundColor(.secondary)
                if viewModel.offersTomorrow {
                    quietButton("See tomorrow", id: "place.times.tomorrow") { viewModel.showTomorrow() }
                }
            }
        case .failed:
            HStack(spacing: 10) {
                Text("Times unavailable right now.")
                    .font(.footnote)
                    .foregroundColor(.secondary)
                quietButton("Retry", id: "place.times.retry") { viewModel.retry() }
            }
        }
    }

    /// Placeholder chips while a fetch is in flight.
    private var loadingChips: some View {
        HStack(spacing: 8) {
            ForEach(0..<4, id: \.self) { _ in
                RoundedRectangle(cornerRadius: 12)
                    .fill(SkeletonStyle.base)
                    .frame(width: 84, height: detailedChipHeight)
            }
        }
        .shimmering()
        .accessibilityHidden(true)
        .accessibilityIdentifier("place.times.loading")
    }

    /// The provider's logo followed by its scrollable time chips (with seating type when available).
    private func providerRow(_ providerTimes: PlaceProviderTimes) -> some View {
        let hasSeatingTypes = providerTimes.slots.contains { !$0.normalizedType.isEmpty }
        let height = hasSeatingTypes ? detailedChipHeight : compactChipHeight
        return HStack(spacing: 8) {
            if let asset = providerTimes.logoAssetName {
                Image(asset)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 22, height: 22)
                    .clipShape(RoundedRectangle(cornerRadius: 5))
                    .accessibilityLabel(providerTimes.displayName)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(providerTimes.slots) { slot in
                        Button { viewModel.openBooking(providerTimes) } label: {
                            VStack(spacing: 2) {
                                Text(slot.minutes.map(PlaceTimesSelection.timeLabel) ?? slot.time)
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundColor(Color.mesaAccent)
                                if !slot.normalizedType.isEmpty {
                                    Text(slot.normalizedType)
                                        .font(.system(size: 11, weight: .medium))
                                        .foregroundColor(.secondary)
                                        .lineLimit(1)
                                }
                            }
                            .padding(.horizontal, 12)
                            .frame(minWidth: 74, minHeight: height, maxHeight: height)
                            .background(RoundedRectangle(cornerRadius: 12).fill(Color.mesaAccent.opacity(0.11)))
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Opens \(providerTimes.displayName)")
                        .accessibilityIdentifier("place.times.slot")
                    }
                }
            }
        }
    }

    /// A small text button used for Retry and See tomorrow.
    private func quietButton(_ title: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.footnote.weight(.semibold))
                .foregroundColor(Color.mesaAccent)
                .padding(.vertical, 6)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }
}
