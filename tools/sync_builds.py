"""Copy TalentMate's researched builds (Builds.lua) into SecondOpinion.

SecondOpinion checks talents against the same World of Warcraft: Forever
leveling builds TalentMate uses. Run this after TalentMate's builds change:

    python tools/sync_builds.py            (from bizzal70/TalentMate main on GitHub)
    python tools/sync_builds.py PATH       (from a local TalentMate/Builds.lua)
"""
import pathlib
import subprocess
import sys

here = pathlib.Path(__file__).resolve().parent.parent
if len(sys.argv) > 1:
    text = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")
else:
    text = subprocess.run(
        ["gh", "api", "repos/bizzal70/TalentMate/contents/Builds.lua",
         "-H", "Accept: application/vnd.github.raw"],
        check=True, capture_output=True, text=True, encoding="utf-8").stdout
if "ns.BUILDS = {}" not in text:
    raise SystemExit("That doesn't look like TalentMate's Builds.lua")
target = here / "Builds.lua"
old = target.read_text(encoding="utf-8") if target.exists() else ""
target.write_text(text, encoding="utf-8", newline="\n")
print("Builds.lua", "unchanged" if old == text else "updated", f"({text.count('id = ')} builds)")
