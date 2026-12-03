# usage-status

Always shows how much of your Claude limits you have used.

- **Status line in Claude Code** (Code tab in the desktop app and the terminal):
  `🟡 Sesja 5h ███████░░░ 73% · reset za 2h04m | 🟢 Tydzień ████░░░░░░ 41% · reset za 3d 4h`
  The last reading is remembered, so a new session shows it right away.
- **`/usage-overlay`** (Windows only): opens a small always-on-top window
  `5h ████░░░░ 52% ↻2h19m │ 7d ███░░░░░ 43% ↻1d8h` that stays visible over every app,
  including the regular Claude chat. Drag it with the left mouse button; right-click for Refresh / Close.
  Hover for the exact reset times.

Readings come from Claude Code responses (claude.ai Pro / Max / Team / Enterprise accounts),
so the numbers update whenever you use the Code tab. Colors: green under 70%, yellow from 70%, red from 90%.

## Install

At the prompt of a Claude Code terminal session:

```
/plugin install usage-status --marketplace dgibek-statscore/claude-usage-status
```

From a shell:

```
claude plugin install usage-status --marketplace dgibek-statscore/claude-usage-status
```

In the Claude desktop app (Code tab), where `/plugin` does not run: click **+** next to the prompt box,
then **Plugins**, **Add marketplace** with `dgibek-statscore/claude-usage-status`, then **Add plugin**.

Answer `y` to add the marketplace and pick the user scope. The status line appears in every new
Claude Code session; type `/usage-overlay` to open the window on Windows.
