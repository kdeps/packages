"""Check that what `kdeps install` downloads from here is complete and unchanged.

    python3 .github/scripts/check_packages.py [--base <commit>] [--formulas <folder>]

It reads files only: no package is run. With --base it also refuses a change to
a release that was published before. With --formulas (formulas/ of
kdeps/registry) it compares the checksum of each formula with the file here.
"""
import argparse
import hashlib
import json
import re
import subprocess
import sys
import tarfile
from pathlib import Path

import yaml

# folder: (extension of its archives, the file that holds metadata.version)
KINDS = {
    "workflows": ("kdeps", "workflow.yaml"),
    "agencies": ("kagency", "agency.yaml"),
    "components": ("komponent", "component.yaml"),
}
RAW = "https://raw.githubusercontent.com/kdeps/packages/main/"
# A published file that a formula or the assets index names by checksum.
RELEASED = re.compile(
    r"^(workflows|agencies|components)/[^/]+/[^/]+\.(kdeps|kagency|komponent)$"
    r"|^examples/.+\.tar\.gz$"
    r"|^assets/.+/\d+\.\d+\.\d+[^/]*\.yaml$"
)
# Can be better in the folder than in the last archive: kdeps.io shows these from here.
DOCS = ("README.md", "screenshots/")
MAX_ARCHIVE = 1 << 20  # bytes: each install downloads it
PRIVATE = re.compile(r"(^|/)(\.env(\..+)?|[^/]+\.(db|db-wal|db-shm|pem|key|pyc))$")


def sha256(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def load(path):
    return yaml.safe_load(path.read_text(encoding="utf-8")) or {}


def check_archive(archive, folder):
    """The archive of the newest version must be a build of the folder."""
    if archive.stat().st_size > MAX_ARCHIVE:
        yield f"{archive}: is larger than 1 MB: name what an install does not need in .kdepsignore"
    try:
        with tarfile.open(archive) as tar:
            for member in tar:
                name = member.name.removeprefix("./")
                if name.startswith("/") or ".." in Path(name).parts:
                    yield f"{archive}: unsafe path {name}"
                elif member.isdir():
                    continue
                elif not member.isfile():
                    yield f"{archive}: {name} is a link or a special file"
                elif PRIVATE.search(name):
                    yield f"{archive}: {name} must not be published"
                elif name.startswith(DOCS):
                    continue
                elif not (folder / name).is_file():
                    yield f"{archive}: {name} is not in the folder"
                elif (folder / name).read_bytes() != tar.extractfile(member).read():
                    yield f"{archive}: {name} is not the same as in the folder: raise the version and build again"
    except (tarfile.TarError, EOFError, OSError) as err:
        yield f"{archive}: cannot be read: {err}"


def check_page(app_json, version):
    """The web interface must name this version and only routes that exist."""
    app = json.loads(app_json.read_text(encoding="utf-8"))
    if app.get("version") != version:
        yield f"{app_json}: version is {app.get('version')}, the package is {version}"
    server = load(app_json.parent.parent / "workflow.yaml")["deploy"]["apiServer"]
    routes = {(m, r["path"]) for r in server["routes"] for m in r.get("methods", ["GET"])}
    for action in app["actions"]:
        if (action["method"], action["path"]) not in routes:
            yield f"{app_json}: no route {action['method']} {action['path']}"


def check_package(folder, extension, main_file):
    for name in ("kdeps.pkg.yaml", "README.md", main_file):
        if not (folder / name).is_file():
            yield f"{folder}: {name} is missing"
            return
    package, metadata = load(folder / "kdeps.pkg.yaml"), load(folder / main_file)["metadata"]
    version = str(package.get("version"))
    if package.get("name") != folder.name:
        yield f"{folder}/kdeps.pkg.yaml: name is {package.get('name')}"
    for key in ("description", "license"):
        if not package.get(key):
            yield f"{folder}/kdeps.pkg.yaml: {key} is missing"
    if str(metadata["version"]) != version:
        yield f"{folder}: {main_file} has version {metadata['version']}, kdeps.pkg.yaml has {version}"
    archive = folder / f"{version}.{extension}"
    if archive.is_file():
        yield from check_archive(archive, folder)
    else:
        yield f"{archive}: is missing: run kdeps build --to package"
    for app_json in folder.glob("**/public/app.json"):
        yield from check_page(app_json, version)


def check_shared_page(root):
    """public/index.html is one file, copied into each package that has an app.json."""
    copies = {}
    for app_json in sorted(root.glob("**/public/app.json")):
        page = app_json.with_name("index.html")
        copies.setdefault(sha256(page), []).append(str(page))
    if len(copies) > 1:
        odd = min(copies.values(), key=len)
        yield f"{', '.join(odd)}: not the same web interface as in the other packages"


def check_assets(root):
    index = root / "assets/index.json"
    for key, item in json.loads(index.read_text(encoding="utf-8"))["items"].items():
        versions = {v["version"]: v["sha256"] for v in item["versions"]}
        if item["latest"] not in versions:
            yield f"{index}: {key} has no version {item['latest']}"
        for version, checksum in versions.items():
            path = root / "assets" / key / f"{version}.yaml"
            if not path.is_file():
                yield f"{path}: is missing, and index.json names it"
            elif sha256(path) != checksum:
                yield f"{path}: its checksum is not the one in index.json"


def check_formulas(root, formulas):
    count = 0
    for formula in sorted(formulas.glob("*.yaml")):
        data = load(formula)
        url = str(data.get("tarball", ""))
        if not url.startswith(RAW):
            continue
        count += 1
        path = root / url.removeprefix(RAW)
        if not path.is_file():
            yield f"{path}: is missing, and the formula {formula.name} names it"
        elif sha256(path) != data.get("sha256"):
            yield f"{path}: its checksum is not the one in the formula {formula.name}"
    if not count:
        yield f"{formulas}: no formula names a file of this repository"


def check_released(root, base):
    """People have the checksum of a release: it cannot change or go away."""
    out = subprocess.run(
        ["git", "-C", str(root), "diff", "--no-renames", "--name-status", "--diff-filter=a", "-z", base, "HEAD"],
        check=True, capture_output=True, text=True,
    ).stdout.split("\0")
    for name in out[1::2]:
        if RELEASED.match(name):
            yield f"{name}: is published and cannot change: add a new version"


def problems(root, base=None, formulas=None):
    for kind, (extension, main_file) in KINDS.items():
        for folder in sorted(p for p in (root / kind).iterdir() if p.is_dir()):
            try:
                yield from check_package(folder, extension, main_file)
            except (KeyError, TypeError, ValueError, yaml.YAMLError) as err:
                yield f"{folder}: cannot be read: {err!r}"
    yield from check_shared_page(root)
    yield from check_assets(root)
    if formulas:
        yield from check_formulas(root, formulas)
    if base:
        yield from check_released(root, base)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--root", type=Path, default=Path("."))
    parser.add_argument("--base", help="commit to compare the published files with")
    parser.add_argument("--formulas", type=Path, help="formulas/ of a kdeps/registry checkout")
    args = parser.parse_args()
    found = list(problems(args.root, args.base, args.formulas))
    for problem in found:
        print(f"::error::{problem}")
    print(f"{len(found)} problems" if found else "All packages, assets and checksums are good.")
    return 1 if found else 0


if __name__ == "__main__":
    sys.exit(main())
