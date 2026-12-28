# Linux Access Audit — Rollback Baseline

**Verification date:** 28 December 2026  
**Environment:** AWS EC2 APP and HELPER instances  
**Status:** Baseline captured and verified

## 1. Backup verification

A backup was created on the HELPER instance before further remediation work.

The backup contains:

- Project account records
- Project account password-lock status
- Department and administrative group records
- Shared-folder ownership, group, and permission metadata

Backup security permissions were verified:

- Backup directory: `700`, owned by `root:root`
- Backup files: `600`, owned by `root:root`

Backup record counts:

| Backup data | Expected records | Verified |
|---|---:|---|
| Project accounts | 10 | Yes |
| Account status records | 10 | Yes |
| Group records | 5 | Yes |
| Shared-folder records | 3 | Yes |

## 2. Account status baseline

All 10 project accounts were checked using `passwd -S`.

Result:

- Locked accounts (`L`): 10
- Other account statuses: 0

**Safety requirement:** Rollback must preserve each account's original lock status. It must never blindly unlock accounts.

## 3. Group membership baseline

The following groups were captured and compared with the current HELPER configuration:

- `finance`
- `engineering`
- `operations`
- `sudo`
- `admin`

Results:

- Department memberships matched the backup.
- The `sudo` group contained the existing administrative account `ubuntu`.
- The `admin` group was empty.

**Safety requirement:** Group restoration must modify only the 10 project accounts. It must preserve non-project members, especially existing administrative access.

## 4. Shared-folder baseline

The three shared folders were verified:

| Folder | Owner | Group | Mode |
|---|---|---|---|
| `/srv/shared/finance` | root | finance | 2770 |
| `/srv/shared/engineering` | root | engineering | 2770 |
| `/srv/shared/operations` | root | operations | 2770 |

All three matched the captured baseline.

## 5. Rollback script status

The current `bin/rollback.sh` has passed:

- Bash syntax validation
- ShellCheck
- Backup directory and file permission checks
- Backup record-count validation
- Dry-run preflight validation

It currently validates backup integrity only.

**Actual restoration is not implemented yet.** The script must not be described as a fully functional rollback mechanism until account status, group membership, and folder metadata restoration are implemented and tested.

## 6. Remaining safety work

Before enabling actual restoration:

1. Implement account-status comparison and safe restoration.
2. Restore only project-user group memberships.
3. Preserve non-project group members and administrative access.
4. Validate shared-folder paths against an explicit allowlist.
5. Validate ownership, group, and permission values before restoration.
6. Add post-remediation verification to `bin/fix.sh`.
7. Test rollback and failure scenarios in a safe environment.

## 7. Current conclusion

The backup baseline is validated, and the current HELPER configuration matches the captured account, group, and folder baseline.

Rollback backup validation and read-only comparison are implemented and tested. The script is restricted to dry-run mode. Actual restoration is not implemented, and no system changes were made during verification.
