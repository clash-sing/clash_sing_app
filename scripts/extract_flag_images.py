#!/usr/bin/env python3
"""从随包的 emoji 字体里取出国旗图，供 Windows 和 macOS 端的节点国旗使用。

用法（在仓库根目录运行）：

    python3 scripts/extract_flag_images.py

读 assets/fonts/NotoColorEmoji.ttf，写出：

- assets/flags/<两个小写字母>.png：每面旗一张，是字体 CBDT 表里那一档位图的 PNG 数据原样拷出，不重新编码；
- lib/src/ui/widgets/flag_image_codes.dart：有图的地区代码表（kFlagImageCodes）。

assets/flags/ 下原有的 PNG 先全部删掉再写，许可证文件不动。

依赖：
- Python 3.9 及以上（只用标准库）；
- HarfBuzz 的命令行工具 hb-shape（macOS：brew install harfbuzz；Debian / Ubuntu：apt install libharfbuzz-bin）。
  用它把「两个区域指示符」排成字形，找出每面旗在字体里的字形号。

为什么要这些图：Windows 上 emoji 字体走 DirectWrite 路径绘制，字体里的位图只有 109 px 一档，
缩到界面字号时按最近邻取样，国旗边缘出锯齿。换成图片后解码带 mipmap，按 FilterQuality.medium 缩小。
"""

import os
import struct
import subprocess
import sys

FONT = 'assets/fonts/NotoColorEmoji.ttf'
OUT_DIR = 'assets/flags'
CODES_FILE = 'lib/src/ui/widgets/flag_image_codes.dart'

# 界面上不画的旗（见 lib/src/utils/node_name.dart 的 _hiddenFlags）：不放图
SKIP = {'tw'}

REGIONAL_A = 0x1F1E6


def read_tables(data):
    count = struct.unpack('>H', data[4:6])[0]
    tables = {}
    for i in range(count):
        tag, _, offset, length = struct.unpack('>4sIII', data[12 + 16 * i:28 + 16 * i])
        tables[tag.decode('ascii')] = (offset, length)
    return tables


def read_strike(data, tables):
    """CBLC 里的第一档位图：返回 (ppem, {字形号: (图片格式, CBDT 内偏移, 长度)})。"""
    cblc = data[tables['CBLC'][0]:]
    if struct.unpack('>I', cblc[4:8])[0] < 1:
        sys.exit('字体里没有位图')
    record = cblc[8:56]
    array_offset, _, subtable_count, _ = struct.unpack('>IIII', record[:16])
    ppem = record[44]
    glyphs = {}
    for k in range(subtable_count):
        first, last, additional = struct.unpack('>HHI', cblc[array_offset + 8 * k:array_offset + 8 * k + 8])
        head = array_offset + additional
        index_format, image_format, image_offset = struct.unpack('>HHI', cblc[head:head + 8])
        n = last - first + 1
        if index_format == 1:
            offsets = struct.unpack('>%dI' % (n + 1), cblc[head + 8:head + 8 + 4 * (n + 1)])
        elif index_format == 3:
            offsets = struct.unpack('>%dH' % (n + 1), cblc[head + 8:head + 8 + 2 * (n + 1)])
        else:
            sys.exit('不认识的 CBLC 索引格式 %d' % index_format)
        for g in range(n):
            if offsets[g + 1] > offsets[g]:
                glyphs[first + g] = (image_format, image_offset + offsets[g], offsets[g + 1] - offsets[g])
    return ppem, glyphs


def png_of(cbdt, entry):
    image_format, offset, length = entry
    if image_format != 17:  # 17：小字形度量 + PNG
        sys.exit('不认识的 CBDT 图片格式 %d' % image_format)
    record = cbdt[offset:offset + length]
    size = struct.unpack('>I', record[5:9])[0]
    return record[9:9 + size]


def flag_glyphs(font):
    """每个两字母代码对应的字形号；字体把这一对区域指示符排成这面旗自己的字形，才算有这面旗。

    字体不认识的一对（例如 ZZ，ISO 3166 留给自定义用途的代码）也排成一个字形：一面通用的「未知旗」。
    这个字形不算。
    """
    codes = [chr(0x61 + i) + chr(0x61 + j) for i in range(26) for j in range(26)]
    text = '\n'.join(chr(REGIONAL_A + ord(c[0]) - 0x61) + chr(REGIONAL_A + ord(c[1]) - 0x61) for c in codes)
    result = subprocess.run(
        ['hb-shape', '--no-glyph-names', '--no-positions', '--no-clusters', font, '--text-file=/dev/stdin'],
        input=text, capture_output=True, text=True, check=True,
    )
    lines = result.stdout.splitlines()
    if len(lines) != len(codes):
        sys.exit('hb-shape 输出 %d 行，应为 %d 行' % (len(lines), len(codes)))
    found = {}
    for code, line in zip(codes, lines):
        glyphs = line.strip().strip('[]').split('|')
        if len(glyphs) == 1:
            found[code] = int(glyphs[0])
    unknown = found.get('zz')
    return {code: glyph for code, glyph in found.items() if glyph != unknown}


def write_codes(codes):
    rows = []
    for i in range(0, len(codes), 16):
        rows.append('  ' + ' '.join("'%s'," % c for c in codes[i:i + 16]))
    body = '\n'.join(rows)
    with open(CODES_FILE, 'w', encoding='utf-8', newline='\n') as f:
        f.write(
            '// 由 scripts/extract_flag_images.py 生成，不要手改。\n'
            '\n'
            '/// assets/flags/ 下有图的国旗：两个区域指示符对应的小写字母。\n'
            'const kFlagImageCodes = <String>{\n'
            + body + '\n'
            '};\n'
        )


def main():
    with open(FONT, 'rb') as f:
        data = f.read()
    tables = read_tables(data)
    cbdt = data[tables['CBDT'][0]:]
    ppem, bitmaps = read_strike(data, tables)

    os.makedirs(OUT_DIR, exist_ok=True)
    for name in os.listdir(OUT_DIR):
        if name.endswith('.png'):
            os.remove(os.path.join(OUT_DIR, name))

    written = []
    total = 0
    for code, glyph in sorted(flag_glyphs(FONT).items()):
        if code in SKIP or glyph not in bitmaps:
            continue
        png = png_of(cbdt, bitmaps[glyph])
        with open(os.path.join(OUT_DIR, code + '.png'), 'wb') as f:
            f.write(png)
        written.append(code)
        total += len(png)

    write_codes(written)
    print('位图 %d ppem；写出 %d 面旗，共 %d 字节' % (ppem, len(written), total))


if __name__ == '__main__':
    main()
