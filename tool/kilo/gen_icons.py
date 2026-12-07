# Regenerates lib/core/design/k_icons.dart from a phosphor_flutter 2.1.0 checkout:
#   python3 tool/kilo/gen_icons.py ~/.pub-cache/hosted/pub.dev/phosphor_flutter-2.1.0
import re, sys
src = sys.argv[1] + '/lib/src/'
out = ['// GENERATED CODE - DO NOT MODIFY BY HAND',
       '// Phosphor Icons 2.1 (MIT), codepoints from phosphor_flutter 2.1.0, whose',
       '// Dart code no longer compiles (IconData became final). The fonts are vendored',
       '// in assets/fonts/kilo/phosphor. Regenerate with tool/kilo/gen_icons.py.',
       '// ignore_for_file: constant_identifier_names', '',
       "import 'package:flutter/widgets.dart';", '']
for cls, f, fam, doc in [
    ('KIcons', 'phosphor_icons_regular.dart', 'Phosphor', 'Phosphor regular weight: the default for every icon.'),
    ('KIconsFill', 'phosphor_icons_fill.dart', 'PhosphorFill', 'Phosphor fill weight: only the current tab and a starred item.')]:
    items = re.findall(r"static const (\w+) = PhosphorFlatIconData\((0x[0-9a-f]+), '\w+'\);", open(src + f).read())
    out += [f'/// {doc}', f'abstract final class {cls} {{']
    out += [f"  static const {n} = IconData({c}, fontFamily: '{fam}');" for n, c in items]
    out += ['}', '']
open('lib/core/design/k_icons.dart', 'w').write('\n'.join(out))
