# TICKET-005: Incorrect Files Server Hostname Mapping

**Classification:** Internal
**Status:** Resolved; remediation verified
**Affected host:** APP (172.31.13.23)
**Expected files server:** HELPER (172.31.2.58)
**Hostname:** files.lab.test

## Problem

The hostname files.lab.test did not resolve to the intended files
server. An incorrect local hostname mapping could direct applications
to the wrong machine.

## Fault Simulation

Added an incorrect entry to APP's /etc/hosts:

172.31.13.23 files.lab.test

The hostname then resolved to APP instead of HELPER.

## Evidence

- docs/evidence/TICKET-005/before.txt
- docs/evidence/TICKET-005/after.txt
- docs/evidence/TICKET-005/after-fix.txt

## Root Cause

An incorrect hostname-to-IP mapping in the APP hosts file.

## Impact

Applications connecting to files.lab.test could reach APP instead
of the intended files server on HELPER.

## Remediation

1. Created and verified a backup of /etc/hosts.
2. Removed the incorrect APP mapping.
3. Added the correct mapping:

   172.31.2.58 files.lab.test

4. Verified resolution using getent hosts.
5. Tested SSH connectivity through files.lab.test.
6. Preserved SSH host-key verification using HostKeyAlias.

## Verification

Hostname resolution returned:

172.31.2.58 files.lab.test

SSH through files.lab.test successfully returned:

ip-172-31-2-58

The original hosts file backup remains preserved at:

/etc/hosts.pre-fault5.bak

## Prevention

- Verify hostname-to-IP mappings before deployment.
- Maintain backups before editing system configuration.
- Test name resolution and service connectivity after changes.
- Preserve SSH host-key verification.

## Final Result

Resolved. files.lab.test correctly resolves to HELPER and
SSH connectivity has been verified.
