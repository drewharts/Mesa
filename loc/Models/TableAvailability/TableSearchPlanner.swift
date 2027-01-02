//
//  TableSearchPlanner.swift
//  loc
//
//  Pure helpers for a streamed "Find a table" search: which places to check (the active chip or search
//  scope, else the whole list), how to split them into request chunks, and how to merge chunk responses.
//

import Foundation

/// What a table search covers: specific places (the active chip or search) or the whole list.
struct TableSearchScope: Equatable {
    /// Lowercased place ids to check, in a stable order.
    let placeIds: [String]
    /// The chip or search text that narrowed the scope ("Sushi"); nil when the whole list is searched.
    let label: String?

    var isEmpty: Bool { placeIds.isEmpty }
}

enum TableSearchPlanner {
    /// Places per request. Matches backend MAX_PLACES on POST /lists/<id>/availability.
    static let chunkSize = 150
    /// Requests in flight at once.
    static let maxConcurrentChunks = 3
    /// The first wave sends small requests (the backend's fast path for 10 or fewer) so results show quickly.
    static let firstChunkSize = 10

    /// Chooses the places to check: the chip/search scope when one is active, else every place of the list
    /// (the whole-list index when known, otherwise the loaded places). Ids are lowercased and de-duplicated.
    /// Displayed places come first, in the order the list shows them; unloaded places follow, sorted.
    static func scope(scopeIds: Set<String>?, label: String?, allIds: Set<String>,
                      displayedIds: [String] = []) -> TableSearchScope {
        let members = Set((scopeIds ?? allIds).map { $0.lowercased() })
        var seen = Set<String>()
        var ordered: [String] = []
        for raw in displayedIds {
            let id = raw.lowercased()
            if members.contains(id), seen.insert(id).inserted { ordered.append(id) }
        }
        ordered += members.subtracting(seen).sorted()
        return TableSearchScope(placeIds: ordered, label: scopeIds == nil ? nil : label)
    }

    /// Splits ids into consecutive chunks: three small ones for the first wave, then at most `chunkSize` each.
    static func chunks(_ ids: [String]) -> [[String]] {
        let first = min(ids.count, firstChunkSize * maxConcurrentChunks)
        return chunks(Array(ids.prefix(first)), size: firstChunkSize)
            + chunks(Array(ids.dropFirst(first)), size: chunkSize)
    }

    /// Splits ids into consecutive chunks of at most `size`.
    static func chunks(_ ids: [String], size: Int) -> [[String]] {
        guard size > 0, !ids.isEmpty else { return [] }
        return stride(from: 0, to: ids.count, by: size).map { Array(ids[$0..<min($0 + size, ids.count)]) }
    }

    /// Merges a chunk's places into the accumulated ones, de-duplicating by place id. A duplicate only replaces
    /// the existing entry when that one could not be checked and the new one could. Order of first arrival is kept.
    static func merge(_ existing: [PlaceTableAvailability], with incoming: [PlaceTableAvailability]) -> [PlaceTableAvailability] {
        var merged = existing
        var indexById = Dictionary(uniqueKeysWithValues: existing.enumerated().map { ($1.id, $0) })
        for place in incoming {
            if let index = indexById[place.id] {
                if !isChecked(merged[index]) && isChecked(place) { merged[index] = place }
            } else {
                indexById[place.id] = merged.count
                merged.append(place)
            }
        }
        return merged
    }

    /// A chunk's tables ordered by their earliest slot, so each arriving batch lands soonest-first.
    static func orderedBySoonest(_ places: [PlaceTableAvailability]) -> [PlaceTableAvailability] {
        places.enumerated().sorted { lhs, rhs in
            let l = lhs.element.sortedSlots.first?.minutes ?? Int.max
            let r = rhs.element.sortedSlots.first?.minutes ?? Int.max
            return l != r ? l < r : lhs.offset < rhs.offset
        }.map(\.element)
    }

    /// True when the provider gave a real answer for the place (tables or none), not an error or unknown.
    private static func isChecked(_ place: PlaceTableAvailability) -> Bool {
        place.status == .available || place.status == .noTables
    }
}
