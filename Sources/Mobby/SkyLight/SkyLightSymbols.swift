import CoreFoundation
import Darwin
import Foundation

/// Completely isolated runtime `dlopen` + `dlsym` loader for private SkyLight Space symbols.
///
/// Never hard-link `/System/Library/PrivateFrameworks/SkyLight.framework`. If Apple renames
/// or removes any symbol in a future macOS release (e.g., macOS 27+), `SkyLightSymbols.shared`
/// cleanly reports `isAvailable == false` so Lock Screen mode disables without crashing.
final class SkyLightSymbols: @unchecked Sendable {
    typealias MainConnectionIDFn = @convention(c) () -> UInt32
    typealias SpaceCreateFn = @convention(c) (UInt32, UInt32, CFDictionary?) -> UInt64
    typealias SpaceDestroyFn = @convention(c) (UInt32, UInt64) -> Void
    typealias SpaceSetAbsoluteLevelFn = @convention(c) (UInt32, UInt64, Int32) -> Int32
    typealias ShowSpacesFn = @convention(c) (UInt32, CFArray) -> Void
    typealias HideSpacesFn = @convention(c) (UInt32, CFArray) -> Void
    /// `CGError SLSSpaceAddWindowsAndRemoveFromSpaces(cid, windows, addToSpaces, removeFromSpaces)`
    typealias AddWindowsAndRemoveFromSpacesFn = @convention(c) (UInt32, CFArray, CFArray?, CFArray?) -> Int32

    static let shared = SkyLightSymbols()

    /// Private absolute Space level placing a Space above the Lock Screen shield layer.
    /// Corresponds to `kSLSSpaceAbsoluteLevelNotificationCenterAtScreenLock` (verify on macOS 26/27 CI/hosts).
    static let lockScreenAbsoluteLevel: Int32 = 400

    private let handle: UnsafeMutableRawPointer?

    let mainConnectionID: MainConnectionIDFn?
    let spaceCreate: SpaceCreateFn?
    let spaceDestroy: SpaceDestroyFn?
    let spaceSetAbsoluteLevel: SpaceSetAbsoluteLevelFn?
    let showSpaces: ShowSpacesFn?
    let hideSpaces: HideSpacesFn?
    let addWindowsAndRemoveFromSpaces: AddWindowsAndRemoveFromSpacesFn?

    var isAvailable: Bool {
        mainConnectionID != nil
            && spaceCreate != nil
            && spaceSetAbsoluteLevel != nil
            && showSpaces != nil
            && addWindowsAndRemoveFromSpaces != nil
    }

    var missingSymbols: [String] {
        var missing: [String] = []
        if mainConnectionID == nil { missing.append("SLSMainConnectionID") }
        if spaceCreate == nil { missing.append("SLSSpaceCreate") }
        if spaceSetAbsoluteLevel == nil { missing.append("SLSSpaceSetAbsoluteLevel") }
        if showSpaces == nil { missing.append("SLSShowSpaces") }
        if addWindowsAndRemoveFromSpaces == nil { missing.append("SLSSpaceAddWindowsAndRemoveFromSpaces") }
        return missing
    }

    private init() {
        let path = "/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight"
        let loaded = dlopen(path, RTLD_NOW)
        self.handle = loaded

        guard let loaded else {
            self.mainConnectionID = nil
            self.spaceCreate = nil
            self.spaceDestroy = nil
            self.spaceSetAbsoluteLevel = nil
            self.showSpaces = nil
            self.hideSpaces = nil
            self.addWindowsAndRemoveFromSpaces = nil
            return
        }

        self.mainConnectionID = Self.resolve(loaded, names: ["SLSMainConnectionID", "CGSMainConnectionID"])
        self.spaceCreate = Self.resolve(loaded, names: ["SLSSpaceCreate", "CGSSpaceCreate"])
        self.spaceDestroy = Self.resolve(loaded, names: ["SLSSpaceDestroy", "CGSSpaceDestroy"])
        self.spaceSetAbsoluteLevel = Self.resolve(loaded, names: ["SLSSpaceSetAbsoluteLevel", "CGSSpaceSetAbsoluteLevel"])
        self.showSpaces = Self.resolve(loaded, names: ["SLSShowSpaces", "CGSShowSpaces"])
        self.hideSpaces = Self.resolve(loaded, names: ["SLSHideSpaces", "CGSHideSpaces"])
        self.addWindowsAndRemoveFromSpaces = Self.resolve(loaded, names: ["SLSSpaceAddWindowsAndRemoveFromSpaces", "CGSSpaceAddWindowsAndRemoveFromSpaces"])
    }

    private static func resolve<T>(_ handle: UnsafeMutableRawPointer, names: [String]) -> T? {
        for name in names {
            if let sym = dlsym(handle, name) {
                return unsafeBitCast(sym, to: T.self)
            }
        }
        return nil
    }
}
