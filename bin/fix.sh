#!/usr/bin/env bash

# Linux Access Audit - Remediation Script
# Runs from APP and applies approved access policy to HELPER.

set -Eeuo pipefail

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CONFIG_FILE="$PROJECT_DIR/config/approved_access.json"

HELPER="ubuntu@172.31.2.58"
SSH_KEY="$HOME/.ssh/app_to_helper"

DRY_RUN=false

case "${1:-}" in
    "")
        ;;
    --dry-run)
        DRY_RUN=true
        ;;
    --help)
        echo "Usage: $0 [--dry-run]"
        exit 0
        ;;
    *)
        echo "ERROR: Unknown option: $1" >&2
        echo "Usage: $0 [--dry-run]" >&2
        exit 2
        ;;
esac

echo "======================================"
echo "       ACCESS REMEDIATION"
echo "======================================"

if [[ "$DRY_RUN" == true ]]; then
    echo "MODE: DRY RUN - no changes will be made"
else
    echo "MODE: APPLY"
fi

echo
echo "1. PRE-FLIGHT VALIDATION"

if [[ ! -f "$CONFIG_FILE" ]]; then
    echo "ERROR: Approved access configuration not found." >&2
    exit 2
fi

if [[ ! -f "$SSH_KEY" ]]; then
    echo "ERROR: HELPER SSH key not found." >&2
    exit 2
fi

if ! command -v python3 >/dev/null 2>&1; then
    echo "ERROR: Python 3 is required." >&2
    exit 2
fi

if ! command -v ssh >/dev/null 2>&1; then
    echo "ERROR: SSH client is required." >&2
    exit 2
fi

if ! python3 -c '
import json
import sys

with open(sys.argv[1], encoding="utf-8") as file:
    config = json.load(file)

required = [
    "approved_users",
    "approved_groups",
    "approved_sudo_users",
    "protected_accounts"
]

for key in required:
    if key not in config:
        raise ValueError(f"Missing configuration field: {key}")

if not isinstance(config["approved_users"], list):
    raise ValueError("approved_users must be a list")

if not isinstance(config["approved_groups"], dict):
    raise ValueError("approved_groups must be an object")

if not isinstance(config["approved_sudo_users"], list):
    raise ValueError("approved_sudo_users must be a list")

if not isinstance(config["protected_accounts"], list):
    raise ValueError("protected_accounts must be a list")

if not {"root", "ubuntu"}.issubset(config["protected_accounts"]):
    raise ValueError("root and ubuntu must be protected")
' "$CONFIG_FILE"; then
    echo "ERROR: Invalid approved access configuration." >&2
    exit 2
fi

echo "Configuration validation: OK"
echo "SSH key validation: OK"
echo "Required tools: OK"


echo
echo "2. LOADING APPROVED ACCESS POLICY"

APPROVED_USERS="$(python3 -c '
import json, sys
with open(sys.argv[1], encoding="utf-8") as f:
    data = json.load(f)
print("\n".join(data["approved_users"]))
' "$CONFIG_FILE")"

APPROVED_GROUPS="$(python3 -c '
import json, sys
with open(sys.argv[1], encoding="utf-8") as f:
    data = json.load(f)
for group, users in data["approved_groups"].items():
    for user in users:
        print(f"{group}:{user}")
' "$CONFIG_FILE")"

APPROVED_SUDO_USERS="$(python3 -c '
import json, sys
with open(sys.argv[1], encoding="utf-8") as f:
    data = json.load(f)
print("\n".join(data["approved_sudo_users"]))
' "$CONFIG_FILE")"

PROTECTED_ACCOUNTS="$(python3 -c '
import json, sys
with open(sys.argv[1], encoding="utf-8") as f:
    data = json.load(f)
print("\n".join(data["protected_accounts"]))
' "$CONFIG_FILE")"

echo "Approved users loaded: $(printf '%s\n' "$APPROVED_USERS" | grep -c .)"
echo "Approved group memberships loaded: $(printf '%s\n' "$APPROVED_GROUPS" | grep -c .)"
echo "Approved sudo users loaded: $(printf '%s\n' "$APPROVED_SUDO_USERS" | grep -c .)"
echo "Protected accounts loaded: $(printf '%s\n' "$PROTECTED_ACCOUNTS" | grep -c .)"


echo
echo "3. HELPER CONNECTIVITY VALIDATION"

remote() {
    ssh -n -i "$SSH_KEY" \
        -o BatchMode=yes \
        -o ConnectTimeout=10 \
        "$HELPER" "$1"
}

if ! remote 'hostname' >/dev/null 2>&1; then
    echo "ERROR: Cannot connect to HELPER." >&2
    exit 2
fi

if ! remote 'sudo -n true' >/dev/null 2>&1; then
    echo "ERROR: HELPER sudo access unavailable." >&2
    exit 2
fi

echo "HELPER SSH connection: OK"
echo "HELPER sudo access: OK"


echo
echo "4. CHECKING PROJECT ACCOUNTS"

REMOTE_PROJECT_USERS="$(remote "getent passwd | awk -F: '\$1 ~ /^(fin_|eng_|ops_)/ || \$1 == \"leaver\" {print \$1}'")"

UNAPPROVED_USERS=""

while IFS= read -r user; do
    [[ -z "$user" ]] && continue

    if ! grep -Fxq -- "$user" <<< "$APPROVED_USERS"; then
        UNAPPROVED_USERS+="${user}"$'\n'
        echo "UNAPPROVED ACCOUNT FOUND: $user"
    fi
done <<< "$REMOTE_PROJECT_USERS"

if [[ -z "$UNAPPROVED_USERS" ]]; then
    echo "All project accounts are approved."
fi


create_backup() {
    echo
    echo "CREATING HELPER ACCESS BACKUP"

    if ! BACKUP_PATH="$(remote "sudo -n bash -c '
        set -Eeuo pipefail

        backup_root=/var/backups/linux-access-audit
        install -d -o root -g root -m 700 \"\$backup_root\"

        destination=\$(mktemp -d \"\$backup_root/backup-XXXXXXXX\")
        chmod 700 \"\$destination\"

        getent passwd | grep -E \"^(fin_[^:]*|eng_[^:]*|ops_[^:]*|leaver):\" > \"\$destination/project-passwd.txt\"

        while IFS=: read -r user _; do
            passwd -S \"\$user\"
        done < \"\$destination/project-passwd.txt\" > \"\$destination/project-account-status.txt\"

        getent group finance engineering operations sudo admin > \"\$destination/project-groups.txt\"

        for folder in finance engineering operations; do
            stat -c \"%n %U %G %a\" \"/srv/shared/\$folder\"
        done > \"\$destination/shared-folders.txt\"

        test \"\$(wc -l < \"\$destination/project-passwd.txt\")\" -eq 10
        test \"\$(wc -l < \"\$destination/project-account-status.txt\")\" -eq 10
        test \"\$(wc -l < \"\$destination/project-groups.txt\")\" -eq 5
        test \"\$(wc -l < \"\$destination/shared-folders.txt\")\" -eq 3

        chmod 600 \"\$destination/\"*.txt

        printf \"%s\\n\" \"\$destination\"
    '")"; then
        echo "ERROR: Backup creation failed. Remediation must stop." >&2
        return 1
    fi

    if [[ -z "$BACKUP_PATH" ]]; then
        echo "ERROR: No backup path returned." >&2
        return 1
    fi

    echo "Backup created and validated: $BACKUP_PATH"
}

echo

echo "5. CHECKING DEPARTMENT GROUP MEMBERSHIPS"

GROUP_DIFFERENCES=""

while IFS= read -r entry; do
    [[ -z "$entry" ]] && continue

    group="${entry%%:*}"
    user="${entry#*:}"

    if ! remote "id -nG '$user' | tr ' ' '\n' | grep -Fxq '$group'"; then
        GROUP_DIFFERENCES+="MISSING:$group:$user"$'\n'
        echo "MISSING MEMBERSHIP: $user should belong to $group"
    fi
done <<< "$APPROVED_GROUPS"

while IFS= read -r group; do
    [[ -z "$group" ]] && continue

    actual_members="$(remote "getent group '$group' | cut -d: -f4 | tr ',' '\n'")"

    while IFS= read -r user; do
        [[ -z "$user" ]] && continue

        if ! grep -Fxq "$group:$user" <<< "$APPROVED_GROUPS"; then
            GROUP_DIFFERENCES+="EXTRA:$group:$user"$'\n'
            echo "UNAPPROVED MEMBERSHIP: $user belongs to $group"
        fi
    done <<< "$actual_members"

done < <(printf '%s\n' finance engineering operations)

if [[ -z "$GROUP_DIFFERENCES" ]]; then
    echo "Department group memberships match approved policy."
fi

echo
echo "6. CHECKING SHARED FOLDER PERMISSIONS"

FOLDER_DIFFERENCES=""

while IFS=: read -r folder group; do
    actual="$(remote "stat -c '%U:%G:%a' '$folder'")"
    expected="root:$group:2770"

    if [[ "$actual" != "$expected" ]]; then
        FOLDER_DIFFERENCES+="$folder"$'\n'
        echo "PERMISSION MISMATCH: $folder"
        echo "  Expected: $expected"
        echo "  Actual:   $actual"
    else
        echo "OK: $folder ($actual)"
    fi
done <<'EOF'
/srv/shared/finance:finance
/srv/shared/engineering:engineering
/srv/shared/operations:operations
EOF

if [[ -z "$FOLDER_DIFFERENCES" ]]; then
    echo "All shared folder permissions match approved policy."
fi

echo
echo "7. CHECKING SUDO ACCESS"

ACTUAL_SUDO_USERS="$(remote "getent group sudo | cut -d: -f4 | tr ',' '\n'")"

SUDO_DIFFERENCES=""

while IFS= read -r user; do
    [[ -z "$user" ]] && continue

    if ! grep -Fxq "$user" <<< "$ACTUAL_SUDO_USERS"; then
        SUDO_DIFFERENCES+="MISSING:$user"$'\n'
        echo "MISSING SUDO ACCESS: $user should be in the sudo group"
    fi
done <<< "$APPROVED_SUDO_USERS"

while IFS= read -r user; do
    [[ -z "$user" ]] && continue

    if ! grep -Fxq "$user" <<< "$APPROVED_SUDO_USERS"; then
        SUDO_DIFFERENCES+="EXTRA:$user"$'\n'
        echo "UNAPPROVED SUDO ACCESS: $user"
    fi
done <<< "$ACTUAL_SUDO_USERS"

if [[ -z "$SUDO_DIFFERENCES" ]]; then
    echo "Sudo group membership matches approved policy."
fi

echo "8. REMEDIATION PLAN"

NEEDS_LOCK=""

if [[ -n "$UNAPPROVED_USERS" ]]; then
    while IFS= read -r user; do
        [[ -z "$user" ]] && continue

        if grep -Fxq -- "$user" <<< "$PROTECTED_ACCOUNTS"; then
            echo "PROTECTED ACCOUNT: $user - SKIPPING"
            continue
        fi

        ACCOUNT_STATUS="$(remote "sudo -n passwd -S '$user' | awk '{print \$2}'")"

        if [[ "$ACCOUNT_STATUS" == "L" || "$ACCOUNT_STATUS" == "LK" ]]; then
            echo "ALREADY LOCKED: $user - no action needed"
        else
            NEEDS_LOCK+="${user}"$'\n'

            if [[ "$DRY_RUN" == true ]]; then
                echo "DRY RUN: Would lock account: $user"
            else
                echo "ACCOUNT NEEDS LOCKING: $user"
            fi
        fi
    done <<< "$UNAPPROVED_USERS"
else
    echo "No unapproved accounts require locking."
fi

echo
echo "9. PRE-REMEDIATION BACKUP"

if [[ "$DRY_RUN" == false ]]; then
    if ! create_backup; then
        echo "ERROR: Backup failed. Stopping remediation." >&2
        exit 2
    fi
else
    echo "DRY RUN: Backup and remediation changes skipped."
fi

echo
echo "10. APPLYING ACCOUNT REMEDIATION"

if [[ "$DRY_RUN" == false ]]; then
    while IFS= read -r user; do
        [[ -z "$user" ]] && continue

        if grep -Fxq -- "$user" <<< "$PROTECTED_ACCOUNTS"; then
            echo "SKIP: Protected account $user"
            continue
        fi

        if [[ -n "$NEEDS_LOCK" ]] && grep -Fxq -- "$user" <<< "$NEEDS_LOCK"; then
            echo "Locking unapproved account: $user"

            if ! remote "sudo -n usermod -L '$user'"; then
                echo "ERROR: Failed to lock $user" >&2
                exit 2
            fi
        fi
    done <<< "$UNAPPROVED_USERS"
else
    echo "DRY RUN: Account changes skipped."
fi

echo
echo "11. APPLYING DEPARTMENT GROUP REMEDIATION"

if [[ "$DRY_RUN" == false ]]; then
    while IFS=: read -r action group user; do
        [[ -z "$action" ]] && continue

        case "$action" in
            MISSING)
                echo "Adding $user to $group"
                if ! remote "sudo -n usermod -aG '$group' '$user'"; then
                    echo "ERROR: Could not add $user to $group" >&2
                    exit 2
                fi
                ;;
            EXTRA)
                echo "Removing $user from $group"
                if ! remote "sudo -n gpasswd -d '$user' '$group'"; then
                    echo "ERROR: Could not remove $user from $group" >&2
                    exit 2
                fi
                ;;
        esac
    done <<< "$GROUP_DIFFERENCES"
else
    echo "DRY RUN: Group changes skipped."
fi

echo
echo "12. APPLYING SUDO REMEDIATION"

if [[ "$DRY_RUN" == false ]]; then
    while IFS=: read -r action user; do
        [[ -z "$action" ]] && continue

        case "$action" in
            MISSING)
                echo "Adding approved sudo user: $user"
                if ! remote "sudo -n usermod -aG sudo '$user'"; then
                    echo "ERROR: Could not add $user to sudo" >&2
                    exit 2
                fi
                ;;
            EXTRA)
                if grep -Fxq -- "$user" <<< "$PROTECTED_ACCOUNTS"; then
                    echo "SKIP: Protected sudo account $user"
                    continue
                fi

                echo "Removing unapproved sudo user: $user"
                if ! remote "sudo -n gpasswd -d '$user' sudo"; then
                    echo "ERROR: Could not remove $user from sudo" >&2
                    exit 2
                fi
                ;;
        esac
    done <<< "$SUDO_DIFFERENCES"
else
    echo "DRY RUN: Sudo changes skipped."
fi

echo
echo "13. APPLYING SHARED FOLDER REMEDIATION"

if [[ "$DRY_RUN" == false ]]; then
    while IFS=: read -r folder group; do
        [[ -z "$folder" ]] && continue

        actual="$(remote "stat -c '%U:%G:%a' '$folder'")"
        expected="root:$group:2770"

        if [[ "$actual" != "$expected" ]]; then
            echo "Correcting permissions: $folder"

            if ! remote "sudo -n chown root:'$group' '$folder' && sudo -n chmod 2770 '$folder'"; then
                echo "ERROR: Could not correct $folder" >&2
                exit 2
            fi
        else
            echo "Already correct: $folder"
        fi
    done <<'EOF'
/srv/shared/finance:finance
/srv/shared/engineering:engineering
/srv/shared/operations:operations
EOF
else
    echo "DRY RUN: Folder changes skipped."
fi
