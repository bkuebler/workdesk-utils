#!/usr/bin/env bash
# Checks out the dotfiles from the bare repository ~/Backups/home.git into $HOME after the
# repository has been restored from restic. Conflicting default files are moved aside.

# Fail on errors
set -euo pipefail

# Paths
GIT_DIR="$HOME/Backups/home.git"
WORK_TREE="$HOME"
CONFLICT_BACKUP="$HOME/.dotfiles-backup-restore"

echo "=== Restoring dotfiles from the bare repository ==="

# 1. Make sure the bare repository exists
if [ ! -d "$GIT_DIR" ]; then
    echo "❌ Error: repository not found at $GIT_DIR!"
    echo "Make sure restic has already restored this directory."
    exit 1
fi

# Git command for the bare repository
git_cmd() {
    /usr/bin/git --git-dir="$GIT_DIR" --work-tree="$WORK_TREE" "$@"
}

# 2. Try to check out and handle conflicts
echo "Checking for existing default files in the home directory..."

# Catch the error if existing files block the checkout
if ! git_cmd checkout 2>/tmp/git_checkout_error.log; then

    echo "⚠️ Conflict: existing default files would be overwritten."
    echo "Creating backup directory: $CONFLICT_BACKUP"
    mkdir -p "$CONFLICT_BACKUP"

    # Extract the blocking files from git's error output:
    # lines starting with four spaces contain the file paths
    grep -E "^[[:space:]]{4}" /tmp/git_checkout_error.log | sed 's/^[[:space:]]*//' | while read -r file; do
        if [ -e "$WORK_TREE/$file" ]; then
            echo "-> Moving: $file"
            # Recreate the directory structure in the backup directory
            mkdir -p "$CONFLICT_BACKUP/$(dirname "$file")"
            mv "$WORK_TREE/$file" "$CONFLICT_BACKUP/$file"
        fi
    done

    # Retry the checkout now that the way is clear
    echo "Retrying checkout..."
    git_cmd checkout
else
    echo "Clean checkout: no conflicting files found."
fi

# 3. Reset untracked-file display to 'normal' (in case it was changed during import)
git_cmd config --local status.showUntrackedFiles normal

echo "✅ Restore completed!"
echo "Your dotfiles have been checked out into $WORK_TREE."
if [ -d "$CONFLICT_BACKUP" ] && [ "$(ls -A "$CONFLICT_BACKUP")" ]; then
    echo "ℹ️ Note: replaced default files were saved to $CONFLICT_BACKUP."
fi
