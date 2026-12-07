# Draws the Kilo app icons into ios/Runner/Assets.xcassets/AppIcon.appiconset.
# Usage: python3 tool/kilo/gen_app_icon.py assets/fonts/kilo/Archivo-Variable.ttf ios/Runner/Assets.xcassets/AppIcon.appiconset /tmp/preview.png  (needs Pillow)
import sys, os, re
from PIL import Image, ImageDraw, ImageFont
font_path, outdir, preview = sys.argv[1], sys.argv[2], sys.argv[3]
def master(bg, fg, transparent=False):
    im = Image.new('RGBA', (1024, 1024), (0,0,0,0) if transparent else bg)
    f = ImageFont.truetype(font_path, 760)
    try: f.set_variation_by_axes([800, 100][:len(f.get_variation_axes())])
    except Exception as e: print('var', e)
    d = ImageDraw.Draw(im)
    l, t, r, b = d.textbbox((0, 0), 'k', font=f)
    d.text(((1024-(r-l))/2 - l, (1024-(b-t))/2 - t), 'k', font=f, fill=fg)
    return im
blue=(0x24,0x49,0xDE,255); white=(255,255,255,255)
masters = {
  '': master(blue, white),
  'Dark-': master((0x0B,0x0D,0x11,255), (0x63,0x80,0xF6,255)),
  'Tinted-': master((0,0,0,255), (255,255,255,255)).convert('LA').convert('RGBA'),
}
for name in os.listdir(outdir):
    m = re.match(r'Icon-App-(Dark-|Tinted-)?([\d.]+)x[\d.]+@(\d)x\.png', name)
    if not m: continue
    px = round(float(m.group(2)) * int(m.group(3)))
    img = masters[m.group(1) or ''].resize((px, px), Image.LANCZOS)
    if m.group(1) != 'Dark-' and m.group(1) is None: img = img.convert('RGB')  # no alpha on the main icon
    img.save(os.path.join(outdir, name))
row = Image.new('RGB', (3*300+40, 300), (200,200,200))
for i, k in enumerate(['', 'Dark-', 'Tinted-']):
    row.paste(masters[k].resize((280,280)).convert('RGB'), (10+i*310, 10))
row.save(preview)
