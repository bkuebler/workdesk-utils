#!/usr/bin/env bash
# Sichert das Bare-Repo ~/Backups/home.git (Dotfiles) und alle sichtbaren Verzeichnisse im Home
# per restic. Aufräumen der Snapshots: home-cleanup.sh.
#
# Optional, z. B. von einem Konfigurationsmanagement gepflegt:
#   RESTIC_ENV_FILE                Datei mit export-Zeilen (RESTIC_REPOSITORY, RESTIC_PASSWORD ...),
#                                  wird geladen, wenn RESTIC_REPOSITORY nicht gesetzt ist
#   ~/.config/restic/extra-paths   weitere Pfade, einer pro Zeile (z. B. versteckte Verzeichnisse)
#   ~/.config/restic/excludes      Ausschlussmuster (restic --exclude-file)

# Fehler abfangen
set -euo pipefail

# Pfad für die permanente Include-Datei im Home
INCLUDE_FILE="$HOME/.restic-include"
EXTRA_PATHS_FILE="${RESTIC_EXTRA_PATHS_FILE:-$HOME/.config/restic/extra-paths}"
EXCLUDE_FILE="${RESTIC_EXCLUDE_FILE:-$HOME/.config/restic/excludes}"

# Umgebung laden, falls nicht interaktiv gestartet (z. B. per systemd-Timer)
if [ -z "${RESTIC_REPOSITORY:-}" ] && [ -n "${RESTIC_ENV_FILE:-}" ] && [ -r "$RESTIC_ENV_FILE" ]; then
    set -a
    # shellcheck disable=SC1090
    . "$RESTIC_ENV_FILE"
    set +a
fi

# SSH-Agent von keychain übernehmen (SFTP-Ziel mit Key-Passphrase), wenn der aktuelle Agent
# keine Schlüssel hat oder keiner gesetzt ist - z. B. unter systemd, wo oft der leere Agent des
# GNOME-Schlüsselbunds in SSH_AUTH_SOCK steht.
KEYCHAIN_FILE="$HOME/.keychain/$(uname -n)-sh"
if ! ssh-add -l >/dev/null 2>&1 && [ -r "$KEYCHAIN_FILE" ]; then
    # shellcheck disable=SC1090
    . "$KEYCHAIN_FILE"
fi

echo "=== Überprüfe Restic Umgebungsvariablen ==="

# Prüfen, ob die notwendigen Restic-Variablen gesetzt sind
if [ -z "${RESTIC_REPOSITORY:-}" ]; then
    echo "❌ Fehler: Die Umgebungsvariable RESTIC_REPOSITORY ist nicht gesetzt!"
    echo "Bitte setze sie mit: export RESTIC_REPOSITORY='/dein/repo/pfad'"
    exit 1
fi

if [ -z "${RESTIC_PASSWORD:-}" ] && [ -z "${RESTIC_PASSWORD_FILE:-}" ] && [ -z "${RESTIC_PASSWORD_COMMAND:-}" ]; then
    echo "❌ Fehler: Weder RESTIC_PASSWORD noch RESTIC_PASSWORD_FILE/RESTIC_PASSWORD_COMMAND sind gesetzt!"
    echo "Bitte setze z. B.: export RESTIC_PASSWORD='dein_passwort'"
    exit 1
fi

echo "✅ Umgebungsvariablen sind korrekt gesetzt."
echo "=== Generiere Dotfiles-Tracking-Liste ==="

# Temporäres File zum Bauen der Liste (um atomares Schreiben zu garantieren)
TMP_INCLUDE=$(mktemp)

# 1. Das Bare-Git Repository immer als erstes einschließen
echo "$HOME/Backups/home.git" > "$TMP_INCLUDE"

# 2. Alle sichtbaren Verzeichnisse im Home einsammeln
for dir in "$HOME"/*/; do
    # Prüfen, ob überhaupt sichtbare Ordner existieren
    [ -d "$dir" ] || continue

    # Den Pfad sauber ohne abschließenden Slash in die Liste schreiben
    echo "${dir%/}" >> "$TMP_INCLUDE"
done

# 3. Zusätzliche Pfade (z. B. versteckte Verzeichnisse), nur wenn vorhanden
if [ -r "$EXTRA_PATHS_FILE" ]; then
    while IFS= read -r path || [ -n "$path" ]; do
        case "$path" in ''|'#'*) continue ;; esac
        if [ -e "$path" ]; then
            echo "$path" >> "$TMP_INCLUDE"
        fi
    done < "$EXTRA_PATHS_FILE"
fi

# 4. Die neue Liste ins Home-Verzeichnis verschieben (Überschreibt die alte)
mv "$TMP_INCLUDE" "$INCLUDE_FILE"

echo "Folgende Verzeichnisse sind in '$INCLUDE_FILE' definiert:"
sed 's/^/  -> /' "$INCLUDE_FILE"
echo "----------------------------------------"

# Ausschlüsse: Cache-Verzeichnisse (CACHEDIR.TAG) immer, weitere Muster aus der Datei
EXCLUDE_ARGS=(--exclude-caches)
if [ -r "$EXCLUDE_FILE" ]; then
    EXCLUDE_ARGS+=(--exclude-file "$EXCLUDE_FILE")
    echo "Ausschlüsse aus: $EXCLUDE_FILE"
fi

# 5. Restic Backup ausführen
echo "=== Starte Restic Backup ==="
if restic backup --files-from "$INCLUDE_FILE" "${EXCLUDE_ARGS[@]}"; then
    echo "✅ Backup erfolgreich abgeschlossen!"
else
    rc=$?
    echo "❌ Backup fehlgeschlagen oder mit Warnungen beendet (Exit-Code $rc)!"
    exit "$rc"
fi
