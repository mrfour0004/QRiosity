#!/usr/bin/env python3
"""Renders App Store marketing screenshots (1320x2868) from raw simulator captures via headless Chrome.

Usage: render.py --raw <dir containing raw_<lang>/> --out <output dir> [lang ...]
Writes <out>/appstore_<lang>/01.png ... and the intermediate HTML to <out>/html/.
"""
import argparse
import os
import subprocess

REPO = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", "..", ".."))
ICON = os.path.join(REPO, "Shared", "Assets.xcassets", "AppIcon.appiconset", "QRiosity App Icon-1024.png")
RAW_ROOT = ""
CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
W, H = 1320, 2868
RAW_W, RAW_H = 1320, 2868

COPY = {
    "zh": {
        "font": '"PingFang TC", -apple-system, '
                '"SF Pro Display", sans-serif',
        "s1": ("QRiosity", "每個條碼<br>都好好收著", "掃描、儲存、隨時出示。"),
        "s2": ("一鍵出示", "需要時<br>立刻亮出來", "清晰重現條碼，Wi‑Fi、結帳、報到不必翻相簿。"),
        "s3": ("多種格式", "登機證到包裹<br>一次收好", "QR Code、Aztec、PDF417、Code 128、Code 39"),
        "s4": ("收藏", "用標籤<br>整理收藏", "旅行、購物、工作⋯點一下就篩選出來。"),
        "s5": ("自訂標籤", "專屬你的<br>分類方式", "替標籤取名、挑圖示，一眼就能分辨。"),
        "chips": ["QR Code", "Aztec", "PDF417", "Code 128", "Code 39"],
    },
    "en": {
        "font": '-apple-system, "SF Pro Display", "Helvetica Neue", sans-serif',
        "s1": ("QRiosity", "Every code,<br>beautifully kept.", "Scan it, save it, show it anytime."),
        "s2": ("Show in a tap", "Ready when<br>you need it.", "Crisp codes for Wi‑Fi, checkout and check‑in."),
        "s3": ("Every format", "Boarding passes<br>to parcels.", "QR Code, Aztec, PDF417, Code 128 and Code 39."),
        "s4": ("Collected", "Organize<br>with labels.", "Filter by travel, shopping, work and more."),
        "s5": ("Custom labels", "Sorted<br>your way.", "Name each label and pick an icon to match."),
        "chips": ["QR Code", "Aztec", "PDF417", "Code 128", "Code 39"],
    },
}

DARK_BG = """
  background:
    radial-gradient(900px 700px at 8% 18%, rgba(57,196,166,.55), transparent 60%),
    radial-gradient(900px 800px at 100% 55%, rgba(229,146,166,.45), transparent 62%),
    radial-gradient(1000px 900px at 20% 100%, rgba(240,186,135,.35), transparent 60%),
    linear-gradient(160deg, #3A47D6 0%, #5B5BF0 45%, #6F4FD8 100%);
"""
LIGHT_BG = """
  background:
    radial-gradient(900px 700px at 95% 10%, rgba(122,108,246,.35), transparent 60%),
    radial-gradient(800px 800px at 0% 60%, rgba(57,196,166,.28), transparent 62%),
    radial-gradient(900px 800px at 90% 100%, rgba(240,186,135,.35), transparent 60%),
    linear-gradient(170deg, #F5F4FF 0%, #EEF0FF 50%, #F7F1FA 100%);
"""


def img(lang, name):
    return f"file://{RAW_ROOT}/raw_{lang}/{name}.png"


def phone(src, width, extra_style=""):
    h = width * RAW_H / RAW_W
    bezel = width * 0.03
    radius = width * 0.135
    return f"""
<div class="phone" style="width:{width + 2 * bezel}px;height:{h + 2 * bezel}px;
  border-radius:{radius + bezel}px;padding:{bezel}px;{extra_style}">
  <div class="screen" style="width:{width}px;height:{h}px;border-radius:{radius}px;
    background-image:url('{src}');"></div>
  <div class="island" style="width:{width * 0.29}px;height:{width * 0.085}px;top:{bezel + width * 0.026}px;
    border-radius:{width * 0.05}px;"></div>
</div>"""


def crop(src, x, y, w, h, scale, radius, extra_style=""):
    return f"""
<div class="crop" style="width:{w * scale}px;height:{h * scale}px;border-radius:{radius}px;
  background-image:url('{src}');background-size:{RAW_W * scale}px {RAW_H * scale}px;
  background-position:{-x * scale}px {-y * scale}px;{extra_style}"></div>"""


def header(copy, dark, align="center", top=190):
    eyebrow, title, sub = copy
    color = "#fff" if dark else "#16162B"
    sub_color = "rgba(255,255,255,.82)" if dark else "rgba(22,22,43,.62)"
    eye_bg = "rgba(255,255,255,.18)" if dark else "rgba(91,91,240,.12)"
    eye_color = "#fff" if dark else "#4B4BD8"
    return f"""
<div class="header" style="top:{top}px;text-align:{align};">
  <div class="eyebrow" style="background:{eye_bg};color:{eye_color};">{eyebrow}</div>
  <h1 style="color:{color};">{title}</h1>
  <p style="color:{sub_color};">{sub}</p>
</div>"""


def page(lang, dark, body):
    c = COPY[lang]
    return f"""<!doctype html><html><head><meta charset="utf-8"><style>
* {{ margin:0; padding:0; box-sizing:border-box; }}
html, body {{ width:{W}px; height:{H}px; overflow:hidden; }}
body {{ font-family:{c['font']}; position:relative; {DARK_BG if dark else LIGHT_BG} }}
.grain {{ position:absolute; inset:0; opacity:.06; mix-blend-mode:overlay;
  background-image:radial-gradient(rgba(255,255,255,.9) 1px, transparent 1px); background-size:6px 6px; }}
.header {{ position:absolute; left:110px; right:110px; }}
.eyebrow {{ display:inline-block; font-size:40px; font-weight:700; letter-spacing:.06em;
  padding:16px 34px; border-radius:999px; margin-bottom:44px; }}
h1 {{ font-size:{132 if lang == 'zh' else 128}px; line-height:1.12; font-weight:800;
  letter-spacing:{'.02em' if lang == 'zh' else '-.03em'}; }}
.header p {{ text-wrap:balance; font-size:48px; line-height:1.45; font-weight:500; margin-top:40px; }}
.phone {{ position:absolute; background:linear-gradient(145deg,#2b2b33,#0c0c10 40%,#1d1d24);
  box-shadow: 0 0 0 4px rgba(255,255,255,.18) inset, 0 80px 160px rgba(20,16,70,.45), 0 30px 60px rgba(20,16,70,.30); }}
.screen {{ background-size:cover; background-position:top center; position:relative; }}
.island {{ position:absolute; left:50%; transform:translateX(-50%); background:#000; }}
.crop {{ position:absolute; background-repeat:no-repeat;
  box-shadow: 0 60px 120px rgba(20,16,70,.40), 0 18px 40px rgba(20,16,70,.25), 0 0 0 3px rgba(255,255,255,.7); }}
.chips {{ display:flex; flex-wrap:wrap; justify-content:center; gap:14px; margin-top:56px; flex-wrap:nowrap; }}
.chip {{ font-size:34px; font-weight:700; color:#fff; padding:16px 28px; border-radius:999px;
  background:rgba(255,255,255,.16); border:2px solid rgba(255,255,255,.40);
  box-shadow:0 16px 40px rgba(20,16,70,.18); white-space:nowrap; }}
.brand {{ display:flex; align-items:center; justify-content:center; gap:30px; margin-bottom:56px; }}
.brand img {{ width:150px; height:150px; border-radius:34px; box-shadow:0 24px 60px rgba(20,16,70,.35); }}
.brand span {{ font-size:72px; font-weight:800; color:#fff; letter-spacing:-.02em;
  font-family:-apple-system, sans-serif; }}
</style></head><body><div class="grain"></div>{body}</body></html>"""


def screen1(lang):
    c = COPY[lang]
    eyebrow, title, sub = c["s1"]
    chip_html = "".join(f'<div class="chip">{t}</div>' for t in c["chips"])
    body = f"""
<div class="header" style="top:150px;text-align:center;">
  <div class="brand"><img src="file://{ICON}"><span>{eyebrow}</span></div>
  <h1 style="color:#fff;">{title}</h1>
  <p style="color:rgba(255,255,255,.85);">{sub}</p>
  <div class="chips">{chip_html}</div>
</div>
{phone(img(lang, '01-history'), 900, 'left:183px;top:1300px;')}"""
    return page(lang, True, body)


def screen2(lang):
    c = COPY[lang]
    body = f"""{header(c['s2'], False)}
{phone(img(lang, '02-detail-wifi'), 720, 'left:110px;top:1150px;transform:rotate(-4deg);')}
{crop(img(lang, '02-detail-wifi'), 330, 1690, 660, 660, 0.85, 48,
      'left:700px;top:1560px;transform:rotate(5deg);background-color:#fff;')}"""
    return page(lang, False, body)


def screen3(lang):
    c = COPY[lang]
    body = f"""{header(c['s3'], True)}
{phone(img(lang, '05-detail-parcel'), 640, 'left:590px;top:1230px;transform:rotate(7deg);')}
{phone(img(lang, '04-detail-boarding'), 700, 'left:90px;top:1120px;transform:rotate(-5deg);')}"""
    return page(lang, True, body)


def screen4(lang):
    c = COPY[lang]
    body = f"""{header(c['s4'], False)}
{phone(img(lang, '06-collected'), 880, 'left:192px;top:1150px;')}
{crop(img(lang, '07-collected-travel'), 20, 350, 1300, 140, 0.96, 68,
      'left:40px;top:1580px;background-color:#eaf6f6;'
      '-webkit-mask-image:linear-gradient(90deg,#000 85%,transparent);')}"""
    return page(lang, False, body)


def screen5(lang):
    c = COPY[lang]
    body = f"""{header(c['s5'], True)}
{phone(img(lang, '10-new-label'), 880, 'left:192px;top:1150px;')}
{crop(img(lang, '10-new-label'), 50, 1405, 1220, 290, 1.0, 56,
      'left:50px;top:2020px;transform:rotate(-3deg);background-color:#fff;')}"""
    return page(lang, True, body)


SCREENS = [screen1, screen2, screen3, screen4, screen5]


def main():
    global RAW_ROOT
    parser = argparse.ArgumentParser()
    parser.add_argument("--raw", required=True, help="Directory that contains raw_<lang>/ captures")
    parser.add_argument("--out", required=True, help="Output directory")
    parser.add_argument("langs", nargs="*", default=["zh", "en"])
    args = parser.parse_args()
    RAW_ROOT = os.path.abspath(args.raw)
    out_root = os.path.abspath(args.out)
    for lang in args.langs:
        out_dir = os.path.join(out_root, f"appstore_{lang}")
        os.makedirs(out_dir, exist_ok=True)
        for i, fn in enumerate(SCREENS, 1):
            html_path = os.path.join(out_root, "html", f"{lang}_{i}.html")
            os.makedirs(os.path.dirname(html_path), exist_ok=True)
            with open(html_path, "w") as f:
                f.write(fn(lang))
            out = os.path.join(out_dir, f"{i:02d}.png")
            subprocess.run([
                CHROME, "--headless=new", "--disable-gpu", "--hide-scrollbars",
                "--allow-file-access-from-files", "--force-device-scale-factor=1",
                f"--window-size={W},{H}", f"--screenshot={out}", f"file://{html_path}",
            ], check=True, capture_output=True)
            print(out)


if __name__ == "__main__":
    main()
