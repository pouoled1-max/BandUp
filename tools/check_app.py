#!/usr/bin/env python3
"""Fails the build if the app bundle would not install with SideStore."""
import plistlib
import sys
from pathlib import Path

app = Path(sys.argv[1])
widget = app / "PlugIns" / "BandUpWidget.appex"


def check(ok, message):
    print(("ok   " if ok else "FAIL ") + message)
    if not ok:
        sys.exit(1)


info = plistlib.loads((app / "Info.plist").read_bytes())
wid = plistlib.loads((widget / "Info.plist").read_bytes())
check(info["CFBundleDisplayName"].isascii(), "English display name: " + info["CFBundleDisplayName"])
for name, folder, plist in (("app", app, info), ("widget", widget, wid)):
    exe = folder / plist["CFBundleExecutable"]
    check("$(" not in plist["CFBundleExecutable"] and exe.is_file() and exe.stat().st_mode & 0o111, f"{name} CFBundleExecutable: {plist['CFBundleExecutable']}")
    check("$(" not in plist["CFBundleIdentifier"], f"{name} bundle id: {plist['CFBundleIdentifier']}")
check(wid["CFBundleIdentifier"].startswith(info["CFBundleIdentifier"] + "."), "widget id sits under the app id")
check(wid["CFBundleVersion"] == info["CFBundleVersion"] and wid["CFBundleShortVersionString"] == info["CFBundleShortVersionString"],
      f"same version: {info['CFBundleShortVersionString']} ({info['CFBundleVersion']})")
check(not (app / "embedded.mobileprovision").exists(), "no provisioning profile (unsigned)")
for name in ("listening", "reading", "writing", "speaking", "vocab", "quotes", "placement"):
    check((app / f"{name}.json").is_file(), f"{name}.json is bundled")
