#!/usr/bin/env python3
"""Verifies that a signed PhoneWatch.app carries every monitoring entitlement.

Usage: verify_signed_app.py <path to PhoneWatch.app>

Reads the entitlements codesign embedded in the app and its embedded
PhoneWatchVPN.appex and checks that Family Controls, App Groups
(group.com.phonewatch.monitor), Access WiFi Information, Network Extensions
(Packet Tunnel) and Personal VPN survived signing. Exits non-zero if any of
them was dropped or the VPN extension is missing.
"""

import os
import plistlib
import subprocess
import sys

APP_GROUP = "group.com.phonewatch.monitor"

REQUIRED = {
    "com.apple.developer.family-controls": lambda value: bool(value),
    "com.apple.developer.networking.wifi-info": lambda value: bool(value),
    "com.apple.developer.networking.networkextension": lambda value: "packet-tunnel-provider" in (value or []),
    "com.apple.developer.networking.vpn.api": lambda value: "allow-vpn" in (value or []),
    "com.apple.security.application-groups": lambda value: APP_GROUP in (value or []),
}

REQUIRED_VPN_EXTENSION = {
    "com.apple.developer.networking.networkextension": lambda value: "packet-tunnel-provider" in (value or []),
    "com.apple.security.application-groups": lambda value: APP_GROUP in (value or []),
}


def signed_entitlements(path):
    try:
        result = subprocess.run(
            ["codesign", "-d", "--entitlements", ":-", path],
            capture_output=True,
            check=True,
        )
    except (subprocess.CalledProcessError, OSError) as error:
        stderr = getattr(error, "stderr", b"") or b""
        print("::error::Could not read the signed entitlements of %s: %s" % (path, stderr.decode(errors="replace").strip()), file=sys.stderr)
        return None
    try:
        return plistlib.loads(result.stdout)
    except Exception as error:
        print("::error::Could not parse the signed entitlements of %s: %s" % (path, error), file=sys.stderr)
        return None


def main():
    if len(sys.argv) != 2:
        print("usage: verify_signed_app.py <path to .app>", file=sys.stderr)
        return 2
    app = sys.argv[1]
    entitlements = signed_entitlements(app)
    if entitlements is None:
        return 1

    missing = [key for key, ok in REQUIRED.items() if not ok(entitlements.get(key))]
    if missing:
        print("::error::The signed app is missing: %s" % ", ".join(missing), file=sys.stderr)
        return 1

    extension = os.path.join(app, "PlugIns", "PhoneWatchVPN.appex")
    if not os.path.isdir(extension):
        print("::error::The signed app does not embed PlugIns/PhoneWatchVPN.appex.", file=sys.stderr)
        return 1
    extension_entitlements = signed_entitlements(extension)
    if extension_entitlements is None:
        return 1
    extension_missing = [key for key, ok in REQUIRED_VPN_EXTENSION.items() if not ok(extension_entitlements.get(key))]
    if extension_missing:
        print("::error::The embedded PhoneWatchVPN.appex is missing: %s" % ", ".join(extension_missing), file=sys.stderr)
        return 1

    app_id = str(entitlements.get("application-identifier", ""))
    print("Signed entitlements OK for %s and PhoneWatchVPN.appex: Family Controls, App Groups, Access WiFi Information, Network Extensions, Personal VPN." % (app_id or "the app"))
    return 0


if __name__ == "__main__":
    sys.exit(main())
