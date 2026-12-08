// analytics.dart
// Cálculos de saúde usados na interface (IMC etc.).

/// "1,70 m", "1.70", "170", "170 cm" -> 1.70 (metros). null se não entender.
double? parseHeightM(String s) {
  final m = RegExp(r'\d+(?:[.,]\d+)?').firstMatch(s);
  if (m == null) return null;
  final v = double.tryParse(m.group(0)!.replaceAll(',', '.'));
  if (v == null || v <= 0) return null;
  final h = v > 3 ? v / 100 : v; // 170 -> 1,70
  return (h >= 0.5 && h <= 2.6) ? h : null;
}

/// "82 kg", "82,5" -> 82.5. null se não entender.
double? parseKg(String s) {
  final m = RegExp(r'\d+(?:[.,]\d+)?').firstMatch(s);
  if (m == null) return null;
  final v = double.tryParse(m.group(0)!.replaceAll(',', '.'));
  return (v != null && v >= 20 && v <= 400) ? v : null;
}

/// IMC = peso / altura². null se faltar algum dado.
double? bmi(String height, String weight) {
  final h = parseHeightM(height), w = parseKg(weight);
  if (h == null || w == null) return null;
  return w / (h * h);
}

/// Classificação da OMS para adultos.
String bmiLabel(double v) {
  if (v < 18.5) return 'Abaixo do peso';
  if (v < 25) return 'Peso normal';
  if (v < 30) return 'Sobrepeso';
  if (v < 35) return 'Obesidade grau I';
  if (v < 40) return 'Obesidade grau II';
  return 'Obesidade grau III';
}

/// "27,7 · Sobrepeso" ou "—" quando não dá para calcular.
String bmiText(String height, String weight) {
  final v = bmi(height, weight);
  if (v == null) return '—';
  return '${v.toStringAsFixed(1).replaceAll('.', ',')} · ${bmiLabel(v)}';
}
