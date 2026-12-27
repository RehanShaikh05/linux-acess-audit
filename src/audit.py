
#!/usr/bin/env python3

"""Compare HELPER access against the approved access configuration."""

import json
import re
import subprocess
import sys
from pathlib import Path

PROJECT_DIR = Path(__file__).resolve().parent.parent
CONFIG_FILE = PROJECT_DIR / "config" / "approved_access.json"
CHECK_SCRIPT = PROJECT_DIR / "bin" / "check.sh"


def get_section(output, heading):
    """Return lines belonging to one numbered audit section."""
    lines = output.splitlines()

    for index, line in enumerate(lines):
        if line.strip() == heading:
            result = []

            for following in lines[index + 1:]:
                if re.match(r"^\d+\.", following.strip()):
                    break
                if following.startswith("===="):
                    break
                result.append(following.strip())

            return result

    return []


def add_finding(findings, severity, message):
    findings.append({
        "severity": severity,
        "message": message
    })


def main():
    if not CONFIG_FILE.is_file():
        print(f"ERROR: Configuration not found: {CONFIG_FILE}")
        return 2

    if not CHECK_SCRIPT.is_file():
        print(f"ERROR: Audit script not found: {CHECK_SCRIPT}")
        return 2

    try:
        with CONFIG_FILE.open(encoding="utf-8") as file:
            approved = json.load(file)
    except (OSError, json.JSONDecodeError) as error:
        print(f"ERROR: Cannot read approved configuration: {error}")
        return 2

    print("Collecting HELPER audit data...")

    try:
        result = subprocess.run(
            ["bash", str(CHECK_SCRIPT)],
            capture_output=True,
            text=True,
            timeout=60,
            check=False
        )
    except (OSError, subprocess.TimeoutExpired) as error:
        print(f"ERROR: Audit collection failed: {error}")
        return 2

    if result.returncode != 0:
        print("ERROR: Bash audit script failed.")
        print(result.stderr)
        return 2

    output = result.stdout

    if "AUDIT DATA COLLECTION COMPLETE" not in output:
        print("ERROR: Audit output is incomplete.")
        return 2

    findings = []

    # 1. Compare project accounts.
    approved_users = set(approved["approved_users"])
    account_lines = get_section(output, "3. PROJECT ACCOUNTS")

    actual_users = {
        line.split(":", 1)[0]
        for line in account_lines
        if re.match(r"^[a-zA-Z0-9_-]+:", line)
    }

    for username in sorted(actual_users - approved_users):
        add_finding(
            findings,
            "HIGH",
            f"Unapproved account exists: {username}"
        )

    for username in sorted(approved_users - actual_users):
        add_finding(
            findings,
            "MEDIUM",
            f"Approved account is missing: {username}"
        )

    # 2. Compare department group memberships.
    approved_groups = approved["approved_groups"]
    group_lines = get_section(output, "4. DEPARTMENT GROUPS")
    actual_groups = {}

    for line in group_lines:
        parts = line.split(":")
        if len(parts) >= 4:
            actual_groups[parts[0]] = {
                user for user in parts[3].split(",") if user
            }

    for group, expected_members in approved_groups.items():
        expected = set(expected_members)
        actual = actual_groups.get(group, set())

        for username in sorted(actual - expected):
            add_finding(
                findings,
                "HIGH",
                f"Unapproved member {username} in group {group}"
            )

        for username in sorted(expected - actual):
            add_finding(
                findings,
                "MEDIUM",
                f"Approved member {username} missing from group {group}"
            )

    # 3. Compare sudo group membership.
    approved_sudo = set(approved["approved_sudo_users"])
    sudo_lines = get_section(output, "5. SUDO GROUP MEMBERS")

    actual_sudo = set()
    for line in sudo_lines:
        parts = line.split(":")
        if len(parts) >= 4 and parts[0] == "sudo":
            actual_sudo.update(
                user for user in parts[3].split(",") if user
            )

    for username in sorted(actual_sudo - approved_sudo):
        add_finding(
            findings,
            "HIGH",
            f"Unapproved sudo group member: {username}"
        )

    for username in sorted(approved_sudo - actual_sudo):
        add_finding(
            findings,
            "MEDIUM",
            f"Approved sudo user missing from sudo group: {username}"
        )

    # 4. Check world-writable files reported by Bash.
    writable_lines = get_section(
        output, "8. WORLD-WRITABLE FILES (PROJECT AREAS)"
    )

    for path in writable_lines:
        if path:
            add_finding(
                findings,
                "HIGH",
                f"World-writable file detected: {path}"
            )

    # Display report.
    print()
    print("=" * 55)
    print("             ACCESS AUDIT REPORT")
    print("=" * 55)

    if not findings:
        print("No discrepancies found.")
    else:
        for number, finding in enumerate(findings, start=1):
            print(
                f"{number}. [{finding['severity']}] "
                f"{finding['message']}"
            )

    counts = {
        severity: sum(
            item["severity"] == severity for item in findings
        )
        for severity in ("HIGH", "MEDIUM", "LOW")
    }

    print()
    print("SUMMARY")
    print(f"HIGH findings:   {counts['HIGH']}")
    print(f"MEDIUM findings: {counts['MEDIUM']}")
    print(f"LOW findings:    {counts['LOW']}")
    print(f"TOTAL findings:  {len(findings)}")
    print("=" * 55)

    return 10 if findings else 0


if __name__ == "__main__":
    sys.exit(main())

