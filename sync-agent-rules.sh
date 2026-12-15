#!/usr/bin/env bash
set -euo pipefail

# Erzeugt aus weblication-rules/*.mdc die Regel-Dateien für alle Agenten im webroot:
#   - webroot/.cursor/rules/*.mdc  (Cursor)
#   - webroot/AGENTS.md            (OpenCode, Codex/GPT, generische Agenten)
#   - webroot/CLAUDE.md            (Claude Code, bindet AGENTS.md ein)
#
# Aufruf: ./sync-agent-rules.sh [QUELLE_REGELN] [WEBROOT]
# Defaults: <script-dir>/weblication-rules und <script-dir>/webroot

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SOURCE_RULES="${1:-$SCRIPT_DIR/weblication-rules}"
WEBROOT="${2:-$SCRIPT_DIR/webroot}"

info() { printf '\033[1;34m→\033[0m %s\n' "$*"; }
ok()   { printf '\033[1;32m✓\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m!\033[0m %s\n' "$*" >&2; }

# Entfernt einen YAML-Frontmatter-Block am Dateianfang (inkl. CRLF-Toleranz).
strip_frontmatter() {
  awk '
    {
      line = $0
      sub(/\r$/, "", line)
      if (NR == 1 && line ~ /^---[[:space:]]*$/) { fm = 1; next }
      if (fm && line ~ /^---[[:space:]]*$/) { fm = 0; next }
      if (fm) next
      print line
    }
  ' "$1"
}

if [[ ! -d "$SOURCE_RULES" ]]; then
  warn "Keine Agenten-Regeln unter $SOURCE_RULES gefunden."
  exit 0
fi

mkdir -p "$WEBROOT"

# --- Cursor ---------------------------------------------------------------
# .mdc unverändert übernehmen, aber globs relativ zum webroot machen
# (weblication-rules nutzt das Präfix "webroot/", weil es aus dem Repo-Root kommt).
mkdir -p "$WEBROOT/.cursor/rules"
for rule in "$SOURCE_RULES"/*.mdc; do
  [[ -e "$rule" ]] || continue
  sed '/^globs:/ s#webroot/##g' "$rule" > "$WEBROOT/.cursor/rules/$(basename "$rule")"
done
ok "Cursor-Regeln → webroot/.cursor/rules"

# --- Universell: AGENTS.md ------------------------------------------------
# Wird von OpenCode, Codex/GPT und vielen generischen Agenten gelesen.
{
  printf '# Weblication-Projekt – Agenten-Regeln\n\n'
  printf '<!-- Automatisch generiert aus `weblication-rules/` durch sync-agent-rules.sh. Bitte dort bearbeiten. -->\n'
  for rule in "$SOURCE_RULES"/*.mdc; do
    [[ -e "$rule" ]] || continue
    printf '\n---\n\n'
    strip_frontmatter "$rule"
    printf '\n'
  done
} > "$WEBROOT/AGENTS.md"
ok "AGENTS.md → webroot/AGENTS.md (OpenCode, Codex/GPT, generische Agenten)"

# --- Claude Code ----------------------------------------------------------
cat > "$WEBROOT/CLAUDE.md" <<'CLAUDE_EOF'
# Claude Code

Die gemeinsamen Agenten-Regeln für dieses Projekt stehen in `AGENTS.md` und werden dort zentral gepflegt.

@AGENTS.md
CLAUDE_EOF
ok "CLAUDE.md → webroot/CLAUDE.md (Claude Code)"
