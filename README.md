# Claude TOPBAR

Um mascotinho no **topo da tela** — na barra de menus do Mac ou numa pílula flutuante no Windows — que mostra, em tempo real, o que o **Claude Code** está fazendo — sem precisar ficar olhando o terminal.

Feito por **Fábio Domiciano** · Instagram [@ofabiodomiciano](https://instagram.com/ofabiodomiciano)

![Claude TOPBAR: o mascote na barra de menus avisando que o Claude terminou](docs/capa.png)

![Mascote trabalhando na barra de menus](docs/trabalhando.gif)

## O que ele mostra

![Os quatro estados: pronto, trabalhando, precisa de você e feito](docs/estados.png)

| Estado | Na barra |
|---|---|
| **Pronto** | mascote parado, piscando |
| **Trabalhando** | mascote martelando + o que o Claude está fazendo e há quanto tempo |
| **Precisa de você** | texto em laranja + balão avisando que o Claude pediu permissão |
| **Feito!** | comemoração com bandeira + balão "Claude terminou!" com o tempo total |

- **Modelo em uso** numa etiqueta ao lado do mascote (Opus, Sonnet, Haiku...).
- **Balão que desce** embaixo do mascote quando o Claude termina ou precisa de você. Clique nele para ir direto à sessão.
![Balão avisando que o Claude precisa de permissão](docs/permissao.png)

- **Várias sessões?** Escolha qual acompanhar pelo menu, ou deixe no automático (mostra a que precisa de atenção).

## Como usar

- **Clique** no mascote → vai para a janela onde o Claude está rodando (Terminal, iTerm, VS Code, app do Claude...).
- **Clique direito** (ou ⌥/⌃ + clique) → menu com:
  - projeto e branch, modelo e esforço, contexto usado
  - uso do plano nas últimas 5h e na semana (quando o Claude Code roda no terminal com assinatura)
  - escolher a sessão para acompanhar
  - quando mostrar o texto (sempre / só quando ativo / nunca), mostrar ou não o modelo, ligar/desligar o balão
  - testar as animações

## Instalar

### Mac

Precisa de macOS 13 ou mais novo e das ferramentas de linha de comando do Xcode (`xcode-select --install`).

```bash
git clone https://github.com/ofabiodomiciano/claude-topbar.git
cd claude-topbar
./install.sh
```

O instalador compila o app, adiciona os hooks no `~/.claude/settings.json` (com backup em `settings.json.topbar-backup`) e abre o mascote na barra.

Para abrir sozinho sempre que você entrar no Mac:

```bash
./install.sh --login
```

**Já tem um statusline?** Ele continua aparecendo igualzinho: a TOPBAR só "escuta" os dados que o Claude Code manda para ele.

**Mac com notch e barra cheia?** Se o mascote sumir atrás do notch, use clique direito → *Texto na barra* → *Só quando estiver ativo* ou *Nunca*.

### Windows

Precisa de Windows 10 ou 11 e do Claude Code instalado. Não precisa instalar mais nada: o instalador compila o app com o .NET Framework que já vem no Windows.

1. Baixe o projeto: botão verde **Code → Download ZIP** (ou `git clone https://github.com/ofabiodomiciano/claude-topbar.git`) e extraia.
2. Abra a pasta `windows` e dê dois cliques em **`instalar.cmd`**.

Pronto: uma pílula com o mascote aparece no topo da tela, e um ícone dele fica na bandeja (perto do relógio). O instalador também faz ele abrir sozinho quando você entra no Windows.

- **Clique** na pílula → vai para a janela do Claude (Windows Terminal, VS Code...).
- **Clique direito** → o mesmo menu do Mac (detalhes, sessões, opções, testar animação).
- **Arraste** a pílula para onde quiser; *Voltar a pílula para o centro* no menu desfaz.
- Prefere sem pílula? Menu → desmarque *Mostrar a pílula no topo*: fica só o ícone da bandeja e os balões.

Para desinstalar, no PowerShell:

```powershell
powershell -ExecutionPolicy Bypass -File windows\instalar.ps1 -Remover
```

> A versão Windows é nova: se algo não funcionar, abra uma [issue](https://github.com/ofabiodomiciano/claude-topbar/issues).

## Atualizar

```bash
git pull && ./install.sh                       # Mac
```

No Windows, baixe de novo e rode o `instalar.cmd`.

## Desinstalar

```bash
./install.sh --uninstall
```

Remove os hooks, o app e devolve o seu statusline original.

## Como funciona

1. Hooks do Claude Code (`hooks/topbar-hook.sh`) gravam o estado de cada sessão em `~/.claude/topbar/`.
2. O statusline (`hooks/topbar-statusline.sh`) guarda o limite de contexto e o uso do plano.
3. O app lê esses arquivos e desenha o mascote 20 vezes por segundo: no Mac em Swift + AppKit (`Sources/`), no Windows em C# + WinForms (`windows/`). Nenhum dos dois tem dependências.

Nada sai do seu computador.

## Imagens do README

As imagens são geradas pelo próprio código de desenho do app: `tools/readme-art/render.sh` (precisa de `ffmpeg`).

## Créditos

O mascote e suas animações vêm do [touchbar-claude](https://github.com/nokzon/touchbar-claude), de Janelle Tan (licença MIT), que mostrava tudo isso na Touch Bar. O Claude TOPBAR leva a ideia para a barra de menus — para quem não tem Touch Bar — com código reescrito, balões, seleção de sessão e tudo em português.

Este projeto não é afiliado à Anthropic. "Claude" é marca da Anthropic.

## Licença

MIT — veja [LICENSE](LICENSE).
