import 'package:flutter/material.dart';
import '../analytics.dart';
import '../app_state.dart';
import '../nutrition.dart';
import '../taco_db.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/glucose_chart.dart';
import '../widgets/nutri_sheets.dart';
import 'diet_screen.dart';
import 'meal_history_screen.dart';

class PatientDetailScreen extends StatefulWidget {
  const PatientDetailScreen({super.key, required this.state, required this.patient});
  final AppState state;
  final Patient patient;
  @override
  State<PatientDetailScreen> createState() => _PatientDetailScreenState();
}

/// Dados reais do paciente (glicemia, refeições registradas e totais do plano).
class _Data {
  _Data(this.glucose, this.foods, this.plan);
  final List<GlucoseLog> glucose;
  final List<FoodLog> foods;
  final ({Macros macros, Micros micros}) plan;
}

class _PatientDetailScreenState extends State<PatientDetailScreen> {
  late Future<_Data> _future = _load();
  late int gMin = widget.patient.glicMin;
  late int gMax = widget.patient.glicMax;

  AppState get state => widget.state;
  Patient get patient => widget.patient;

  Future<_Data> _load() async {
    final d = await state.loadPatientData(patient);
    final plan = await state.loadPatientPlan(patient);
    final totals = await Nutrition.instance.totalsOf(plan);
    return _Data(d.glucose, d.foods, totals);
  }

  void _openDiet(BuildContext context, {required bool editing}) => Navigator.of(context)
      .push(MaterialPageRoute(builder: (_) => DietScreen(state: state, patient: patient, startEditing: editing)))
      .then((_) => setState(() => _future = _load())); // a dieta pode ter mudado

  /// A nutricionista ajusta a faixa de glicemia deste paciente.
  Future<void> _editLimits(BuildContext context) async {
    final minC = TextEditingController(text: '$gMin');
    final maxC = TextEditingController(text: '$gMax');
    String? err;
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('Limiares de glicemia'),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Faixa considerada "na meta" para ${patient.name}.', style: const TextStyle(fontSize: 12, color: AppColors.muted)),
            const SizedBox(height: 12),
            TextField(
              controller: minC,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Mínimo', suffixText: 'mg/dL'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: maxC,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Máximo', suffixText: 'mg/dL'),
            ),
            if (err != null)
              Padding(padding: const EdgeInsets.only(top: 8), child: Text(err!, style: const TextStyle(fontSize: 12, color: AppColors.danger))),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
            FilledButton(
              onPressed: () async {
                final mn = int.tryParse(minC.text.trim());
                final mx = int.tryParse(maxC.text.trim());
                if (mn == null || mx == null) {
                  setD(() => err = 'Informe números inteiros.');
                  return;
                }
                final e = await state.setPatientThresholds(patient, mn, mx);
                if (e != null) {
                  setD(() => err = e);
                  return;
                }
                gMin = mn;
                gMax = mx;
                if (ctx.mounted) Navigator.pop(ctx, true);
              },
              child: const Text('Salvar'),
            ),
          ],
        ),
      ),
    );
    minC.dispose();
    maxC.dispose();
    if (saved == true && mounted) {
      setState(() {});
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Limiares atualizados.')));
    }
  }

  static String _fmtDate(DateTime? d) => d == null
      ? '—'
      : '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

  @override
  Widget build(BuildContext context) {
    final initials = patient.initials.isNotEmpty
        ? patient.initials
        : (patient.name.isNotEmpty ? patient.name[0].toUpperCase() : '?');
    return Scaffold(
      appBar: AppBar(
        title: Text(patient.name),
        actions: [
          IconButton(
            tooltip: 'Excluir paciente',
            icon: const Icon(Icons.delete_outline),
            onPressed: () => confirmDeletePatient(context, state, patient, closeScreen: true),
          ),
        ],
      ),
      body: SafeArea(
        child: FutureBuilder<_Data>(
          future: _future,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snap.hasError) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text('Não foi possível carregar os dados do paciente.\n${snap.error}', textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    FilledButton(onPressed: () => setState(() => _future = _load()), child: const Text('Tentar novamente')),
                  ]),
                ),
              );
            }
            return _body(context, snap.data!, initials);
          },
        ),
      ),
    );
  }

  Widget _body(BuildContext context, _Data d, String initials) {
    final avg = glucoseAverage(d.glucose);
    final adherence = planAdherence(d.foods, d.plan.macros, since: patient.createdAt);
    final kcal = d.plan.macros.kcal;
    // barras: parte das calorias do plano vinda de cada macro (4/4/9 kcal por grama)
    double share(double g, double kcalPerG) => kcal <= 0 ? 0 : (g * kcalPerG / kcal).clamp(0.0, 1.0).toDouble();
    final weight = patient.weight.isEmpty ? '—' : patient.weight;
    final recent = List<FoodLog>.of(d.foods)
      ..sort((a, b) {
        final c = b.date.compareTo(a.date);
        return c != 0 ? c : b.id.compareTo(a.id);
      });
    return RefreshIndicator(
      onRefresh: () async {
        setState(() => _future = _load());
        await _future;
      },
      child: ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.all(16), children: [
        Row(children: [
          InitialsAvatar(initials, radius: 32),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(patient.name, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
              Text(patient.condition, style: const TextStyle(fontSize: 11, color: AppColors.muted)),
              Text('Acompanhamento desde ${_fmtDate(patient.createdAt)}', style: const TextStyle(fontSize: 11, color: AppColors.muted)),
            ]),
          ),
        ]),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(
            child: OutlinedButton(
              onPressed: () {
                Navigator.of(context).pop();
                state.openChat(patient.name);
              },
              child: const Text('Enviar mensagem'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(child: FilledButton(onPressed: () => _openDiet(context, editing: true), child: const Text('Editar dieta'))),
        ]),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(child: _Stat('Glicemia média', avg == null ? '—' : '$avg', 'mg/dL', '')),
          const SizedBox(width: 8),
          Expanded(child: _Stat('Adesão ao plano', adherence == null ? '—' : '$adherence', '%', '')),
          const SizedBox(width: 8),
          Expanded(child: _Stat('Peso atual', weight, '', '')),
        ]),
        const SizedBox(height: 4),
        AppCard(
          padding: const EdgeInsets.all(18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Eyebrow('Últimas medições'),
                  SizedBox(height: 2),
                  Text('Evolução da glicemia', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                ]),
              ),
              InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => _editLimits(context),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                  decoration: BoxDecoration(color: AppColors.mint, borderRadius: BorderRadius.circular(10)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Text('Meta: $gMin–$gMax', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: AppColors.olive)),
                    const SizedBox(width: 4),
                    const Icon(Icons.edit, size: 11, color: AppColors.olive),
                  ]),
                ),
              ),
            ]),
            const SizedBox(height: 16),
            GlucoseHistoryChart(logs: d.glucose, height: 190, min: gMin, max: gMax),
            if (d.glucose.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text('Última: ${d.glucose.first.value} mg/dL · ${d.glucose.first.whenText}',
                  style: const TextStyle(fontSize: 11, color: AppColors.muted)),
            ],
          ]),
        ),
        AppCard(
          padding: const EdgeInsets.all(18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Eyebrow('Plano alimentar atual'),
            const SizedBox(height: 4),
            Text(kcal > 0 ? '${kcal.round()} kcal / dia' : 'Sem dieta montada', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
            const SizedBox(height: 14),
            _Bar('Proteínas', '${d.plan.macros.proteina.round()} g', share(d.plan.macros.proteina, 4), AppColors.teal),
            _Bar('Carboidratos', '${d.plan.macros.carbo.round()} g', share(d.plan.macros.carbo, 4), AppColors.lime),
            _Bar('Gorduras', '${d.plan.macros.gordura.round()} g', share(d.plan.macros.gordura, 9), AppColors.leaf),
            _Bar('Fibras', '${d.plan.micros.fibra.round()} g', (d.plan.micros.fibra / 25).clamp(0.0, 1.0).toDouble(), AppColors.olive),
            const SizedBox(height: 4),
            SizedBox(width: double.infinity, child: OutlinedButton(onPressed: () => _openDiet(context, editing: false), child: const Text('Visualizar dieta completa'))),
          ]),
        ),
        AppCard(
          padding: const EdgeInsets.all(18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Eyebrow('Adesão alimentar'),
            const SizedBox(height: 2),
            const Text('Histórico de refeições realizadas', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            const SizedBox(height: 6),
            if (recent.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Text('Nenhuma refeição registrada.', style: TextStyle(fontSize: 12, color: AppColors.muted)),
              )
            else
              for (final log in recent.take(5))
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(log.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                  subtitle: Text('${log.meal} · ${log.date.split('-').reversed.join('/')} · ${log.amount}', style: const TextStyle(fontSize: 11)),
                  trailing: Text('${log.kcal} kcal', style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.teal, fontSize: 12)),
                ),
            if (recent.isNotEmpty)
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => MealHistoryScreen(logs: d.foods, title: 'Histórico de ${patient.name.split(' ').first}')),
                  ),
                  child: const Text('Ver histórico completo'),
                ),
              ),
          ]),
        ),
      ]),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value, this.unit, this.note);
  final String label, value, unit, note;
  @override
  Widget build(BuildContext context) => AppCard(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(fontSize: 10, color: AppColors.muted)),
          const SizedBox(height: 4),
          Text.rich(TextSpan(text: value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800), children: [
            TextSpan(text: ' $unit', style: const TextStyle(fontSize: 9, color: AppColors.muted, fontWeight: FontWeight.w400)),
          ])),
          const SizedBox(height: 2),
          Text(note, style: const TextStyle(fontSize: 10, color: AppColors.teal, fontWeight: FontWeight.w600)),
        ]),
      );
}

class _Bar extends StatelessWidget {
  const _Bar(this.label, this.value, this.progress, this.color);
  final String label, value;
  final double progress;
  final Color color;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(children: [
          Row(children: [
            Expanded(child: Text(label, style: const TextStyle(fontSize: 12, color: AppColors.muted))),
            Text(value, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
          ]),
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(value: progress, minHeight: 6, color: color, backgroundColor: color.withValues(alpha: .2)),
          ),
        ]),
      );
}
