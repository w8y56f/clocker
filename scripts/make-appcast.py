#!/usr/bin/env python3
"""Render an appcast from the packaged application's metadata and sign it."""
import argparse
from datetime import datetime, timezone
from email.utils import format_datetime
from pathlib import Path
import plistlib
import re
import shutil
import subprocess
import tempfile
from urllib.parse import urlsplit
import xml.etree.ElementTree as ET
from zipfile import ZipFile

SPARKLE = "http://www.andymatuschak.org/xml-namespaces/sparkle"
ET.register_namespace("sparkle", SPARKLE)


def sparkle(name):
    return f"{{{SPARKLE}}}{name}"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ("info", "archive", "notes", "output", "previous"):
        parser.add_argument(f"--{name}", type=Path, required=name != "previous")
    for name in ("url", "release-url", "account", "sign-update"):
        parser.add_argument(f"--{name}", required=True)
    args = parser.parse_args()
    with ZipFile(args.archive) as archive:
        plist_paths = [
            name for name in archive.namelist()
            if name.count("/") == 2 and name.endswith(".app/Contents/Info.plist")
        ]
        if len(plist_paths) != 1:
            parser.error("The ZIP must contain exactly one Clocker application.")
        info = plistlib.loads(archive.read(plist_paths[0]))
    if info != plistlib.loads(args.info.read_bytes()):
        parser.error("The supplied Info.plist must match the app inside the ZIP.")
    version = info["CFBundleShortVersionString"]
    build = info["CFBundleVersion"]
    minimum = info["LSMinimumSystemVersion"]
    notes = args.notes.read_text().strip()
    if not re.fullmatch(r"[0-9]+", build) or not notes:
        parser.error("An integer CFBundleVersion and nonempty release notes are required.")
    for url in (args.url, args.release_url):
        parsed = urlsplit(url)
        if parsed.scheme != "https" and not (
            parsed.scheme == "http" and parsed.hostname == "127.0.0.1"
            and urlsplit(info["SUFeedURL"]).hostname == "127.0.0.1"
        ):
            parser.error("Update URLs must use HTTPS outside the isolated debug build.")

    sign = [args.sign_update, "--account", args.account]
    public_key = subprocess.check_output(
        [str(Path(args.sign_update).with_name("generate_keys")), "--account", args.account, "-p"], text=True
    ).strip()
    if public_key != info["SUPublicEDKey"]:
        parser.error("The selected signing key must match the application's SUPublicEDKey.")
    signature = subprocess.check_output([*sign, "-p", str(args.archive)], text=True).strip()
    subprocess.run([*sign, "--verify", str(args.archive), signature], check=True)
    enclosure = {
        "url": args.url,
        "length": str(args.archive.stat().st_size),
        "type": "application/octet-stream",
        sparkle("edSignature"): signature,
    }
    minimum = ".".join((minimum.split(".") + ["0", "0"])[:3])
    if args.previous:
        subprocess.run([*sign, "--verify", str(args.previous)], check=True)
        rss = ET.parse(args.previous).getroot()
        channel = rss.find("channel")
        latest = max(channel.findall("item"), key=lambda entry: int(entry.findtext(sparkle("version"))), default=None)
        if latest is not None:
            latest_build = int(latest.findtext(sparkle("version")))
            if int(build) == latest_build and (
                latest.find("enclosure").attrib == enclosure
                and latest.findtext(sparkle("shortVersionString")) == version
                and latest.findtext(sparkle("minimumSystemVersion")) == minimum
                and latest.findtext("description") == notes
                and latest.findtext("link") == args.release_url
            ):
                shutil.copyfile(args.previous, args.output)
                return
            if int(build) <= latest_build:
                parser.error("CFBundleVersion must increase relative to the published appcast.")
    else:
        rss = ET.Element("rss", {"version": "2.0"})
        channel = ET.SubElement(rss, "channel")
        ET.SubElement(channel, "title").text = "Clocker"
        ET.SubElement(channel, "link").text = info["SUFeedURL"]
    item = ET.Element("item")
    channel.insert(2, item)
    ET.SubElement(item, "title").text = f"Clocker {version}"
    ET.SubElement(item, "link").text = args.release_url
    ET.SubElement(item, sparkle("shortVersionString")).text = version
    ET.SubElement(item, sparkle("version")).text = build
    ET.SubElement(item, sparkle("minimumSystemVersion")).text = minimum
    ET.SubElement(item, "description", {sparkle("format"): "plain-text"}).text = notes
    ET.SubElement(item, "pubDate").text = format_datetime(datetime.now(timezone.utc))
    ET.SubElement(item, "enclosure", enclosure)
    ET.indent(rss)
    with tempfile.TemporaryDirectory(dir=args.output.parent) as temp:
        output = Path(temp) / "appcast.xml"
        ET.ElementTree(rss).write(output, encoding="utf-8", xml_declaration=True)
        subprocess.run([*sign, str(output)], check=True)
        subprocess.run([*sign, "--verify", str(output)], check=True)
        output.replace(args.output)


if __name__ == "__main__":
    main()
