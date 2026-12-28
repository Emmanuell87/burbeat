"""Builds the Windows app to give to other people: with its server inside,
and nothing of this PC in it.

    python tool/build_shared.py --server <folder> --work <folder>

--server is what the server's packaging/build_server.py made. --work keeps
the build between runs; the result is <work>/Burbeat, <work>/Burbeat.zip and,
with Inno Setup installed, <work>/Burbeat-<version>-setup.exe.

It builds what's committed (not the working tree), from a drive letter of
its own: Flutter writes the project's path inside the app. At the end every
file is searched for this PC's user, folders and private addresses, and
finding any is an error.
"""

import argparse
import ctypes
import io
import os
import re
import shutil
import string
import subprocess
import sys
import tarfile
import zipfile
from pathlib import Path

APP = Path(__file__).resolve().parent.parent
RELEASE = Path("build/windows/x64/runner/Release")
MARK = ".made-by-build_shared"

# Sharing the library isn't offered to others: the server they get only
# answers the PC it's on.
NO_SHARING = "--dart-define=SHARED_LIBRARY=false"
# It says when a newer one is out.
NEW_VERSIONS = "--dart-define=NEW_VERSIONS=true"

# Without them the app doesn't open on a PC that never had them.
RUNTIME = ("msvcp140.dll", "vcruntime140.dll", "vcruntime140_1.dll")

# media_kit's, to draw videos, and what's left from linking: this app only
# plays sound, and nothing in it opens them.
UNUSED = (
    "libGLESv2.dll", "libEGL.dll", "d3dcompiler_47.dll", "vk_swiftshader.dll",
    "vulkan-1.dll", "burbeat.lib", "burbeat.exp",
)  # fmt: skip

_PRIVATE = re.compile(
    rb"(?<![\d.])(?:192\.168\.\d{1,3}\.\d{1,3}|10\.\d{1,3}\.\d{1,3}\.\d{1,3}"
    rb"|172\.(?:1[6-9]|2\d|3[01])\.\d{1,3}\.\d{1,3}"
    rb"|100\.(?:6[4-9]|[7-9]\d|1[01]\d|12[0-7])\.\d{1,3}\.\d{1,3})(?![\d.])"
)
# The examples the app shows.
_EXAMPLES = {b"192.168.1.20", b"100.64.0.5"}


def checkout(to: Path) -> None:
    """What's committed, over the last build's files (it stays quick)."""
    kept = {"build", ".dart_tool"}
    if to.exists():
        if not (to / MARK).exists():
            sys.exit(f"{to} isn't a folder of this script")
        for old in to.iterdir():
            if old.name not in kept:
                shutil.rmtree(old) if old.is_dir() else old.unlink()
    to.mkdir(parents=True, exist_ok=True)
    (to / MARK).touch()
    tar = subprocess.run(
        ["git", "archive", "HEAD"], cwd=APP, check=True, capture_output=True
    ).stdout
    with tarfile.open(fileobj=io.BytesIO(tar)) as files:
        files.extractall(to, filter="data")
    # What the plugins download once (libmpv): from this PC's last build.
    ours = to / "build/windows/x64"
    ours.mkdir(parents=True, exist_ok=True)
    for archive in (APP / "build/windows/x64").glob("*.7z"):
        if not (ours / archive.name).exists():
            shutil.copy2(archive, ours)


def free_letter() -> str:
    # Asked to Windows: a network drive that's off has no folder to find.
    used = ctypes.windll.kernel32.GetLogicalDrives()
    for i in range(25, 2, -1):
        if not used >> i & 1:
            return f"{string.ascii_uppercase[i]}:"
    sys.exit("no drive letter is free")


def letter_for(work: Path) -> str:
    """The drive letter to build from: the last time's, or a free one and
    without that build's files, which say where they were with it."""
    record = work / "letter.txt"
    last = record.read_text("utf-8").strip() if record.exists() else ""
    if re.fullmatch("[D-Z]:", last):
        used = ctypes.windll.kernel32.GetLogicalDrives()
        if not used >> string.ascii_uppercase.index(last[0]) & 1:
            return last
    letter = free_letter()
    source = work / "source"
    if (source / MARK).exists():
        for old in (source / "build", source / ".dart_tool"):
            if old.exists():
                shutil.rmtree(old)
    work.mkdir(parents=True, exist_ok=True)
    record.write_text(letter, "utf-8")
    return letter


def build(work: Path, letter: str) -> None:
    env = dict(os.environ)
    # The Rust plugin writes where its sources were.
    env["CARGO_ENCODED_RUSTFLAGS"] = f"--remap-path-prefix={Path.home()}=home"
    subprocess.run(["subst", letter, str(work)], check=True)
    try:
        # Not at the drive's root: Flutter's build breaks there.
        subprocess.run(
            ["flutter.bat", "build", "windows", "--release", NO_SHARING, NEW_VERSIONS],
            cwd=f"{letter}/source", env=env, check=True,
        )
    finally:
        subprocess.run(["subst", letter, "/D"], check=False)


def runtime_folder() -> Path:
    base = Path(os.environ["ProgramFiles"]) / "Microsoft Visual Studio"
    found = sorted(base.glob("*/*/VC/Redist/MSVC/*/x64/Microsoft.VC*.CRT"))
    if not found:
        sys.exit("Visual C++'s redistributable files aren't on this PC")
    return found[-1]


def assemble(source: Path, server: Path, out: Path) -> None:
    if out.exists():
        shutil.rmtree(out)  # under --work, always this script's
    shutil.copytree(
        source / RELEASE, out, ignore=shutil.ignore_patterns("server", *UNUSED)
    )
    for name in RUNTIME:
        shutil.copy2(runtime_folder() / name, out)
    shutil.copytree(server, out / "server")


def personal(out: Path) -> list[str]:
    """What the files have of this PC."""
    user = re.escape(Path.home().name.encode())
    # As text, with either slash, once or twice; and as Windows writes it.
    path = re.compile(rb"users[\\/]{1,2}" + user, re.IGNORECASE)
    wide = f"Users\\{Path.home().name}".encode("utf-16-le").lower()
    found = []
    for file in out.rglob("*"):
        if not file.is_file():
            continue
        data = file.read_bytes()
        name = str(file.relative_to(out))
        if path.search(data) or wide in data.lower():
            found.append(f"{name}: this PC's user folder")
        # Python's own libraries have made-up addresses in their examples.
        if not name.startswith("server") or name.startswith("server\\app"):
            for address in set(_PRIVATE.findall(data)) - _EXAMPLES:
                found.append(f"{name}: {address.decode()}")
    return found


def installer(work: Path, out: Path) -> None:
    folders = (os.environ["LOCALAPPDATA"] + "/Programs", os.environ["ProgramFiles"])
    found = [f for base in folders for f in Path(base).glob("Inno Setup */ISCC.exe")]
    if not found:
        print("no installer: Inno Setup isn't on this PC")
        return
    pubspec = (work / "source/pubspec.yaml").read_text("utf-8")
    version = re.search(r"^version:\s*([\d.]+)", pubspec, re.M)[1]
    subprocess.run(
        [
            str(found[0]), "/Q", f"/DSource={out}", f"/DOutput={work}",
            f"/DVersion={version}", str(work / "source/tool/installer.iss"),
        ],
        check=True,
    )  # fmt: skip
    made = work / f"Burbeat-{version}-setup.exe"
    print(f"{made}: {made.stat().st_size >> 20} MB")


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--server", type=Path, required=True)
    parser.add_argument("--work", type=Path, required=True)
    args = parser.parse_args()
    server, work = args.server.resolve(), args.work.resolve()
    if not (server / "python/python.exe").exists():
        sys.exit(f"{server} isn't the server's folder")

    letter = letter_for(work)
    checkout(work / "source")
    build(work, letter)
    out = work / "Burbeat"
    assemble(work / "source", server, out)
    if found := personal(out):
        sys.exit("Not to be shared:\n  " + "\n  ".join(found))

    with zipfile.ZipFile(
        work / "Burbeat.zip", "w", zipfile.ZIP_DEFLATED, compresslevel=9
    ) as pack:
        for file in sorted(out.rglob("*")):
            if file.is_file():
                pack.write(file, Path("Burbeat") / file.relative_to(out))
    print(f"{work / 'Burbeat.zip'}: {(work / 'Burbeat.zip').stat().st_size >> 20} MB")
    installer(work, out)


if __name__ == "__main__":
    main()
