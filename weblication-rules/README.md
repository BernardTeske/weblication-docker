# Agenten-Regeln (Quelle)

Diese `.mdc`-Dateien sind die zentrale Quelle für alle Agenten-Regeln — Cursor, Claude Code, OpenCode, Codex/GPT und generische Agenten.

- **Format:** Cursor-Regeln mit YAML-Frontmatter (`description`, `globs`, `alwaysApply`).
- **`globs:`** sind relativ zum Docker-Repo-Root angegeben (mit `webroot/`-Präfix). Beim Kopieren in den `webroot` wird das Präfix entfernt, damit die Pfade relativ zum geöffneten `webroot`-Workspace stimmen.
- **Erzeugte Dateien** (durch `../sync-agent-rules.sh` bzw. das Install-Skript):
  - `webroot/.cursor/rules/*.mdc` — Cursor
  - `webroot/AGENTS.md` — OpenCode, Codex/GPT, generische Agenten
  - `webroot/CLAUDE.md` — Claude Code (bindet `AGENTS.md` ein)

> Regeln **hier** bearbeiten, nicht im generierten `webroot`. Die Dateien dort werden bei jedem Sync überschrieben.
