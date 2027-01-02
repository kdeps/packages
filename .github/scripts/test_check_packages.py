"""Each test breaks a copy of a small repository in one way, and expects the check to say so."""
import hashlib
import json
import os
import subprocess
import tarfile
import tempfile
import unittest
from pathlib import Path

import check_packages


class CheckPackages(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name) / "packages"
        self.formulas = Path(tmp.name) / "formulas"
        self.pkg = self.root / "workflows/demo"
        for kind in ("agencies", "components"):
            (self.root / kind).mkdir(parents=True)
        self.write("workflows/demo/kdeps.pkg.yaml", "name: demo\nversion: '1.0.0'\ndescription: d\nlicense: Apache-2.0\n")
        self.write("workflows/demo/README.md", "# demo\n")
        self.write("workflows/demo/workflow.yaml",
                   "metadata: {name: demo, version: '1.0.0'}\n"
                   "deploy: {apiServer: {routes: [{path: /api/v1/run, methods: [POST]}]}}\n")
        self.write("workflows/demo/public/index.html", "<!doctype html>")
        self.app("1.0.0", "/api/v1/run")
        self.build()
        asset = self.write("assets/tools/t/1.0.0.yaml", "a: 1\n")
        self.write("assets/index.json", json.dumps({"items": {"tools/t": {
            "latest": "1.0.0", "versions": [{"version": "1.0.0", "sha256": self.sha(asset)}]}}}))
        self.formulas.mkdir()
        (self.formulas / "demo.yaml").write_text(
            f"tarball: {check_packages.RAW}workflows/demo/1.0.0.kdeps\nsha256: {self.sha(self.pkg / '1.0.0.kdeps')}\n")
        self.git("init", "-q")
        self.commit()

    def write(self, name, text):
        path = self.root / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text)
        return path

    def app(self, version, path):
        self.write("workflows/demo/public/app.json",
                   json.dumps({"version": version, "actions": [{"method": "POST", "path": path}]}))

    def build(self, extra=()):
        with tarfile.open(self.pkg / "1.0.0.kdeps", "w:gz") as tar:
            for name in ("kdeps.pkg.yaml", "README.md", "workflow.yaml", "public", *extra):
                tar.add(self.pkg / name, name)

    def sha(self, path):
        return hashlib.sha256(path.read_bytes()).hexdigest()

    def git(self, *args):
        subprocess.run(["git", "-C", str(self.root), "-c", "user.name=t", "-c", "user.email=t@example.com",
                        "-c", "commit.gpgsign=false", *args], check=True, capture_output=True)

    def commit(self):
        self.git("add", "-A")
        self.git("commit", "-q", "--allow-empty", "-m", "c")

    def expect(self, *parts, base=None):
        found = list(check_packages.problems(self.root, base, self.formulas))
        self.assertTrue(any(all(p in f for p in parts) for f in found), found)

    def test_good(self):
        self.assertEqual(list(check_packages.problems(self.root, "HEAD", self.formulas)), [])

    def test_readme_can_be_newer_than_the_archive(self):
        self.write("workflows/demo/README.md", "# better\n")
        self.assertEqual(list(check_packages.problems(self.root)), [])

    def test_source_changed_without_a_release(self):
        self.write("workflows/demo/public/index.html", "<!doctype html><p>")
        self.expect("index.html", "raise the version")

    def test_versions_differ(self):
        self.write("workflows/demo/kdeps.pkg.yaml", "name: demo\nversion: '1.0.1'\ndescription: d\nlicense: x\n")
        self.expect("workflow.yaml has version 1.0.0")
        self.expect("1.0.1.kdeps", "is missing")

    def test_no_license(self):
        self.write("workflows/demo/kdeps.pkg.yaml", "name: demo\nversion: '1.0.0'\ndescription: d\n")
        self.expect("license is missing")

    def test_private_file_in_archive(self):
        self.write("workflows/demo/.env", "KEY=1\n")
        self.build([".env"])
        self.expect(".env must not be published")

    def test_link_in_archive(self):
        (self.pkg / "link").symlink_to("/etc/passwd")
        self.build(["link"])
        self.expect("link is a link")

    def test_large_archive(self):
        self.write("workflows/demo/screenshots/a.png", "").write_bytes(os.urandom(check_packages.MAX_ARCHIVE))
        self.build(["screenshots"])
        self.expect("larger than 1 MB")

    def test_broken_archive(self):
        (self.pkg / "1.0.0.kdeps").write_bytes(b"no")
        self.expect("cannot be read")

    def test_page_names_a_route_that_is_not_there(self):
        self.app("1.0.0", "/api/v1/other")
        self.expect("no route POST /api/v1/other")

    def test_page_has_an_old_version(self):
        self.app("0.9.0", "/api/v1/run")
        self.expect("version is 0.9.0")

    def test_shared_page_differs(self):
        self.write("workflows/other/public/index.html", "other")
        self.write("workflows/other/public/app.json", "{}")
        self.expect("not the same web interface")

    def test_asset_checksum(self):
        self.write("assets/tools/t/1.0.0.yaml", "a: 2\n")
        self.expect("not the one in index.json")

    def test_formula_checksum(self):
        (self.formulas / "demo.yaml").write_text(
            f"tarball: {check_packages.RAW}workflows/demo/1.0.0.kdeps\nsha256: '0'\n")
        self.expect("not the one in the formula demo.yaml")

    def test_release_changed(self):
        self.write("workflows/demo/README.md", "# better\n")
        self.build()
        self.commit()
        self.expect("1.0.0.kdeps", "is published", base="HEAD~1")

    def test_release_removed(self):
        (self.root / "assets/tools/t/1.0.0.yaml").unlink()
        self.commit()
        self.expect("assets/tools/t/1.0.0.yaml", "is published", base="HEAD~1")


if __name__ == "__main__":
    unittest.main()
