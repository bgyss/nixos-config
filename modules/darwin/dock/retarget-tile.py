"""Point an existing Dock app tile at another copy of the same app.

Usage: retarget-tile.py <label> <app-path> <bundle-id>

dockutil (3.1.3) writes tiles as a bare path (_CFURLStringType 0) with no
bundle-identifier. The Dock normally canonicalizes those itself, but not
reliably: a Steam tile left in that form opened a Finder window instead of
launching the app. This writes the tile the way the Dock itself does
(file:// URL, type 15, bundle-identifier) and keeps its position.

Goes through `defaults export`/`import` rather than editing the plist file, so
cfprefsd's cached copy stays coherent. Exits 1 if no tile has <label>.
"""

import pathlib
import plistlib
import subprocess
import sys


def main() -> int:
    label, app_path, bundle_id = sys.argv[1:4]
    exported = subprocess.run(
        ["/usr/bin/defaults", "export", "com.apple.dock", "-"],
        check=True,
        capture_output=True,
    ).stdout
    prefs = plistlib.loads(exported)

    url = pathlib.Path(app_path).resolve().as_uri().rstrip("/") + "/"
    for tile in prefs.get("persistent-apps", []):
        data = tile.get("tile-data", {})
        if data.get("file-label") != label:
            continue
        file_data = data.setdefault("file-data", {})
        file_data["_CFURLString"] = url
        file_data["_CFURLStringType"] = 15
        data["bundle-identifier"] = bundle_id
        # Cached bookmark/modification data would still point at the old copy.
        for stale in ("book", "file-mod-date", "parent-mod-date"):
            data.pop(stale, None)
        break
    else:
        print(f"retarget-tile: no Dock tile labelled {label!r}", file=sys.stderr)
        return 1

    subprocess.run(
        ["/usr/bin/defaults", "import", "com.apple.dock", "-"],
        input=plistlib.dumps(prefs, fmt=plistlib.FMT_BINARY),
        check=True,
    )
    subprocess.run(["/usr/bin/killall", "Dock"], check=False)
    return 0


if __name__ == "__main__":
    sys.exit(main())
