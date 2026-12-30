#!/usr/bin/env python3
"""Verifies that a signed PhoneWatch.app carries every monitoring entitlement.

Usage: verify_signed_app.py <path to PhoneWatch.app>

Reads the entitlements codesign embedded in the app and checks that Family
Controls, App Groups (group.com.phonewatch.monitor) and Access WiFi Information
survived signing. Exits non-zero if any of them was dropped.
"""

import plistlib
import subprocess
import sys

REQUIRED = {
    "com.apple.developer.family-controls": lambda value: bool(value),
    "com.apple.developer.networking.wifi-info": lambda value: bool(value),
    "com.apple.security.application-groups": lambda value: "group.com.phonewatch.monitor" in (value or []),
}


def main():
    if len(sys.argv) != 2:
        print("usage: verify_signed_app.py <path to .app>", file=sys.stderr)
        return 2
    app = sys.argv[1]
    try:
        result = subprocess.run(
            ["codesign", "-d", "--entitlements", ":-", app],
            capture_output=True,
            check=True,
        )
    except (subprocess.CalledProcessError, OSError) as error:
        stderr = getattr(error, "stderr", b"") or b""
        print("::error::Could not read the signed app's entitlements: %s" % stderr.decode(errors="replace").strip(), file=sys.stderr)
        return 1
    try:
        entitlements = plistlib.loads(result.stdout)
    except Exception as error:
        print("::error::Could not parse the signed entitlements: %s" % error, file=sys.stderr)
        return 1

    missing = [key for key, ok in REQUIRED.items() if not ok(entitlements.get(key))]
    if missing:
        print("::error::The signed app is missing: %s" % ", ".join(missing), file=sys.stderr)
        return 1

    app_id = str(entitlements.get("application-identifier", ""))
    print("Signed entitlements OK for %s: Family Controls, App Groups, Access WiFi Information." % (app_id or "the app"))
    return 0


if __name__ == "__main__":
    sys.exit(main())
