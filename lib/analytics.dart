// analytics.dart
// Cálculos de saúde usados na interface (IMC, glicemia, adesão ao plano).
import 'models.dart';
import 'taco_db.dart';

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

// ---------------- Glicemia ----------------
/// Média dos últimos [days] dias (registros sem data contam como recentes). null se não houver.
int? glucoseAverage(List<GlucoseLog> logs, {int days = 7}) {
  final from = DateTime.now().subtract(Duration(days: days));
  final list = [for (final g in logs) if (g.at == null || g.at!.isAfter(from)) g.value];
  if (list.isEmpty) return null;
  return (list.reduce((a, b) => a + b) / list.length).round();
}

/// % das medições dos últimos [days] dias dentro de [min]..[max]. null se não houver.
int? glucoseInRangePct(List<GlucoseLog> logs, int min, int max, {int days = 7}) {
  final from = DateTime.now().subtract(Duration(days: days));
  final list = [for (final g in logs) if (g.at == null || g.at!.isAfter(from)) g.value];
  if (list.isEmpty) return null;
  return (list.where((v) => v >= min && v <= max).length / list.length * 100).round();
}

// ---------------- Adesão ao plano ----------------
String _key(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Quanto o consumido de UM dia bate com o plano: média da proximidade de kcal,
/// proteína, carboidrato e gordura (100% = igual ao plano; passar do plano também reduz).
double dayAdherence(List<FoodLog> dayLogs, Macros plan) {
  double score(double eaten, double goal) {
    if (goal <= 0) return 1;
    return (1 - (eaten - goal).abs() / goal).clamp(0.0, 1.0).toDouble();
  }
  final kcal = dayLogs.fold<double>(0, (s, f) => s + f.kcal);
  final p = dayLogs.fold<double>(0, (s, f) => s + f.protein);
  final c = dayLogs.fold<double>(0, (s, f) => s + f.carbs);
  final g = dayLogs.fold<double>(0, (s, f) => s + f.fat);
  return (score(kcal, plan.kcal) + score(p, plan.proteina) + score(c, plan.carbo) + score(g, plan.gordura)) / 4;
}

/// Adesão (%) dos últimos [days] dias. Dias antes da criação da conta não contam;
/// o dia de hoje só conta se já tiver registro; dia sem registro vale 0.
/// null se o plano está vazio ou ainda não há nenhum dia para avaliar.
int? planAdherence(List<FoodLog> logs, Macros plan, {DateTime? since, int days = 7}) {
  if (plan.kcal <= 0) return null;
  final today = DateTime.now();
  final byDay = <String, List<FoodLog>>{};
  for (final f in logs) {
    byDay.putIfAbsent(f.date, () => []).add(f);
  }
  final first = since == null ? null : DateTime(since.year, since.month, since.day);
  var sum = 0.0;
  var n = 0;
  for (var i = 0; i < days; i++) {
    final d = DateTime(today.year, today.month, today.day).subtract(Duration(days: i));
    if (first != null && d.isBefore(first)) continue;
    final list = byDay[_key(d)] ?? const <FoodLog>[];
    if (i == 0 && list.isEmpty) continue;
    sum += list.isEmpty ? 0 : dayAdherence(list, plan);
    n++;
  }
  if (n == 0) return null;
  return (sum / n * 100).round();
}
