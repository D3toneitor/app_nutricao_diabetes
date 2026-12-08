// nutrition.dart
// Liga o plano alimentar do app ao banco da TACO (taco_db.dart).
import 'taco_db.dart';

/// Item do plano: um alimento da TACO (pelo id) + a quantidade em gramas.
class PlanItem {
  const PlanItem(this.tacoId, this.grams);
  final int tacoId;
  final double grams;
}

/// PLANO DE EXEMPLO, já com alimentos da TACO. A chave é o nome da refeição
/// (o mesmo `key` usado em data.dart).
/// A TACO não tem granola nem sopa pronta, então foram usados equivalentes.
/// Quando a nutricionista montar o plano de verdade, é aqui (ou no Supabase)
/// que ficam os ids e as gramas.
const planByMeal = <String, List<PlanItem>>{
  'Café da manhã': [
    PlanItem(448, 170), // Iogurte, natural
    PlanItem(182, 80), //  Banana, prata, crua (~1 unidade)
    PlanItem(7, 30), //    Aveia, flocos, crua (no lugar da granola)
  ],
  'Almoço': [
    PlanItem(410, 120), // Frango, peito, sem pele, grelhado
    PlanItem(1, 100), //   Arroz, integral, cozido
    PlanItem(100, 75), //  Brócolis, cozido
    PlanItem(109, 75), //  Cenoura, cozida
  ],
  'Lanche': [
    PlanItem(222, 130), // Maçã, Fuji, com casca, crua (~1 unidade)
    PlanItem(589, 20), //  Castanha-do-Brasil, crua
  ],
  'Jantar': [
    PlanItem(64, 100), //  Abóbora, cabotian, cozida (sopa)
    PlanItem(70, 100), //  Abobrinha, italiana, cozida (sopa)
    PlanItem(109, 100), // Cenoura, cozida (sopa)
    PlanItem(328, 80), //  Carne, bovina, acém, sem gordura, cozido
    PlanItem(52, 50), //   Pão, trigo, forma, integral
  ],
};

/// Acesso único ao banco. Chame `await Nutrition.instance.init()` no main().
class Nutrition {
  Nutrition._();
  static final Nutrition instance = Nutrition._();

  final TacoDb taco = TacoDb();
  final Map<int, Alimento> _cache = {};

  /// Dieta que as telas leem. Começa com o plano de exemplo (modo local).
  /// Com o Supabase, é trocada pela dieta que a nutricionista montou (setPlan).
  Map<String, List<PlanItem>> _plan = planByMeal;

  Future<void>? _initFuture;

  /// Carrega na memória os alimentos do plano (assim as telas leem sem await).
  /// Pode ser chamado várias vezes: só carrega uma vez.
  Future<void> init() => _initFuture ??= _load();

  Future<void> _load() async {
    for (final items in planByMeal.values) {
      for (final i in items) {
        if (_cache.containsKey(i.tacoId)) continue;
        final a = await taco.porId(i.tacoId);
        if (a != null) _cache[a.id] = a;
      }
    }
  }

  /// true enquanto estiver usando o plano de exemplo (sem Supabase).
  bool get usingExample => identical(_plan, planByMeal);

  /// Cópia da dieta atual (para a nutricionista editar).
  Map<String, List<PlanItem>> get currentPlan => {
    for (final e in _plan.entries) e.key: List<PlanItem>.of(e.value),
  };

  /// Alimento já carregado na memória (ou null).
  Alimento? cached(int id) => _cache[id];

  /// Troca a dieta que as telas mostram. Devolve true se algo mudou.
  Future<bool> setPlan(Map<String, List<PlanItem>> plan) async {
    for (final items in plan.values) {
      for (final i in items) {
        if (_cache.containsKey(i.tacoId)) continue;
        final a = await taco.porId(i.tacoId);
        if (a != null) _cache[a.id] = a;
      }
    }
    final changed = usingExample || _signature(plan) != _signature(_plan);
    _plan = plan;
    return changed;
  }

  static String _signature(Map<String, List<PlanItem>> p) {
    final b = StringBuffer();
    for (final k in planByMeal.keys) {
      b.write('$k:');
      for (final i in p[k] ?? const <PlanItem>[]) {
        b.write('${i.tacoId}x${i.grams},');
      }
      b.write('|');
    }
    return b.toString();
  }

  /// Título da refeição na tela do paciente (montado a partir dos alimentos).
  String titleFor(String mealKey, String fallback) {
    if (usingExample) return fallback;
    final names = [
      for (final p in portions(mealKey)) p.alimento.nome.split(',').first.trim(),
    ];
    if (names.isEmpty) return 'Sem alimentos prescritos';
    if (names.length == 1) return names.first;
    if (names.length <= 3) {
      return '${names.sublist(0, names.length - 1).join(', ')} e ${names.last}';
    }
    return '${names.take(3).join(', ')} e mais ${names.length - 3}';
  }

  /// Porções (alimento + gramas) de uma refeição do plano.
  List<Porcao> portions(String mealKey) => [
    for (final i in _plan[mealKey] ?? const <PlanItem>[])
      if (_cache[i.tacoId] != null) Porcao(_cache[i.tacoId]!, i.grams),
  ];

  /// Macros somados de uma refeição do plano.
  Macros mealMacros(String mealKey) =>
      portions(mealKey).fold<Macros>(const Macros(), (s, p) => s + p.macros);

  /// Macros somados do dia inteiro (meta do dia = soma do plano).
  Macros dayMacros() =>
      planByMeal.keys.fold<Macros>(const Macros(), (s, k) => s + mealMacros(k));

  /// Fibras (e demais micronutrientes) somados de uma refeição do plano.
  Micros mealMicros(String mealKey) =>
      portions(mealKey).fold<Micros>(const Micros(), (s, p) => s + p.micros);

  /// Fibras do dia inteiro (meta do dia = soma do plano).
  Micros dayMicros() =>
      planByMeal.keys.fold<Micros>(const Micros(), (s, k) => s + mealMicros(k));

  /// Totais do dia de um plano QUALQUER (ex.: o de um paciente, visto pela nutricionista).
  Future<({Macros macros, Micros micros})> totalsOf(Map<String, List<PlanItem>> plan) async {
    var m = const Macros();
    var u = const Micros();
    for (final items in plan.values) {
      for (final i in items) {
        final a = _cache[i.tacoId] ?? await taco.porId(i.tacoId);
        if (a == null) continue;
        _cache[a.id] = a;
        final p = Porcao(a, i.grams);
        m = m + p.macros;
        u = u + p.micros;
      }
    }
    return (macros: m, micros: u);
  }
}

/// "Arroz, integral, cozido" -> "Arroz integral cozido" (nomes da TACO sem vírgulas).
String semVirgula(String nome) =>
    nome.replaceAll(RegExp(r'\s*,\s*'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();

/// 12.5 -> "12,5"   (d = casas decimais)
String fmtNum(double v, [int d = 1]) =>
    v.toStringAsFixed(d).replaceAll('.', ',');

/// 170.0 -> "170" ; 62.5 -> "62,5"
String fmtGramas(double g) =>
    g == g.roundToDouble() ? g.round().toString() : fmtNum(g);
