//
//  ListPlacesScrollView.swift
//  loc
//
//  Places of the map-first list sheet, rendered as large square photo tiles.
//  Collapsed (peek) detent: one horizontal row of tiles. Half/full: a 2-column grid
//  matching the pre-map-first list popup. Handles shimmer skeletons, empty state, pagination
//  and scrolling a tile into view when its pin is tapped. All actions are closures.
//

import SwiftUI

struct ListPlacesScrollView: View {
    let places: [LightweightPlace]
    let isLoadingInitial: Bool
    let isLoadingMore: Bool
    let showAddedBy: Bool
    let focusedPlaceId: String?
    let scrollRequest: ListMapSheetViewModel.ScrollRequest?
    let locationText: (String) -> String?
    let onRowAppear: (LightweightPlace) -> Void
    let onLoadMore: () -> Void
    let onSelect: (LightweightPlace) -> Void
    let onOpenDetail: (LightweightPlace) -> Void
    /// Optional destructive action (own lists only).
    let onRemove: ((String) -> Void)?
    /// Shows the tag chips (All, Sushi, Coffee, ...) above the places. Off for the map's "Places here" sheet.
    var showsTypeFilter: Bool = false
    /// The list being shown; with `showsTypeFilter` it lets the chips cover every place in the list.
    var listId: String? = nil
    /// Loads every remaining place of the list so a selected chip shows all of its matches.
    var onLoadAll: (() async -> Void)? = nil
    /// Whether any place in the list can be reserved; "Find a table" stays hidden when false.
    /// Nil (the default) looks it up for `listId`, and keeps the button hidden until the answer is known.
    var hasReservablePlaces: Bool? = nil
    /// When set, the "Find a table" button is hosted by the caller's header: receives its action while it should show, nil otherwise.
    var onHeaderFindTable: (((() -> Void)?) -> Void)? = nil

    @StateObject private var filterVM = ListTypeFilterViewModel()
    @StateObject private var findTableVM = FindTableViewModel()
    @State private var lookedUpReservable: Bool?
    @State private var resyPlaceIds: Set<String> = []
    @State private var quickTablesPlace: LightweightPlace?
    @ObservedObject private var sheetVM = ListMapSheetViewModel.shared

    static let rowTileSize: CGFloat = 150

    private let columns = [
        GridItem(.flexible(), spacing: 12, alignment: .top),
        GridItem(.flexible(), spacing: 12, alignment: .top)
    ]

    private var isCollapsed: Bool { sheetVM.detent == .peek }

    /// Side of a square tile in points, used to warm images at the size the tiles will request.
    private var tileSide: CGFloat {
        isCollapsed ? Self.rowTileSize : ListTypeFilterViewModel.gridTileSide(screenWidth: UIScreen.main.bounds.width)
    }

    /// Whether "Find a table" applies here: a full list (not "Places here") and the backend offers it.
    private var showsFindTable: Bool { showsTypeFilter && listId != nil && (hasReservablePlaces ?? lookedUpReservable) == true && findTableVM.isOffered }

    /// Whether the entry button should show: until a search is running (then the status bar and chip take over).
    private var showsFindTableButton: Bool { showsFindTable && !findTableVM.isActive }

    /// The filled button inline above the chips; hidden when the caller's header hosts it.
    @ViewBuilder
    private var findTableButton: some View {
        if showsFindTableButton && onHeaderFindTable == nil {
            FindTableButton(onTap: { findTableVM.presentForm() })
        }
    }

    /// The chip row, or nothing when filtering is off or the list has too few tags.
    @ViewBuilder
    private func typeFilterRow(display: ListTypeFilterViewModel.Display) -> some View {
        if display.showsFilterRow {
            ListTypeFilterRow(
                chips: display.chips,
                isSelected: { filterVM.isSelected($0) },
                onSelect: { chip in withAnimation(.easeInOut(duration: 0.2)) { filterVM.handleChipTap(chip) } },
                isSearching: filterVM.isSearching,
                searchQuery: Binding(get: { filterVM.searchQuery }, set: { filterVM.setSearchQuery($0) }),
                onBeginSearch: { filterVM.beginSearch() },
                onClearOrCloseSearch: { filterVM.clearOrCloseSearch() },
                onCollapseSearch: { filterVM.endSearch() },
                showsFindTable: showsFindTable && findTableVM.isActive,
                isFindTableActive: findTableVM.isActive,
                onFindTable: { findTableVM.presentForm() }
            )
            .padding(.vertical, 4)
        }
    }

    /// The table-search status line (checking / results summary) with its way back to the full list.
    @ViewBuilder
    private var findTableStatusBar: some View {
        if findTableVM.showsSearchShimmer {
            FindTableStatusBar(isShimmering: true, progress: findTableVM.progress, onExit: { findTableVM.exit() })
        } else if let summary = findTableVM.resultsSummary {
            FindTableStatusBar(text: summary, onExit: { findTableVM.exit() })
        }
    }

    /// The error or empty state of a table search; nil while loading or when there are tables to show.
    @ViewBuilder
    private var findTableMessage: some View {
        if case .failed = findTableVM.state {
            FindTableMessageView(title: "Couldn't check right now", detail: "Table availability is unavailable at the moment.",
                                 primaryTitle: "Try again",
                                 onPrimary: { if let listId { findTableVM.retry(listId: listId) } },
                                 onExit: { findTableVM.exit() })
        } else {
            FindTableMessageView(title: "No tables found", detail: "Nothing open for \(findTableVM.partySize) · \(findTableVM.selectionSummary).",
                                 primaryTitle: "Change search", onPrimary: { findTableVM.presentForm() },
                                 onExit: { findTableVM.exit() })
        }
    }

    /// Whether the table search ended with nothing to show (an error, or no place with tables).
    private var findTableShowsMessage: Bool {
        if case .failed = findTableVM.state { return true }
        return findTableVM.hasNoTables
    }

    /// The chip row and table-search status as their own row above the places, on an opaque sheet-colored background so tiles never sit under it.
    private func filterHeader(display: ListTypeFilterViewModel.Display) -> some View {
        VStack(spacing: 6) {
            findTableButton
            typeFilterRow(display: display)
            findTableStatusBar
        }
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity)
        .background(Color(.systemBackground))
        .zIndex(1)
    }

    /// Opens the "Find a table" form when Explore asked for it for this list, and consumes the request only
    /// once the form is confirmed on screen (a torn-down or too-early instance leaves it for the next one).
    /// Does not wait for the reservable-places lookup: the user already asked to find a table, and the form
    /// (party, day, window) does not need that result or the list's places.
    private func openFindTableIfRequested() async {
        guard findTableVM.isOffered, let listId, sheetVM.hasFindTableRequest(for: listId) else { return }
        guard await findTableVM.presentFormWhenHostSettled(listId: listId), !Task.isCancelled else { return }
        sheetVM.completeFindTableRequest(for: listId)
    }

    private func isSelected(_ place: LightweightPlace) -> Bool {
        guard let focusedPlaceId else { return false }
        return focusedPlaceId.caseInsensitiveCompare(place.place_id) == .orderedSame
    }

    var body: some View {
        // Chips, de-duplicated tiles and load-more ids are memoized in the view model: computed once per render.
        let listDisplay = filterVM.display(for: places, filtersByType: showsTypeFilter)
        let display = findTableVM.scopeIds.map { listDisplay.narrowed(toPlaceIds: $0) } ?? listDisplay
        return ScrollViewReader { proxy in
            VStack(spacing: 0) {
                filterHeader(display: display)
                Group {
                if places.isEmpty && !isLoadingInitial {
                    Text("No places in this list")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 40)
                } else if findTableShowsMessage {
                    findTableMessage
                } else if display.tiles.isEmpty && !isLoadingInitial && !filterVM.isLoadingMatches && !findTableVM.isActive {
                    ListFilterEmptyState(loadFailed: filterVM.matchesLoadFailed, message: filterVM.hasSearchQuery ? "No places match your search" : nil) {
                        Task { await filterVM.loadMatchesIfNeeded(loaded: { places }, loadAll: { await onLoadAll?() }) }
                    }
                } else if isCollapsed {
                    ScrollView(.horizontal, showsIndicators: false) {
                        LazyHStack(alignment: .top, spacing: 12) {
                            content(display, tileWidth: Self.rowTileSize)
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 12)
                    }
                    .transition(.opacity)
                } else {
                    ScrollView {
                        LazyVGrid(columns: columns, spacing: 16) {
                            content(display, tileWidth: nil)
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 32)
                    }
                    .transition(.opacity)
                }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
            .sheet(isPresented: $findTableVM.isFormPresented) {
                FindTableSheet(viewModel: findTableVM, onSearch: { if let listId { findTableVM.search(listId: listId, scope: filterVM.findTableScope(loaded: places)) } })
                    .onAppear { findTableVM.formDidAppear() }
            }
            .sheet(item: $quickTablesPlace) { place in
                PlaceQuickTablesSheet(place: place, onOpenPlace: { onOpenDetail(place) })
            }
            // Results cover the whole list, so make sure every place is loaded before narrowing the tiles and map.
            .onChange(of: findTableVM.scopeIds) { old, ids in
                guard old == nil, ids != nil else { return }
                Task { await onLoadAll?() }
            }
            .onChange(of: listId) { _, _ in findTableVM.exit() }
            .task(id: listId) {
                guard let listId else { return }
                resyPlaceIds = []
                if hasReservablePlaces == nil { lookedUpReservable = nil }
                if let ids = await ExploreListsService.shared.resyPlaceIds(inList: listId) {
                    resyPlaceIds = ids
                    if hasReservablePlaces == nil { lookedUpReservable = !ids.isEmpty }
                } else if hasReservablePlaces == nil {
                    lookedUpReservable = true
                }
            }
            .onChange(of: showsFindTableButton, initial: true) { _, shows in
                onHeaderFindTable?(shows ? { findTableVM.presentForm() } : nil)
            }
            // Opened from Explore's "Find a table": show the form (Tonight, party of 2 by default) as soon as this list is up.
            // Keyed on the request and list, not on the reservable lookup, so the form is not blocked on a network fetch.
            .task(id: "\(String(describing: sheetVM.findTableRequest))-\(listId ?? "")") { await openFindTableIfRequested() }
            .animation(.easeInOut(duration: 0.3), value: findTableVM.scopeIds)
            .animation(.easeInOut(duration: 0.25), value: isCollapsed)
            // A narrower filter may leave too few tiles to scroll; ask for the next page so more can match.
            .onChange(of: filterVM.selection) { _, _ in
                filterVM.beginLoadingMatchesIfNeeded(loaded: places)
                filterVM.prefetchImages(for: display.tiles, tileSide: tileSide)
                if filterVM.mayHaveUnloadedMatches(loaded: places) { onLoadMore() }
                Task { await filterVM.loadMatchesIfNeeded(loaded: { places }, loadAll: { await onLoadAll?() }) }
            }
            // Typing narrows the list instantly from memory; paging in unloaded matches waits for a pause in typing.
            .onChange(of: filterVM.searchQuery) { _, _ in filterVM.beginLoadingMatchesIfNeeded(loaded: places) }
            .task(id: filterVM.searchQuery) {
                guard filterVM.hasSearchQuery else { return }
                try? await Task.sleep(nanoseconds: 300_000_000)
                guard !Task.isCancelled else { return }
                filterVM.prefetchImages(for: display.tiles, tileSide: tileSide)
                if filterVM.mayHaveUnloadedMatches(loaded: places) { onLoadMore() }
                Task { await filterVM.loadMatchesIfNeeded(loaded: { places }, loadAll: { await onLoadAll?() }) }
            }
            .task(id: places.count) {
                guard showsTypeFilter, let listId else { return }
                await filterVM.refreshTagSource(listId: listId, loaded: places)
                // The whole-list index may arrive after a chip was tapped; load that chip's missing places now.
                // Unstructured: a changing place count restarts this task and must not cancel the network load.
                Task { await filterVM.loadMatchesIfNeeded(loaded: { places }, loadAll: { await onLoadAll?() }) }
            }
            .onAppear {
                for p in places { if let la = p.latitude, let lo = p.longitude {
                    PlaceTimeZoneCache.shared.registerCoordinate(placeId: p.place_id, latitude: la, longitude: lo)
                } }
                PlaceHoursStore.shared.prefetch(places.map(\.place_id))
            }
            .onChange(of: places.count) { _, _ in
                PlaceHoursStore.shared.prefetch(places.map(\.place_id))
                if filterVM.selection != nil { filterVM.prefetchImages(for: display.tiles, tileSide: tileSide) }
            }
            // The map behind the sheet and the header count follow the selected chip.
            .onChange(of: display.scopeIds) { _, ids in sheetVM.setChipScope(ids) }
            .onDisappear { sheetVM.setChipScope(nil) }
            .onChange(of: scrollRequest) { _, request in
                guard let request else { return }
                scroll(proxy, to: request.placeId, delay: 250_000_000)
            }
            .onChange(of: isCollapsed) { _, _ in
                // Keep the selected tile visible when the layout switches between row and grid.
                if let focusedPlaceId {
                    scroll(proxy, to: focusedPlaceId, delay: 350_000_000)
                }
            }
        }
    }

    private func scroll(_ proxy: ScrollViewProxy, to placeId: String, delay: UInt64) {
        let anchor: UnitPoint = .center
        Task {
            try? await Task.sleep(nanoseconds: delay)
            withAnimation(.easeInOut(duration: 0.3)) {
                proxy.scrollTo(placeId, anchor: anchor)
            }
        }
    }

    @ViewBuilder
    private func content(_ display: ListTypeFilterViewModel.Display, tileWidth: CGFloat?) -> some View {
        if places.isEmpty || findTableVM.isLoading || (findTableVM.isActive && display.tiles.isEmpty) {
            ForEach(0..<6, id: \.self) { _ in
                ListPlaceTileSkeleton(width: tileWidth)
            }
        } else {
            ForEach(display.tiles) { place in
                let tileAvailability = findTableVM.availability(for: place.place_id)
                let canCheckTables = resyPlaceIds.contains(place.place_id.lowercased()) && tileAvailability == nil
                ListPlaceTileView(
                    place: place,
                    locationText: locationText(place.place_id),
                    isSelected: isSelected(place),
                    showAddedBy: showAddedBy,
                    width: tileWidth,
                    availability: tileAvailability,
                    timeText: { findTableVM.timeText(minutes: $0) },
                    onSlotTap: { if let found = tileAvailability { findTableVM.openBooking(for: found) } },
                    onCheckTables: canCheckTables ? { quickTablesPlace = place } : nil,
                    onTap: { onSelect(place) }
                )
                .id(place.place_id)
                .transition(.opacity)
                .contextMenu {
                    Button {
                        onOpenDetail(place)
                    } label: {
                        Label("Open place", systemImage: "arrow.up.right")
                    }
                    if resyPlaceIds.contains(place.place_id.lowercased()) {
                        Button {
                            quickTablesPlace = place
                        } label: {
                            Label("Check tables", systemImage: "fork.knife")
                        }
                    }
                    if let onRemove {
                        Button(role: .destructive) {
                            onRemove(place.place_id)
                        } label: {
                            Label("Remove from list", systemImage: "trash")
                        }
                    }
                }
                .onAppear {
                    onRowAppear(place)
                    if display.loadMoreTriggerIds.contains(place.place_id.lowercased()) {
                        onLoadMore()
                    }
                }
            }
            // Skeletons only stand in for matches that are still loading, never for tiles already in memory.
            ForEach(0..<max(isLoadingMore ? 2 : 0, filterVM.pendingSkeletonCount(loaded: places)), id: \.self) { _ in
                ListPlaceTileSkeleton(width: tileWidth)
            }
        }
    }
}

// MARK: - Tile

/// Large square photo tile: rounded photo (or colored placeholder), name and a short meta line below.
/// Selected tiles get an accent ring. Tap once to select/center the pin, again to open the place.
struct ListPlaceTileView: View {
    let place: LightweightPlace
    let locationText: String?
    let isSelected: Bool
    let showAddedBy: Bool
    /// Fixed width for the horizontal row; nil fills the grid column.
    let width: CGFloat?
    /// Table availability to show as time pills under the tile (table search results only).
    var availability: PlaceTableAvailability? = nil
    var timeText: ((Int) -> String)? = nil
    var onSlotTap: (() -> Void)? = nil
    /// Quick per-place table lookup action for Resy places (nil when unsupported or search slots are already shown).
    var onCheckTables: (() -> Void)? = nil
    let onTap: () -> Void

    private let radius: CGFloat = 12
    @ObservedObject private var hoursStore = PlaceHoursStore.shared

    var body: some View {
        // Compute hours state once per render (it was evaluated three times per tile).
        let hoursState = hoursStore.state(for: place.place_id)
        return VStack(alignment: .leading, spacing: 6) {
            Color.clear
                .aspectRatio(1, contentMode: .fit)
                .overlay(
                    GeometryReader { geo in
                        ListPlaceThumbnail(place: place, size: geo.size.width, cornerRadius: radius, showsShadow: false)
                    }
                )
                .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
                .overlay(alignment: .bottomLeading) {
                    if let state = hoursState {
                        OpenNowPill(isOpen: state.isOpen)
                            .padding(7)
                    }
                }
                .overlay(alignment: .bottomTrailing) {
                    if let onCheckTables {
                        Button(action: onCheckTables) {
                            HStack(spacing: 4) {
                                Image(systemName: "fork.knife")
                                    .font(.system(size: 10, weight: .semibold))
                                Text("Tables")
                                    .font(.caption2.weight(.semibold))
                            }
                            .foregroundColor(.white)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(Color.mesaAccent.opacity(0.92)))
                        }
                        .buttonStyle(.plain)
                        .padding(7)
                        .accessibilityLabel("Check tables for \(LightweightPlace.displayName(place.name))")
                        .accessibilityIdentifier("list.tile.tables")
                    }
                }
                .overlay(
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .stroke(isSelected ? Color.mesaAccent : Color.gray.opacity(0.15),
                                lineWidth: isSelected ? 3 : 1)
                )
                // Shadow is cast by a plain rounded rect behind the photo (cheap, known shape) instead of by the
                // clipped photo/overlay stack, which forced an offscreen render pass per tile while scrolling.
                .background(
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .fill(Color(.systemBackground))
                        .shadow(color: Color.black.opacity(isSelected ? 0.16 : 0.07), radius: isSelected ? 8 : 5, x: 0, y: 3)
                )
                .scaleEffect(isSelected ? 1.0 : 0.985)

            VStack(alignment: .leading, spacing: 2) {
                Text(LightweightPlace.displayName(place.name))
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .foregroundColor(.primary)
                    .lineLimit(1)
                // Every line is always laid out (blank when missing) so all tiles in a row
                // are the same height and the grid stays aligned.
                if let state = hoursState {
                    // Glanceable status line: "Open · Closes 10 PM" / "Closed · Opens 9 AM".
                    HStack(spacing: 4) {
                        Text(state.isOpen ? "Open" : "Closed")
                            .fontWeight(.semibold)
                            .foregroundColor(state.isOpen ? .green : .secondary)
                        if let change = PlaceHours.changeText(for: state, timeZone: hoursStore.timeZone(for: place.place_id)) {
                            Text("· \(change)").foregroundColor(.secondary)
                        }
                    }
                    .font(.caption)
                    .lineLimit(1)
                } else {
                    Text(" ").font(.caption).lineLimit(1).accessibilityHidden(true)
                }
                Text(meta ?? " ")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                if let availability, let timeText, let onSlotTap {
                    TableSlotPills(slots: availability.sortedSlots, timeText: timeText, onTap: onSlotTap)
                        .padding(.top, 2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .padding(.horizontal, 2)
        }
        .frame(width: width)
        .frame(maxWidth: width == nil ? .infinity : nil, alignment: .topLeading)
        .contentShape(Rectangle())
        .onTapGesture(perform: onTap)
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: isSelected)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(isSelected ? AccessibilityTraits([.isButton, .isSelected]) : AccessibilityTraits.isButton)
    }

    private var meta: String? {
        if showAddedBy, let addedBy = place.added_by_name, !addedBy.isEmpty {
            return "Added by \(addedBy)"
        }
        return ListPlaceRowView.subtitle(for: place, locationText: locationText)
    }
}

/// Small "Open" (green dot) / "Closed" pill drawn over a tile photo.
struct OpenNowPill: View {
    let isOpen: Bool

    var body: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(isOpen ? Color.green : Color.white.opacity(0.7))
                .frame(width: 6, height: 6)
            Text(isOpen ? "Open" : "Closed")
                .font(.caption2)
                .fontWeight(.semibold)
                .foregroundColor(.white)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(Capsule().fill(Color.black.opacity(isOpen ? 0.55 : 0.4)))
        .accessibilityLabel(isOpen ? "Open now" : "Closed")
    }
}

/// Shimmer skeleton shaped like `ListPlaceTileView`.
struct ListPlaceTileSkeleton: View {
    let width: CGFloat?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ShimmerView()
                .aspectRatio(1, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            SkeletonBlock(width: 110, height: 13, cornerRadius: 6)
            SkeletonBlock(width: 80, height: 10, cornerRadius: 5)
        }
        .frame(width: width)
        .frame(maxWidth: width == nil ? .infinity : nil, alignment: .topLeading)
        .accessibilityHidden(true)
    }
}
