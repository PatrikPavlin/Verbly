#!/usr/bin/env python3
"""Puts a release's "What's new" section into its appcast.xml, for Verbly's update window.

    python3 scripts/appcast-release-notes.py appcast.xml notes.html

notes.html is the release text as HTML (GitHub's body_html). Only the part under the
"What's new" heading is used, up to the next heading of the same level, so the install
steps for new users stay out of the update window. Without that heading, all of it is used.
The Appcast workflow runs this when a release is published.
"""
import re
import sys
from pathlib import Path

START = "<!-- release notes -->"
END = "<!-- /release notes -->"


def whats_new(html: str) -> str:
    heading = re.search(r"<h([1-6])[^>]*>(?:(?!</h\1>).)*what(?:'|&#39;|’|&rsquo;)?s\s+new(?:(?!</h\1>).)*</h\1>",
                        html, re.IGNORECASE | re.DOTALL)
    if not heading:
        return html.strip()
    level = heading.group(1)
    rest = html[heading.end():]
    following = re.search(rf"<h[1-{level}][\s>]", rest, re.IGNORECASE)
    section = rest[: following.start()] if following else rest
    # GitHub wraps each heading in <div class="markdown-heading"> with an anchor link:
    # drop the end of the "What's new" wrapper and the start of the next heading's.
    section = re.sub(r"^\s*(?:<a\b[^>]*>.*?</a>\s*)?</div>", "", section, flags=re.DOTALL)
    section = re.sub(r"<div[^>]*markdown-heading[^>]*>\s*$", "", section)
    return section.strip()


def main() -> None:
    appcast_path, notes_path = Path(sys.argv[1]), Path(sys.argv[2])
    appcast = appcast_path.read_text(encoding="utf-8")
    notes = whats_new(notes_path.read_text(encoding="utf-8"))
    if not notes:
        print("The release has no text, so appcast.xml keeps its link to GitHub.")
        return
    if START not in appcast or END not in appcast:
        sys.exit("error: appcast.xml has no release notes markers (was it made by scripts/make-appcast.sh?)")
    # The notes go inside CDATA, which ends at the first "]]>".
    notes = notes.replace("]]>", "]]&gt;")
    before, rest = appcast.split(START, 1)
    _, after = rest.split(END, 1)
    appcast_path.write_text(f"{before}{START}\n{notes}\n{END}{after}", encoding="utf-8")
    print("Release notes written into appcast.xml")


if __name__ == "__main__":
    main()
