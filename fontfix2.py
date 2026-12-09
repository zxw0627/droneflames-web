#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""字体瘦身（安全版）：双字体集合 -> 单字体集合，汉字一个不裁。

问题背景
--------
zh_font.ttc 是 TrueType Collection，里面塞了两个完整字体
（WenQuanYi Micro Hei 正文 + 等宽），各 49531 字形、合计 5.1 MB。
Godot 排版时要在双字体集合里反复查字形，建造面板一开就是几百次，
主线程被拖死。

这一版只做两件事，保证不缺字、也不会格式不匹配：
  1) 只保留 face 0，重新打包成"单面 TTC"(.ttc 头 ttcf)
  2) 去 hinting（屏幕字体用不到）
汉字范围：cmap 里所有 CJK 汉字 + CJK 标点 + 全角 + 通用标点 + ASCII，
不做词表裁剪，所以不可能出现方块或乱码。

用法: python3 fontfix2.py zh_font.ttc
"""

import pathlib
import sys
import tempfile

for _st in (sys.stdout, sys.stderr):
    try:
        _st.reconfigure(encoding="utf-8", errors="replace")
    except Exception:
        pass

try:
    from fontTools.ttLib import TTCollection
    from fontTools import subset as fsubset
except ImportError:
    print("[fontfix] 没装 fonttools，跳过")
    sys.exit(0)


def pick_target(argv):
    if len(argv) > 1:
        return pathlib.Path(argv[1])
    for cand in ("zh_font.ttc", "translations/zh_font.ttc"):
        p = pathlib.Path(cand)
        if p.exists():
            return p
    return None


def wanted_codepoints(cmap):
    keep = set(chr(i) for i in range(0x20, 0x7F))
    for cp in cmap:
        if 0x3400 <= cp <= 0x4DBF:
            keep.add(chr(cp))
        elif 0x4E00 <= cp <= 0x9FFF:
            keep.add(chr(cp))
        elif 0xF900 <= cp <= 0xFAFF:
            keep.add(chr(cp))
        elif 0x3000 <= cp <= 0x303F:
            keep.add(chr(cp))
        elif 0xFF00 <= cp <= 0xFFEF:
            keep.add(chr(cp))
        elif 0x2000 <= cp <= 0x206F:
            keep.add(chr(cp))
    return "".join(sorted(keep))


def main():
    target = pick_target(sys.argv)
    if target is None or not target.exists():
        print("[fontfix] 找不到字体文件，跳过")
        return

    before = target.stat().st_size
    workdir = pathlib.Path(tempfile.mkdtemp(prefix="df_font_"))

    try:
        col = TTCollection(str(target))
        face = col.fonts[0]
        print("[fontfix] TTC 内含 %d 个字体，取 face 0" % len(col.fonts))
    except Exception as e:
        print("[fontfix] 不是可解析的集合字体，保留原文件：", e)
        return

    tmp = workdir / "face0.ttf"
    face.save(str(tmp))

    text = wanted_codepoints(face.getBestCmap())
    cjk = sum(1 for ch in text if "\u4e00" <= ch <= "\u9fff")
    print("[fontfix] 保留码位 %d，其中汉字 %d" % (len(text), cjk))

    opts = fsubset.Options()
    opts.hinting = False
    opts.desubroutinize = True
    opts.name_IDs = ["*"]
    opts.name_legacy = True
    opts.notdef_outline = True
    opts.drop_tables += ["DSIG"]

    try:
        font = fsubset.load_font(str(tmp), opts)
        sub = fsubset.Subsetter(options=opts)
        sub.populate(text=text)
        sub.subset(font)
        glyphs = len(font.getGlyphOrder())
    except Exception as e:
        print("[fontfix] 子集失败，保留原字体：", e)
        return

    try:
        pack = TTCollection()
        pack.fonts = [font]
        out = workdir / "subset.ttc"
        pack.save(str(out))
    except Exception as e:
        print("[fontfix] 打包单面 TTC 失败，保留原字体：", e)
        return

    data = out.read_bytes()
    if data[:4] != b"ttcf":
        print("[fontfix] 输出不是 TTC，保留原字体")
        return

    target.write_bytes(data)
    print(
        "[fontfix] %s: %d KB -> %d KB, 字形 %d, 容器 ttcf"
        % (target.name, before // 1024, len(data) // 1024, glyphs)
    )


main()
