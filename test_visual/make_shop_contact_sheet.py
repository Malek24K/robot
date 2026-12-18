"""Arrange real Flutter captures for review; never edits product source images."""
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

PROJECT = Path(__file__).resolve().parents[2]
CAPTURES = PROJECT / "validation" / "shop_ui"
FONTS = PROJECT / "app" / "assets" / "fonts"


def main():
    tile_width = 360
    tile_height = round(1000 * tile_width / 412)
    gap = 24
    header = 104
    caption = 42
    width = gap * 4 + tile_width * 3
    height = header + (tile_height + caption + gap) * 2 + 34
    sheet = Image.new("RGB", (width, height), "#F7F7FC")
    draw = ImageDraw.Draw(sheet)
    title_font = ImageFont.truetype(str(FONTS / "NotoSans-Bold.ttf"), 30)
    body_font = ImageFont.truetype(str(FONTS / "NotoSans-Regular.ttf"), 17)
    label_font = ImageFont.truetype(str(FONTS / "NotoSans-Bold.ttf"), 17)
    draw.text((gap, 20), "VIMO STORE | Actual Flutter UI", font=title_font, fill="#25233B")
    draw.text((gap, 66), "Bundled product images + real widgets. Synthetic account data; no request sent.", font=body_font, fill="#716E85")

    for row, theme in enumerate(("light", "dark")):
        for column, (stage, label) in enumerate((("browse", "01  Robot"), ("customize", "02  Accessories"), ("review", "03  Request review"))):
            source = CAPTURES / f"shop_412_{theme}_{stage}.png"
            image = Image.open(source).convert("RGB")
            image = image.resize((tile_width, tile_height), Image.Resampling.LANCZOS)
            x = gap + column * (tile_width + gap)
            y = header + row * (tile_height + caption + gap)
            draw.text((x, y + 5), f"{label}  /  {theme.upper()}", font=label_font, fill="#6959C8")
            sheet.paste(image, (x, y + caption))
            draw.rectangle((x - 1, y + caption - 1, x + tile_width, y + caption + tile_height), outline="#E5E2F0", width=1)
    sheet.save(CAPTURES / "VIMO_Shop_Actual_UI_Contact_Sheet.png")


if __name__ == "__main__":
    main()
