#!/usr/bin/env bash
# Räumt die restic-Snapshots von home-backup.sh auf (Aufbewahrung pro Host und Pfadliste).
# RESTIC_ENV_FILE und keychain wie in home-backup.sh.
set -euo pipefail

if [ -z "${RESTIC_REPOSITORY:-}" ] && [ -n "${RESTIC_ENV_FILE:-}" ] && [ -r "$RESTIC_ENV_FILE" ]; then
    set -a
    # shellcheck disable=SC1090
    . "$RESTIC_ENV_FILE"
    set +a
fi

KEYCHAIN_FILE="$HOME/.keychain/$(uname -n)-sh"
if [ -z "${SSH_AUTH_SOCK:-}" ] && [ -r "$KEYCHAIN_FILE" ]; then
    # shellcheck disable=SC1090
    . "$KEYCHAIN_FILE"
fi

restic forget --group-by host,paths \
	--keep-daily 7 \
	--keep-weekly 4 \
	--keep-monthly 12 \
	--keep-yearly 5 \
	--prune
