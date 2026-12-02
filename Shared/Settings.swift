import Foundation

/// Settings shared between the container app (writes) and the Mail extension (reads)
/// through an App Group container.
struct Settings: Equatable {
    var trustedAuthservIDs: [String] = []
    var showBannerForVerified = true
    var bannerOnCryptoMessages = false
    var colorFailedMessages = true
    var colorWeakMessages = false

    private enum Key {
        static let trusted = "trustedAuthservIDs"
        static let bannerVerified = "showBannerForVerified"
        static let bannerCrypto = "bannerOnCryptoMessages"
        static let colorFailed = "colorFailedMessages"
        static let colorWeak = "colorWeakMessages"
    }

    /// App Group identifier, injected via Info.plist (`SenderSealAppGroup`) so it can carry the team prefix.
    static var appGroup: String? {
        Bundle.main.object(forInfoDictionaryKey: "SenderSealAppGroup") as? String
    }

    static var defaults: UserDefaults {
        appGroup.flatMap(UserDefaults.init(suiteName:)) ?? .standard
    }

    static var current: Settings {
        let d = defaults
        var s = Settings()
        s.trustedAuthservIDs = d.stringArray(forKey: Key.trusted) ?? []
        if d.object(forKey: Key.bannerVerified) != nil { s.showBannerForVerified = d.bool(forKey: Key.bannerVerified) }
        if d.object(forKey: Key.bannerCrypto) != nil { s.bannerOnCryptoMessages = d.bool(forKey: Key.bannerCrypto) }
        if d.object(forKey: Key.colorFailed) != nil { s.colorFailedMessages = d.bool(forKey: Key.colorFailed) }
        if d.object(forKey: Key.colorWeak) != nil { s.colorWeakMessages = d.bool(forKey: Key.colorWeak) }
        return s
    }

    func save() {
        let d = Self.defaults
        d.set(trustedAuthservIDs, forKey: Key.trusted)
        d.set(showBannerForVerified, forKey: Key.bannerVerified)
        d.set(bannerOnCryptoMessages, forKey: Key.bannerCrypto)
        d.set(colorFailedMessages, forKey: Key.colorFailed)
        d.set(colorWeakMessages, forKey: Key.colorWeak)
    }
}
