"""Check version and licensing across clients without running the apps."""
from pathlib import Path
import hashlib
import plistlib
import re
import sys
import zipfile

root = Path(__file__).resolve().parents[1]


def source(file):
    return (root / file).read_text(encoding="utf-8-sig")


def check(condition, reason):
    if not condition:
        raise SystemExit(f"Release check failed: {reason}")


info = plistlib.loads((root / "Resources/Info.plist").read_bytes())
version = info["CFBundleShortVersionString"]
build = info["CFBundleVersion"]
check(re.fullmatch(r"\d+\.\d+\.\d+", version), "macOS version")
check(source("Windows/build.txt").strip() == build, "build numbers")
check(f"$sweepVersion = '{version}'" in source("Windows/AgentSweep.ps1"), "Windows version")
for file in ("Engine/Cargo.toml", "Engine/Cargo.lock"):
    check(f'name = "agentsweep-core"\nversion = "{version}"' in source(file), file)
check('license = "AGPL-3.0-only"' in source("Engine/Cargo.toml"), "Cargo license")
check(hashlib.sha256(source("LICENSE").encode()).hexdigest() == "0d96a4ff68ad6d4b6f1f30f713b18d5184912ba8dd389f86aa7710db079abcb0",
      "GNU AGPLv3 text")
notices = source("Resources/LICENSES.txt")
for owner in ("AgentSweep contributors", "funny-dog", "Görkem YILDIZ"):
    check(owner in notices, f"copyright notice for {owner}")
check(notices.count("Permission is hereby granted") >= 3, "original MIT notices")
for file in ("README.md", "README.zh-CN.md", "NOTICE.md"):
    check(f"/v{version}/AgentSweep-{version}-source.tar.gz" in source(file), file)
for file in ("Sources/LicenseView.swift", "Windows/Workspace.ps1"):
    check("AGPL-3.0-only" in source(file) and "/tree/v" in source(file), file)
for arg in sys.argv[1:]:
    with zipfile.ZipFile(arg) as package:
        check(package.testzip() is None, "damaged file in " + arg)
        is_windows = "agentsweep-core.exe" in package.namelist()
        prefix = "" if is_windows else "AgentSweep.app/Contents/Resources/"
        for file in ("LICENSE", "NOTICE.md", "Resources/LICENSES.txt", "Resources/RustNotices.txt"):
            check(package.read(prefix + Path(file).name) == (root / file).read_bytes(), file)
        if is_windows:
            check(package.read("build.txt").decode().strip() == build, "Windows build")
            check("LLVM-LICENSE.txt" in package.namelist(), "Windows toolchain notice")
            for file in (root / "Windows").glob("*.ps1"):
                check(package.read(file.name) == file.read_bytes(), str(file))
        else:
            check(plistlib.loads(package.read("AgentSweep.app/Contents/Info.plist")) == info, "Info.plist")
print(f"PASS · AgentSweep {version} · build {build} · AGPL-3.0-only · {len(sys.argv)-1} archives")
