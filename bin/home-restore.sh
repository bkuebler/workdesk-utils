#!/usr/bin/env bash

# Fehler abfangen
set -euo pipefail

# Pfade definieren
GIT_DIR="$HOME/Backups/home.git"
WORK_TREE="$HOME"
CONFLICT_BACKUP="$HOME/.dotfiles-backup-restore"

echo "=== Starte Dotfiles Recovery aus Bare-Repository ==="

# 1. Prüfen, ob das Bare-Repo überhaupt existiert
if [ ! -d "$GIT_DIR" ]; then
    echo "❌ Fehler: Das Repository unter $GIT_DIR wurde nicht gefunden!"
    echo "Bitte stelle sicher, dass Restic das Verzeichnis bereits wiederhergestellt hat."
    exit 1
fi

# Basis-Git-Befehl für das Bare-Repo definieren
git_cmd() {
    /usr/bin/git --git-dir="$GIT_DIR" --work-tree="$WORK_TREE" "$@"
}

# 2. Versuchen auszuchecken und potenzielle Konflikte abfangen
echo "Prüfe auf bestehende Standarddateien im Home-Verzeichnis..."

# Wir fangen den Fehler ab, falls Dateien das Auschecken blockieren
if ! git_cmd checkout 2>/tmp/git_checkout_error.log; then
    
    echo "⚠️ Konflikt: Es existieren bereits Standarddateien, die überschrieben würden."
    echo "Erstelle Backup-Verzeichnis unter: $CONFLICT_BACKUP"
    mkdir -p "$CONFLICT_BACKUP"
    
    # Extrahiere die blockierenden Dateien aus dem Git-Error-Log
    # Zeilen, die mit vier Leerzeichen beginnen, enthalten die Dateipfade
    grep -E "^[[:space:]]{4}" /tmp/git_checkout_error.log | sed 's/^[[:space:]]*//' | while read -r file; do
        if [ -e "$WORK_TREE/$file" ]; then
            echo "-> Verschiebe: $file"
            # Verzeichnisstruktur im Backup-Ordner nachbauen
            mkdir -p "$CONFLICT_BACKUP/$(dirname "$file")"
            mv "$WORK_TREE/$file" "$CONFLICT_BACKUP/$file"
        fi
    done
    
    # Erneuter Checkout-Versuch, nachdem der Weg frei ist
    echo "Führe Checkout erneut aus..."
    git_cmd checkout
else
    echo "Müheloser Checkout: Keine kollidierenden Dateien gefunden."
fi

# 3. Untracked Files wieder auf 'normal' setzen (falls beim Import verstellt)
git_cmd config --local status.showUntrackedFiles normal

echo "✅ Erfolgreich wiederhergestellt!"
echo "Deine Dotfiles wurden erfolgreich in $WORK_TREE eingespielt."
if [ -d "$CONFLICT_BACKUP" ] && [ "$(ls -A "$CONFLICT_BACKUP")" ]; then
    echo "ℹ️ Hinweis: Ersetzte Standarddateien wurden unter $CONFLICT_BACKUP gesichert."
fi

