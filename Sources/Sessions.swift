import Cocoa
import QuartzCore

// Claude TOPBAR — leitura do estado das sessões do Claude Code.
// O hook (hooks/topbar-hook.sh) grava um arquivo por sessão em ~/.claude/topbar/sessions;
// aqui a gente lê esses arquivos e decide o humor do mascote.

enum Paths {
    static let root = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude/topbar")
    static let sessions = root.appendingPathComponent("sessions")
    static let meta = root.appendingPathComponent("meta")
    static let status = root.appendingPathComponent("status")
}

struct Session {
    enum State: String { case idle, working, waiting, done }
    let id: String
    let state: State
    let since: Double       // quando entrou no estado atual
    let workStart: Double   // quando começou o trabalho do prompt atual
    let updated: Double     // último evento do hook
    let tool: String        // última ferramenta usada

    /// Linha "estado since workStart updated tool" gravada pelo hook.
    init?(id: String, line: String) {
        let p = line.split(separator: " ", maxSplits: 4).map(String.init)
        guard p.count >= 4, let st = State(rawValue: p[0]),
              let a = Double(p[1]), let b = Double(p[2]), let c = Double(p[3]) else { return nil }
        self.id = id; state = st; since = a; workStart = b; updated = c
        tool = p.count > 4 ? p[4] : ""
    }

    /// Projeto, branch, transcript e cadeia de processos (escritos pelo hook).
    struct Place { var transcript = "", cwd = "", app = "", pids: [pid_t] = [], project = "", branch = "" }

    var place: Place {
        let lines = (try? String(contentsOf: Paths.meta.appendingPathComponent(id), encoding: .utf8))?
            .components(separatedBy: "\n") ?? []
        func at(_ i: Int) -> String { i < lines.count ? lines[i] : "" }
        var p = Place(transcript: at(0), cwd: at(1), app: at(2),
                      pids: at(3).split(separator: " ").compactMap { pid_t($0) },
                      project: at(4), branch: at(5))
        if p.project.isEmpty { p.project = (p.cwd as NSString).lastPathComponent }
        if p.project.isEmpty { p.project = "Sessão \(id.prefix(6))" }
        return p
    }
}

final class SessionStore {
    static let doneFor: Double = 60          // quanto tempo o "Feito!" fica antes de voltar ao Pronto
    static let workingExpires: Double = 1200 // "trabalhando" sem eventos há 20 min = travado/abandonado
    static let forgetAfter: Double = 12 * 3600

    private(set) var all: [Session] = []
    private(set) var tracked: [Session] = []
    private(set) var mood: Mood = .idle
    private(set) var moodStart = CACurrentMediaTime()
    var onMoodChange: ((Mood) -> Void)?

    /// Sessão escolhida no menu; nil = automático.
    var pinned: String? { didSet { refresh(force: true) } }

    private var lastRead = 0.0
    private var preview: (mood: Mood, until: Double)?
    private let transcripts = TranscriptReader()

    // MARK: Atualização

    func refresh(force: Bool = false) {
        let now = CACurrentMediaTime()
        if !force && now - lastRead < 0.4 { return }
        lastRead = now
        all = Self.load()
        if let p = pinned, !all.contains(where: { $0.id == p }) { pinned = nil; return }
        tracked = pinned.map { id in all.filter { $0.id == id } } ?? all

        var next = liveMood()
        if let pv = preview { if now < pv.until { next = pv.mood } else { preview = nil } }
        if next != mood {
            mood = next
            moodStart = now
            onMoodChange?(next)
        }
    }

    func runPreview(_ m: Mood) {
        preview = (m, CACurrentMediaTime() + (m == .done ? 20 : 12))
        mood = m == .idle ? .working : .idle   // garante a troca para reiniciar a animação
        refresh(force: true)
    }

    private static func load() -> [Session] {
        let fm = FileManager.default
        guard let names = try? fm.contentsOfDirectory(atPath: Paths.sessions.path) else { return [] }
        let now = Date().timeIntervalSince1970
        return names.filter { !$0.hasPrefix(".") }.compactMap { name in
            let url = Paths.sessions.appendingPathComponent(name)
            guard let raw = try? String(contentsOf: url, encoding: .utf8),
                  let s = Session(id: name, line: raw.trimmingCharacters(in: .whitespacesAndNewlines)) else { return nil }
            if now - s.updated > forgetAfter { try? fm.removeItem(at: url); return nil }
            return s
        }
    }

    // MARK: Grupos

    private var now: Double { Date().timeIntervalSince1970 }
    var working: [Session] { tracked.filter { $0.state == .working && now - $0.updated < Self.workingExpires } }
    var waiting: [Session] { tracked.filter { $0.state == .waiting } }
    var done: [Session] { tracked.filter { $0.state == .done && now - $0.since < Self.doneFor } }

    private func liveMood() -> Mood {
        if !waiting.isEmpty { return .waiting }
        if !working.isEmpty { return .working }
        if !done.isEmpty { return .done }
        return .idle
    }

    /// A sessão de que a barra está falando agora.
    var focus: Session? {
        let group: [Session]
        switch mood {
        case .waiting: group = waiting
        case .working: group = working
        case .done: group = done
        case .idle: group = tracked
        }
        return (group.isEmpty ? tracked : group).max { $0.updated < $1.updated }
    }

    // MARK: Detalhes (modelo, contexto, uso)

    private var cache: (at: Double, id: String?, info: SessionInfo?, usage: Usage?)?

    func details() -> (SessionInfo?, Usage?) {
        let t = CACurrentMediaTime(), id = focus?.id
        if let c = cache, t - c.at < 1, c.id == id { return (c.info, c.usage) }
        var info: SessionInfo?, usage: Usage?
        if let f = focus {
            let place = f.place
            if !place.transcript.isEmpty {
                var i = transcripts.read(place.transcript) ?? SessionInfo()
                i.project = place.project
                i.branch = place.branch
                info = i
                usage = Usage.load(session: f.id, info: i)
            }
        }
        cache = (t, id, info, usage)
        return (info, usage)
    }

    // MARK: Ir para a sessão

    /// Traz para frente o app onde a sessão roda (Terminal, iTerm, VS Code, Claude...).
    func bringFocusToFront() {
        var app: NSRunningApplication?
        if let place = focus?.place {
            if let alive = place.pids.first(where: { kill($0, 0) == 0 }) { app = Self.windowedApp(from: alive) }
            if app == nil, !place.app.isEmpty {
                app = NSRunningApplication.runningApplications(withBundleIdentifier: place.app).first
            }
        }
        app = app ?? NSRunningApplication.runningApplications(withBundleIdentifier: "com.anthropic.claudefordesktop").first
        app?.activate(options: [.activateAllWindows])
    }

    private static func windowedApp(from pid: pid_t) -> NSRunningApplication? {
        var p = pid
        for _ in 0..<20 where p > 1 {
            if let a = NSRunningApplication(processIdentifier: p), a.activationPolicy == .regular { return a }
            var info = kinfo_proc(), size = MemoryLayout<kinfo_proc>.stride
            var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, p]
            guard sysctl(&mib, 4, &info, &size, nil, 0) == 0, size > 0 else { return nil }
            p = info.kp_eproc.e_ppid
        }
        return nil
    }
}
