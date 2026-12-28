# Linux Access Audit

## Project Overview

A Linux system administration and security auditing project
that checks user accounts, group memberships, sudo privileges,
file permissions, and SSH access.

## Environment

- Application VM: Ubuntu EC2
- Helper VM: Ubuntu EC2
- Version control: Git and GitHub
- Automation: Bash and Python

## Project Structure

- bin/: Shell scripts
- src/: Python source code
- tests/: Automated tests
- schedule/: Scheduled tasks
- docs/tickets/: Incident tickets
- docs/: Project documentation

## Planned Features

1. Audit Linux users and groups.
2. Check sudo privileges.
3. Detect world-writable files.
4. Check SSH key permissions.
5. Compare actual access with approved access.
6. Generate a severity-ranked audit report.
7. Safely remediate unauthorized access.
8. Validate rollback backups and compare current access against saved baselines (dry-run only).

## Security Principles

- Never delete user accounts or files during remediation.
- Never modify the active administrator or root account.
- Support dry-run before making changes.
- Save state before remediation.
- Never commit passwords, private keys, or credentials.

## Project Status

Initial infrastructure and GitHub repository setup completed.
