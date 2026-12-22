import Foundation

/// Helpers for turning raw system paths into the app a person would recognize.
public enum AppPaths {
    /// Returns the outermost `.app` in a path, or `nil` if there is none.
    ///
    /// Apps contain helper apps. A change anywhere inside `Foo.app` should be
    /// reported once, as `Foo.app`.
    public static func outermostApp(in path: String) -> URL? {
        var url = URL(fileURLWithPath: "/")
        for component in URL(fileURLWithPath: path).pathComponents.dropFirst() {
            url.appendPathComponent(component)
            if component.count > 4, component.lowercased().hasSuffix(".app") { return url }
        }
        return nil
    }

    /// Finds the real location of an app that macOS launched from a copy.
    ///
    /// Gatekeeper may run a quarantined app through a randomized, read-only
    /// mount, which Apple calls app translocation. This function lives in the
    /// Security framework and is published in Apple's open source, but has no
    /// public header, so it is looked up by name. If a future macOS drops it,
    /// this returns `nil` and only prompts for translocated launches are lost.
    public static func resolvingTranslocation(_ url: URL) -> URL? {
        guard url.path.contains("/AppTranslocation/") else { return url }
        typealias OriginalPath = @convention(c) (
            CFURL, UnsafeMutablePointer<Unmanaged<CFError>?>?
        ) -> Unmanaged<CFURL>?
        let everyLoadedLibrary = UnsafeMutableRawPointer(bitPattern: -2) // RTLD_DEFAULT
        guard let symbol = dlsym(everyLoadedLibrary, "SecTranslocateCreateOriginalPathForURL") else { return nil }
        let originalPath = unsafeBitCast(symbol, to: OriginalPath.self)
        return originalPath(url as CFURL, nil)?.takeRetainedValue() as URL?
    }
}
