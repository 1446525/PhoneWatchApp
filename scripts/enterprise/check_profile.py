#!/usr/bin/env python3
"""Checks an enterprise provisioning profile against PhoneWatch's entitlements.

Usage: check_profile.py <profile.plist> <entitlements.plist> <bundle-id>

Exits non-zero with a readable list when the profile can't back every feature
the target declares (Family Controls, App Groups, Access WiFi Information,
Network Extensions, Personal VPN, and anything else added to the entitlements
later). When GITHUB_ENV is set, writes PROFILE_UUID, PROFILE_NAME and TEAM_ID
for the following CI steps; set PROFILE_ENV_PREFIX (for example VPN_) to write
prefixed variables instead, so a second profile does not overwrite the first.
"""

import datetime
import os
import plistlib
import sys


def fail(messages):
    print("::error::" + " | ".join(messages))
    for message in messages:
        print("  - " + message, file=sys.stderr)
    sys.exit(1)


def main():
    if len(sys.argv) != 4:
        fail(["usage: check_profile.py <profile.plist> <entitlements.plist> <bundle-id>"])

    profile_path, entitlements_path, bundle_id = sys.argv[1:4]
    try:
        with open(profile_path, "rb") as handle:
            profile = plistlib.load(handle)
    except Exception as error:
        fail(["Could not read the provisioning profile: %s" % error])
    try:
        with open(entitlements_path, "rb") as handle:
            app_entitlements = plistlib.load(handle)
    except Exception as error:
        fail(["Could not read %s: %s" % (entitlements_path, error)])

    profile_entitlements = profile.get("Entitlements") or {}
    problems = []

    expires = profile.get("ExpirationDate")
    if isinstance(expires, datetime.datetime):
        now = datetime.datetime.now(datetime.timezone.utc).replace(tzinfo=None)
        if expires < now:
            problems.append("The provisioning profile expired on %s. Regenerate it in the developer portal." % expires.strftime("%Y-%m-%d"))

    app_id = str(profile_entitlements.get("application-identifier", ""))
    if not (app_id == bundle_id or app_id.endswith("." + bundle_id)):
        problems.append(
            "The profile is for %s, not %s. Use an In-House profile for the App ID %s."
            % (app_id or "an unknown App ID", bundle_id, bundle_id)
        )

    for key, value in app_entitlements.items():
        if key not in profile_entitlements:
            problems.append("The provisioning profile is missing %s." % key)
            continue
        profile_value = profile_entitlements[key]
        if isinstance(value, bool):
            if value and not profile_value:
                problems.append("The provisioning profile has %s set to false." % key)
        elif isinstance(value, list):
            for item in value:
                if item not in (profile_value or []):
                    problems.append("The provisioning profile is missing %s in %s." % (item, key))
        elif isinstance(value, str) and profile_value != value:
            problems.append("The provisioning profile has %s set to %s, not %s." % (key, profile_value, value))

    if problems:
        problems.append(
            "Enable the missing capabilities on the App ID %s in Certificates, Identifiers & Profiles "
            "(Family Controls, App Groups with group.com.phonewatch.monitor, Access WiFi Information, "
            "Network Extensions with Packet Tunnel, Personal VPN), regenerate the In-House provisioning "
            "profile, and update the matching repository secret."
            % bundle_id
        )
        fail(problems)

    uuid = str(profile.get("UUID", ""))
    name = str(profile.get("Name", ""))
    teams = profile.get("TeamIdentifier") or []
    team = str(teams[0]) if teams else ""
    if not uuid or not name or not team:
        fail(["The provisioning profile is missing UUID, Name or TeamIdentifier."])

    if not profile.get("ProvisionsAllDevices"):
        print(
            "::notice::This profile does not set ProvisionsAllDevices, so it is not an In-House "
            "enterprise profile; it only installs on its listed devices."
        )

    output_path = os.environ.get("GITHUB_ENV")
    if output_path:
        prefix = os.environ.get("PROFILE_ENV_PREFIX", "")
        with open(output_path, "a", encoding="utf-8") as output:
            output.write("%sPROFILE_UUID=%s\n" % (prefix, uuid))
            output.write("%sPROFILE_NAME=%s\n" % (prefix, name))
            output.write("%sTEAM_ID=%s\n" % (prefix, team))

    print("Profile OK: %s (%s) for team %s." % (name, uuid, team))
    print("Covers %d app entitlements: %s" % (len(app_entitlements), ", ".join(sorted(app_entitlements.keys()))))


if __name__ == "__main__":
    main()
