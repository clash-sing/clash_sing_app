"""由几何参数生成 Clash Sing 的 logo 路径。

用法（在仓库根目录）：

    uv run --with shapely scripts/logo/gen_logo.py

只依赖 shapely（做图形的并、交、差）。产物：

- assets/images/logo.svg                 完整版（含胡须），App 内使用
- scripts/logo/logo_mark.svg             小尺寸版（无胡须、圆环加粗、眼睛略大），
                                         给启动图标和其它平台的小图标用
- android/app/src/main/res/drawable/ic_launcher_foreground.xml
                                         Android 自适应图标的前景与单色层（小尺寸版）

坐标系是 880×880。改形状就改 build() 里的参数，然后重新运行；不要手改产物。
"""
import pathlib
from shapely.geometry import Point, Polygon, LineString, box
from shapely.ops import unary_union

C = (429.0, 415.0)          # 圆环圆心
R_OUT = 349.0               # 圆环外半径
BOTTOM = 750.0              # 底边（圆环在这里被切平）
AXIS = 430.0                # 猫的左右对称轴
Q = 24                      # 每四分之一圆的分段数


def line_y(p, q, x):
    return p[1] + (q[1] - p[1]) * (x - p[0]) / (q[0] - p[0])


def half_plane_below(p, q, big=5000.0):
    """直线 pq 下方（y 更大）的半平面：沿直线方向取一条长边，再向下方推出一个大四边形。"""
    if p[0] > q[0]:
        p, q = q, p
    dx, dy = q[0] - p[0], q[1] - p[1]
    n = (dx * dx + dy * dy) ** 0.5
    ux, uy = dx / n, dy / n          # 沿直线的单位向量
    nx, ny = -uy, ux                 # 法向，y 分量为正（朝下）
    a = (p[0] - ux * big, p[1] - uy * big)
    b = (q[0] + ux * big, q[1] + uy * big)
    return Polygon([a, b, (b[0] + nx * big, b[1] + ny * big), (a[0] + nx * big, a[1] + ny * big)])


def build(ring_w, gap, whiskers, eye_r, band):
    disc = Point(C).buffer(R_OUT, quad_segs=Q)
    ring = disc.difference(Point(C).buffer(R_OUT - ring_w, quad_segs=Q))

    # 猫：左半边的轮廓点，右半边镜像
    left = [(192, 750), (264, 150), (277, 134), (368, 232)]
    top = [(400, 225), (430, 222)]
    pts = left + top
    pts += [(2 * AXIS - x, y) for x, y in reversed(left + top[:1])]
    cat = Polygon(pts).buffer(-9, quad_segs=Q).buffer(9, quad_segs=Q)
    # 底部两个角用更大的圆角（耳尖保持小圆角）
    cat = cat.intersection(unary_union([cat.buffer(-24, quad_segs=Q).buffer(24, quad_segs=Q), box(-2000, -2000, 2000, 690)]))

    # 眼睛：圆被一条斜线切掉上半
    def eye(cx, sign):
        circ = Point(cx + sign * 2, 325).buffer(eye_r, quad_segs=Q)
        a, b = (cx - sign * 32, 302), (cx + sign * 38, 338)
        if a[0] > b[0]:
            a, b = b, a
        return circ.intersection(half_plane_below(a, b))
    eyes = unary_union([eye(348, 1), eye(2 * AXIS - 348, -1)])

    # 斜切：上沿 lu、下沿 ll 之间是留白；刀尖在 tip
    tip = (842.0, 298.0)
    lu = ((224.0, 732.0 + (34 - band) / 2), (624.0, 432.0 + (34 - band) / 2))
    ll = ((248.0, 750.0), tip)
    above = box(-3000, -3000, 3000, 3000).difference(half_plane_below(*lu))
    below = half_plane_below(*ll)
    blade = Polygon([tip, (560.0, line_y(*ll, 560.0)), (632.0, 504.0)])

    wh = []
    if whiskers:
        for a, b in [((192, 324), (244, 340)), ((172, 386), (238, 378))]:
            wh.append(LineString([a, b]).buffer(10.5, quad_segs=Q))
            wh.append(LineString([(2 * AXIS - a[0], a[1]), (2 * AXIS - b[0], b[1])]).buffer(10.5, quad_segs=Q))
    wh = unary_union(wh) if wh else Polygon()

    # 圆环在猫的外轮廓（含两耳之间）附近断开，留出间隙
    # 两耳上方不画圆环
    head_gap = box(264 - gap - 6, -2000, 2 * AXIS - 264 + gap + 6, 240)
    upper = unary_union(
        [cat, ring.difference(cat.convex_hull.buffer(gap, quad_segs=Q)).difference(head_gap), wh]
    ).intersection(above)
    # 斜切以下：猫身与圆环连成一块，并收在圆内
    # 圆心左侧保留猫身的直角底边，右侧收在圆内
    keep = unary_union([disc, box(-2000, -2000, C[0], 2000)])
    lower = unary_union([cat, ring.difference(blade.buffer(gap, quad_segs=Q))]).intersection(below).intersection(keep)
    mark = unary_union([upper, lower, blade]).difference(eyes)
    mark = mark.intersection(box(-2000, -2000, 2000, BOTTOM))
    return mark.simplify(0.15)


def path_data(geom):
    polys = [geom] if geom.geom_type == "Polygon" else list(geom.geoms)
    out = []
    for p in sorted(polys, key=lambda g: -g.area):
        for ring in [p.exterior, *p.interiors]:
            cs = list(ring.coords)[:-1]
            out.append("M" + " L".join(f"{x:.1f},{y:.1f}" for x, y in cs) + "Z")
    return " ".join(out)


def svg(d, fill):
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="880" height="880" viewBox="0 0 880 880">\n'
            f'  <path fill="{fill}" fill-rule="evenodd" d="{d}"/>\n</svg>\n')


def vector_drawable(d, geom):
    # 自适应图标画布 108dp，安全区是直径 66dp 的圆。
    # 居中用圆环的圆心（视觉重心），不用外接范围的中心：刀尖向右伸出圆环，
    # 按外接范围居中会把圆环和猫整体推到左边。竖直方向取图形上下沿的中点。
    _, miny, _, maxy = geom.bounds
    cx, cy = C[0], (miny + maxy) / 2
    # 离中心最远的是刀尖：让它落在半径 31dp 以内（安全区半径 33dp）
    r = max(Point(cx, cy).hausdorff_distance(geom), 1)
    s = 31.0 / r
    return f'''<?xml version="1.0" encoding="utf-8"?>
<!-- 由 scripts/logo/gen_logo.py 生成，不要手改 -->
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="108dp"
    android:height="108dp"
    android:viewportWidth="108"
    android:viewportHeight="108">
    <group
        android:scaleX="{s:.5f}"
        android:scaleY="{s:.5f}"
        android:translateX="{54 - cx * s:.3f}"
        android:translateY="{54 - cy * s:.3f}">
        <path
            android:fillColor="#F8F8F8"
            android:fillType="evenOdd"
            android:pathData="{d}" />
    </group>
</vector>
'''


if __name__ == "__main__":
    root = pathlib.Path(__file__).resolve().parents[2]
    full = build(ring_w=33, gap=24, whiskers=True, eye_r=42, band=34)
    mark = build(ring_w=46, gap=30, whiskers=False, eye_r=46, band=40)
    (root / "assets/images/logo.svg").write_text(svg(path_data(full), "#f8f8f8"))
    (root / "scripts/logo/logo_mark.svg").write_text(svg(path_data(mark), "#f8f8f8"))
    (root / "android/app/src/main/res/drawable/ic_launcher_foreground.xml").write_text(
        vector_drawable(path_data(mark), mark)
    )
    print("logo.svg", len(path_data(full)), "bytes of path; mark", len(path_data(mark)))
