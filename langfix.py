# 让「没选过语言」的情况一律落到中文。
# 原来 GameConfig.lang 为空时 norm("") 会回落成 SRC="ru"，于是老存档/新存档都显示俄文。
# 这里只改 boot() 的取值，不动用户主动选择的结果。
import pathlib

p = pathlib.Path('core/loc.gd')
s = p.read_text(encoding='utf-8')

old = 'var want: String = GameConfig.lang'
new = 'var want: String = GameConfig.lang if GameConfig.lang != "" else "zh"'

if new in s:
    print('loc.gd: 已有空值兜底')
elif old in s:
    s = s.replace(old, new, 1)
    p.write_text(s, encoding='utf-8')
    print('loc.gd: 空语言 -> zh')
else:
    print('loc.gd: 没找到目标行，跳过')

# 双保险：如果 LANGS 里还没有 zh，这里再补一次
if '"es", "zh"' not in s:
    s = p.read_text(encoding='utf-8')
    s = s.replace('["ru", "uk", "en", "es"]', '["ru", "uk", "en", "es", "zh"]')
    p.write_text(s, encoding='utf-8')
    print('LANGS: +zh')

print('langfix 完成')
