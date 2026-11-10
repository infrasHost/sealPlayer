#!/usr/bin/env python3
"""Guard the password-field convention in the Flutter shell.

`obscureText: true` only masks the glyphs; it does not tell Windows TSF that
the field is a password, so a plain `TextInputType.text` still raises the IME
candidate window and can insert full-width characters into a password. Every
obscured field must therefore also declare a visible-password keyboard and
turn off autocorrect / suggestions.

Run standalone or from tool/package.sh:
    python tool/check_password_fields.py
"""

from __future__ import annotations

import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
UI_DIR = ROOT / "app" / "lib"

REQUIRED = (
    "keyboardType: TextInputType.visiblePassword",
    "autocorrect: false",
    "enableSuggestions: false",
)

OBSCURED = re.compile(r"^\s*obscureText:")


def main() -> int:
    errors: list[str] = []
    checked = 0
    for path in sorted(UI_DIR.rglob("*.dart")):
        lines = path.read_text(encoding="utf-8").splitlines()
        for index, line in enumerate(lines):
            if not OBSCURED.match(line):
                continue
            checked += 1
            following = "\n".join(lines[index + 1 : index + 5])
            for requirement in REQUIRED:
                if requirement not in following:
                    errors.append(
                        f"{path.relative_to(ROOT)}:{index + 1}: "
                        f"obscured field is missing `{requirement}`"
                    )
    if checked == 0:
        print("FATAL: no obscured text fields found (guard is stale)")
        return 1
    if errors:
        for error in errors:
            print("PASSWORD_FIELD_ERROR " + error)
        return 1
    print(f"PASSWORD_FIELDS_OK ({checked} fields)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
