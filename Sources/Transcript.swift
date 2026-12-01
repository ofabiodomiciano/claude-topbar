import Foundation

// Claude TOPBAR — modelo, contexto e uso do plano.

/// O que dá para saber de uma sessão lendo o transcript (.jsonl).
struct SessionInfo: Equatable {
    var model = ""
    var effort = ""
    var context = 0
    var lastReply: Date?
    var project = ""
    var branch = ""

    var isEmpty: Bool { model.isEmpty && context == 0 }

    /// "claude-opus-5-5[1m]-20260101" → "claude-opus-5-5"
    static func stripVersion(_ id: String) -> String {
        id.replacingOccurrences(of: "[1m]", with: "")
            .replacingOccurrences(of: "[-@][0-9]{8}$", with: "", options: .regularExpression)
    }

    /// "claude-opus-5-5" → "Opus 5.5"
    var modelName: String {
        guard model.hasPrefix("claude-") else { return model }
        let parts = Self.stripVersion(model).dropFirst("claude-".count).split(separator: "-").map(String.init)
        let numeric = { (s: String) in !s.isEmpty && s.allSatisfy { $0.isNumber || $0 == "." } }
        guard let family = parts.first(where: { !numeric($0) }) else { return model }
        let version = parts.filter { numeric($0) && $0.count <= 3 }.joined(separator: ".")
        return family.capitalized + (version.isEmpty ? "" : " \(version)")
    }
}

/// Lê transcripts aos poucos: só os bytes novos desde a última leitura.
final class TranscriptReader {
    private struct State { var offset: UInt64 = 0; var info = SessionInfo(); var partial = Data() }
    private var states: [String: State] = [:]
    private let dates: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    func read(_ path: String) -> SessionInfo? {
        guard let h = FileHandle(forReadingAtPath: path) else { return nil }
        defer { try? h.close() }
        var st = states[path] ?? State()
        let end = (try? h.seekToEnd()) ?? 0
        if end < st.offset { st = State() }   // arquivo foi reescrito
        if end > st.offset {
            try? h.seek(toOffset: st.offset)
            let chunk = h.readDataToEndOfFile()
            st.offset += UInt64(chunk.count)
            var lines = (st.partial + chunk).split(separator: 0x0A, omittingEmptySubsequences: false)
            st.partial = Data(lines.removeLast())
            for l in lines where !l.isEmpty { consume(Data(l), &st.info) }
        }
        states[path] = st
        return st.info
    }

    private func consume(_ line: Data, _ info: inout SessionInfo) {
        guard let o = try? JSONSerialization.jsonObject(with: line) as? [String: Any] else { return }
        if o["isSidechain"] as? Bool == true { return }                        // subagente
        if o["subtype"] as? String == "compact_boundary" { info.context = 0 } // contexto compactado
        guard o["type"] as? String == "assistant", let msg = o["message"] as? [String: Any],
              let model = msg["model"] as? String, model != "<synthetic>" else { return }
        let u = msg["usage"] as? [String: Any] ?? [:]
        let tokens = ["input_tokens", "cache_read_input_tokens", "cache_creation_input_tokens"]
            .reduce(0) { $0 + ((u[$1] as? Int) ?? 0) }
        info.model = model
        info.effort = o["effort"] as? String ?? ""
        info.lastReply = (o["timestamp"] as? String).flatMap(dates.date)
        if tokens > 0 { info.context = tokens }
    }
}

/// Limite de contexto e uso do plano (5h / semana), salvos pelo statusline.
struct Usage {
    static let validFor: Double = 300   // uso é da conta toda: fica velho rápido

    var contextLimit: Int?
    var fiveHour: (used: Double, reset: Double)?
    var week: (used: Double, reset: Double)?

    static func load(session: String, info: SessionInfo, now: Date = Date()) -> Usage? {
        let url = Paths.status.appendingPathComponent("\(session).json")
        guard let reply = info.lastReply,
              let saved = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date,
              saved > reply.addingTimeInterval(-10),
              let data = try? Data(contentsOf: url),
              let o = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        var u = Usage()
        if let w = o["context_window"] as? [String: Any], !(w["current_usage"] is NSNull),
           let id = (o["model"] as? [String: Any])?["id"] as? String,
           SessionInfo.stripVersion(id) == SessionInfo.stripVersion(info.model),
           let size = w["context_window_size"] as? Int, size > 0 {
            u.contextLimit = size
        }
        if saved >= reply, now.timeIntervalSince(reply) <= validFor, let rl = o["rate_limits"] as? [String: Any] {
            func window(_ k: String) -> (Double, Double)? {
                guard let w = rl[k] as? [String: Any],
                      let used = (w["used_percentage"] as? NSNumber)?.doubleValue,
                      let reset = (w["resets_at"] as? NSNumber)?.doubleValue,
                      reset > now.timeIntervalSince1970 else { return nil }
                return (used, reset)
            }
            u.fiveHour = window("five_hour")
            u.week = window("seven_day")
        }
        return u
    }
}

enum Fmt {
    static func tokens(_ n: Int) -> String {
        if n >= 1_000_000 { return String(format: n % 1_000_000 == 0 ? "%.0fM" : "%.1fM", Double(n) / 1e6) }
        if n >= 1000 { return "\(Int((Double(n) / 1000).rounded()))k" }
        return "\(n)"
    }

    static func duration(_ s: Double) -> String {
        let s = Int(max(0, s))
        if s < 60 { return "\(s)s" }
        if s < 3600 { return "\(s / 60)m \(s % 60)s" }
        return "\(s / 3600)h \(s % 3600 / 60)m"
    }

    static func until(_ epoch: Double) -> String {
        let m = Int(max(0, epoch - Date().timeIntervalSince1970) / 60)
        if m >= 1440 { return "\(m / 1440)d\(m % 1440 / 60)h" }
        return m >= 60 ? "\(m / 60)h\(m % 60)m" : "\(m)m"
    }

    static func meter(_ pct: Double) -> String {
        let n = max(0, min(10, Int((pct / 10).rounded())))
        return String(repeating: "▰", count: n) + String(repeating: "▱", count: 10 - n)
    }
}
