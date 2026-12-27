# TICKET-002: Disk Capacity Exhaustion

Classification: Internal
Status: Resolved; isolated lab filesystem unmounted
Date: 2026-12-27
Affected host: HELPER (172.31.2.58)

## Problem
A user-owned file consumed the available capacity on a filesystem.
Further data writes failed.

## Lab Simulation
Created a bounded 64 MiB filesystem at /mnt/audit-lab.
Created a 54 MiB test file owned by fin_ana.

## Evidence
- disk-usage.txt: isolated filesystem at 100%;
  actual root filesystem at 35%.
- file-ownership.txt: test file owned by fin_ana.
- failed-write.txt: additional write returned
  "No space left on device".

## Root Cause
The test filesystem ran out of available data blocks
after the user-owned test file consumed its capacity.

## Safety
The real root filesystem was not filled.
The simulation was confined to a 64 MiB disk image.

## Remediation
Unmounted /mnt/audit-lab after capturing evidence.
The real root filesystem remains healthy at 35% usage.
The disk image and test files are preserved for audit purposes.

## Prevention
Monitor filesystem capacity, establish usage alerts,
and apply appropriate quotas and retention policies.

## Result
Fault reproduced, evidence preserved, and isolated filesystem
successfully unmounted. Real root filesystem unaffected.
