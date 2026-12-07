import 'package:opennutritracker/features/add_meal/domain/meal_interpreter_exception.dart';
import 'package:opennutritracker/features/label_scan/domain/label_result.dart';

export 'package:opennutritracker/features/add_meal/domain/meal_interpreter_exception.dart';
export 'package:opennutritracker/features/label_scan/domain/label_result.dart';

/// The instruction sent with the photo. ONT's meal-photo prompt forbids
/// reading numbers; this one exists to read them, and only them.
const labelReaderPrompt = '''
You read nutrition labels. The image is a photo of the nutrition table on a food package.

Reply with ONE JSON object and nothing else: no prose, no code fence. Use exactly these keys:

{"basis":"per_100g"|"per_serving","serving_size_g":number|null,"energy_kcal":number|null,"fat_g":number|null,"saturated_fat_g":number|null,"carbs_g":number|null,"sugars_g":number|null,"fibre_g":number|null,"protein_g":number|null,"salt_g":number|null,"sodium_mg":number|null,"energy_from_kj":true|false}

Rules:
- Copy numbers exactly as printed. Never guess, estimate or calculate a missing value: use null. If the image is not a nutrition label, or is unreadable, set every value to null.
- basis is "per_100g" when the label has a per 100 g (or per 100 ml) column, even if a per-serving column also exists. Read that column. Use "per_serving" only when the label has no per 100 g column.
- serving_size_g is the serving size in grams (or ml) printed on the label, else null.
- energy_kcal is in kcal. If the label gives only kJ, divide the kJ by 4.184, round to a whole number, and set energy_from_kj to true. If kcal is printed, use it and set energy_from_kj to false.
- carbs_g is total carbohydrate; sugars_g is "of which sugars". saturated_fat_g is "of which saturates". fibre_g is dietary fibre.
- Give salt_g when the label gives salt. Give sodium_mg only when the label gives sodium and not salt. Never convert between them yourself.
- A trace written as "<0.5" is reported as 0.
- All values are plain numbers in g (mg for sodium_mg), with a dot as the decimal separator.
''';

/// One request to a vision model: an image and the prompt, text back.
abstract interface class LabelVisionClient {
  Future<String> read({
    required String mediaType,
    required String base64Data,
    required String prompt,
  });
}

/// Sends one compressed label photo and parses the answer.
class LabelReader {
  final LabelVisionClient _client;

  const LabelReader(this._client);

  /// Throws [MealInterpreterException] for provider or network failures and
  /// [LabelParseException] when the reply holds no usable values.
  Future<LabelResult> read({
    required String mediaType,
    required String base64Data,
  }) async {
    final reply = await _client.read(
      mediaType: mediaType,
      base64Data: base64Data,
      prompt: labelReaderPrompt,
    );
    return parseLabelReply(reply);
  }
}
