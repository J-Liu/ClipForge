#!/usr/bin/env python3
"""Test script for appcast.xml update logic."""

import re
from datetime import datetime

def update_appcast(appcast_path, version, build, signature, length):
    """Update appcast.xml by inserting a new item before the first existing item."""

    date_str = datetime.utcnow().strftime("%a, %d %b %Y %H:%M:%S +0000")

    # Build the new item with proper formatting
    new_item = f'''        <item>
            <title>Version {version}</title>
            <pubDate>{date_str}</pubDate>
            <sparkle:version>{build}</sparkle:version>
            <sparkle:shortVersionString>{version}</sparkle:shortVersionString>
            <sparkle:minimumSystemVersion>13.0</sparkle:minimumSystemVersion>
            <enclosure
                url="https://github.com/J-Liu/ClipForge/releases/download/v{version}/ClipForge-{version}.zip"
                sparkle:edSignature="{signature}"
                length="{length}"
                type="application/octet-stream"/>
        </item>'''

    # Read existing file
    with open(appcast_path) as f:
        content = f.read()

    # Find the first <item> and insert before it
    # Match the indentation pattern before <item>
    match = re.search(r'( *)<item>', content)
    if match:
        indent = match.group(1)  # Get existing indentation (e.g., 8 spaces)
        pos = match.start()       # Position where indentation starts
        # Insert new item + newline + same indentation + original <item>
        content = content[:pos] + new_item + '\n' + indent + '<item>' + content[match.end():]
    else:
        # No existing items, insert after <language>
        content = re.sub(
            r'(<language>en</language>)',
            r'\1\n' + new_item,
            content,
            count=1
        )

    with open(appcast_path, "w") as f:
        f.write(content)

    print(f"Added item for version {version}")

if __name__ == "__main__":
    # Test values - these will be appended to appcast
    update_appcast(
        "docs/appcast.xml",
        version="0.1.17",
        build="12",
        signature="TEST_SIGNATURE_BASE64_STRING_FOR_TESTING_PURPOSES",
        length="12345678"
    )
    print("Done. Check docs/appcast.xml for the result.")
