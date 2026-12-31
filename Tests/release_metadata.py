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
check(f"$sweepVersion = '{version}'" in source("Windows/PineJetty.ps1"), "Windows version")
for file in ("Engine/Cargo.toml", "Engine/Cargo.lock"):
    check(f'name = "agentsweep-core"\nversion = "{version}"' in source(file), file)
check('license-file = "../LICENSE"' in source("Engine/Cargo.toml"), "Cargo license")
check(info["CFBundleDisplayName"] == info["CFBundleExecutable"] == "PineJetty", "App name")
check("PJ-1.2" in source("LICENSE"), "Terms")
notices = source("Resources/LICENSES.txt")
for owner in ("AgentSweep contributors", "funny-dog", "Görkem YILDIZ"):
    check(owner in notices, f"copyright notice for {owner}")
check(notices.count("Permission is hereby granted") >= 3, "original MIT notices")
for file in ("README.md","README.zh-CN.md","Windows/README.md"):
    check("https://www.tidydocklab.com/register/" in source(file),file)
for file in ("Sources/Registration.swift","Windows/Registration.ps1"):
    check("PJ-1.2" in source(file) and "register/" in source(file),file)
for file in ("LICENSE","README.md","README.zh-CN.md","Windows/README.md","Sources/Registration.swift","Windows/Registration.ps1"):
    content = source(file)
    for forbidden in ("免费登记", "无需另交许可费", "费用 0 元"):
        check(forbidden not in content, f"stale free-commercial term '{forbidden}' in {file}")
for name, client in [("libpinejetty_license.dylib", "Sources/MonitorRuntime.swift"),
                     ("pinejetty_license.dll", "Windows/MonitorRuntime.ps1")]:
    digest = hashlib.sha256((root / "Runtime" / name).read_bytes()).hexdigest()
    check(digest in source(client), "runtime mismatch for " + client)
check(not list((root / "Runtime").rglob("*.rs")), "unexpected runtime source")
for arg in sys.argv[1:]:
    with zipfile.ZipFile(arg) as package:
        check(package.testzip() is None, "damaged file in " + arg)
        is_windows = "agentsweep-core.exe" in package.namelist()
        prefix = "" if is_windows else "PineJetty.app/Contents/Resources/"
        for file in ("LICENSE", "NOTICE.md", "Resources/LICENSES.txt", "Resources/CommonApps.json", "Resources/RustNotices.txt"):
            check(package.read(prefix + Path(file).name) == (root / file).read_bytes(), file)
        lib = "pinejetty_license.dll" if is_windows else "libpinejetty_license.dylib"
        path = lib if is_windows else "PineJetty.app/Contents/MacOS/" + lib
        check(package.read(path) == (root / "Runtime" / lib).read_bytes(), lib)
        check(package.read(prefix + "LicenseNotices.txt") == (root / "Runtime/LicenseNotices.txt").read_bytes(), "runtime notices")
        if is_windows:
            check(package.read("build.txt").decode().strip() == build, "Windows build")
            check("LLVM-LICENSE.txt" in package.namelist(), "Windows toolchain notice")
            check(package.read("README.md") == (root / "Windows/README.md").read_bytes(), "Windows installation guide")
            for file in (root / "Windows").glob("*.ps1"):
                check(package.read(file.name) == file.read_bytes(), str(file))
        else:
            check(plistlib.loads(package.read("PineJetty.app/Contents/Info.plist")) == info, "Info.plist")
print(f"PASS · PineJetty {version} · build {build} · PJ-1.2 · {len(sys.argv)-1} archives")
