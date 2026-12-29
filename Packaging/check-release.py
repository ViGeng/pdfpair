"""Check the inventory and embedded data in a staged PDFPair release."""

from pathlib import Path
import re
import sys
import zipfile


def check(name, data):
    patterns = {
        "development path": rb"/(?:Users|home|private/tmp|var/folders)/[A-Za-z0-9._-]+",
        "embedded server": rb"(?i)https?://(?!(?:api\.example\.com|pdfpair\.invalid)/v1\b)[A-Za-z0-9.\[\]_-]+",
        "credential": rb"(?i)Bearer [A-Za-z0-9+/_.-]{16,}|-----BEGIN [A-Z ]*PRIVATE KEY|github_pat_[A-Za-z0-9_]{24,}",
    }
    for reason, pattern in patterns.items():
        if reason == "embedded server" and not name.endswith("/MacOS/PDFPair"):
            continue
        if re.search(pattern, data):
            sys.exit(f"The release contains an unexpected {reason} in {name}.")


root = Path(sys.argv[1])
expected = {
    "PDFPair.app/Contents/Info.plist",
    "PDFPair.app/Contents/MacOS/PDFPair",
    "PDFPair.app/Contents/_CodeSignature/CodeResources",
    "PDFPair.app/Contents/Resources/PDFPair.icns",
}
for bundle in ["PDFPair.app", "Translate to English.workflow", "Translate to Chinese.workflow"]:
    if bundle.endswith(".workflow"):
        expected.update(f"{bundle}/Contents/{name}" for name in ("Info.plist", "document.wflow"))
    for locale in ("en", "zh-Hans"):
        expected.add(f"{bundle}/Contents/Resources/{locale}.lproj/ServicesMenu.strings")

with zipfile.ZipFile(root / "PDFPair.zip") as archive:
    entries = [item.filename for item in archive.infolist() if not item.is_dir()]
    if sorted(entries) != sorted(expected):
        sys.exit("The archive inventory differs from the app and two expected workflows.")
    for name in entries:
        check(name, archive.read(name))
check("Guide.zh-Hans.md", (root / "Guide.zh-Hans.md").read_bytes())
print("The release inventory and embedded data passed the packaging checks.")
