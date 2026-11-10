#!/usr/bin/env python3
"""Guard for player/qml: every Text / FluText block that renders a `text:`
property must opt out of Qt's AutoText.

Qt 6 defaults Text (and the vendor FluText, which is a Text) to
Text.AutoText, so an external string containing HTML such as
`<img src=...>` is interpreted as rich text and triggers a remote image
request. First-party QML therefore writes `textFormat: Text.PlainText` on
every instance. The vendor FluInfoBar cannot be edited here; its callers
escape the whole `text` argument with `root.plainText()` instead.

Usage: python check_qml_textformat.py <qml-dir>

Prints one `file:line` per offending block and exits 1, or
`QML_TEXTFORMAT_OK` and exits 0. Only `Text {` / `FluText {` *element*
blocks are inspected, so `FluButton.text`, `placeholderText`, `title`,
`FluMenuItem.text`, etc. are never false positives.
"""

import re
import sys
from pathlib import Path

# An element definition, not `Text.Raised` / `Text.Wrap` / `obj.text`.
_ELEMENT = re.compile(r"\b(?:Text|FluText)\s*\{")
# A `text:` property binding. The look-behind rejects `placeholderText:`,
# `decodeText.text`, `modelData.text`, etc.; `textFormat:` does not match
# because `text` is followed by `Format`, not optional space + colon.
_TEXT_PROP = re.compile(r"(?<![\w.])text\s*:")
_PLAIN = re.compile(r"textFormat\s*:\s*Text\.PlainText")


def _regex_allowed(src, i):
    """True when the '/' at i starts a JS regex literal rather than a division.
    Main.qml's plainText() uses /.../g regexes whose quotes and braces must
    not be parsed as strings or structural braces (a bare /'/g would otherwise
    look like an unterminated single-quoted string and swallow the rest of the
    file, hiding later Text blocks)."""
    j = i - 1
    while j >= 0 and src[j] in " \t\r\n":
        j -= 1
    if j < 0:
        return True
    prev = src[j]
    return not (prev.isalnum() or prev in "_.)]}'\"")


def _clean(src):
    """Return a same-length copy with string literals, regex literals and
    comments blanked to spaces, so brace counting sees only structural
    braces. Newlines are kept to preserve line numbers for reporting."""
    out = list(src)
    i, n = 0, len(src)
    while i < n:
        c = src[i]
        if c == '"' or c == "'":
            quote = c
            j = i + 1
            while j < n:
                if src[j] == "\\":
                    j += 2
                    continue
                if src[j] == quote:
                    j += 1
                    break
                j += 1
            for k in range(i, min(j, n)):
                if src[k] != "\n":
                    out[k] = " "
            i = j
            continue
        if c == "/" and i + 1 < n and src[i + 1] == "/":
            j = src.find("\n", i)
            j = n if j == -1 else j
            for k in range(i, j):
                out[k] = " "
            i = j
            continue
        if c == "/" and i + 1 < n and src[i + 1] == "*":
            end = src.find("*/", i + 2)
            j = n if end == -1 else end + 2
            for k in range(i, j):
                if src[k] != "\n":
                    out[k] = " "
            i = j
            continue
        if c == "/" and _regex_allowed(src, i):
            # JS regex literal: skip to the closing '/', honouring escapes and
            # trailing flags. Its contents (quotes, braces, '//') are inert.
            j = i + 1
            while j < n and src[j] != "\n":
                if src[j] == "\\":
                    j += 2
                    continue
                if src[j] == "/":
                    j += 1
                    while j < n and src[j].isalpha():
                        j += 1
                    break
                j += 1
            for k in range(i, min(j, n)):
                out[k] = " "
            i = j
            continue
        i += 1
    return "".join(out)


def _blocks(cleaned):
    """Yield (open_index, close_index) for each Text/FluText element block,
    matching braces by depth so nested JS/object braces are handled."""
    for m in _ELEMENT.finditer(cleaned):
        o = m.end() - 1  # index of the opening '{'
        depth = 0
        for k in range(o, len(cleaned)):
            ch = cleaned[k]
            if ch == "{":
                depth += 1
            elif ch == "}":
                depth -= 1
                if depth == 0:
                    yield (o, k)
                    break


def main():
    if len(sys.argv) != 2:
        print("usage: check_qml_textformat.py <qml-dir>", file=sys.stderr)
        return 2
    qml_dir = Path(sys.argv[1])
    files = sorted(qml_dir.glob("*.qml"))
    if not files:
        print("no .qml files found in {}".format(qml_dir), file=sys.stderr)
        return 2

    violations = []
    for path in files:
        with open(path, "r", encoding="utf-8", newline="") as f:
            src = f.read()
        cleaned = _clean(src)
        for o, c in _blocks(cleaned):
            body = cleaned[o:c + 1]
            if _TEXT_PROP.search(body) and not _PLAIN.search(body):
                line = src.count("\n", 0, o) + 1
                violations.append("{}:{}".format(path, line))

    if violations:
        for v in violations:
            print(v)
        print("QML_TEXTFORMAT_FAIL ({} block(s))".format(len(violations)),
              file=sys.stderr)
        return 1
    print("QML_TEXTFORMAT_OK")
    return 0


if __name__ == "__main__":
    sys.exit(main())
