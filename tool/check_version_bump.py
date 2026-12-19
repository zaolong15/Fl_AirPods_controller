#!/usr/bin/env python3
"""Fail unless pubspec.yaml version increased compared with the update base.

GitHub Actions usage (env provided by workflow):
  EVENT_NAME=pull_request PR_BASE_SHA=...
  EVENT_NAME=push PUSH_BEFORE_SHA=... REF=refs/heads/main
Local usage:
  python3 tool/check_version_bump.py --base HEAD~1
"""

from __future__ import annotations

import os
import re
import subprocess
import sys
from pathlib import Path

VERSION_RE = re.compile(r"^version:\s*(\d+)\.(\d+)\.(\d+)\+(\d+)\s*(?:#.*)?$")


def git(*args: str) -> str:
    return subprocess.check_output(
        ["git", *args], text=True, encoding="utf-8"
    ).strip()


def commit_exists(sha: str) -> bool:
    return (
        subprocess.run(
            ["git", "cat-file", "-e", f"{sha}^{{commit}}"],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        ).returncode
        == 0
    )


def parse_version(text: str, source: str) -> tuple[tuple[int, int, int], int]:
    for line in text.splitlines():
        match = VERSION_RE.match(line.strip())
        if match:
            major, minor, patch, build = (int(value) for value in match.groups())
            return (major, minor, patch), build
    raise ValueError(f"{source}: expected `version: MAJOR.MINOR.PATCH+BUILD`")


def fmt(name: tuple[int, int, int]) -> str:
    return f"{name[0]}.{name[1]}.{name[2]}"


def _is_non_app_change(path: str) -> bool:
    """Paths whose edits do not require an app version bump."""
    return (
        path.startswith(".github/")
        or path.startswith(".claude/")
        or path.startswith("tool/")
        or path.endswith(".md")
        or path == "skills-lock.json"
    )


def main() -> int:
    if len(sys.argv) == 3 and sys.argv[1] == "--base":
        base = sys.argv[2]
        label = base
    elif len(sys.argv) != 1:
        print("usage: check_version_bump.py [--base <git-rev>]", file=sys.stderr)
        return 2
    else:
        event = os.environ.get("EVENT_NAME", "")
        ref = os.environ.get("REF", "")
        if event == "workflow_dispatch":
            print("version check skipped: workflow_dispatch (rebuild of an existing commit)")
            return 0
        if event == "push" and (
            ref.startswith("refs/tags/") or os.environ.get("DELETED") == "true"
        ):
            print("version check skipped: tag push or branch deletion")
            return 0
        if event == "pull_request":
            base = os.environ.get("PR_BASE_SHA", "")
            label = f"PR base {base[:12]}"
        elif event == "push":
            base = os.environ.get("PUSH_BEFORE_SHA", "")
            if not base or set(base) == {"0"}:
                print("version check skipped: initial push / new branch")
                return 0
            label = f"previous commit {base[:12]}"
        else:
            print(f"error: unsupported event {event!r}; pass --base <git-rev>", file=sys.stderr)
            return 2
        if not base:
            print(f"error: missing base SHA for {event}", file=sys.stderr)
            return 2

    if not commit_exists(base):
        subprocess.run(
            ["git", "fetch", "--no-tags", "--depth=1", "origin", base],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            check=False,
        )
    if not commit_exists(base):
        print(
            f"error: base commit {base} unavailable; fetch history or avoid force-push",
            file=sys.stderr,
        )
        return 2

    if (
        subprocess.run(
            ["git", "cat-file", "-e", f"{base}:pubspec.yaml"],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        ).returncode
        != 0
    ):
        print(f"version check skipped: pubspec.yaml absent at {label}")
        return 0

    # Doc/CI/tooling-only changes (common for manual GitHub web edits or
    # workflow tweaks) are not app updates and do not require a version bump.
    changed = [line for line in git("diff", "--name-only", base).splitlines() if line]
    app_changed = [path for path in changed if not _is_non_app_change(path)]
    if changed and not app_changed:
        print(
            "version check skipped: only non-app files changed ("
            + ", ".join(changed[:5])
            + ("..." if len(changed) > 5 else "")
            + ")"
        )
        return 0

    base_text = git("show", f"{base}:pubspec.yaml")
    current_text = Path("pubspec.yaml").read_text(encoding="utf-8")
    try:
        base_name, base_code = parse_version(base_text, f"pubspec.yaml @ {label}")
        current_name, current_code = parse_version(current_text, "pubspec.yaml @ HEAD")
    except ValueError as exc:
        print(f"error: {exc}", file=sys.stderr)
        return 1

    errors = []
    if current_code <= base_code:
        errors.append(
            f"versionCode (+N) must increase: {base_code} -> {current_code}"
        )
    if current_name <= base_name:
        errors.append(
            f"versionName must increase: {fmt(base_name)} -> {fmt(current_name)}"
        )
    if errors:
        for error in errors:
            print(f"error: {error}", file=sys.stderr)
        print(
            "Update `version:` in pubspec.yaml (for example 2.3.0+4 -> 2.4.0+5) and push again.",
            file=sys.stderr,
        )
        return 1

    print(
        f"version bump OK: {fmt(base_name)}+{base_code} -> {fmt(current_name)}+{current_code}"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
