#!/usr/bin/env python3
"""Guard the password-field convention in the Flutter shell.

`obscureText: true` only masks the glyphs; on Windows it neither tells TSF that
the field is a password nor hides the IME candidate window. Every obscured
field must therefore:

* declare a visible-password keyboard with autocorrect / suggestions off, and
* be wrapped in `PasswordImeScope`, which asks the Windows runner to detach the
  IMM32 context and swallow WM_IME_* messages while the field has focus.

See app/windows/runner/ime_guard.cpp for the native half.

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
SCOPE = re.compile(r"PasswordImeScope\(")

# How far above an `obscureText:` line the opening `PasswordImeScope(` may sit.
# The wrapper can carry a comment / `enabled:` argument before `child:`.
SCOPE_LOOKBEHIND = 6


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
            preceding = "\n".join(
                lines[max(0, index - SCOPE_LOOKBEHIND) : index]
            )
            if not SCOPE.search(preceding):
                errors.append(
                    f"{path.relative_to(ROOT)}:{index + 1}: "
                    "obscured field is not wrapped in `PasswordImeScope`"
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
