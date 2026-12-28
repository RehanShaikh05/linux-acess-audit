#!/usr/bin/env bash
set -Eeuo pipefail

HELPER="ubuntu@172.31.2.58"
SSH_KEY="$HOME/.ssh/app_to_helper"
BACKUP_PATH="${1:-}"
MODE="${2:---dry-run}"

if [[ -z "$BACKUP_PATH" || "$MODE" != "--dry-run" ]]; then
    echo "Usage: $0 BACKUP_PATH --dry-run"
    exit 2
fi

if [[ ! "$BACKUP_PATH" =~ ^/var/backups/linux-access-audit/backup-[A-Za-z0-9]+$ ]]; then
    echo "ERROR: Invalid backup path."
    exit 2
fi

echo "ROLLBACK VALIDATION"
echo "Mode: DRY RUN"
echo "Backup: $BACKUP_PATH"

ssh -i "$SSH_KEY" -o BatchMode=yes "$HELPER" \
    "sudo -n bash -s -- '$BACKUP_PATH'" <<'REMOTE'
set -Eeuo pipefail

backup="$1"

test -d "$backup"
test "$(stat -c '%a:%U:%G' "$backup")" = "700:root:root"

for file in project-passwd.txt project-account-status.txt project-groups.txt shared-folders.txt; do
    test -f "$backup/$file"
    test "$(stat -c '%a:%U:%G' "$backup/$file")" = "600:root:root"
done

test "$(wc -l < "$backup/project-passwd.txt")" -eq 10
test "$(wc -l < "$backup/project-account-status.txt")" -eq 10
test "$(wc -l < "$backup/project-groups.txt")" -eq 5
test "$(wc -l < "$backup/shared-folders.txt")" -eq 3

echo "BACKUP INTEGRITY: OK"
echo "10 accounts, 10 statuses, 5 groups, 3 folders"
REMOTE

COMPARE_SCRIPT="$(dirname "$0")/rollback-compare.sh"

if [[ ! -x "$COMPARE_SCRIPT" ]]; then
    echo "ERROR: Comparison script missing or not executable."
    exit 2
fi

bash "$COMPARE_SCRIPT" "$BACKUP_PATH"

echo "Rollback pre-flight validation completed."
echo "No system changes were made."
