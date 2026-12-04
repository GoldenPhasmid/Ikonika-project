"""Render creative.html into the App Store header, search results and universal images.

Sizes and art safe areas come from Apple's creative assets specification:
https://developer.apple.com/help/app-store-connect/reference/app-information/creative-assets-specifications

Usage: python design/app-store/render.py [--guide]
--guide draws the safe area outline, for checking only; never upload those.
Output goes to build/app-store/.
"""

import subprocess
import sys
from pathlib import Path

from PIL import Image

Root = Path(__file__).resolve().parents[2]
Source = Root / "design" / "app-store" / "creative.html"
Output = Root / "build" / "app-store"
Chrome = Path(r"C:\Program Files\Google\Chrome\Application\chrome.exe")

# name: (width, height, safe x, safe y, safe width, safe height)
Placements = {
    "header-3840x1646": (3840, 1646, 1097, 493, 1646, 661),
    "search-results-3840x2560": (3840, 2560, 836, 765, 2168, 1030),
    "universal-5244x2950": (5244, 2950, 1921, 660, 1402, 962),
}


def Render(Name, Placement, Guide):
    Width, Height, SafeX, SafeY, SafeWidth, SafeHeight = Placement
    Query = f"w={Width}&h={Height}&sx={SafeX}&sy={SafeY}&sw={SafeWidth}&sh={SafeHeight}"
    if Guide:
        Query += "&guide=1"
        Name += "-guide"
    Target = Output / f"{Name}.png"
    subprocess.run(
        [
            str(Chrome),
            "--headless=new",
            "--disable-gpu",
            "--hide-scrollbars",
            "--force-device-scale-factor=1",
            "--allow-file-access-from-files",
            "--virtual-time-budget=3000",
            f"--window-size={Width},{Height}",
            f"--screenshot={Target}",
            Source.as_uri() + "?" + Query,
        ],
        check=True,
        capture_output=True,
    )
    # Apple refuses alpha channels, so flatten to RGB.
    with Image.open(Target) as Shot:
        if Shot.size != (Width, Height):
            sys.exit(f"{Target.name}: rendered {Shot.size}, expected {(Width, Height)}")
        Flat = Shot.convert("RGB")
    Flat.save(Target, optimize=True)
    print(f"{Target.relative_to(Root)}  {Width}x{Height}  {Target.stat().st_size // 1024} KB")


def Main():
    Guide = "--guide" in sys.argv
    Output.mkdir(parents=True, exist_ok=True)
    for Name, Placement in Placements.items():
        Render(Name, Placement, Guide)


if __name__ == "__main__":
    Main()
