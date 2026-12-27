
import json
import unittest
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest.mock import patch
from contextlib import redirect_stdout
from io import StringIO

from src import audit


class AuditTests(unittest.TestCase):

    def test_get_section_extracts_lines(self):
        output = (
            "3. PROJECT ACCOUNTS\n"
            "fin_ana:x:1001\n"
            "leaver:x:1004\n"
            "4. DEPARTMENT GROUPS\n"
            "finance:x:1001\n"
        )

        result = audit.get_section(output, "3. PROJECT ACCOUNTS")

        self.assertEqual(
            result,
            ["fin_ana:x:1001", "leaver:x:1004"]
        )

    def test_get_section_missing_heading(self):
        result = audit.get_section("Some output", "UNKNOWN SECTION")
        self.assertEqual(result, [])

    def test_add_finding_records_high_severity(self):
        findings = []

        audit.add_finding(findings, "HIGH", "Unauthorized account")

        self.assertEqual(len(findings), 1)
        self.assertEqual(findings[0]["severity"], "HIGH")

    def test_add_finding_records_medium_severity(self):
        findings = []

        audit.add_finding(findings, "MEDIUM", "Missing account")

        self.assertEqual(findings[0]["severity"], "MEDIUM")

    def test_main_fails_when_config_missing(self):
        with patch.object(audit, "CONFIG_FILE", Path("/missing/config.json")):
            with redirect_stdout(StringIO()):
                result = audit.main()

        self.assertEqual(result, 2)

    def test_main_success_with_no_findings(self):
        approved_config = {
            "approved_users": ["fin_ana"],
            "approved_groups": {
                "finance": ["fin_ana"],
                "engineering": [],
                "operations": []
            },
            "approved_sudo_users": ["ubuntu"],
            "protected_accounts": ["root", "ubuntu"]
        }

        check_output = (
            "3. PROJECT ACCOUNTS\n"
            "fin_ana:x:1001:1004::/home/fin_ana:/bin/bash\n"
            "4. DEPARTMENT GROUPS\n"
            "finance:x:1001:fin_ana\n"
            "engineering:x:1002:\n"
            "operations:x:1003:\n"
            "5. SUDO GROUP MEMBERS\n"
            "sudo:x:27:ubuntu\n"
            "8. WORLD-WRITABLE FILES (PROJECT AREAS)\n"
            "10. SUDO CONFIGURATION VALIDATION\n"
            "AUDIT DATA COLLECTION COMPLETE\n"
        )

        with TemporaryDirectory() as directory:
            config = Path(directory) / "approved_access.json"
            config.write_text(
                json.dumps(approved_config),
                encoding="utf-8"
            )

            check_script = Path(directory) / "check.sh"
            check_script.write_text(
                "#!/bin/bash\n",
                encoding="utf-8"
            )

            with patch.object(audit, "CONFIG_FILE", config), \
                 patch.object(audit, "CHECK_SCRIPT", check_script), \
                 patch.object(audit.subprocess, "run") as mock_run:

                mock_run.return_value.returncode = 0
                mock_run.return_value.stdout = check_output
                mock_run.return_value.stderr = ""

                with redirect_stdout(StringIO()):
                    result = audit.main()

        self.assertEqual(result, 0)


    def test_main_fails_when_config_invalid(self):
        with TemporaryDirectory() as directory:
            config = Path(directory) / "approved_access.json"
            config.write_text("{invalid json", encoding="utf-8")

            with patch.object(audit, "CONFIG_FILE", config):
                with redirect_stdout(StringIO()):
                    result = audit.main()

        self.assertEqual(result, 2)

    def test_main_fails_when_check_script_missing(self):
        with patch.object(audit, "CHECK_SCRIPT", Path("/missing/check.sh")):
            with redirect_stdout(StringIO()):
                result = audit.main()

        self.assertEqual(result, 2)


if __name__ == "__main__":
    unittest.main()

