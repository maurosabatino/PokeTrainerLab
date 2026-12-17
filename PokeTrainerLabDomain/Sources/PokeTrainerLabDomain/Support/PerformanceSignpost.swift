import Foundation
import os

/// Profiler-ready signposts for the expensive paths (catalog load, search
/// filtering, sync, image download/decode). One subsystem so Instruments'
/// Points of Interest / os_signpost instruments show every interval in a
/// single lane: filter subsystem `com.maurosabatino.poketrainerlab`,
/// category `Performance`.
///
/// Deliberately not closure-based (`measure { ... }`): callers pass typed
/// interval state around their own code, including across `await`s, and an
/// interval left open by an early return is visible in review instead of
/// hidden inside a helper. Signposts are near-zero cost when no profiler
/// is attached; they carry no user data, only static interval names.
public enum PerformanceSignpost {
    private static let signposter = OSSignposter(
        subsystem: "com.maurosabatino.poketrainerlab",
        category: "Performance"
    )

    /// Starts an interval. Pair every call with `end(_:_:)` on every exit
    /// path (`defer` where the scope allows it).
    public static func begin(_ name: StaticString) -> OSSignpostIntervalState {
        signposter.beginInterval(name)
    }

    public static func end(_ name: StaticString, _ state: OSSignpostIntervalState) {
        signposter.endInterval(name, state)
    }

    /// Instant marker for discrete events (cache hit/miss style facts)
    /// that do not bound a duration.
    public static func event(_ name: StaticString) {
        signposter.emitEvent(name)
    }
}
