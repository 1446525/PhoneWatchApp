#!/usr/bin/env python3
"""Drops the App Groups entitlement when an enterprise profile does not cover it.

Usage: prepare_optional_entitlements.py <profile.plist> <entitlements.plist>...

PhoneWatch works with or without an App Groups provisioning profile. If the
profile covers every App Group declared by the targets, the entitlements are
left alone and the sandbox bridge can use its App Group path. If the profile
does not (or only covers some of them), com.apple.security.application-groups
is removed from every entitlements file in place so manual signing succeeds
without it; at runtime the sandbox bridge falls back to its own-container
strategies.
"""

import plistlib
import sys

APP_GROUPS = "com.apple.security.application-groups"


def main():
    if len(sys.argv) < 2:
        print("usage: prepare_optional_entitlements.py <profile.plist> <entitlements.plist>...", file=sys.stderr)
        return 2

    profile_path, entitlements_paths = sys.argv[1], sys.argv[2:]
    try:
        with open(profile_path, "rb") as handle:
            profile = plistlib.load(handle)
    except Exception as error:
        print("::error::Could not read the provisioning profile: %s" % error, file=sys.stderr)
        return 1

    profile_entitlements = profile.get("Entitlements") or {}
    profile_groups = profile_entitlements.get(APP_GROUPS) or []
    if isinstance(profile_groups, str):
        profile_groups = [profile_groups]

    declared = set()
    parsable = []
    for path in entitlements_paths:
        try:
            with open(path, "rb") as handle:
                entitlements = plistlib.load(handle)
        except Exception as error:
            print("::warning::Could not read %s: %s" % (path, error))
            continue
        parsable.append(path)
        groups = entitlements.get(APP_GROUPS) or []
        if isinstance(groups, str):
            groups = [groups]
        declared.update(groups)

    if not declared:
        return 0

    covered = all(group in profile_groups for group in declared)
    if covered:
        print("Profile covers App Groups: %s." % ", ".join(sorted(declared)))
        return 0

    for path in parsable:
        with open(path, "rb") as handle:
            entitlements = plistlib.load(handle)
        if APP_GROUPS not in entitlements:
            continue
        entitlements.pop(APP_GROUPS, None)
        with open(path, "wb") as handle:
            plistlib.dump(entitlements, handle)

    missing = sorted(group for group in declared if group not in profile_groups)
    print(
        "::notice title=Signing without App Groups::The provisioning profile does not cover %s, so "
        "com.apple.security.application-groups was removed from the entitlements for this build. "
        "PhoneWatch falls back to its own-container sandbox bridge." % ", ".join(missing)
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
