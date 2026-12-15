#!/usr/bin/env bash
# Backs up the bare repository ~/Backups/home.git (dotfiles) and every visible directory in
# $HOME with restic. Pruning old snapshots: home-cleanup.sh.
#
# Optional, e.g. managed by a configuration management tool:
#   RESTIC_ENV_FILE                file with export lines (RESTIC_REPOSITORY, RESTIC_PASSWORD ...),
#                                  loaded when RESTIC_REPOSITORY is not set
#   ~/.config/restic/extra-paths   additional paths, one per line (e.g. hidden directories)
#   ~/.config/restic/excludes      exclude patterns (restic --exclude-file)

# Fail on errors
set -euo pipefail

# Permanent include list in the home directory
INCLUDE_FILE="$HOME/.restic-include"
EXTRA_PATHS_FILE="${RESTIC_EXTRA_PATHS_FILE:-$HOME/.config/restic/extra-paths}"
EXCLUDE_FILE="${RESTIC_EXCLUDE_FILE:-$HOME/.config/restic/excludes}"

# Load the environment when started non-interactively (e.g. by a systemd timer)
if [ -z "${RESTIC_REPOSITORY:-}" ] && [ -n "${RESTIC_ENV_FILE:-}" ] && [ -r "$RESTIC_ENV_FILE" ]; then
    set -a
    # shellcheck disable=SC1090
    . "$RESTIC_ENV_FILE"
    set +a
fi

# Use the keychain SSH agent (SFTP target with a passphrase-protected key) if the current agent
# holds no keys or none is set - e.g. under systemd, where SSH_AUTH_SOCK often points to the
# empty GNOME keyring agent.
KEYCHAIN_FILE="$HOME/.keychain/$(uname -n)-sh"
if ! ssh-add -l >/dev/null 2>&1 && [ -r "$KEYCHAIN_FILE" ]; then
    # shellcheck disable=SC1090
    . "$KEYCHAIN_FILE"
fi

echo "=== Checking restic environment variables ==="

# Make sure the required restic variables are set
if [ -z "${RESTIC_REPOSITORY:-}" ]; then
    echo "❌ Error: RESTIC_REPOSITORY is not set!"
    echo "Set it with: export RESTIC_REPOSITORY='/your/repo/path'"
    exit 1
fi

if [ -z "${RESTIC_PASSWORD:-}" ] && [ -z "${RESTIC_PASSWORD_FILE:-}" ] && [ -z "${RESTIC_PASSWORD_COMMAND:-}" ]; then
    echo "❌ Error: none of RESTIC_PASSWORD, RESTIC_PASSWORD_FILE, RESTIC_PASSWORD_COMMAND is set!"
    echo "Set e.g.: export RESTIC_PASSWORD='your_password'"
    exit 1
fi

echo "✅ Environment variables are set."
echo "=== Building the include list ==="

# Build the list in a temporary file (atomic replacement)
TMP_INCLUDE=$(mktemp)

# 1. Always include the bare git repository first
echo "$HOME/Backups/home.git" > "$TMP_INCLUDE"

# 2. Collect all visible directories in the home directory
for dir in "$HOME"/*/; do
    # Skip if there are no visible directories at all
    [ -d "$dir" ] || continue

    # Write the path without the trailing slash
    echo "${dir%/}" >> "$TMP_INCLUDE"
done

# 3. Additional paths (e.g. hidden directories), only if they exist
if [ -r "$EXTRA_PATHS_FILE" ]; then
    while IFS= read -r path || [ -n "$path" ]; do
        case "$path" in ''|'#'*) continue ;; esac
        if [ -e "$path" ]; then
            echo "$path" >> "$TMP_INCLUDE"
        fi
    done < "$EXTRA_PATHS_FILE"
fi

# 4. Move the new list into place (replaces the old one)
mv "$TMP_INCLUDE" "$INCLUDE_FILE"

echo "Paths in '$INCLUDE_FILE':"
sed 's/^/  -> /' "$INCLUDE_FILE"
echo "----------------------------------------"

# Excludes: cache directories (CACHEDIR.TAG) always, further patterns from the file
EXCLUDE_ARGS=(--exclude-caches)
if [ -r "$EXCLUDE_FILE" ]; then
    EXCLUDE_ARGS+=(--exclude-file "$EXCLUDE_FILE")
    echo "Excludes from: $EXCLUDE_FILE"
fi

# 5. Run the restic backup
echo "=== Starting restic backup ==="
if restic backup --files-from "$INCLUDE_FILE" "${EXCLUDE_ARGS[@]}"; then
    echo "✅ Backup completed successfully!"
else
    rc=$?
    echo "❌ Backup failed or finished with warnings (exit code $rc)!"
    exit "$rc"
fi
