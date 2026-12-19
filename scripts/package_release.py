"""Build the two release ZIPs from the same committed SDK revision."""

import argparse
import configparser
from pathlib import Path
import re
import subprocess
from zipfile import ZIP_DEFLATED, ZipFile


ROOT = Path(__file__).resolve().parents[1]
ADDON = "addons/plateau"
EXTENSION = f"{ADDON}/godot-plateau.gdextension"
WALK = "samples/street_walk/street_walk.tscn"


def git(*args):
    return subprocess.check_output(["git", *args], cwd=ROOT)


def verify(addon, demo):
    def contents(archive, root):
        files = {}
        for entry in archive.infolist():
            if entry.is_dir():
                continue
            if not entry.filename.startswith(root + "/"):
                raise ValueError(f"Unexpected ZIP root: {entry.filename}")
            name = entry.filename[len(root) + 1:]
            if name in files:
                raise ValueError(f"Duplicate ZIP entry: {name}")
            files[name] = (entry.file_size, entry.CRC)
        return files

    with ZipFile(addon) as sdk, ZipFile(demo) as project:
        standalone = contents(sdk, "godot-plateau")
        bundled = contents(project, demo.stem)
        if standalone != {k: v for k, v in bundled.items() if k.startswith(ADDON + "/")}:
            raise ValueError("The archives must contain the same add-on and no extra standalone files")
        config = configparser.ConfigParser(interpolation=None)
        config.read_string(sdk.read(f"godot-plateau/{EXTENSION}").decode("utf-8"))
        libraries = {ADDON + "/" + path.strip('"').removeprefix("./")
                     for path in config["libraries"].values()}
        actual = {name for name, (size, _) in standalone.items()
                  if size and name.endswith((".dll", ".so", ".dylib"))}
        if not libraries or actual != libraries:
            raise ValueError(f"Native libraries differ from {EXTENSION}: {libraries ^ actual}")
        for name in ("project.godot", ".godot/extension_list.cfg", WALK,
                     "samples/street_walk/shinjuku.res", "samples/street_walk/CREDITS.md",
                     "samples/street_walk/GDQuest-LICENSE", "samples/street_walk/gobot/gobot.glb",
                     "samples/street_walk/sophia/sophia.glb"):
            if name not in bundled or not bundled[name][0]:
                raise ValueError(f"Missing demo file: {name}")


def package(destination, version=None):
    # Pin both archives to one tree. Local imports and editor caches stay out.
    commit = git("rev-parse", "HEAD").decode().strip()
    project = f"{commit}:project"
    config = configparser.ConfigParser(interpolation=None)
    config.read_string(git("show", f"{project}/{ADDON}/plugin.cfg").decode("utf-8"))
    actual = config["plugin"]["version"].strip('"')
    if not re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+(?:-[0-9A-Za-z.-]+)?", actual):
        raise ValueError(f"Invalid plugin version: {actual}")
    if version is not None and version.removeprefix("v") != actual:
        raise ValueError(f"Requested version {version} does not match plugin.cfg ({actual})")

    destination.mkdir(parents=True, exist_ok=True)
    addon = destination / f"godot-plateau-v{actual}.zip"
    demo = destination / f"godot-plateau-demo-v{actual}.zip"
    license_text = git("show", f"{commit}:LICENSE.md")
    settings = git("show", f"{project}/project.godot").decode("utf-8")
    settings, count = re.subn(r"^run/main_scene=.*$", f'run/main_scene="res://{WALK}"',
                              settings, flags=re.MULTILINE)
    if count != 1:
        raise ValueError("Expected one main scene in project.godot")

    for archive, root, extra in (
        (addon, "godot-plateau", []),
        (demo, demo.stem, ["samples", "fonts", "icon.svg", "icon.svg.import", "README.md"]),
    ):
        git("archive", "--format=zip", f"--prefix={root}/", f"--output={archive.resolve()}",
            project, ADDON, *extra)
        with ZipFile(archive, "a", ZIP_DEFLATED) as output:
            output.writestr(f"{root}/{ADDON}/LICENSE.md", license_text)
            if archive == demo:
                output.writestr(f"{root}/project.godot", settings)
                # Discover native types before the first editor scan.
                output.writestr(f"{root}/.godot/extension_list.cfg", f"res://{EXTENSION}\n")
    verify(addon, demo)
    return addon, demo


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--version", help="Check that the release and plugin versions match")
    parser.add_argument("--destination", type=Path, default=ROOT / "build/release")
    args = parser.parse_args()
    for path in package(args.destination, args.version):
        print(path)
