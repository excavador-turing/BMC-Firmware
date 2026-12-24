#!/usr/bin/env python3
"""Move the bmcd, tpi and BMC-UI pins to their latest releases, sums included.

    scripts/pins.py --dry-run     # what would move
    scripts/pins.py               # move it: .mk, .hash, CHANGELOG.md
    scripts/pins.py --tips        # also when only the tip of a branch moved

It commits nothing. The workflow component-pins.yaml runs it every morning and
opens a pull request with the result; `just bump-pins` is the same by hand.

WHICH COMMIT. BMC-UI is pinned by release tag. bmcd and tpi are pinned by
commit, and tests/pins-are-current.sh refuses a firmware tag unless that commit
is the TIP of their `hive`, not only their latest release. A tip often moves
after a release without changing the program: a workflow, a README. So for each
of the two:

    the component's own `scripts/release.py plan` says there is nothing left to
    release          -> pin the tip; it is the release, plus such commits
    anything else    -> pin the release itself, and say that the component has
                        to release first before a firmware tag can pass

Nothing moves until some component has a NEW RELEASE; then all three are brought
up to date together. --tips skips that condition, for the case where a firmware
tag was refused because a README changed.

THE SUMS. bmcd and tpi: scripts/cargo-hash-in-ci-image.sh, which measures in
the container CI builds in. BMC-UI: the release asset is downloaded, summed here
and compared with the release's own SHA256SUMS.
"""

import argparse
import datetime
import hashlib
import io
import json
import os
import pathlib
import re
import subprocess
import sys
import tarfile
import tempfile
import urllib.request

ORG = "excavador-turing"
GITHUB = f"https://github.com/{ORG}"
ROOT = pathlib.Path(__file__).resolve().parent.parent
PACKAGES = ROOT / "tp2bmc" / "package"
VERSION = re.compile(r"^\d+\.\d+\.\d+$")

# repository -> package directory, and the line of its .mk that is the pin
PINS = {
    "bmcd": ("bmcd", r"^(BMCD_VERSION = )(\S+)$"),
    "tpi": ("tpi", r"^(TPI_VERSION:= *)(\S+)$"),
    "BMC-UI": ("bmc-ui", r"^(BMC_UI_VERSION = )(\S+)$"),
}


class Stop(Exception):
    """Nothing was moved, and a person has to look."""


def fetch(url):
    request = urllib.request.Request(url, headers={"User-Agent": "component-pins"})
    # The token raises the API's rate limit. It goes to the API and nowhere else.
    if url.startswith("https://api.github.com/") and os.environ.get("GITHUB_TOKEN"):
        request.add_header("Authorization", f"Bearer {os.environ['GITHUB_TOKEN']}")
    with urllib.request.urlopen(request, timeout=60) as answer:
        return answer.read()


def latest_release(repo):
    """The version of the newest published release that is not a pre-release."""
    url = f"https://api.github.com/repos/{ORG}/{repo}/releases/latest"
    version = json.loads(fetch(url))["tag_name"].removeprefix("v")
    if not VERSION.match(version):
        raise Stop(f"the latest release of {repo} is not vX.Y.Z")
    return version


def clone(repo, into):
    subprocess.run(
        ["git", "clone", "-q", "--branch", "hive", f"{GITHUB}/{repo}.git", into], check=True
    )


def key(version):
    return tuple(int(part) for part in version.split("."))


def mk_path(repo):
    directory = PINS[repo][0]
    return PACKAGES / directory / f"{directory}.mk"


def hash_path(repo):
    directory = PINS[repo][0]
    return PACKAGES / directory / f"{directory}.hash"


def pinned(repo):
    found = re.search(PINS[repo][1], mk_path(repo).read_text(), re.M)
    if not found:
        raise Stop(f"{mk_path(repo).name}: the pin was not found")
    return found.group(2)


# --- what should be pinned --------------------------------------------------


class Checkout:
    """A clone of bmcd or tpi, with the questions asked about it here."""

    def __init__(self, repo, path):
        self.repo, self.path = repo, path

    def git(self, *args):
        done = subprocess.run(["git", "-C", self.path, *args], capture_output=True, text=True)
        if done.returncode != 0:
            raise Stop(f"{self.repo}: git {' '.join(args)}: {done.stderr.strip()}")
        return done.stdout.strip()

    def contains(self, commit, other):
        """Is `other` in the history of `commit`?"""
        return subprocess.run(
            ["git", "-C", self.path, "merge-base", "--is-ancestor", other, commit]
        ).returncode == 0

    def version(self, commit):
        manifest = "bmcd/Cargo.toml" if self.repo == "bmcd" else "Cargo.toml"
        found = re.search(r'^version = "([^"]+)"', self.git("show", f"{commit}:{manifest}"), re.M)
        if not found or not VERSION.match(found.group(1)):
            raise Stop(f"{self.repo}: no version in {manifest} at {commit[:8]}")
        return found.group(1)

    def nothing_left_to_release(self):
        script = pathlib.Path(self.path, "scripts", "release.py")
        if not script.exists():
            return False
        env = {k: v for k, v in os.environ.items() if k not in ("GITHUB_OUTPUT", "GITHUB_TOKEN")}
        done = subprocess.run(
            [sys.executable, "scripts/release.py", "plan"],
            cwd=self.path, env=env, capture_output=True, text=True,
        )
        return done.returncode == 0 and done.stdout.startswith("none:")


def find_moves(tips, work):
    """[{repo, old, new, old_version, new_version, note}] for what should move."""
    moves, new_release = [], False

    ui_old, ui_new = pinned("BMC-UI").removeprefix("v"), latest_release("BMC-UI")
    if key(ui_new) > key(ui_old):
        new_release = True
        moves.append(dict(repo="BMC-UI", old=f"v{ui_old}", new=f"v{ui_new}",
                          old_version=ui_old, new_version=ui_new, note=""))

    for repo in ("tpi", "bmcd"):
        path = os.path.join(work, repo)
        clone(repo, path)
        source, old, released = Checkout(repo, path), pinned(repo), latest_release(repo)
        tag = source.git("rev-parse", f"v{released}^{{commit}}")
        tip = source.git("rev-parse", "HEAD")
        if not source.contains(old, tag):
            new_release = True
        if tip == tag or source.nothing_left_to_release():
            new, note = tip, ""
            after = int(source.git("rev-list", "--count", f"{tag}..{tip}"))
            if after:
                note = f"the release and {after} later commit(s) that do not change the program"
        else:
            new = tag
            note = f"{repo} has changes after this release; release them, or a firmware tag is refused"
        if new == old or source.contains(old, new):
            continue
        moves.insert(0, dict(repo=repo, old=old, new=new, old_version=source.version(old),
                             new_version=source.version(new), note=note))

    return moves if new_release or tips else []


# --- writing it down --------------------------------------------------------


def measure(repo, new):
    """The .hash line for a cargo package whose .mk already names `new`."""
    done = subprocess.run(
        [str(ROOT / "scripts" / "cargo-hash-in-ci-image.sh"), repo],
        stdout=subprocess.PIPE, text=True, check=True,
    )
    line = done.stdout.strip().splitlines()[-1]
    if not re.fullmatch(rf"sha256  [0-9a-f]{{64}}  {repo}-{new}-cargo2\.tar\.gz", line):
        raise Stop(f"{repo}: the measurement did not end in a .hash line")
    return line


def sum_of_asset(version):
    base = f"{GITHUB}/BMC-UI/releases/download/v{version}"
    name = f"bmc-ui-v{version}.tar.gz"
    data = fetch(f"{base}/{name}")
    got = hashlib.sha256(data).hexdigest()
    listed = dict(
        reversed(line.split(maxsplit=1)) for line in fetch(f"{base}/SHA256SUMS").decode().splitlines()
    )
    if listed.get(name) != got:
        raise Stop(f"{name}: the bytes sum to {got}, its SHA256SUMS says {listed.get(name)}")
    with tarfile.open(fileobj=io.BytesIO(data)) as archive:
        if "dist/LICENSE" not in archive.getnames():
            raise Stop(f"{name}: no dist/LICENSE in it")
    return f"sha256  {got}  {name}"


def write_pin(move):
    path = mk_path(move["repo"])
    text, count = re.subn(
        PINS[move["repo"]][1], lambda m: m.group(1) + move["new"], path.read_text(), flags=re.M
    )
    if count != 1:
        raise Stop(f"{path.name}: expected one pin, found {count}")
    path.write_text(text)


def write_sum(move, line, today):
    path = hash_path(move["repo"])
    text = path.read_text()
    if line in text.splitlines():
        return
    new = move["new_version"]
    where = f"v{new}" if move["repo"] == "BMC-UI" else f"{new}, {move['new'][:8]}"
    how = (
        "Downloaded from the release and summed, equal to its SHA256SUMS"
        if move["repo"] == "BMC-UI"
        else "Measured in CI's container by scripts/cargo-hash.sh"
    )
    path.write_text(
        text.rstrip("\n") + "\n#\n"
        f"# {move['repo']} {where}, from {move['old_version']}. Moved by scripts/pins.py; what changed:\n"
        f"# {GITHUB}/{move['repo']}/releases/tag/v{new}\n"
        f"# {how}, {today}.\n"
        f"{line}\n"
    )


def write_changelog(moves):
    """One line per component under [Unreleased], `### Components`."""
    path = ROOT / "CHANGELOG.md"
    text = path.read_text()
    found = re.search(r"^## \[Unreleased\][^\n]*\n(.*?)(?=^## |\Z)", text, re.M | re.S)
    if not found:
        raise Stop("CHANGELOG.md has no [Unreleased] section")
    body = found.group(1).strip("\n")
    for move in sorted(moves, key=lambda m: list(PINS).index(m["repo"])):
        repo, old, new = move["repo"], move["old_version"], move["new_version"]
        if old == new:
            continue
        # Moved twice since the last firmware: keep where it started.
        line = re.compile(rf"^- \*\*{re.escape(repo)} [^*\n]+\*\*, from (\S+) \(.*\)\.$", re.M)
        before = line.search(body)
        entry = (
            f"- **{repo} {new}**, from {before.group(1) if before else old} "
            f"([what changed]({GITHUB}/{repo}/blob/v{new}/CHANGELOG.md))."
        )
        if before:
            body = body.replace(before.group(0), entry)
        elif re.search(r"^### Components$", body, re.M):
            body = re.sub(r"(^### Components\n\n(?:- .*\n?)*)", lambda m: m.group(1).rstrip("\n")
                          + f"\n{entry}\n", body, count=1, flags=re.M).rstrip("\n")
        else:
            body = f"{body}\n\n### Components\n\n{entry}".strip("\n")
    start, end = found.span(1)
    path.write_text(text[:start] + "\n" + (body + "\n\n" if body else "") + text[end:])


def describe(moves):
    """The pull request's title, and its text. Only names and versions that were
    checked above go in: nothing written by a contributor is copied here."""
    title = "Pins: " + ", ".join(f"{m['repo']} {m['new_version']}" for m in moves)
    lines = [
        "| Component | From | To | |",
        "|---|---|---|---|",
    ]
    for m in moves:
        old, new = (m[k] if m["repo"] == "BMC-UI" else m[k][:8] for k in ("old", "new"))
        link = f"[compare]({GITHUB}/{m['repo']}/compare/{m['old']}...{m['new']})"
        lines.append(
            f"| {m['repo']} | {m['old_version']} (`{old}`) | {m['new_version']} (`{new}`) | {link} |"
        )
    notes = [f"- {m['repo']}: {m['note']}." for m in moves if m["note"]]
    if notes:
        lines += ["", *notes]
    lines += [
        "",
        "Opened by `component-pins.yaml`. The sums were measured before this was opened.",
        "",
        "**To see it build, press \"Approve workflows to run\" below.** GitHub holds the",
        "checks of a pull request that a workflow opened. If there is no such button,",
        "close this pull request and open it again.",
        "",
        "Merging puts these versions into the next firmware. It does not release a",
        "firmware: at most a candidate (`vX.Y.Z-rc.N`) is tagged. docs/releasing.md says",
        "what happens then. If you close it instead, it is not opened again for the same",
        "versions.",
    ]
    return title, "\n".join(lines) + "\n"


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n", 1)[0])
    parser.add_argument("--dry-run", action="store_true", help="say what would move, and stop")
    parser.add_argument("--tips", action="store_true", help="move although no release is new")
    parser.add_argument("--body", help="write the pull request text to this file")
    args = parser.parse_args()
    today = datetime.datetime.now(datetime.timezone.utc).date().isoformat()

    try:
        with tempfile.TemporaryDirectory() as work:
            moves = find_moves(args.tips, work)
        for m in moves:
            print(f"{m['repo']}: {m['old_version']} ({m['old'][:8]}) -> "
                  f"{m['new_version']} ({m['new'][:8]}) {m['note']}")
        if not moves:
            print("The pins are at the latest releases; nothing to move.")
        elif not args.dry_run:
            for move in moves:
                write_pin(move)
            for move in moves:
                line = (sum_of_asset(move["new_version"]) if move["repo"] == "BMC-UI"
                        else measure(move["repo"], move["new"]))
                write_sum(move, line, today)
            write_changelog(moves)
    except Stop as stop:
        print(f"pins.py: {stop}", file=sys.stderr)
        return 1

    if moves:
        title, body = describe(moves)
        if args.body:
            pathlib.Path(args.body).write_text(body)
        identity = " ".join(f"{m['repo']}={m['new']}" for m in moves)
        outputs = dict(title=title, id=hashlib.sha256(identity.encode()).hexdigest()[:10])
    else:
        outputs = dict(title="", id="")
    if os.environ.get("GITHUB_OUTPUT"):
        with open(os.environ["GITHUB_OUTPUT"], "a", encoding="utf-8") as out:
            for name, value in outputs.items():
                out.write(f"{name}={value}\n")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
