#!/usr/bin/env bash
set -euo pipefail

IMAGE_DEFAULT="ghcr.io/bernardteske/weblication-docker:latest"
PORT=8080
SETUP_URL="http://localhost:${PORT}/wSetup.php"

info()  { printf '\033[1;34m→\033[0m %s\n' "$*"; }
ok()    { printf '\033[1;32m✓\033[0m %s\n' "$*"; }
warn()  { printf '\033[1;33m!\033[0m %s\n' "$*" >&2; }
error() { printf '\033[1;31m✗\033[0m %s\n' "$*" >&2; exit 1; }

prompt_input() {
  local var_name="$1"
  local prompt_text="$2"
  local value=""

  if [[ -t 0 ]]; then
    read -r -p "$prompt_text" value
  elif [[ -r /dev/tty ]]; then
    read -r -p "$prompt_text" value </dev/tty
  else
    error "Kein interaktives Terminal. Bitte Skript herunterladen und ausführen: ./install-weblication.sh"
  fi

  printf -v "$var_name" '%s' "$value"
}

require_command() {
  command -v "$1" >/dev/null 2>&1 || error "'$1' ist nicht installiert oder nicht im PATH."
}

validate_project_name() {
  local name="$1"
  [[ "$name" =~ ^[a-zA-Z0-9][a-zA-Z0-9_.-]*$ ]] || return 1
}

expand_path() {
  local path="$1"
  if [[ "$path" == "~" ]]; then
    printf '%s\n' "$HOME"
  elif [[ "$path" == "~/"* ]]; then
    printf '%s/%s\n' "$HOME" "${path#~/}"
  else
    printf '%s\n' "$path"
  fi
}

open_browser() {
  local url="$1"
  if command -v open >/dev/null 2>&1; then
    open "$url"
  elif command -v xdg-open >/dev/null 2>&1; then
    xdg-open "$url" >/dev/null 2>&1 &
  else
    warn "Browser konnte nicht automatisch geöffnet werden."
    info "Bitte manuell öffnen: $url"
    return 1
  fi
}

wait_for_setup() {
  local url="$1"
  local max_attempts=60
  local attempt=1

  info "Warte auf Weblication-Setup (kann beim ersten Start etwas dauern) …"

  while (( attempt <= max_attempts )); do
    if curl -fsS "$url" >/dev/null 2>&1; then
      ok "Setup erreichbar unter $url"
      return 0
    fi
    sleep 2
    (( attempt++ ))
  done

  warn "Setup-Seite antwortet noch nicht. Container-Logs prüfen:"
  warn "  docker compose -f \"$TARGET_DIR/docker-compose.yml\" logs -f weblication"
  return 1
}

prompt_project_name() {
  local name=""
  while true; do
    prompt_input name "Projektname (z. B. meinseseite): "
    name="${name// /}"

    if [[ -z "$name" ]]; then
      warn "Bitte einen Projektnamen eingeben."
      continue
    fi

    if validate_project_name "$name"; then
      PROJECT_NAME="$name"
      return
    fi

    warn "Ungültiger Name. Erlaubt: Buchstaben, Zahlen, _, . und - (nicht am Anfang)."
  done
}

prompt_install_location() {
  local cwd webprojects_path local_path choice custom

  cwd="$(pwd)"
  local_path="${cwd}/${PROJECT_NAME}"
  webprojects_path="${HOME}/webprojects/${PROJECT_NAME}"

  prompt_input choice "In ${local_path} installieren? [J/n]: "
  if [[ -z "$choice" || "$choice" =~ ^[jJyY]$ ]]; then
    TARGET_DIR="$local_path"
    return
  fi

  prompt_input choice "~/webprojects/${PROJECT_NAME} verwenden? [J/n]: "
  if [[ -z "$choice" || "$choice" =~ ^[jJyY]$ ]]; then
    TARGET_DIR="$webprojects_path"
    return
  fi

  while true; do
    prompt_input custom "Anderes Zielverzeichnis: "
    custom="$(expand_path "$custom")"
    if [[ -n "$custom" ]]; then
      TARGET_DIR="$custom"
      return
    fi
    warn "Bitte einen Pfad eingeben."
  done
}

prepare_target_dir() {
  local target="$1"

  if [[ -e "$target" ]] && [[ -n "$(ls -A "$target" 2>/dev/null)" ]]; then
    if [[ -d "$target/webroot" || -f "$target/docker-compose.yml" ]]; then
      warn "Zielverzeichnis existiert bereits: $target"
      prompt_input reuse "Fortfahren und docker-compose.yml aktualisieren? [j/N]: "
      if [[ ! "$reuse" =~ ^[jJyY]$ ]]; then
        error "Installation abgebrochen."
      fi
      return
    fi
    error "Zielverzeichnis ist nicht leer: $target"
  fi

  mkdir -p "$target"
}

write_compose_file() {
  local target="$1"
  local compose_file="$target/docker-compose.yml"

  cat > "$compose_file" <<EOF
services:
  weblication:
    image: ${IMAGE}
    container_name: ${PROJECT_NAME}
    ports:
      - "${PORT}:80"
    volumes:
      - ./webroot:/var/www/html
    environment:
      TZ: Europe/Berlin
    healthcheck:
      test: ["CMD-SHELL", "curl -fsS http://localhost/ || exit 1"]
      interval: 10s
      timeout: 3s
      retries: 10
    restart: unless-stopped
EOF

  ok "docker-compose.yml erstellt (Image: $IMAGE)."
}

main() {
  require_command docker
  require_command curl

  docker compose version >/dev/null 2>&1 || error "Docker Compose ist nicht verfügbar (docker compose)."

  IMAGE="${WEBCLICATION_IMAGE:-$IMAGE_DEFAULT}"

  echo
  info "Weblication Docker Installation"
  echo

  prompt_project_name
  prompt_install_location

  info "Image:       $IMAGE"
  info "Ziel:        $TARGET_DIR"
  info "Container:   $PROJECT_NAME"
  echo

  prepare_target_dir "$TARGET_DIR"
  write_compose_file "$TARGET_DIR"
  mkdir -p "$TARGET_DIR/webroot"

  info "Starte Docker-Container (Image wird gepullt) …"
  if ! (
    cd "$TARGET_DIR"
    docker compose pull
  ); then
    error "Image konnte nicht gepullt werden. Falls das GHCR-Paket privat ist: 'docker login ghcr.io' ausführen oder das Paket auf public stellen."
  fi

  (
    cd "$TARGET_DIR"
    docker compose up -d
  )
  ok "Container gestartet."

  if wait_for_setup "$SETUP_URL"; then
    open_browser "$SETUP_URL"
    ok "Browser geöffnet: $SETUP_URL"
  fi

  echo
  ok "Installation abgeschlossen."
  info "Projektverzeichnis: $TARGET_DIR"
  info "Container stoppen:  cd \"$TARGET_DIR\" && docker compose down"
  info "Logs anzeigen:      cd \"$TARGET_DIR\" && docker compose logs -f weblication"
  echo
}

main "$@"
