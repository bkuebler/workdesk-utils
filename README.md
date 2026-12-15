# workdesk-utils

A utility repository with tools and scripts which are useful on your workstation / notebook
for general purposes. Add `bin/` to your `PATH`.

## Home backup: dotfiles in a bare repo + restic

Keep your dotfiles versioned in a **local-only** bare repository whose work tree is `$HOME`,
and back up the home directory (including that repository) with [restic](https://restic.net).

```bash
git init --bare ~/Backups/home.git
alias home='git --git-dir=$HOME/Backups/home.git --work-tree=$HOME'
home config status.showUntrackedFiles normal
# list directories that should never be tracked in ~/.gitignore, then:
home add .bashrc .gitconfig ... && home commit -m "initial dotfiles"
```

| Script | Purpose |
| --- | --- |
| `bin/home-backup.sh` | Backs up `~/Backups/home.git` and every visible directory in `$HOME` |
| `bin/home-cleanup.sh` | Prunes snapshots: `forget --group-by host,paths`, keeps 7 daily / 4 weekly / 12 monthly / 5 yearly |
| `bin/home-restore.sh` | After restoring `~/Backups/home.git` from restic: checks out the dotfiles into `$HOME`, moving conflicting default files to `~/.dotfiles-backup-restore` |

### Configuration

Required: `RESTIC_REPOSITORY` and one of `RESTIC_PASSWORD`, `RESTIC_PASSWORD_FILE`,
`RESTIC_PASSWORD_COMMAND` (standard restic variables).

Optional, e.g. managed by a configuration management tool:

| Setting | Default | Effect |
| --- | --- | --- |
| `RESTIC_ENV_FILE` | – | File with `export` lines, loaded when `RESTIC_REPOSITORY` is not set (non-interactive runs, e.g. a systemd timer) |
| `RESTIC_EXTRA_PATHS_FILE` | `~/.config/restic/extra-paths` | Additional paths, one per line (`#` comments, missing paths are skipped) — e.g. hidden directories |
| `RESTIC_EXCLUDE_FILE` | `~/.config/restic/excludes` | Exclude patterns passed as `--exclude-file` |

Directories tagged with `CACHEDIR.TAG` are always excluded (`--exclude-caches`).
`home-backup.sh` exits with restic's exit code on failure.

If the current SSH agent holds no keys (or none is set) and a
[keychain](https://www.funtoo.org/Funtoo:Keychain) file `~/.keychain/<hostname>-sh` exists, it is
loaded — e.g. under systemd, where `SSH_AUTH_SOCK` often points to the empty GNOME keyring agent — useful for SFTP repositories with a passphrase-protected key. keychain is optional.

### Scheduled runs (systemd user timer)

```ini
# ~/.config/systemd/user/home-backup.service
[Service]
Type=oneshot
Environment=RESTIC_ENV_FILE=%h/.config/restic/env
# fail instead of waiting for a passphrase dialog nobody answers
Environment=SSH_ASKPASS_REQUIRE=never
ExecStart=%h/path/to/workdesk-utils/bin/home-backup.sh
ExecStartPost=%h/path/to/workdesk-utils/bin/home-cleanup.sh

# ~/.config/systemd/user/home-backup.timer
[Timer]
OnCalendar=*-*-* 12,19:00:00
Persistent=true

[Install]
WantedBy=timers.target
```

```bash
systemctl --user enable --now home-backup.timer
```

### Notes

- The bare repository may contain secrets on purpose. **Never add a remote to it**; it is only
  ever backed up (encrypted) by restic. Blocking all transports makes this explicit:
  `git --git-dir=$HOME/Backups/home.git config protocol.allow never`
- Requirements: bash, git, restic; optional keychain.

## License

GPL-3.0, see [LICENSE](LICENSE).
