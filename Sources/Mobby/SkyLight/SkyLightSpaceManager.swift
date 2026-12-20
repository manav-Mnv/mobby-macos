import AppKit
import CoreFoundation
import Foundation

/// Safe wrapper managing a single elevated private Space while the macOS Lock Screen is active.
/// Automatically tears down on unlock so desktop Spaces are never occluded.
@MainActor
final class SkyLightSpaceManager: LockScreenPresenter {
    private let symbols: SkyLightSymbols
    private var connectionID: UInt32 = 0
    private var spaceID: UInt64 = 0
    private var delegatedWindowNumbers: [NSNumber] = []

    var isSupported: Bool { symbols.isAvailable }
    var unavailableReason: String? {
        symbols.isAvailable
            ? nil
            : "Missing SkyLight symbols: \(symbols.missingSymbols.joined(separator: ", "))"
    }

    init(symbols: SkyLightSymbols = .shared) {
        self.symbols = symbols
    }

    /// Creates/reuses the elevated Lock Screen Space and delegates the provided windows into it.
    /// Returns `true` if delegation succeeded.
    @discardableResult
    func attachWindows(_ windows: [NSWindow]) -> Bool {
        guard symbols.isAvailable,
              let mainConn = symbols.mainConnectionID,
              let create = symbols.spaceCreate,
              let setLevel = symbols.spaceSetAbsoluteLevel,
              let show = symbols.showSpaces,
              let addRemove = symbols.addWindowsAndRemoveFromSpaces else {
            return false
        }

        if connectionID == 0 {
            connectionID = mainConn()
        }
        guard connectionID != 0 else { return false }

        if spaceID == 0 {
            // Flag `1` corresponds to a standard unmanaged space allocation.
            let created = create(connectionID, 1, nil)
            guard created != 0 else { return false }
            spaceID = created
            _ = setLevel(connectionID, spaceID, SkyLightSymbols.lockScreenAbsoluteLevel)
        }

        let windowNumbers = windows
            .map { NSNumber(value: $0.windowNumber) }
            .filter { $0.intValue > 0 }
        guard !windowNumbers.isEmpty else { return false }

        let spaceArray = [NSNumber(value: spaceID)] as CFArray
        show(connectionID, spaceArray)
        let err = addRemove(connectionID, windowNumbers as CFArray, spaceArray, nil)
        guard err == 0 else { return false }
        delegatedWindowNumbers = windowNumbers
        return true
    }

    /// Refreshes space visibility after external monitor hot-plug or wake while locked.
    func refreshActiveSpace() {
        guard symbols.isAvailable,
              connectionID != 0,
              spaceID != 0,
              let show = symbols.showSpaces else {
            return
        }
        show(connectionID, [NSNumber(value: spaceID)] as CFArray)
    }

    /// Tears down the elevated Space and releases tracked windows immediately on unlock.
    func detachAndDestroy() {
        guard connectionID != 0, spaceID != 0 else {
            delegatedWindowNumbers.removeAll()
            return
        }

        let spaceArray = [NSNumber(value: spaceID)] as CFArray
        if !delegatedWindowNumbers.isEmpty, let addRemove = symbols.addWindowsAndRemoveFromSpaces {
            _ = addRemove(connectionID, delegatedWindowNumbers as CFArray, nil, spaceArray)
        }
        symbols.hideSpaces?(connectionID, spaceArray)
        symbols.spaceDestroy?(connectionID, spaceID)

        spaceID = 0
        delegatedWindowNumbers.removeAll()
    }
}
