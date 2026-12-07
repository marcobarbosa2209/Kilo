// Generates lib/core/design/kilo_tokens.dart from the hand-off's
// design/tokens.json. Run from the app folder:
//
//   fvm dart run tool/kilo/gen_tokens.dart [path/to/tokens.json]
//
// The default input is ../design/tokens.json (the Kilo hand-off folder).
import 'dart:convert';
import 'dart:io';

void main(List<String> args) {
  final input = File(args.isNotEmpty ? args.first : '../design/tokens.json');
  final json = jsonDecode(input.readAsStringSync()) as Map<String, dynamic>;
  final out = StringBuffer()
    ..writeln('// GENERATED CODE - DO NOT MODIFY BY HAND')
    ..writeln('// Source: design/tokens.json (Kilo v${json['version']}).')
    ..writeln('// Regenerate: fvm dart run tool/kilo/gen_tokens.dart')
    ..writeln('// ignore_for_file: constant_identifier_names')
    ..writeln()
    ..writeln("import 'package:flutter/painting.dart';")
    ..writeln("import 'package:flutter/material.dart' show ThemeExtension;")
    ..writeln();

  // ---- Colours -------------------------------------------------------------
  final colorTokens = (json['color']['tokens'] as List).cast<Map>();
  final primitives = <String, String>{};
  final semantic = <String, Map<String, String>>{};
  for (final t in colorTokens) {
    final name = t['name'] as String;
    final value = t['value'];
    if (value is String) {
      primitives[name] = value;
    } else {
      semantic[name] = (value as Map).cast<String, String>();
    }
  }

  String resolve(String v) {
    final ref = RegExp(r'^\{(.+)\}$').firstMatch(v);
    if (ref != null) return resolve(primitives[ref.group(1)]!);
    return v;
  }

  out.writeln('/// Colour primitives. Screens never use these directly.');
  out.writeln('abstract final class KiloPrimitives {');
  primitives.forEach((name, v) {
    out.writeln('  static const ${_camel(name)} = ${_color(v)};');
  });
  out.writeln('}');
  out.writeln();

  final fields = semantic.keys.map(_camel).toList();
  out.writeln(
    '/// Semantic colours, light and dark, exposed as a ThemeExtension.',
  );
  out.writeln('/// Read them with `context.k` (see kilo_theme.dart).');
  out.writeln('class KiloColors extends ThemeExtension<KiloColors> {');
  for (final f in fields) {
    out.writeln('  final Color $f;');
  }
  out.writeln();
  out.writeln('  const KiloColors({');
  for (final f in fields) {
    out.writeln('    required this.$f,');
  }
  out.writeln('  });');
  out.writeln();
  for (final theme in ['light', 'dark']) {
    out.writeln('  static const $theme = KiloColors(');
    semantic.forEach((name, values) {
      out.writeln('    ${_camel(name)}: ${_color(resolve(values[theme]!))},');
    });
    out.writeln('  );');
    out.writeln();
  }
  out.writeln('  @override');
  out.writeln('  KiloColors copyWith() => this;');
  out.writeln();
  out.writeln('  @override');
  out.writeln('  KiloColors lerp(covariant KiloColors? other, double t) {');
  out.writeln('    if (other == null) return this;');
  out.writeln('    return KiloColors(');
  for (final f in fields) {
    out.writeln('      $f: Color.lerp($f, other.$f, t)!,');
  }
  out.writeln('    );');
  out.writeln('  }');
  out.writeln('}');
  out.writeln();

  // ---- Spacing, radius, sizes -----------------------------------------------
  void scale(String cls, String key, String doc) {
    out.writeln('/// $doc');
    out.writeln('abstract final class $cls {');
    for (final t in (json[key]['tokens'] as List).cast<Map>()) {
      final name = (t['name'] as String).replaceFirst(
        RegExp(r'^(space|radius)-'),
        '',
      );
      final id = RegExp(r'^\d').hasMatch(name) ? 's$name' : _camel(name);
      out.writeln('  static const double $id = ${_px(t['value'] as String)};');
    }
    out.writeln('}');
    out.writeln();
  }

  scale('KSpace', 'spacing', 'Spacing on a 4 px base.');
  scale('KRadius', 'radius', 'Corner radii by role.');
  scale('KSize', 'size', 'Fixed sizes: tap target, controls, tab bar.');

  // ---- Shadows -------------------------------------------------------------
  out.writeln('/// The two shadows: under a sheet, and under the add button.');
  out.writeln('abstract final class KShadows {');
  for (final t in (json['shadow']['tokens'] as List).cast<Map>()) {
    final values = (t['value'] as Map).cast<String, String>();
    for (final theme in ['light', 'dark']) {
      out.writeln(
        '  static const ${_camel(t['name'] as String)}'
        '${theme == 'light' ? 'Light' : 'Dark'} = <BoxShadow>[',
      );
      for (final s in _splitShadows(values[theme]!)) {
        out.writeln('    ${_shadow(s)},');
      }
      out.writeln('  ];');
    }
  }
  out.writeln('}');
  out.writeln();

  // ---- Type ----------------------------------------------------------------
  final families = {'sans': 'Archivo', 'num': 'Archivo Narrow'};
  out.writeln(
    '/// Type styles. Numerals use Archivo Narrow with tabular figures.',
  );
  out.writeln('abstract final class KType {');
  out.writeln("  static const sans = 'Archivo';");
  out.writeln("  static const num = 'Archivo Narrow';");
  out.writeln(
    "  static const tabular = <FontFeature>[FontFeature.tabularFigures()];",
  );
  for (final g in (json['type']['groups'] as List).cast<Map>()) {
    final fam = g['family'] as String;
    for (final s in (g['styles'] as List).cast<Map>()) {
      final size = _px(s['fontSize'] as String);
      final lh = _px(s['lineHeight'] as String);
      final w = s['fontWeight'] as int;
      final ls = s['letterSpacing'] as String?;
      out.writeln('  static const ${_camel(s['name'] as String)} = TextStyle(');
      out.writeln("    fontFamily: '${families[fam]}',");
      out.writeln('    fontSize: $size,');
      out.writeln('    height: ${_fmt(lh / size)},');
      out.writeln('    fontWeight: ${_weight(w)},');
      out.writeln("    fontVariations: [FontVariation('wght', $w)],");
      if (ls != null) {
        out.writeln('    letterSpacing: ${_fmt(_em(ls) * size)},');
      }
      if (fam == 'num') out.writeln('    fontFeatures: tabular,');
      out.writeln('  );');
    }
  }
  out.writeln('}');

  final target = File('lib/core/design/kilo_tokens.dart');
  target.createSync(recursive: true);
  target.writeAsStringSync(out.toString());
  stdout.writeln('Wrote ${target.path}');
}

String _camel(String s) {
  final parts = s.split('-');
  return parts.first +
      parts.skip(1).map((p) => p[0].toUpperCase() + p.substring(1)).join();
}

double _px(String v) => double.parse(v.replaceAll('px', ''));

double _em(String v) => double.parse(v.replaceAll('em', ''));

String _fmt(double v) {
  final s = v.toStringAsFixed(4);
  return s.contains('.')
      ? s.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '.0')
      : s;
}

String _weight(int w) {
  final rounded = ((w / 100).round() * 100).clamp(100, 900);
  return 'FontWeight.w$rounded';
}

String _color(String v) {
  v = v.trim();
  if (v.startsWith('#')) {
    var hex = v.substring(1);
    if (hex.length == 3) hex = hex.split('').map((c) => '$c$c').join();
    return 'Color(0xFF${hex.toUpperCase()})';
  }
  final m = RegExp(r'rgba?\(([^)]+)\)').firstMatch(v)!;
  final p = m.group(1)!.split(',').map((e) => e.trim()).toList();
  final a = p.length > 3 ? double.parse(p[3]) : 1.0;
  return 'Color.fromRGBO(${p[0]}, ${p[1]}, ${p[2]}, ${_fmt(a)})';
}

List<String> _splitShadows(String v) {
  final parts = <String>[];
  var depth = 0;
  var start = 0;
  for (var i = 0; i < v.length; i++) {
    if (v[i] == '(') depth++;
    if (v[i] == ')') depth--;
    if (v[i] == ',' && depth == 0) {
      parts.add(v.substring(start, i).trim());
      start = i + 1;
    }
  }
  parts.add(v.substring(start).trim());
  return parts;
}

String _shadow(String s) {
  final color = RegExp(
    r'rgba?\([^)]+\)|#[0-9a-fA-F]+',
  ).firstMatch(s)!.group(0)!;
  final nums = s
      .replaceAll(color, '')
      .trim()
      .split(RegExp(r'\s+'))
      .map(_px)
      .toList();
  final blur = nums.length > 2 ? nums[2] : 0.0;
  final spread = nums.length > 3 ? nums[3] : 0.0;
  return 'BoxShadow(color: ${_color(color)}, '
      'offset: Offset(${nums[0]}, ${nums[1]}), '
      'blurRadius: $blur, spreadRadius: $spread)';
}
