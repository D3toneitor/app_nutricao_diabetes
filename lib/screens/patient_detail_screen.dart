import 'package:flutter/material.dart';
import '../app_state.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/glucose_chart.dart';
import '../widgets/nutri_sheets.dart';
import 'diet_screen.dart';

class PatientDetailScreen extends StatelessWidget {
  const PatientDetailScreen({super.key, required this.state, required this.patient});
  final AppState state;
  final Patient patient;

  List<FoodLog> _history() => state.foodLogs;

  void _openDiet(BuildContext context, {required bool editing}) => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => DietScreen(state: state, patient: patient, startEditing: editing)),
      );

  @override
  Widget build(BuildContext context) {
    final history = _history();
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
            onPressed: () async {
              final ok = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Excluir paciente'),
                  content: Text('Deseja remover ${patient.name}?'),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('Cancelar'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('Excluir'),
                    ),
                  ],
                ),
              );
              if (ok == true && context.mounted) {
                state.patients.removeWhere((p) => p.id == patient.id);
                // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
                state.notifyListeners();
                Navigator.of(context).pop();
              }
            },
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(16), children: [
          Row(children: [
            InitialsAvatar(initials, radius: 32),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(patient.name, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
                Text(patient.condition, style: const TextStyle(fontSize: 11, color: AppColors.muted)),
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
            Expanded(child: _Stat('Glicemia média', patient.glucose > 0 ? '${patient.glucose}' : '—', 'mg/dL', '')),
            const SizedBox(width: 8),
            const Expanded(child: _Stat('Adesão ao plano', '—', '%', '')),
            const SizedBox(width: 8),
            const Expanded(child: _Stat('Peso atual', '—', 'kg', '')),
          ]),
          const SizedBox(height: 4),
          AppCard(
            padding: const EdgeInsets.all(18),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Eyebrow('Últimos 7 dias'),
                    SizedBox(height: 2),
                    Text('Evolução da glicemia', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                  ]),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                  decoration: BoxDecoration(color: AppColors.mint, borderRadius: BorderRadius.circular(10)),
                  child: const Text('Meta: —', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: AppColors.olive)),
                ),
              ]),
              const SizedBox(height: 16),
              const GlucoseChart(),
            ]),
          ),
          AppCard(
            padding: const EdgeInsets.all(18),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Eyebrow('Plano alimentar atual'),
              const SizedBox(height: 4),
              const Text('— kcal / dia', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
              const SizedBox(height: 14),
              const _Bar('Proteínas', '—', .70, AppColors.teal),
              const _Bar('Carboidratos', '—', .72, AppColors.lime),
              const _Bar('Gorduras', '—', .65, AppColors.leaf),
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
              if (history.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: Text('Nenhuma refeição registrada.', style: TextStyle(fontSize: 12, color: AppColors.muted)),
                )
              else
                for (final log in history)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(log.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                    subtitle: Text('${log.meal} · ${log.date.split('-').reversed.join('/')} · ${log.amount}', style: const TextStyle(fontSize: 11)),
                    trailing: Text('${log.kcal} kcal', style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.teal, fontSize: 12)),
                  ),
            ]),
          ),
        ]),
      ),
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
