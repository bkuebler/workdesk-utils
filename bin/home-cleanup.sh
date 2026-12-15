#!/usr/bin/env bash
# Prunes the restic snapshots created by home-backup.sh (retention per host and path list).
# RESTIC_ENV_FILE and keychain are handled as in home-backup.sh.
set -euo pipefail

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

restic forget --group-by host,paths \
	--keep-daily 7 \
	--keep-weekly 4 \
	--keep-monthly 12 \
	--keep-yearly 5 \
	--prune
