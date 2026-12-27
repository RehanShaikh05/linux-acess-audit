#!/usr/bin/env bash

# Linux Access Audit
# Read-only security inventory of HELPER.
# Run from APP.

set -Eeuo pipefail

# Invoked indirectly by the ERR trap.
# shellcheck disable=SC2329
audit_error() {
    local rc=$1
    printf "ERROR: Audit collection failed (status %s).\n" "$rc" >&2
    exit 2
}

trap 'audit_error "$?"' ERR

LOCK_FILE="/tmp/linux-access-audit.lock"
exec 200>"$LOCK_FILE"

if ! flock -n 200; then
    echo "ERROR: Another audit is already running."
    exit 11
fi

HELPER="ubuntu@172.31.2.58"
SSH_KEY="$HOME/.ssh/app_to_helper"

if [[ ! -f "$SSH_KEY" ]]; then
    echo "ERROR: SSH key not found."
    exit 2
fi

remote() {
    if ! ssh -i "$SSH_KEY" \
        -o BatchMode=yes \
        -o ConnectTimeout=10 \
        "$HELPER" "$1"; then
        echo "ERROR: Remote command failed: $1" >&2
        return 1
    fi
}

echo "======================================"
echo "        LINUX ACCESS AUDIT"
echo "======================================"

echo
echo "1. SSH CONNECTIVITY"

if ! remote 'hostname' >/dev/null 2>&1; then
    echo "ERROR: Cannot connect to HELPER."
    exit 2
fi
echo "SSH connection: OK"

echo
echo "2. REMOTE SUDO"

if ! remote 'sudo -n true' >/dev/null 2>&1; then
    echo "ERROR: Remote sudo unavailable."
    exit 2
fi
echo "Remote sudo: OK"

echo
echo "3. PROJECT ACCOUNTS"

remote "getent passwd | grep -E '^(fin_[^:]*|eng_[^:]*|ops_[^:]*|leaver):' || test \$? -eq 1"

echo
echo "4. DEPARTMENT GROUPS"

remote "getent group finance engineering operations"

echo
echo "5. SUDO GROUP MEMBERS"

remote "getent group sudo"

echo
echo "6. ACTIVE SUDO RULES"

remote "sudo -n bash -c 'grep -nEv \"^[[:space:]]*(#|$)\" /etc/sudoers; find /etc/sudoers.d -maxdepth 1 -type f -exec grep -nEv \"^[[:space:]]*(#|$)\" {} +'"

echo
echo "7. SHARED FOLDER PERMISSIONS"

remote "sudo -n ls -ld /srv/shared/finance /srv/shared/engineering /srv/shared/operations"

echo
echo "8. WORLD-WRITABLE FILES (PROJECT AREAS)"

remote "sudo -n find /srv/shared /home -xdev -type f -perm -0002 -print"

echo
echo "9. SSH PRIVATE KEY PERMISSIONS"

remote "sudo -n find /home -type f \( -name 'id_*' -o -name '*_rsa' -o -name '*_ed25519' -o -name '*_ecdsa' \) ! -name '*.pub' -printf '%m %u:%g %p\n'"

echo
echo "10. SUDO CONFIGURATION VALIDATION"

remote "sudo -n visudo -c"

echo
echo "======================================"
echo "AUDIT DATA COLLECTION COMPLETE"
echo "======================================"

exit 0

