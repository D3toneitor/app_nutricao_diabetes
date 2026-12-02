import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/material.dart';
import '../app_state.dart';
import '../data.dart';
import '../models.dart';
import '../nutrition.dart';
import '../taco_db.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// Dieta de um paciente. SÓ a nutricionista edita (o banco também confere isso).
/// O paciente continua podendo trocar alimentos ao registrar suas refeições.
class DietScreen extends StatefulWidget {
  const DietScreen({super.key, required this.state, required this.patient, this.startEditing = false});
  final AppState state;
  final Patient patient;
  final bool startEditing;
  @override
  State<DietScreen> createState() => _DietScreenState();
}

/// Um alimento da dieta durante a edição: alimento da TACO + gramas digitadas.
class _Row {
  _Row(this.alimento, double gramas) : grams = TextEditingController(text: fmtGramas(gramas));
  final Alimento alimento;
  final TextEditingController grams;

  double? get value {
    final v = double.tryParse(grams.text.trim().replaceAll(',', '.'));
    return (v == null || v <= 0) ? null : v;
  }
}

class _DietScreenState extends State<DietScreen> {
  bool loading = true;
  bool saving = false;
  String? loadError;
  late bool editing = widget.startEditing;
  final Map<String, List<_Row>> rows = {for (final m in meals) m.key: <_Row>[]};
  final List<_Row> _trash = []; // linhas removidas (controllers liberados no fim)

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final l in rows.values) {
      for (final r in l) { r.grams.dispose(); }
    }
    for (final r in _trash) { r.grams.dispose(); }
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final plan = await widget.state.loadPatientPlan(widget.patient);
      final next = <String, List<_Row>>{for (final m in meals) m.key: <_Row>[]};
      for (final m in meals) {
        for (final i in plan[m.key] ?? const <PlanItem>[]) {
          final a = Nutrition.instance.cached(i.tacoId) ?? await Nutrition.instance.taco.porId(i.tacoId);
          if (a != null) next[m.key]!.add(_Row(a, i.grams));
        }
      }
      if (!mounted) {
        for (final l in next.values) {
          for (final r in l) { r.grams.dispose(); }
        }
        return;
      }
      setState(() {
        rows
          ..clear()
          ..addAll(next);
        loading = false;
      });
    } catch (e) {
      debugPrint('[Dieta] erro ao carregar: $e');
      if (!mounted) return;
      setState(() {
        loadError = 'Não foi possível carregar a dieta.\n\nDetalhe: $e';
        loading = false;
      });
    }
  }

  void _snack(String msg) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));

  Macros _macros(String mealKey) => rows[mealKey]!.fold<Macros>(
        const Macros(),
        (s, r) => s + Porcao(r.alimento, r.value ?? 0).macros,
      );

  Future<void> _addFood(String mealKey) async {
    final a = await showModalBottomSheet<Alimento>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const _FoodSearchSheet(),
    );
    if (a == null || !mounted) return;
    setState(() => rows[mealKey]!.add(_Row(a, 100)));
  }

  void _removeRow(String mealKey, _Row r) {
    setState(() {
      rows[mealKey]!.remove(r);
      _trash.add(r);
    });
  }

  Future<void> _save() async {
    final plan = <String, List<PlanItem>>{};
    for (final m in meals) {
      final list = <PlanItem>[];
      for (final r in rows[m.key]!) {
        final g = r.value;
        if (g == null || g > 5000) {
          _snack('Confira as gramas de ${r.alimento.nome} (${m.key}).');
          return;
        }
        list.add(PlanItem(r.alimento.id, g));
      }
      plan[m.key] = list;
    }
    setState(() => saving = true);
    final err = await widget.state.savePatientPlan(widget.patient, plan);
    if (!mounted) return;
    setState(() {
      saving = false;
      if (err == null) editing = false;
    });
    _snack(err ?? 'Dieta salva. O paciente verá as mudanças ao abrir o app.');
  }

  @override
  Widget build(BuildContext context) {
    final day = meals.fold<Macros>(const Macros(), (s, m) => s + _macros(m.key));
    return Scaffold(
      appBar: AppBar(
        title: Text(editing ? 'Editar dieta' : 'Dieta completa'),
        actions: [
          if (!editing && !loading && loadError == null)
            TextButton(onPressed: () => setState(() => editing = true), child: const Text('Editar dieta')),
        ],
      ),
      bottomNavigationBar: editing
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: FilledButton(onPressed: saving ? null : _save, child: Text(saving ? 'Salvando...' : 'Salvar dieta')),
              ),
            )
          : null,
      body: SafeArea(
        child: loading
            ? const Center(child: CircularProgressIndicator())
            : loadError != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Text(loadError!, textAlign: TextAlign.center),
                        const SizedBox(height: 16),
                        FilledButton(
                          onPressed: () {
                            setState(() {
                              loading = true;
                              loadError = null;
                            });
                            _load();
                          },
                          child: const Text('Tentar novamente'),
                        ),
                      ]),
                    ),
                  )
                : ListView(padding: const EdgeInsets.all(16), children: [
                    Eyebrow('Plano alimentar de ${widget.patient.name}'),
                    const SizedBox(height: 4),
                    Text(
                      'Plano diário de ${fmtNum(day.kcal, 0)} kcal. Só você altera a dieta; o paciente pode trocar alimentos ao registrar suas refeições.',
                      style: const TextStyle(color: AppColors.muted, fontSize: 12),
                    ),
                    const SizedBox(height: 14),
                    for (final m in meals) editing ? _editCard(m) : _viewCard(m),
                  ]),
      ),
    );
  }

  Widget _viewCard(Meal m) {
    final list = rows[m.key]!;
    final mm = _macros(m.key);
    return AppCard(
      padding: const EdgeInsets.all(18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Eyebrow(m.time),
              const SizedBox(height: 2),
              Text(m.key, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
            ]),
          ),
          Text('${fmtNum(mm.kcal, 0)} kcal', style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.teal)),
        ]),
        const SizedBox(height: 10),
        if (list.isEmpty)
          const Text('Nenhum alimento prescrito.', style: TextStyle(fontSize: 12, color: AppColors.muted))
        else
          for (final r in list)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(children: [
                Expanded(child: Text(r.alimento.nome, style: const TextStyle(fontSize: 13))),
                Text('${fmtGramas(r.value ?? 0)} g', style: const TextStyle(fontSize: 12, color: AppColors.muted)),
              ]),
            ),
        const Divider(height: 24),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          _Macro('Proteínas', '${fmtNum(mm.proteina, 0)}g'),
          _Macro('Carboidratos', '${fmtNum(mm.carbo, 0)}g'),
          _Macro('Gorduras', '${fmtNum(mm.gordura, 0)}g'),
        ]),
      ]),
    );
  }

  Widget _editCard(Meal m) {
    final list = rows[m.key]!;
    final mm = _macros(m.key);
    return AppCard(
      padding: const EdgeInsets.all(18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Eyebrow(m.time),
              const SizedBox(height: 2),
              Text(m.key, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
            ]),
          ),
          Text('${fmtNum(mm.kcal, 0)} kcal', style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.teal)),
        ]),
        const SizedBox(height: 8),
        if (list.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 6),
            child: Text('Nenhum alimento. Toque em "Adicionar alimento".', style: TextStyle(fontSize: 12, color: AppColors.muted)),
          ),
        for (final r in list)
          Row(children: [
            Expanded(child: Text(r.alimento.nome, style: const TextStyle(fontSize: 13))),
            SizedBox(
              width: 86,
              child: TextField(
                controller: r.grams,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(isDense: true, suffixText: 'g'),
              ),
            ),
            IconButton(
              tooltip: 'Remover alimento',
              icon: const Icon(Icons.delete_outline, size: 20, color: AppColors.muted),
              onPressed: () => _removeRow(m.key, r),
            ),
          ]),
        const SizedBox(height: 4),
        TextButton.icon(onPressed: () => _addFood(m.key), icon: const Icon(Icons.add), label: const Text('Adicionar alimento')),
      ]),
    );
  }
}

/// Busca um alimento na TACO e devolve o escolhido.
class _FoodSearchSheet extends StatefulWidget {
  const _FoodSearchSheet();
  @override
  State<_FoodSearchSheet> createState() => _FoodSearchSheetState();
}

class _FoodSearchSheetState extends State<_FoodSearchSheet> {
  final search = TextEditingController();
  List<Alimento> results = [];
  bool noResult = false;
  int _req = 0;

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  Future<void> _search(String q) async {
    final id = ++_req;
    if (q.trim().length < 2) {
      setState(() { results = []; noResult = false; });
      return;
    }
    final r = await Nutrition.instance.taco.buscar(q.trim(), limite: 12);
    if (!mounted || id != _req) return;
    setState(() { results = r; noResult = r.isEmpty; });
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Adicionar alimento', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          TextField(
            controller: search,
            autofocus: true,
            onChanged: _search,
            decoration: const InputDecoration(labelText: 'Buscar na TACO', hintText: 'Ex.: arroz, frango, maçã', prefixIcon: Icon(Icons.search, size: 18)),
          ),
          Flexible(
            child: ListView(shrinkWrap: true, children: [
              for (final r in results)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(r.nome),
                  subtitle: Text('${fmtNum(r.por100g.kcal, 0)} kcal por 100 g'),
                  onTap: () => Navigator.pop(context, r),
                ),
              if (noResult)
                const Padding(
                  padding: EdgeInsets.only(top: 12),
                  child: Text('Nenhum alimento encontrado na TACO.', style: TextStyle(fontSize: 12, color: AppColors.muted)),
                ),
            ]),
          ),
        ]),
      );
}

class _Macro extends StatelessWidget {
  const _Macro(this.label, this.value);
  final String label, value;
  @override
  Widget build(BuildContext context) => Text.rich(TextSpan(text: '$label ', style: const TextStyle(fontSize: 11, color: AppColors.muted), children: [
        TextSpan(text: value, style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.deep)),
      ]));
}
