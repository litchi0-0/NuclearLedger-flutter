#!/usr/bin/env python3
"""从 Fusion Pixel 12px proportional TTF 子集化简中像素字体。

用法：python3 tools/build_pixel_font.py <源TTF> <输出TTF>
源：https://github.com/TakWolf/fusion-pixel-font （OFL 1.1）
子集 = GB2312 符号区（1-9 区）+ 全部汉字（16-87 区）+ lib/ 源码出现的字符
+ 常用符号，保证 App 文案、默认分类（含「餐」）与用户常用分类名不缺字。
"""
import shutil
import subprocess
import sys
from pathlib import Path

SYMBOLS = (
    '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ'
    'abcdefghijklmnopqrstuvwxyz'
    '，。！？：；（）【】·—…％￥℃×÷'
    '+-*/<>=@#&"\'\\|~^_$`{}[]'
    '.,?!;:()<>% '
)


def gb2312_chars() -> set[str]:
    chars: set[str] = set()
    # 0xA1-0xA9 为 1-9 区符号（《》『』～、￥ 等用户备注常用符号在此区），
    # 0xB0-0xD7 为 16-55 区一级常用字，0xD8-0xF7 为 56-87 区二级次常用字
    # （店铺名/人名常见），共 6763 字全部纳入。
    for b1 in range(0xA1, 0xF8):
        for b2 in range(0xA1, 0xFF):
            try:
                chars.add(bytes([b1, b2]).decode('gb2312'))
            except UnicodeDecodeError:
                pass
    return chars


def app_chars() -> set[str]:
    if not Path('lib').is_dir():
        print('错误：当前目录没有 lib/，请在项目根目录运行', file=sys.stderr)
        sys.exit(1)
    chars: set[str] = set()
    for dart in Path('lib').rglob('*.dart'):
        chars.update(dart.read_text(encoding='utf-8'))
    return chars


def subset_cmd() -> list[str]:
    if shutil.which('pyftsubset'):
        return ['pyftsubset']
    return [sys.executable, '-m', 'fontTools.subset']


def main() -> None:
    if len(sys.argv) != 3:
        print('用法：python3 tools/build_pixel_font.py <源TTF> <输出TTF>', file=sys.stderr)
        sys.exit(1)
    source, output = sys.argv[1], sys.argv[2]
    charset = ''.join(gb2312_chars() | app_chars() | set(SYMBOLS))
    list_file = Path('/tmp/pixel-font-charset.txt')
    list_file.write_text(charset, encoding='utf-8')
    subprocess.run(
        subset_cmd()
        + [
            source,
            f'--text-file={list_file}',
            f'--output-file={output}',
            '--name-IDs=*',
            '--drop-tables+=DSIG',
        ],
        check=True,
    )
    print(f'子集完成：{output}')


if __name__ == '__main__':
    main()
