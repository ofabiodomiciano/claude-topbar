import Cocoa

// Claude TOPBAR — convite para seguir o autor no Instagram.
// Aparece pouco depois da primeira instalação e depois a cada 10 dias.
// "Já sigo" desliga o convite de vez.

enum Instagram {
    static let handle = "ofabiodomiciano"
    static let url = URL(string: "https://instagram.com/\(handle)")!
    static let every: TimeInterval = 10 * 24 * 3600
    static let firstDelay: TimeInterval = 90

    private static let nextKey = "instagramNextAsk"
    private static let stopKey = "instagramFollowing"
    private static var d: UserDefaults { .standard }

    /// Hora de mostrar? Na primeira execução agenda para daqui a pouco.
    static var isDue: Bool {
        if d.bool(forKey: stopKey) { return false }
        guard let next = d.object(forKey: nextKey) as? Date else {
            d.set(Date().addingTimeInterval(firstDelay), forKey: nextKey)
            return false
        }
        return Date() >= next
    }

    static func snooze() { d.set(Date().addingTimeInterval(every), forKey: nextKey) }
    static func open() { NSWorkspace.shared.open(url); snooze() }
    static func alreadyFollowing() { d.set(true, forKey: stopKey) }

    static var isOff: Bool { d.bool(forKey: stopKey) }
    static func turnBackOn() { d.set(false, forKey: stopKey); snooze() }
}
