import 'dart:convert';

import 'package:opennutritracker/features/log_food/domain/salt_sodium.dart';

/// What a nutrition label said, after the model's reply has been parsed,
/// validated and normalised.
///
/// Values are **per 100 g** whenever that is known: a per-serving label with a
/// serving size is converted. A per-serving label with no serving size stays
/// per serving ([perServing] true, [servingG] null) so nothing is invented.
/// A value the label did not state, or that failed validation, is null.
class LabelResult {
  /// True when the values are per serving (only possible without a usable
  /// serving size, or when the model said so and there was nothing to scale).
  final bool perServing;

  /// The serving size on the label, in g. Kept even after the values have been
  /// converted to per 100 g, because the form offers it as the default portion.
  final double? servingG;

  final double? kcal;
  final double? fatG;
  final double? saturatedFatG;
  final double? carbsG;
  final double? sugarsG;
  final double? fibreG;
  final double? proteinG;

  /// Salt in g on the same basis as the rest.
  final double? saltG;

  /// True when the energy was read in kJ and converted (kJ / 4.184).
  final bool energyFromKj;

  /// True when per-serving values were scaled to per 100 g.
  final bool scaledFromServing;

  /// Fields that were present but rejected (out of range, not a number).
  final List<String> dropped;

  const LabelResult({
    this.perServing = false,
    this.servingG,
    this.kcal,
    this.fatG,
    this.saturatedFatG,
    this.carbsG,
    this.sugarsG,
    this.fibreG,
    this.proteinG,
    this.saltG,
    this.energyFromKj = false,
    this.scaledFromServing = false,
    this.dropped = const [],
  });

  /// Sodium in mg per 100 g, the way ONT stores it. Null when salt is unknown
  /// or the values are still per serving.
  double? get sodiumMgPer100 =>
      (saltG == null || perServing) ? null : saltToSodiumMgPer100(saltG!);

  /// Number of nutrient values read, not counting the serving size.
  int get valueCount => [
    kcal,
    fatG,
    saturatedFatG,
    carbsG,
    sugarsG,
    fibreG,
    proteinG,
    saltG,
  ].nonNulls.length;
}

class LabelParseException implements Exception {
  final String reason;

  const LabelParseException(this.reason);

  @override
  String toString() => 'LabelParseException($reason)';
}

const _kjPerKcal = 4.184;

/// Parses a model reply into a [LabelResult].
///
/// Tolerant of what models actually send: a bare object, an object inside a
/// ```json fence, an object surrounded by prose, numbers written as strings
/// (`"12,5 g"`, `"<0.5"`). Strict about what it accepts as a value: anything
/// out of range for a nutrition label is dropped rather than trusted.
///
/// Throws [LabelParseException] when no JSON object can be found or when no
/// nutrient survives.
LabelResult parseLabelReply(String reply) {
  final map = _extractObject(reply);
  if (map == null) {
    throw const LabelParseException('no JSON object in the reply');
  }

  final dropped = <String>[];
  double? read(String key) {
    final raw = map[key];
    if (raw == null) return null;
    final v = _number(raw);
    if (v == null || v < 0 || !v.isFinite) {
      dropped.add(key);
      return null;
    }
    return v;
  }

  final basisRaw = '${map['basis'] ?? ''}'.toLowerCase();
  final declaredPerServing =
      basisRaw.contains('serving') || basisRaw.contains('portion');

  var servingG = read('serving_size_g');
  if (servingG != null && (servingG < 1 || servingG > 2000)) {
    dropped.add('serving_size_g');
    servingG = null;
  }

  var kcal = read('energy_kcal');
  var fromKj = false;
  if (kcal == null) {
    final kj = read('energy_kj');
    if (kj != null) {
      kcal = kj / _kjPerKcal;
      fromKj = true;
    }
  }
  if (kcal != null && map['energy_from_kj'] == true) fromKj = true;

  final fat = read('fat_g');
  final sat = read('saturated_fat_g');
  final carbs = read('carbs_g');
  final sugars = read('sugars_g');
  final fibre = read('fibre_g');
  final protein = read('protein_g');

  var salt = read('salt_g');
  if (salt == null) {
    final sodiumMg = read('sodium_mg');
    if (sodiumMg != null) salt = sodiumMgPer100ToSalt(sodiumMg);
  }

  final scaling = declaredPerServing && servingG != null;
  final factor = scaling ? 100 / servingG : 1.0;

  // Plausibility, applied to the value as it will be stored. Per 100 g nothing
  // can exceed 100 g and fat tops out near 900 kcal. A per-serving label with
  // no serving size cannot be scaled, so it gets the loose whole-pack bounds.
  final perServingUnscaled = declaredPerServing && !scaling;
  final gramCeiling = perServingUnscaled ? 1000.0 : 100.0;
  final kcalCeiling = perServingUnscaled ? 5000.0 : 950.0;

  double? scaled(String key, double? v, double ceiling) {
    if (v == null) return null;
    final out = v * factor;
    if (out > ceiling + 0.0001) {
      dropped.add(key);
      return null;
    }
    return out;
  }

  final result = LabelResult(
    perServing: perServingUnscaled,
    servingG: servingG,
    kcal: scaled('energy_kcal', kcal, kcalCeiling),
    fatG: scaled('fat_g', fat, gramCeiling),
    saturatedFatG: scaled('saturated_fat_g', sat, gramCeiling),
    carbsG: scaled('carbs_g', carbs, gramCeiling),
    sugarsG: scaled('sugars_g', sugars, gramCeiling),
    fibreG: scaled('fibre_g', fibre, gramCeiling),
    proteinG: scaled('protein_g', protein, gramCeiling),
    saltG: scaled('salt_g', salt, gramCeiling),
    energyFromKj: fromKj,
    scaledFromServing: scaling,
    dropped: List.unmodifiable(dropped),
  );

  if (result.valueCount == 0) {
    throw const LabelParseException('no nutrition values in the reply');
  }
  return result;
}

/// The first JSON object in [text], whether bare, fenced or inside prose.
Map<String, dynamic>? _extractObject(String text) {
  final trimmed = text.trim();
  if (trimmed.isEmpty) return null;

  Map<String, dynamic>? tryDecode(String s) {
    try {
      final decoded = jsonDecode(s);
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (_) {
      return null;
    }
  }

  final direct = tryDecode(trimmed);
  if (direct != null) return direct;

  final fence = RegExp(
    r'```(?:json|JSON)?\s*([\s\S]*?)```',
  ).firstMatch(trimmed);
  if (fence != null) {
    final fenced = tryDecode(fence.group(1)!.trim());
    if (fenced != null) return fenced;
  }

  // Scan for balanced braces, honouring strings, so prose before or after the
  // object (and braces inside a note) cannot break the match.
  for (var start = trimmed.indexOf('{'); start >= 0;) {
    final end = _matchingBrace(trimmed, start);
    if (end != null) {
      final found = tryDecode(trimmed.substring(start, end + 1));
      if (found != null) return found;
    }
    start = trimmed.indexOf('{', start + 1);
  }
  return null;
}

int? _matchingBrace(String s, int start) {
  var depth = 0;
  var inString = false;
  var escaped = false;
  for (var i = start; i < s.length; i++) {
    final c = s[i];
    if (inString) {
      if (escaped) {
        escaped = false;
      } else if (c == r'\') {
        escaped = true;
      } else if (c == '"') {
        inString = false;
      }
      continue;
    }
    if (c == '"') {
      inString = true;
    } else if (c == '{') {
      depth++;
    } else if (c == '}') {
      depth--;
      if (depth == 0) return i;
    }
  }
  return null;
}

double? _number(Object raw) {
  if (raw is num) return raw.toDouble();
  if (raw is! String) return null;
  final s = raw.trim();
  if (s.isEmpty) return null;
  // "<0.5 g" is how labels write a trace; it is stored as zero.
  if (s.startsWith('<')) return 0;
  final m = RegExp(r'^-?\d+(?:[.,]\d+)?').firstMatch(s);
  if (m == null) return null;
  return double.tryParse(m.group(0)!.replaceAll(',', '.'));
}
