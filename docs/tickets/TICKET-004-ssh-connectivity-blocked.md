# TICKET-004: APP-to-HELPER SSH Connectivity Blocked

**Classification:** Internal  
**Status:** Resolved; remediation verified  
**Affected host:** HELPER (172.31.2.58)  
**Source host:** APP (172.31.13.23)  
**Affected service:** SSH (TCP port 22)

## Problem

APP could not establish an SSH connection to HELPER.
The connection was refused, preventing remote administration
and access-audit operations.

## Fault Simulation

A temporary iptables INPUT rule was inserted on HELPER:

`iptables -I INPUT 1 -s 172.31.13.23 -p tcp --dport 22 -j REJECT`

The rule rejected SSH connections originating from APP only.

## Evidence

- `docs/evidence/TICKET-004/before.txt`
- `docs/evidence/TICKET-004/after-fix.txt`

## Root Cause

An inbound firewall rule on HELPER explicitly rejected TCP port 22
traffic from APP's private IP address.

## Impact

APP could not connect to HELPER over SSH.
The direct Windows-to-HELPER recovery connection remained available.

## Remediation

Removed the exact temporary firewall rule:

`iptables -D INPUT -s 172.31.13.23 -p tcp --dport 22 -j REJECT`

Verified that the HELPER INPUT chain returned to its original
ACCEPT policy with no rules.

## Verification

- APP-to-HELPER SSH worked before fault injection.
- APP-to-HELPER SSH failed while the rule was active.
- APP-to-HELPER SSH succeeded after rule removal.
- Direct Windows-to-HELPER access remained available.
- The temporary rule was not made persistent.

## Prevention

- Review firewall rules before changing remote access.
- Restrict firewall changes to the intended source and service.
- Maintain an independent recovery session during firewall testing.
- Verify connectivity after every firewall change.

## Final Result

Resolved. APP can connect to HELPER over SSH again.
