#!/usr/bin/env python3
"""pins.py and firmware_release.py against small repositories. No network, no docker.

    python3 scripts/test_release_scripts.py
"""

import os
import pathlib
import shutil
import subprocess
import sys
import tempfile
import unittest
from unittest import mock

SCRIPTS = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(SCRIPTS))
import pins  # noqa: E402

CHANGELOG = """# Changelog

## [Unreleased]
{unreleased}
## [v2.63.0] \u2014 2026-01-02

### Fixed

- An old one.
"""


class Repository(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = pathlib.Path(temp.name) / "firmware"
        self.root.mkdir()

    def git(self, *args, cwd=None):
        return subprocess.run(
            ["git", "-c", "user.name=t", "-c", "user.email=t@example.org",
             "-c", "commit.gpgsign=false", "-c", "tag.gpgsign=false", *args],
            cwd=cwd or self.root, check=True, capture_output=True, text=True,
        ).stdout.strip()

    def write(self, name, text, root=None):
        path = (root or self.root) / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text)

    def read(self, name):
        return (self.root / name).read_text()

    def commit(self, message, cwd=None):
        self.git("add", "-A", cwd=cwd)
        self.git("commit", "-q", "--allow-empty", "-m", message, cwd=cwd)
        return self.git("rev-parse", "HEAD", cwd=cwd)


class FirmwareRelease(Repository):
    def setUp(self):
        super().setUp()
        self.git("init", "-q", "-b", "hive")
        self.write("scripts/build-gate.sh", (SCRIPTS / "build-gate.sh").read_text())
        self.write("image", "1\n")
        self.changelog("")
        self.commit("v2.63.0")
        self.git("tag", "v2.63.0")

    def changelog(self, unreleased):
        self.write("CHANGELOG.md", CHANGELOG.format(unreleased=unreleased))

    def script(self, *args):
        env = {k: v for k, v in os.environ.items() if k != "GITHUB_OUTPUT"}
        return subprocess.run(
            [sys.executable, str(SCRIPTS / "firmware_release.py"), *args],
            cwd=self.root, env=env, capture_output=True, text=True,
        )

    def says(self, expected, *args):
        done = self.script(*args)
        self.assertEqual(done.returncode, 0, done.stderr)
        self.assertIn(expected, done.stdout)

    def refuses(self, expected, *args):
        done = self.script(*args)
        self.assertEqual(done.returncode, 1, done.stdout)
        self.assertIn(expected, done.stderr)

    def change(self, unreleased):
        self.write("image", self.read("image") + "x\n")
        self.changelog(unreleased)
        self.commit("change")

    def tested(self, unreleased="\n### Fixed\n\n- A fix.\n", tag="v2.63.1-rc.1"):
        self.change(unreleased)
        self.git("tag", tag)

    def test_nothing_to_release(self):
        self.refuses("nothing under [Unreleased]", "candidate")

    def test_fixes_are_a_patch(self):
        self.change("\n### Fixed\n\n- A fix.\n")
        self.says("v2.63.1-rc.1", "candidate")

    def test_a_patch_of_a_component_is_a_patch(self):
        self.change("\n### Components\n\n- **bmcd 2.53.1**, from 2.53.0 ([what changed](x)).\n")
        self.says("v2.63.1-rc.1", "candidate")

    def test_a_minor_of_a_component_is_a_minor(self):
        self.change("\n### Components\n\n- **bmcd 2.53.1**, from 2.53.0 ([what changed](x)).\n"
                    "- **tpi 3.1.0**, from 3.0.0 ([what changed](x)).\n")
        self.says("v2.64.0-rc.1", "candidate")

    def test_a_feature_is_a_minor(self):
        self.change("\n### Added\n\n- More.\n")
        self.says("v2.64.0-rc.1", "candidate")

    def test_a_person_names_the_number_and_it_stays(self):
        self.change("\n### Fixed\n\n- A fix.\n")
        self.says("v3.0.0-rc.1", "candidate", "--version", "3.0.0")
        self.git("tag", "v3.0.0-rc.1")
        self.says("already has a candidate", "candidate")
        self.change("\n### Fixed\n\n- A fix.\n- Another.\n")
        self.says("v3.0.0-rc.2", "candidate")
        self.refuses("not newer", "candidate", "--version", "2.63.0")
        self.refuses("not X.Y.Z", "candidate", "--version", "3.0; true")

    def test_the_tenth_candidate_comes_after_the_ninth(self):
        self.change("\n### Fixed\n\n- A fix.\n")
        first = self.git("rev-parse", "HEAD")
        self.commit("more")
        for n in range(1, 11):
            self.git("tag", f"v2.63.1-rc.{n}", first)
        self.says("v2.63.1-rc.11", "candidate")
        self.refuses("not the newest candidate", "final", "v2.63.1-rc.9")

    def test_final_writes_the_heading(self):
        self.tested()
        self.says("v2.63.1", "final", "v2.63.1-rc.1", "--date", "2026-02-03")
        self.assertEqual(self.read("CHANGELOG.md"), CHANGELOG.format(
            unreleased="\n## [v2.63.1] \u2014 2026-02-03\n\n### Fixed\n\n- A fix.\n"))

    def test_final_after_a_change_that_stays_off_the_board(self):
        self.tested()
        self.write("docs/a.md", "words\n")
        self.commit("docs")
        self.says("v2.63.1", "final", "v2.63.1-rc.1")

    def test_final_refuses_an_image_nobody_tested(self):
        self.tested()
        self.change("\n### Fixed\n\n- A fix.\n- One more.\n")
        self.refuses("not what was tested", "final", "v2.63.1-rc.1")
        self.assertNotIn("[v2.63.1]", self.read("CHANGELOG.md"))

    def test_final_refuses_what_is_not_a_candidate(self):
        self.tested()
        self.refuses("not a candidate tag", "final", "v2.63.1")
        self.refuses("not a candidate tag", "final", "v2.63.1-rc.1; true")
        self.refuses("there is no tag", "final", "v2.63.1-rc.2")

    def test_final_refuses_a_released_version(self):
        self.tested()
        self.git("tag", "v2.63.1")
        self.refuses("not newer", "final", "v2.63.1-rc.1")

    def test_a_heading_written_by_a_person(self):
        self.write("image", "2\n")
        self.write("CHANGELOG.md", CHANGELOG.format(
            unreleased="\n## [v2.70.0] \u2014 2026-02-03\n\n### Added\n\n- More.\n"))
        self.commit("v2.70.0, by hand")
        self.says("v2.70.0-rc.1", "candidate")
        self.git("tag", "v2.70.0-rc.1")
        before = self.read("CHANGELOG.md")
        self.says("v2.70.0", "final", "v2.70.0-rc.1")
        self.assertEqual(self.read("CHANGELOG.md"), before)


class Pins(Repository):
    """The three components are small repositories in a directory."""

    def setUp(self):
        super().setUp()
        self.sources = self.root.parent / "sources"
        self.commits = {}
        for repo, manifest in (("bmcd", "bmcd/Cargo.toml"), ("tpi", "Cargo.toml")):
            root = self.sources / repo
            root.mkdir(parents=True)
            self.git("init", "-q", "-b", "hive", cwd=root)
            self.release(repo, manifest, "1.0.0")
        self.latest = {"bmcd": "1.0.0", "tpi": "1.0.0", "BMC-UI": "4.0.0"}

        self.write("CHANGELOG.md", CHANGELOG.format(unreleased=""))
        packages = self.root / "tp2bmc" / "package"
        self.write("bmcd/bmcd.mk", f"BMCD_VERSION = {self.commits['bmcd']}\nBMCD_X = 1\n", packages)
        self.write("tpi/tpi.mk", f"TPI_VERSION:= {self.commits['tpi']}\n", packages)
        self.write("bmc-ui/bmc-ui.mk", "BMC_UI_VERSION = v4.0.0\n", packages)
        for name in ("bmcd", "tpi", "bmc-ui"):
            self.write(f"{name}/{name}.hash", "# sums\n", packages)

        for name, value in {
            "ROOT": self.root, "PACKAGES": packages,
            "latest_release": lambda repo: self.latest[repo],
            "clone": lambda repo, into: shutil.copytree(self.sources / repo, into),
            "measure": lambda repo, new: f"sha256  {'a' * 64}  {repo}-{new}-cargo2.tar.gz",
            "sum_of_asset": lambda version: f"sha256  {'b' * 64}  bmc-ui-v{version}.tar.gz",
        }.items():
            patch = mock.patch.object(pins, name, value)
            patch.start()
            self.addCleanup(patch.stop)

    def release(self, repo, manifest, version):
        root = self.sources / repo
        self.write(manifest, f'[package]\nname = "{repo}"\nversion = "{version}"\n', root)
        self.commits[repo] = self.commit(version, cwd=root)
        self.git("tag", f"v{version}", cwd=root)

    def release_script(self, repo, answer):
        """The component's own release.py, reduced to its answer."""
        self.write("scripts/release.py", f"print({answer!r})\n", self.sources / repo)
        return self.commit("a script", cwd=self.sources / repo)

    def run_pins(self, *args):
        env = {k: v for k, v in os.environ.items() if k != "GITHUB_OUTPUT"}
        body = self.root.parent / "body.md"
        with mock.patch.object(sys, "argv", ["pins.py", "--body", str(body), *args]), \
                mock.patch.dict(os.environ, env, clear=True), mock.patch("builtins.print"):
            self.assertEqual(pins.main(), 0)
        return body.read_text() if body.exists() else ""

    def mk(self, name):
        return self.read(f"tp2bmc/package/{name}/{name}.mk")

    def test_nothing_new(self):
        before = self.read("CHANGELOG.md")
        self.assertEqual(self.run_pins(), "")
        self.assertEqual(self.read("CHANGELOG.md"), before)

    def test_a_new_release_moves_everything_that_belongs_to_it(self):
        self.release("bmcd", "bmcd/Cargo.toml", "1.0.1")
        self.latest.update({"bmcd": "1.0.1", "BMC-UI": "4.1.0"})
        body = self.run_pins()
        new = self.commits["bmcd"]
        self.assertEqual(self.mk("bmcd"), f"BMCD_VERSION = {new}\nBMCD_X = 1\n")
        self.assertEqual(self.mk("bmc-ui"), "BMC_UI_VERSION = v4.1.0\n")
        self.assertTrue(self.read("tp2bmc/package/bmcd/bmcd.hash").endswith(
            f"\nsha256  {'a' * 64}  bmcd-{new}-cargo2.tar.gz\n"))
        self.assertEqual(self.read("tp2bmc/package/tpi/tpi.hash"), "# sums\n")
        base = "https://github.com/excavador-turing"
        self.assertEqual(self.read("CHANGELOG.md"), CHANGELOG.format(unreleased=(
            "\n### Components\n\n"
            f"- **bmcd 1.0.1**, from 1.0.0 ([what changed]({base}/bmcd/blob/v1.0.1/CHANGELOG.md)).\n"
            f"- **BMC-UI 4.1.0**, from 4.0.0 ([what changed]({base}/BMC-UI/blob/v4.1.0/CHANGELOG.md)).\n"
        )))
        self.assertIn("| bmcd | 1.0.0 (", body)

    def test_a_second_move_keeps_where_it_started(self):
        for version in ("1.0.1", "1.0.2"):
            self.release("bmcd", "bmcd/Cargo.toml", version)
            self.latest["bmcd"] = version
            self.run_pins()
        self.latest["BMC-UI"] = "4.0.1"
        self.run_pins()
        text = self.read("CHANGELOG.md")
        self.assertIn("- **bmcd 1.0.2**, from 1.0.0 (", text)
        self.assertNotIn("1.0.1", text)
        self.assertEqual(text.count("### Components"), 1)
        self.assertIn("CHANGELOG.md)).\n- **BMC-UI 4.0.1**", text)
        self.assertIn("CHANGELOG.md)).\n\n## [v2.63.0]", text)

    def test_other_entries_stay(self):
        self.write("CHANGELOG.md", CHANGELOG.format(unreleased="\n### Fixed\n\n- A fix.\n"))
        self.latest["BMC-UI"] = "4.0.1"
        self.run_pins()
        self.assertIn("## [Unreleased]\n\n### Fixed\n\n- A fix.\n\n### Components\n\n- **BMC-UI",
                      self.read("CHANGELOG.md"))

    def test_a_tip_that_changes_nothing_waits_for_a_release(self):
        tip = self.release_script("tpi", "none: - (nothing)")
        self.assertEqual(self.run_pins(), "")
        # With a release of another component it comes along, so that the
        # firmware tag is not refused for it.
        self.latest["BMC-UI"] = "4.0.1"
        self.run_pins()
        self.assertEqual(self.mk("tpi"), f"TPI_VERSION:= {tip}\n")
        self.assertNotIn("tpi", self.read("CHANGELOG.md"))

    def test_tips_on_request(self):
        tip = self.release_script("tpi", "none: - (nothing)")
        self.run_pins("--tips")
        self.assertEqual(self.mk("tpi"), f"TPI_VERSION:= {tip}\n")

    def test_unreleased_work_is_not_pinned(self):
        self.release("tpi", "Cargo.toml", "1.0.1")
        released = self.commits["tpi"]
        self.release_script("tpi", "wait: - (a feature)")
        self.latest["tpi"] = "1.0.1"
        body = self.run_pins()
        self.assertEqual(self.mk("tpi"), f"TPI_VERSION:= {released}\n")
        self.assertIn("tpi has changes after this release", body)

    def test_dry_run_writes_nothing(self):
        self.latest["BMC-UI"] = "4.0.1"
        self.run_pins("--dry-run")
        self.assertEqual(self.mk("bmc-ui"), "BMC_UI_VERSION = v4.0.0\n")


if __name__ == "__main__":
    unittest.main()
