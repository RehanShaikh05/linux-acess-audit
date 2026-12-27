# TICKET-001: Expired Account Disrupts Cron Job

Classification: Internal
Status: Resolved
Date: 2026-12-27
Affected host: HELPER (172.31.2.58)
Affected account: fin_ana

## Problem

The approved account fin_ana had an expired account date.
Its scheduled cron job stopped executing.

## Investigation

Initial checks showed:
- Cron service was active.
- Account expiry was initially set to never.
- A harmless test cron job executed successfully.

## Reproduction

Simulated account expiry using:

    sudo chage -E 0 fin_ana

Cron journal reported:

    account fin_ana has expired (account expired)
    Authentication failure

The cron log stopped receiving new timestamps.

## Root Cause

The account expiry date prevented cron from opening
a valid PAM account session for fin_ana.

## Remediation

Restored the original account expiry setting:

    sudo chage -E -1 fin_ana

## Verification

- Account expiry returned to never.
- Cron resumed executing the scheduled job.
- New timestamps appeared in cron.log.

## Prevention

Monitor account expiry dates and compare them against
the approved access configuration.

## Result

Resolved. No users or existing user files were deleted.
