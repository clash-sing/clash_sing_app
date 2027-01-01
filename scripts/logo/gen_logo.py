"""由两份矢量源生成 Clash Sing 各处用的标志和图标。

用法（在仓库根目录）：

    uv run --with resvg-py==0.5.0 --with pillow==13.0.0 scripts/logo/gen_logo.py

版本写死是因为光栅化和 PNG 的编码字节会随渲染器、编码器的版本变：按上面的命令重新生成，得到的就是
入库的字节。换版本后字节可能不同，换了就连产物一起提交。

源文件（改形状就换这两份，然后重新运行；不要手改产物）：

- scripts/logo/logo_full.svg      全身的猫。应用里的标志、Android 的主题图标和启动页、电视横幅用它
- scripts/logo/logo_closeup.svg   正面特写。各平台的应用图标用它（猫撑满画布，放在深蓝的底上）

产物：

- assets/images/logo.svg                        应用里的标志（填充色 #f8f8f8；有的地方按一个颜色整体染色，有的地方直接用这个颜色）
- assets/images/logo-blue.png                   深蓝的标志，透明底
- android/.../drawable/ic_launcher_foreground.xml   自适应图标的前景（特写）
- android/.../drawable/ic_launcher_monochrome.xml   Android 13+「主题图标」的单色层（全身）；启动页中间也画这份图
- android/.../mipmap-*/ic_launcher.png          旧版 Android 的启动图标
- android/.../drawable-xhdpi/tv_banner.png      Android TV 桌面横幅
- windows/runner/resources/app_icon.ico、assets/desktop/logo.ico   Windows 的应用、安装器图标，Linux 的托盘图标
- assets/desktop/tray_icon_macos.png            macOS 菜单栏单色 Template 图标（18×18pt @2x，36×36px / 144 DPI）
- macos/.../AppIcon.appiconset/app_icon_*.png   macOS 的应用图标（圆角方块，四周留白）
- ios/.../AppIcon.appiconset/Icon-App-*.png     iOS 的应用图标（满版方块，系统自己裁圆角）
"""
import io
import json
import pathlib
import re
import struct

import resvg_py
from PIL import Image, ImageDraw

ROOT = pathlib.Path(__file__).resolve().parents[2]
NAVY = "#041a48"   # 图标的底色，和 android 的 colorBackground 是同一个
WHITE = "#f8f8f8"
CANVAS = 1254.0    # 两份源文件的画布

# 特写在画布的左边（y 从 431.377 往下）和下边（x 到 1160.931）贴着边。自适应图标里画布的这两条边
# 放在看得见的范围之外（见 main），所以这里不去猜画布外面猫长什么样：只把贴边的那两段直着铺出去，
# 给桌面做视差动画时偶尔露出来的那一圈垫个底
CLOSE_BLEED = "M-2000,431.377 L0,431.377 L0,1254 L1160.931,1254 L1160.931,3254 L-2000,3254 Z"


NUMBER = r"-?\d+\.?\d*"


def check_path(d, name):
    """bounds 只认绝对坐标的 M、L、C、Z 和普通写法的数字。别的写法（相对坐标、H / V / S / Q / A、
    科学计数法、省略前导 0 的小数）会让它把数字拆错或把 x、y 配错，所以在这里报错停下。"""
    rest = re.search(r"[^MLCZ,\s]", re.sub(NUMBER, "", d))
    if rest:
        raise ValueError(f"{name}：路径里有不支持的写法 {rest.group(0)!r}，只支持绝对坐标的 M、L、C、Z")
    if len(re.findall(NUMBER, d)) % 2:
        raise ValueError(f"{name}：路径里的数字个数是奇数，x、y 配不成对")


def path_of(name):
    text = (ROOT / "scripts/logo" / name).read_text(encoding="utf-8")
    found = re.search(r'\sd="([^"]*)"', text, re.S)
    if not found:
        raise ValueError(f"{name}：找不到路径（<path> 的 d 属性）")
    d = " ".join(found.group(1).split())
    check_path(d, name)
    return d


def bounds(d):
    """路径的外框。源文件只用绝对坐标的 M、L、C、Z（path_of 里校验过），所以直接看全部坐标。
    曲线的控制点也算在内，得到的是保守的外框：可能比实际轮廓略大，不会更小。"""
    nums = [float(x) for x in re.findall(NUMBER, d)]
    xs, ys = nums[0::2], nums[1::2]
    return min(xs), min(ys), max(xs), max(ys)


def svg(d, fill, view, background=None):
    x, y, w, h = view
    bg = f'  <rect x="{x:g}" y="{y:g}" width="{w:g}" height="{h:g}" fill="{background}"/>\n' if background else ""
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="880" height="880" viewBox="{x:g} {y:g} {w:g} {h:g}">\n'
            f'{bg}  <path fill="{fill}" fill-rule="evenodd" d="{d}"/>\n</svg>\n')


def square_view(d, pad):
    """把路径的外框补成正方形并四周留 pad（占边长的比例）：图形在画布正中。"""
    x0, y0, x1, y1 = bounds(d)
    side = max(x1 - x0, y1 - y0) * (1 + 2 * pad)
    return ((x0 + x1 - side) / 2, (y0 + y1 - side) / 2, side, side)


def render(svg_text, size):
    data = resvg_py.svg_to_bytes(svg_string=svg_text, width=size, height=size)
    return Image.open(io.BytesIO(bytes(data))).convert("RGBA")


def vector_drawable(d, scale, tx, ty, note, extra=""):
    return f'''<?xml version="1.0" encoding="utf-8"?>
<!-- 由 scripts/logo/gen_logo.py 生成，不要手改。{note} -->
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="108dp"
    android:height="108dp"
    android:viewportWidth="108"
    android:viewportHeight="108">
    <group
        android:scaleX="{scale:.5f}"
        android:scaleY="{scale:.5f}"
        android:translateX="{tx:.3f}"
        android:translateY="{ty:.3f}">
        <path
            android:fillColor="#F8F8F8"
            android:fillType="evenOdd"
            android:pathData="{d}" />{extra}
    </group>
</vector>
'''


def write_text(path, text):
    """文本产物一律 UTF-8、LF：同一份源在哪个平台生成，字节都相同。"""
    path.write_text(text, encoding="utf-8", newline="\n")


def write_ico(path, frames):
    """多尺寸 ico，每帧是 32 位未压缩的 DIB：40 字节的头、自下而上的 BGRA 像素、再跟一份 1 位的
    AND 掩码（全 0，透明度已经在 alpha 通道里）。头里的高度按格式写成两倍，掩码每行补齐到 4 字节。"""
    images = []
    for im in frames:
        w, h = im.size
        pixels = im.tobytes("raw", "BGRA", 0, -1)
        mask = bytes(((w + 31) // 32) * 4 * h)
        header = struct.pack("<IiiHHIIiiII", 40, w, 2 * h, 1, 32, 0, len(pixels) + len(mask), 0, 0, 0, 0)
        images.append((w, h, header + pixels + mask))
    out = struct.pack("<HHH", 0, 1, len(images))
    offset = len(out) + 16 * len(images)
    for w, h, data in images:
        out += struct.pack("<BBBBHHII", w % 256, h % 256, 0, 0, 1, 32, len(data), offset)
        offset += len(data)
    path.write_bytes(out + b"".join(data for _, _, data in images))


def main():
    full, close = path_of("logo_full.svg"), path_of("logo_closeup.svg")
    full_view = square_view(full, 0.02)
    whole = (0, 0, CANVAS, CANVAS)

    # 应用里的标志：全身，裁到猫自己的外框并居中
    write_text(ROOT / "assets/images/logo.svg", svg(full, WHITE, full_view))
    render(svg(full, NAVY, full_view), 880).save(ROOT / "assets/images/logo-blue.png")

    res = ROOT / "android/app/src/main/res"
    # 自适应图标画布 108dp，桌面露出中间的 72dp（圆形桌面是直径 72dp 的圆）。
    # 特写按原图摆：猫靠左、靠下，画布的左边和下边落在看得见的范围之外（原图本来就是从这两边
    # 出血的，身体被裁掉一点），上边和右边露出底色。大小和位置按「两只耳朵尖都在圆里」定
    s = 0.051
    tx, ty = 17.5, 30.5
    bleed = f'''
        <path
            android:fillColor="#F8F8F8"
            android:pathData="{CLOSE_BLEED}" />'''
    write_text(
        res / "drawable/ic_launcher_foreground.xml",
        vector_drawable(close, s, tx, ty, "自适应图标的前景：正面特写", extra=bleed),
    )
    # 主题图标的单色层：全身，收在直径 66dp 的安全区里。启动页（launch_background.xml）中间画的也是
    # 这一份：它是一只完整、居中、四周留白的猫，前景那份带出血，没有桌面的遮罩就会被直着切断
    x0, y0, x1, y1 = bounds(full)
    s = 56.0 / max(x1 - x0, y1 - y0)
    write_text(
        res / "drawable/ic_launcher_monochrome.xml",
        vector_drawable(full, s, 54 - (x0 + x1) / 2 * s, 54 - (y0 + y1) / 2 * s,
                        "主题图标的单色层：全身。启动页中间也画这份图"),
    )

    icon = svg(close, WHITE, whole, background=NAVY)   # 满版的方块图标
    for density, size in [("mdpi", 48), ("hdpi", 72), ("xhdpi", 96), ("xxhdpi", 144), ("xxxhdpi", 192)]:
        render(icon, size).save(res / f"mipmap-{density}/ic_launcher.png")

    # 电视横幅 320×180：深蓝的底，中间一只全身的猫
    banner = Image.new("RGBA", (320, 180), NAVY)
    cat = render(svg(full, WHITE, full_view), 132)
    banner.alpha_composite(cat, ((320 - 132) // 2, (180 - 132) // 2))
    banner.save(res / "drawable-xhdpi/tv_banner.png")

    # Windows：多尺寸 ico，每个尺寸各自从矢量画一遍（不是从大图缩下来）
    frames = [render(icon, n) for n in [256, 128, 64, 48, 32, 24, 16]]
    for target in ["windows/runner/resources/app_icon.ico", "assets/desktop/logo.ico"]:
        write_ico(ROOT / target, frames)

    # macOS 菜单栏 Template 图标：全身猫剪影（纯黑 + 透明底），36×36px 写入 144 DPI（18×18pt @2x），
    # AppKit 开启 isIconTemplate 后随系统浅色/深色顶栏与点击高亮自动反色
    tray_view = square_view(full, 0.06)
    render(svg(full, "#000000", tray_view), 36).save(
        ROOT / "assets/desktop/tray_icon_macos.png",
        dpi=(144, 144),
    )

    # macOS：圆角方块，四周留白（系统不替应用裁形状）
    mac = ROOT / "macos/Runner/Assets.xcassets/AppIcon.appiconset"
    for size in [16, 32, 64, 128, 256, 512, 1024]:
        big = 4 if size < 256 else 1                 # 小尺寸放大了画再缩，圆角的边才平滑
        n = size * big
        inset, radius = round(n * 100 / 1024), round(n * 185 / 1024)
        body = render(icon, n - 2 * inset)
        mask = Image.new("L", body.size, 0)
        ImageDraw.Draw(mask).rounded_rectangle([0, 0, body.size[0] - 1, body.size[1] - 1], radius, fill=255)
        out = Image.new("RGBA", (n, n), (0, 0, 0, 0))
        out.paste(body, (inset, inset), mask)
        out.resize((size, size), Image.LANCZOS).save(mac / f"app_icon_{size}.png")

    # iOS：满版方块，不带透明通道
    ios = ROOT / "ios/Runner/Assets.xcassets/AppIcon.appiconset"
    for item in json.loads((ios / "Contents.json").read_text(encoding="utf-8"))["images"]:
        px = round(float(item["size"].split("x")[0]) * int(item["scale"][0]))
        render(icon, px).convert("RGB").save(ios / item["filename"])

    print("ok")


if __name__ == "__main__":
    main()
