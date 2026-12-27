# TICKET-003: Finance Folder Exposure and Unauthorized Sudo Access

Classification: Confidential  
Status: Resolved; remediation verified 
Date: 2026-12-27  
Affected host: HELPER (172.31.2.58)

## Problem
The finance shared folder was accessible to all local users. The departed contractor account `leaver` also had unauthorized administrative privileges and finance group membership.

## Fault Simulation
1. Changed `/srv/shared/finance` permissions from `2770` to `2777`.
2. Added `leaver` to the `sudo` group.

## Evidence
- `docs/evidence/TICKET-003/before.txt`: original permissions and memberships.
- `docs/evidence/TICKET-003/after.txt`: verified insecure permissions and memberships.
- `docs/evidence/TICKET-003/after-fix.txt`: verified secure state after remediation.

## Root Cause
Excessively permissive directory permissions exposed finance data to unrelated local users. An unapproved account retained finance access and was granted sudo membership.

## Impact
All local users could access and modify the finance shared folder. The unapproved `leaver` account had administrative privileges.

## Remediation
1. Restored /srv/shared/finance permissions to 2770.
2. Removed leaver from the sudo group.
3. Removed leaver from the finance group.
4. Locked leaver using usermod -L.
5. Preserved the ubuntu administrator account and sudo access.
6. Did not delete the leaver account or its files.

## Prevention
- Review directory permissions regularly.
- Enforce approved access lists.
- Audit sudo group membership.
- Review departed-user access promptly.

## Result
All three access issues corrected and verified.
Finance folder permissions are restricted to root and finance.
Leaver has no supplementary group memberships and is locked.
Ubuntu sudo access remains intact.
Evidence preserved in docs/evidence/TICKET-003/.
