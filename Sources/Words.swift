import QuartzCore

// Claude TOPBAR — o que a barra escreve em cada estado.

enum Words {
    /// Verbos que giram enquanto o Claude trabalha (no espírito dos que o Claude Code mostra).
    static let verbs = [
        "Forjando", "Cozinhando", "Tramando", "Martelando", "Rabiscando", "Montando", "Lapidando",
        "Pensando", "Matutando", "Costurando", "Moldando", "Fermentando", "Destrinchando", "Aprontando",
        "Garimpando", "Remexendo", "Caprichando", "Arquitetando", "Bolando", "Tecendo", "Polindo",
        "Calibrando", "Esculpindo", "Alinhavando", "Decifrando", "Maquinando", "Engenhando",
    ]

    static func tool(_ name: String) -> String {
        switch name {
        case "": return "Pensando"
        case "Bash", "BashOutput", "KillShell": return "Rodando comando"
        case "Edit", "MultiEdit", "Write", "NotebookEdit": return "Editando arquivos"
        case "Read": return "Lendo arquivos"
        case "Grep", "Glob", "LS": return "Buscando no código"
        case "WebFetch", "WebSearch": return "Navegando na web"
        case "Task", "Agent": return "Rodando subagente"
        case "TodoWrite": return "Planejando"
        default: return name.hasPrefix("mcp__") ? "Usando ferramenta" : name
        }
    }

    /// Monta a cena atual (humor + tempo de animação + textos).
    static func scene(_ store: SessionStore) -> Scene {
        let t = CACurrentMediaTime() - store.moodStart
        let now = Date().timeIntervalSince1970
        switch store.mood {
        case .idle:
            return Scene(mood: .idle, t: t, title: "Pronto", subtitle: "Esperando seu prompt")
        case .waiting:
            let n = store.waiting.count
            return Scene(mood: .waiting, t: t, title: "Precisa de você",
                         subtitle: n > 1 ? "\(n) sessões pedindo permissão" : "Claude está pedindo permissão")
        case .working:
            let list = store.working.sorted { $0.updated > $1.updated }
            var sub = "Editando arquivos · \(Fmt.duration(t))"   // usado na prévia
            if let s = list.first {
                sub = "\(tool(s.tool)) · \(Fmt.duration(now - s.workStart))"
                if list.count > 1 { sub += " · \(list.count) sessões" }
            }
            // Um verbo novo a cada ~3s; 7 é primo com o total, então todos aparecem.
            let seed = Int(list.first?.workStart ?? 0) % verbs.count
            let verb = verbs[(seed + Int(t / 3.2) * 7) % verbs.count]
            return Scene(mood: .working, t: t, title: verb + String(repeating: ".", count: Int(t * 2.5) % 4), subtitle: sub)
        case .done:
            var sub = "Tudo pronto"
            if let s = store.done.max(by: { $0.since < $1.since }), s.since > s.workStart, s.workStart > 0 {
                sub = "Terminou em \(Fmt.duration(s.since - s.workStart))"
            }
            return Scene(mood: .done, t: t, title: "Feito!", subtitle: sub)
        }
    }

    /// Texto curto que vai ao lado do mascote.
    static func bar(_ s: Scene) -> String {
        let title = s.title.trimmingCharacters(in: CharacterSet(charactersIn: "."))
        switch s.mood {
        case .idle, .waiting: return title
        case .working:
            let dots = String(repeating: ".", count: s.title.count - title.count)
            return title + dots.padding(toLength: 3, withPad: " ", startingAt: 0) + " " + s.subtitle
        case .done: return "\(title) \(s.subtitle)"
        }
    }
}
