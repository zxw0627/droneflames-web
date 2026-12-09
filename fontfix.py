#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""字体瘦身：把双字体集合 zh_font.ttc 压成单字体子集 TTF。

为什么需要：
  WenQuanYi Micro Hei 的 .ttc 里塞了两个完整字体（正文 + 等宽），
  各 49531 个字形，文件 5.1 MB。游戏只需要约 1400 个字符，
  每次开面板做字形查找都要在这个大集合里翻，界面一多就卡死。

做什么：
  1) 若是 .ttc 集合，只取 face 0（正文体，丢掉等宽体）
  2) 按 zh.po 实际用到的字符 + ASCII + 常用标点做子集
  3) 去 hinting，写回同一路径（内容变成单字体 TTF）

用法：
  python3 fontfix.py zh_font.ttc
"""

import pathlib
import sys

try:
    from fontTools.ttLib import TTCollection
    from fontTools import subset as fsubset
except ImportError:
    print("[fontfix] 没装 fonttools，跳过")
    sys.exit(0)

EXTRA = (
    "·—…“”‘’《》〈〉【】、，。！？：；（）％＋－×÷≤≥≠→←↑↓○●■□★☆✓"
    "请把手机横过来旋转至横屏资源补给自动运营稳定模式已连上世界启用关闭"
    "检测到掉帧降级停经济扩张打击解除帧率恢复"
)


def pick_target(argv):
    if len(argv) > 1:
        return pathlib.Path(argv[1])
    for cand in ("translations/zh_font.ttc", "zh_font.ttc", "translations/zh_font.ttf"):
        p = pathlib.Path(cand)
        if p.exists():
            return p
    return None


def collect_chars():
    chars = set(chr(i) for i in range(0x20, 0x7F))
    chars |= set(EXTRA)
    po = pathlib.Path("translations/zh.po")
    if po.exists():
        for line in po.read_text(encoding="utf-8", errors="ignore").splitlines():
            if line.startswith('msgstr "'):
                chars.update(line[8:-1])
    return "".join(sorted(chars))


def main():
    target = pick_target(sys.argv)
    if target is None or not target.exists():
        print("[fontfix] 找不到字体文件，跳过")
        return

    before = target.stat().st_size
    text = collect_chars()

    if target.read_bytes()[:4] == b"ttcf":
        try:
            col = TTCollection(str(target))
            face0 = col.fonts[0]
            tmp = pathlib.Path("/tmp/_df_face0.ttf")
            face0.save(str(tmp))
            src = str(tmp)
            print("[fontfix] TTC 内含 %d 个字体，取 face 0" % len(col.fonts))
        except Exception as e:
            print("[fontfix] TTC 解析失败，跳过：", e)
            return
    else:
        src = str(target)

    opts = fsubset.Options()
    opts.hinting = False
    opts.desubroutinize = True
    opts.name_IDs = ["*"]
    opts.name_legacy = True
    opts.notdef_outline = True
    opts.drop_tables += ["DSIG"]

    try:
        font = fsubset.load_font(src, opts)
        sub = fsubset.Subsetter(options=opts)
        sub.populate(text=text)
        sub.subset(font)
        out = pathlib.Path("/tmp/_df_subset.ttf")
        fsubset.save_font(font, str(out), opts)
    except Exception as e:
        print("[fontfix] 子集失败，保留原字体：", e)
        return

    data = out.read_bytes()
    target.write_bytes(data)
    print(
        "[fontfix] %s: %d KB -> %d KB, 字符 %d"
        % (target.name, before // 1024, len(data) // 1024, len(text))
    )


main()
