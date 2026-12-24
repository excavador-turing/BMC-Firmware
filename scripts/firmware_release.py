#!/usr/bin/env python3
"""Name the next firmware candidate, and turn a tested one into a release.

    scripts/firmware_release.py candidate                    # vX.Y.Z-rc.N for this commit
    scripts/firmware_release.py candidate --version 3.0.0    # a person names the number
    scripts/firmware_release.py final v2.64.0-rc.2           # check, and write the heading

A CANDIDATE is a tag and nothing else: CHANGELOG.md keeps its [Unreleased]. The
number comes from what is under [Unreleased]: a patch if it holds only fixes and
patch releases of the components, a minor otherwise. Nothing depends on that
guess, because a person starts the final release and can name another number.

A FINAL release is the tested candidate plus a changelog heading. `final`
refuses if anything that reaches the board changed after the candidate, using
the same rule that decides whether CI has to build (scripts/build-gate.sh). It
writes the heading and does not commit.

The workflows candidate.yaml and final-release.yaml do the tagging, and run
tests/pins-are-current.sh before they do.
"""

import argparse
import datetime
import os
import pathlib
import re
import subprocess
import sys

FINAL = re.compile(r"^v(\d+)\.(\d+)\.(\d+)$")
CANDIDATE = re.compile(r"^v(\d+)\.(\d+)\.(\d+)-rc\.(\d+)$")
UNRELEASED = re.compile(r"^## \[Unreleased\][^\n]*\n(.*?)(?=^## |\Z)", re.M | re.S)
MOVED = re.compile(r"^- \*\*\S+ (\d+)\.(\d+)\.\d+\*\*, from (\d+)\.(\d+)\.\d+ ", re.M)
# Headings that say nothing about the size of the change.
NEUTRAL = {"tests", "tested", "documented", "note", "notes", "known issue"}


class Stop(Exception):
    """Not releasable as it stands."""


def git(*args):
    done = subprocess.run(["git", *args], capture_output=True, text=True)
    if done.returncode != 0:
        raise Stop(f"git {' '.join(args)}: {done.stderr.strip()}")
    return done.stdout


def numbers(pattern, tags):
    return [tuple(int(n) for n in m.groups()) for m in map(pattern.match, tags) if m]


def name(version):
    return "v" + ".".join(str(n) for n in version)


def unreleased(text):
    found = UNRELEASED.search(text)
    if not found:
        raise Stop("CHANGELOG.md has no [Unreleased] section")
    return found.group(1).strip()


def headed(text):
    """The newest version that has a heading in CHANGELOG.md."""
    found = re.search(r"^## \[v?(\d+)\.(\d+)\.(\d+)\]", text, re.M)
    return tuple(int(n) for n in found.groups()) if found else (0, 0, 0)


def next_version(text, last):
    body = unreleased(text)
    if not body:
        if headed(text) > last:
            return headed(text)  # a person has already written the heading
        raise Stop(f"nothing under [Unreleased] since {name(last)}")
    if headed(text) > last:
        raise Stop(f"{name(headed(text))} has a heading and no tag, and [Unreleased] is not empty")
    sections = re.split(r"^### +(.+?) *$", body, flags=re.M)
    small = True
    for title, content in zip(sections[1::2], sections[2::2]):
        if title.lower() == "components":
            small = small and all((a, b) == (c, d) for a, b, c, d in MOVED.findall(content))
        elif title.lower() not in {"fixed", "security"} | NEUTRAL:
            small = False
    if len(sections) == 1:
        small = False
    major, minor, patch = last
    return (major, minor, patch + 1) if small else (major, minor + 1, 0)


def candidate(wanted):
    tags = git("tag", "--list", "v*").split()
    last = max(numbers(FINAL, tags))
    candidates = numbers(CANDIDATE, tags)
    here = numbers(CANDIDATE, git("tag", "--points-at", "HEAD").split())
    text = pathlib.Path("CHANGELOG.md").read_text()

    if wanted:
        if not FINAL.match("v" + wanted):
            raise Stop(f"{wanted!r} is not X.Y.Z")
        version = tuple(int(n) for n in wanted.split("."))
        if version <= last:
            raise Stop(f"{wanted} is not newer than {name(last)}")
    else:
        # A number a person gave an earlier candidate stays until it is released.
        version = max([next_version(text, last), *[c[:3] for c in candidates if c[:3] > last]])
    if any(c[:3] == version for c in here):
        return dict(tag="", reason=f"this commit already has a candidate for {name(version)}")
    number = max([c[3] for c in candidates if c[:3] == version], default=0) + 1
    return dict(tag=f"{name(version)}-rc.{number}", reason="")


def final(tag, date):
    if not CANDIDATE.match(tag):
        raise Stop(f"{tag!r} is not a candidate tag, vX.Y.Z-rc.N")
    *version, _ = (int(n) for n in CANDIDATE.match(tag).groups())
    version = tuple(version)
    tags = git("tag", "--list", "v*").split()
    if tag not in tags:
        raise Stop(f"there is no tag {tag}")
    newest = max(c for c in numbers(CANDIDATE, tags) if c[:3] == version)
    if CANDIDATE.match(tag).groups() != tuple(str(n) for n in newest):
        raise Stop(f"{tag} is not the newest candidate: that is {name(version)}-rc.{newest[3]}")
    last = max(numbers(FINAL, tags))
    if version <= last:
        raise Stop(f"{name(version)} is not newer than {name(last)}")
    tested = git("rev-parse", f"{tag}^{{commit}}").strip()
    head = git("rev-parse", "HEAD").strip()
    if subprocess.run(["git", "merge-base", "--is-ancestor", tested, head]).returncode != 0:
        raise Stop(f"{tag} is not in the history of this branch")
    if tested != head:
        # Said by the script that decides whether CI has to build an image.
        gate = subprocess.run(
            ["sh", "scripts/build-gate.sh"], capture_output=True, text=True,
            env={**os.environ, "EVENT": "push", "REF": "refs/heads/hive",
                 "BEFORE": tested, "SHA": head},
        )
        if gate.returncode != 0 or not gate.stdout.startswith("false:"):
            raise Stop(
                f"the image changed after {tag}, so it is not what was tested; "
                f"cut a new candidate. {gate.stderr.strip()}"
            )

    path = pathlib.Path("CHANGELOG.md")
    text = path.read_text()
    body, wanted = unreleased(text), name(version)
    if headed(text) == version and not body:
        return dict(tag=wanted, tested=tested, reason="the heading is already there")
    if headed(text) >= version:
        raise Stop(f"CHANGELOG.md has a heading for {name(headed(text))} and text under [Unreleased]")
    if not body:
        raise Stop("CHANGELOG.md has nothing under [Unreleased]")
    released = f"## [Unreleased]\n\n## [{wanted}] \u2014 {date}\n\n{body}\n\n"
    path.write_text(UNRELEASED.sub(lambda _: released, text, count=1))
    return dict(tag=wanted, tested=tested, reason="")


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n", 1)[0])
    commands = parser.add_subparsers(dest="command", required=True)
    one = commands.add_parser("candidate")
    one.add_argument("--version", default="", help="X.Y.Z, instead of working it out")
    two = commands.add_parser("final")
    two.add_argument("tag", help="the tested candidate, vX.Y.Z-rc.N")
    two.add_argument("--date", help="YYYY-MM-DD, today in UTC by default")
    args = parser.parse_args()
    today = datetime.datetime.now(datetime.timezone.utc).date().isoformat()
    try:
        if args.command == "candidate":
            result = candidate(args.version)
        else:
            result = final(args.tag, args.date or today)
    except Stop as stop:
        print(f"firmware_release.py: {stop}", file=sys.stderr)
        return 1
    print(result["tag"] or result["reason"])
    if os.environ.get("GITHUB_OUTPUT"):
        with open(os.environ["GITHUB_OUTPUT"], "a", encoding="utf-8") as out:
            for key, value in result.items():
                out.write(f"{key}={value}\n")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
