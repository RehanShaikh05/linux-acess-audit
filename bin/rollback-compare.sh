#!/usr/bin/env bash
set -Eeuo pipefail

HELPER="ubuntu@172.31.2.58"
SSH_KEY="$HOME/.ssh/app_to_helper"
BACKUP_PATH="${1:-}"

if [[ ! "$BACKUP_PATH" =~ ^/var/backups/linux-access-audit/backup-[A-Za-z0-9]+$ ]]; then
    echo "ERROR: Invalid backup path."
    exit 2
fi

echo "ACCOUNT STATUS COMPARISON"
echo "Mode: READ-ONLY"

ssh -i "$SSH_KEY" -o BatchMode=yes "$HELPER" \
    "sudo -n bash -s -- '$BACKUP_PATH'" <<'REMOTE'
set -Eeuo pipefail
backup="$1"

while read -r user expected _; do
    actual="$(passwd -S "$user" | awk '{print $2}')"

    if [[ "$actual" == "$expected" ]]; then
        echo "MATCH: $user ($actual)"
    else
        echo "DIFFERENCE: $user expected=$expected actual=$actual"
            exit 1
    fi
done < "$backup/project-account-status.txt"

REMOTE

echo "Comparison completed. No system changes were made."

echo
echo "GROUP MEMBERSHIP COMPARISON"

ssh -i "$SSH_KEY" -o BatchMode=yes "$HELPER" \
    "sudo -n bash -s -- '$BACKUP_PATH'" <<'REMOTE'
set -Eeuo pipefail
backup="$1"

for group in finance engineering operations sudo admin; do
    expected="$(awk -F: -v g="$group" '$1==g {print $4}' "$backup/project-groups.txt")"
    actual="$(getent group "$group" | cut -d: -f4)"

    expected="${expected//,/ }"
    actual="${actual//,/ }"

    for user in $(cut -d: -f1 "$backup/project-passwd.txt"); do
        if [[ " $expected " == *" $user "* ]]; then
            wanted=yes
        else
            wanted=no
        fi

        if [[ " $actual " == *" $user "* ]]; then
            present=yes
        else
            present=no
        fi

        if [[ "$wanted" == "$present" ]]; then
            echo "MATCH: $group / $user"
        else
            echo "DIFFERENCE: $group / $user expected=$wanted actual=$present"
            exit 1
        fi
    done
done
REMOTE

echo "Group comparison completed. No system changes were made."

echo
echo "SHARED FOLDER COMPARISON"

ssh -i "$SSH_KEY" -o BatchMode=yes "$HELPER" \
    "sudo -n bash -s -- '$BACKUP_PATH'" <<'REMOTE'
set -Eeuo pipefail
backup="$1"

while read -r path owner group mode; do
    case "$path" in
        /srv/shared/finance|/srv/shared/engineering|/srv/shared/operations)
            ;;
        *)
            echo "ERROR: Unexpected folder path"
            exit 2
            ;;
    esac

    actual="$(stat -c '%U %G %a' "$path")"
    expected="$owner $group $mode"

    if [[ "$actual" == "$expected" ]]; then
        echo "MATCH: $path"
    else
        echo "DIFFERENCE: $path expected=[$expected] actual=[$actual]"
            exit 1
    fi
done < "$backup/shared-folders.txt"
REMOTE

echo "Folder comparison completed. No system changes were made."
