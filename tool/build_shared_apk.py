# Copyright (C) 2025-2026 Emmanuell87
# SPDX-License-Identifier: GPL-3.0-only

"""Builds the Android app to give to other people: with its server inside,
and nothing of this PC in it.

    python tool/build_shared_apk.py --server <folder> --work <folder>
        [--key <key.properties>] [--abi x86_64]

--server is what the server's packaging/build_phone.py made. --work keeps the
build between runs (not the one build_shared.py uses); the result is
<work>/Burbeat-<version>.apk.

--key says how it's signed (see android/app/build.gradle.kts). It has to be
the same one always, or phones refuse the update. Without it, it's signed
with this PC's debug key and named "-test": not to be shared.

It's for 64-bit ARM phones, the ones the server is made for (--abi x86_64: an
emulator). As build_shared.py does, it builds what's committed, from a drive
letter of its own, and searches every file for what's private.
"""

import argparse
import os
import re
import shutil
import subprocess
import sys
import zipfile
from pathlib import Path

from build_shared import NEW_VERSIONS, checkout, letter_for, personal

APP_ID = "app.burbeat"
APK = Path("build/app/outputs/flutter-apk/app-release.apk")
PLATFORMS = {"arm64-v8a": "android-arm64", "x86_64": "android-x64"}


def phone_server(made: Path, to: Path, abi: str) -> None:
    """The server's files for one processor."""
    if to.exists():
        shutil.rmtree(to)  # under --work, always this script's
    (to / "assets").mkdir(parents=True)
    for name in ("server.zip", f"dyn-{abi}.zip"):
        shutil.copy2(made / "assets" / name, to / "assets")
    shutil.copytree(made / "jniLibs" / abi, to / "jniLibs" / abi)


def build(work: Path, letter: str, abi: str, key: Path | None) -> None:
    source = work / "source"
    lines = [f"burbeat.server={(work / 'server').as_posix()}", f"burbeat.abi={abi}"]
    if key:
        lines.append(f"burbeat.key={key.as_posix()}")
    # Flutter adds where it and Android's tools are.
    (source / "android/local.properties").write_text("\n".join(lines) + "\n", "utf-8")
    with (source / "android/gradle.properties").open("a", encoding="utf-8") as options:
        # The packages are in another drive than the project: Kotlin can't
        # keep track of what changed between two.
        options.write("\nkotlin.incremental=false\n")
    subprocess.run(["subst", letter, str(work)], check=True)
    try:
        subprocess.run(
            ["flutter.bat", "build", "apk", "--release",
             "--target-platform", PLATFORMS[abi], NEW_VERSIONS],
            cwd=f"{letter}/source", check=True,
        )  # fmt: skip
    finally:
        # It would keep the drive in use, and a lot of memory.
        subprocess.run(
            ["cmd", "/c", r".\gradlew.bat", "--stop"],
            cwd=f"{letter}/source/android", check=False, stdout=subprocess.DEVNULL,
        )  # fmt: skip
        subprocess.run(["subst", letter, "/D"], check=False)


def unpack(apk: Path, to: Path) -> None:
    """Every file in it, the server's too (in the folder personal() knows)."""
    if to.exists():
        shutil.rmtree(to)
    with zipfile.ZipFile(apk) as files:
        files.extractall(to / "apk")
    for packed in (to / "apk/assets").glob("*.zip"):
        with zipfile.ZipFile(packed) as files:
            files.extractall(to / "server")
        packed.unlink()


def wrong(apk: Path, abi: str) -> list[str]:
    """What it is, told by Android's own tool."""
    tools = Path(os.environ["LOCALAPPDATA"]) / "Android/Sdk/build-tools"
    aapt = sorted(tools.glob("*/aapt2.exe"))
    if not aapt:
        sys.exit("Android's build tools aren't on this PC")
    told = subprocess.run(
        [str(aapt[-1]), "dump", "badging", str(apk)],
        check=True, capture_output=True, encoding="utf-8",
    ).stdout  # fmt: skip
    found = []
    if f"package: name='{APP_ID}'" not in told:
        found.append(f"it isn't {APP_ID}")
    if f"native-code: '{abi}'\n" not in told:
        found.append(f"it isn't only for {abi}")
    return found


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--server", type=Path, required=True)
    parser.add_argument("--work", type=Path, required=True)
    parser.add_argument("--key", type=Path)
    parser.add_argument("--abi", choices=PLATFORMS, default="arm64-v8a")
    args = parser.parse_args()
    made, work = args.server.resolve(), args.work.resolve()
    key = args.key.resolve() if args.key else None
    if not (made / "assets/server.zip").exists():
        sys.exit(f"{made} isn't the server's folder")
    if key and not key.is_file():
        sys.exit(f"{key} doesn't exist")

    letter = letter_for(work)
    checkout(work / "source")
    phone_server(made, work / "server", args.abi)
    build(work, letter, args.abi, key)

    built = work / "source" / APK
    unpack(built, work / "unpacked")
    if found := wrong(built, args.abi) + personal(work / "unpacked"):
        sys.exit("Not to be shared:\n  " + "\n  ".join(found))

    pubspec = (work / "source/pubspec.yaml").read_text("utf-8")
    version = re.search(r"^version:\s*([\d.]+)", pubspec, re.M)[1]
    ending = "" if args.abi == "arm64-v8a" else f"-{args.abi}"
    if not key:
        ending += "-test"
    out = work / f"Burbeat-{version}{ending}.apk"
    shutil.copy2(built, out)
    print(f"{out}: {out.stat().st_size >> 20} MB")
    if not key:
        print("signed with this PC's debug key: only to try it")


if __name__ == "__main__":
    main()
