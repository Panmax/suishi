#!/usr/bin/env python3
"""Write the Sparkle appcast for one release (the feed is attached to every GitHub release;
the app reads releases/latest/download/appcast.xml). Release notes come from CHANGELOG.md."""
import argparse, html, re, sys
from email.utils import formatdate

p = argparse.ArgumentParser()
for a in ("version", "build", "url", "signature", "length"):
    p.add_argument("--" + a, required=True)
p.add_argument("--changelog", default="CHANGELOG.md")
p.add_argument("--min-system", default="14.0")
a = p.parse_args()

# the "## <version> — date" section, up to the next "## "
section, on = [], False
for line in open(a.changelog, encoding="utf-8"):
    if line.startswith("## "):
        if on: break
        on = line[3:].split(" ")[0] == a.version
        continue
    if on: section.append(line.rstrip("\n"))
if not section:
    sys.exit(f"CHANGELOG.md has no section for {a.version}")

def inline(s):
    s = html.escape(s)
    s = re.sub(r"\*\*(.+?)\*\*", r"<b>\1</b>", s)
    return re.sub(r"`(.+?)`", r"<code>\1</code>", s)

out, in_list = [], False
for line in section:
    if line.startswith("- "):
        if not in_list: out.append("<ul>"); in_list = True
        out.append(f"<li>{inline(line[2:])}</li>")
        continue
    if in_list: out.append("</ul>"); in_list = False
    if line.strip(): out.append(f"<p>{inline(line)}</p>")
if in_list: out.append("</ul>")
notes = ('<style>body{font:13px -apple-system,"PingFang SC",sans-serif;line-height:1.6}'
         'ul{padding-left:1.2em;margin:.4em 0}li{margin:.2em 0}p{margin:.6em 0 .3em}</style>' + "".join(out))

print(f"""<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>岁时</title>
    <link>https://suishi.jiapan.me</link>
    <item>
      <title>岁时 {html.escape(a.version)}</title>
      <pubDate>{formatdate(usegmt=True)}</pubDate>
      <sparkle:version>{html.escape(a.build)}</sparkle:version>
      <sparkle:shortVersionString>{html.escape(a.version)}</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>{html.escape(a.min_system)}</sparkle:minimumSystemVersion>
      <description><![CDATA[{notes}]]></description>
      <enclosure url="{html.escape(a.url)}" length="{int(a.length)}" type="application/octet-stream" sparkle:edSignature="{html.escape(a.signature)}"/>
    </item>
  </channel>
</rss>""")
