"""Compose localized first screenshots from actual Godot store captures."""
import argparse
import base64
import html
import json
from pathlib import Path

from playwright.sync_api import sync_playwright

TEMPLATE = """
<!doctype html>
<html lang="{locale}" dir="{direction}">
<meta charset="utf-8">
<style>
* {{ box-sizing: border-box; }}
body {{
  margin: 0;
  width: {width}px;
  height: {height}px;
  display: grid;
  justify-items: center;
  align-content: center;
  gap: 3.8vh;
  background: #e5f3f7;
  color: #123542;
  font-family: system-ui, "Apple SD Gothic Neo", "Thonburi", "Geeza Pro", sans-serif;
}}
h1 {{
  margin: 0;
  width: 88vw;
  font-size: {font_size}px;
  line-height: 1.22;
  font-weight: 800;
  text-align: center;
  text-wrap: balance;
  word-break: keep-all;
}}
section {{
  position: relative;
  direction: ltr;
  width: {game_width}px;
  aspect-ratio: {width} / {height};
}}
img {{
  display: block;
  width: 100%;
  height: 100%;
  object-fit: contain;
  border-radius: 1.5vw;
}}
span {{
  position: absolute;
  width: 12%;
  aspect-ratio: 1;
  translate: -50% -50%;
  border: max(6px, .6vw) solid #0e6781;
  box-shadow: 0 0 0 max(3px, .3vw) #ffffff;
  border-radius: 50%;
}}
</style>
<h1>{headline}</h1>
<section>
  <img src="data:image/png;base64,{data}" alt="">
  {markers}
</section>
</html>
"""


def screenshot(page, captures, directory, locale, text, slot, spec):
    width, height = spec["width"], spec["height"]
    game_locale = "ko" if locale == "ko" else "en"
    raw = captures / game_locale / f"{slot}-0-game.png"
    positions = json.loads(raw.with_suffix(".json").read_text())
    if len(positions) != 2 or any(not 0 < value < 1 for point in positions for value in point):
        raise ValueError(f"Invalid coordinates for {slot}/{game_locale}")
    markers = "\n".join(
        f'<span style="left:{x * 100:.4f}%;top:{y * 100:.4f}%"></span>'
        for x, y in positions
    )
    path = directory / locale / f"{slot}-0.png"
    path.parent.mkdir(parents=True, exist_ok=True)
    page.set_viewport_size({"width": width, "height": height})
    page.set_content(
        TEMPLATE.format(
            locale=html.escape(locale),
            direction="rtl" if locale.startswith("ar") else "ltr",
            width=width,
            height=height,
            font_size=round(width * 0.064),
            game_width=round(width * 0.78),
            headline=html.escape(text),
            data=base64.b64encode(raw.read_bytes()).decode("ascii"),
            markers=markers,
        ),
        wait_until="load",
    )
    assert page.locator("img").evaluate("(img) => img.naturalWidth") == width
    assert page.locator("section").evaluate("(node) => node.getBoundingClientRect().bottom < innerHeight")
    assert page.locator("h1").evaluate("(node) => node.getBoundingClientRect().top > 0")
    page.screenshot(path=path)
    print(f"{locale} {slot} {width}×{height}")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--captures", type=Path, required=True)
    parser.add_argument("--metadata", type=Path, required=True)
    args = parser.parse_args()
    metadata = json.loads(args.metadata.read_text())
    with sync_playwright() as driver:
        browser = driver.chromium.launch()
        page = browser.new_page(device_scale_factor=1)
        for locale, strings in metadata["localizations"].items():
            for slot, spec in metadata["screenshots"].items():
                screenshot(
                    page, args.captures, args.metadata.parent / "screenshots",
                    locale, strings["screenshotHeadline"], slot, spec,
                )
        browser.close()


if __name__ == "__main__":
    main()
