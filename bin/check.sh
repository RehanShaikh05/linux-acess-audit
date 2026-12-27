
#!/usr/bin/env bash

# Linux Access Audit
# Read-only security inventory of HELPER.
# Run from APP.

set -u

HELPER="ubuntu@172.31.2.58"
SSH_KEY="$HOME/.ssh/app_to_helper"

if [[ ! -f "$SSH_KEY" ]]; then
    echo "ERROR: SSH key not found."
    exit 2
fi

remote() {
    ssh -i "$SSH_KEY" \
        -o BatchMode=yes \
        -o ConnectTimeout=10 \
        "$HELPER" "$1"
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

remote "getent passwd | grep -E '^(fin_[^:]*|eng_[^:]*|ops_[^:]*|leaver):' || true"

echo
echo "4. DEPARTMENT GROUPS"

remote "getent group finance engineering operations"

echo
echo "5. SUDO GROUP MEMBERS"

remote "getent group sudo"

echo
echo "6. ACTIVE SUDO RULES"

remote "sudo -n grep -nEv '^[[:space:]]*(#|$)' /etc/sudoers /etc/sudoers.d/* 2>/dev/null || true"

echo
echo "7. SHARED FOLDER PERMISSIONS"

remote "sudo -n ls -ld /srv/shared/finance /srv/shared/engineering /srv/shared/operations"

echo
echo "8. WORLD-WRITABLE FILES (PROJECT AREAS)"

remote "sudo -n find /srv/shared /home -xdev -type f -perm -0002 -print 2>/dev/null || true"

echo
echo "9. SSH PRIVATE KEY PERMISSIONS"

remote "sudo -n find /home -path '*/.ssh/*' -type f ! -name '*.pub' -printf '%m %u:%g %p\n' 2>/dev/null || true"

echo
echo "10. SUDO CONFIGURATION VALIDATION"

remote "sudo -n visudo -c"

echo
echo "======================================"
echo "AUDIT DATA COLLECTION COMPLETE"
echo "======================================"

exit 0

