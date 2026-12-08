import 'package:flutter/material.dart';
import '../analytics.dart';
import '../app_state.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/glucose_chart.dart';
import '../widgets/sheets.dart';

class GlucoseScreen extends StatefulWidget {
  const GlucoseScreen({super.key, required this.state});
  final AppState state;
  @override
  State<GlucoseScreen> createState() => _GlucoseScreenState();
}

class _GlucoseScreenState extends State<GlucoseScreen> {
  bool editing = false;

  Future<void> _confirmDelete(Medication med) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Excluir medicamento'),
        content: Text('Tem certeza que deseja apagar este registro? ${med.name} será removido da sua rotina.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Confirmar')),
        ],
      ),
    );
    if (ok == true) widget.state.removeMedication(med.id);
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final logs = state.glucoseLogs;
    final avgText = glucoseAverage(logs)?.toString() ?? '—';
    final targetText = glucoseInRangePct(logs, state.glucoseMin, state.glucoseMax)?.toString() ?? '—';
    return ListView(padding: const EdgeInsets.all(16), children: [
      const PageHeading(eyebrow: 'Acompanhamento', title: 'Glicose e saúde', subtitle: 'Acompanhe sua glicemia, medicamentos e vitaminas.'),
      FilledButton.icon(onPressed: () => showAddGlucoseSheet(context, state), icon: const Icon(Icons.add), label: const Text('Nova medição')),
      const SizedBox(height: 16),
      Row(children: [
        Expanded(child: _Stat('Média de 7 dias', avgText, 'mg/dL', '')),
        SizedBox(width: 12),
        Expanded(child: _Stat('Tempo na meta', targetText, '%', '')),
      ]),
      const SizedBox(height: 12),
      AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Expanded(child: Text('Histórico de glicemia', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16))),
            TextButton(
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => GlucoseHistoryScreen(logs: state.glucoseLogs, min: state.glucoseMin, max: state.glucoseMax))),
              child: const Text('Ver todos'),
            ),
          ]),
          for (final e in state.glucoseLogs.take(3).toList().asMap().entries) _LogRow(e.value, e.key, state.glucoseMin, state.glucoseMax),
        ]),
      ),
      AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Expanded(child: Text('Medicamentos e vitaminas', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16))),
            TextButton(onPressed: () => setState(() => editing = !editing), child: Text(editing ? 'Concluir' : 'Editar')),
          ]),
          for (final med in state.medications)
            ListTile(
              contentPadding: EdgeInsets.zero,
              isThreeLine: med.prescriber.isNotEmpty,
              // check-up: marca quando o remédio foi tomado hoje
              leading: editing
                  ? IconButton(icon: const Icon(Icons.delete_outline, color: AppColors.danger), onPressed: () => _confirmDelete(med))
                  : Checkbox(
                      value: med.takenOn(dateKey(DateTime.now())),
                      activeColor: AppColors.teal,
                      onChanged: (_) => state.toggleMedTaken(med.id),
                    ),
              title: Text(
                med.name,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  decoration: med.takenOn(dateKey(DateTime.now())) ? TextDecoration.lineThrough : null,
                ),
              ),
              subtitle: Text(
                med.prescriber.isEmpty
                    ? '${med.type} · ${med.dose}'
                    : '${med.type} · ${med.dose}\nPrescrito por ${med.prescriber}',
              ),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [const Icon(Icons.schedule, size: 14), const SizedBox(width: 4), Text(med.time)]),
            ),
          OutlinedButton.icon(onPressed: () => showAddMedicationSheet(context, state), icon: const Icon(Icons.add), label: const Text('Adicionar medicamento')),
        ]),
      ),
    ]);
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value, this.unit, this.note);
  final String label, value, unit, note;
  @override
  Widget build(BuildContext context) => AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
          const SizedBox(height: 4),
          Text.rich(TextSpan(text: value, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800), children: [
            TextSpan(text: ' $unit', style: const TextStyle(fontSize: 12, color: AppColors.muted, fontWeight: FontWeight.w400)),
          ])),
          Text(note, style: const TextStyle(fontSize: 12, color: AppColors.teal, fontWeight: FontWeight.w600)),
        ]),
      );
}

class _LogRow extends StatelessWidget {
  const _LogRow(this.log, this.index, this.min, this.max);
  final GlucoseLog log;
  final int index;
  final int min, max;
  @override
  Widget build(BuildContext context) {
    final high = log.value > max;
    final low = log.value < min;
    final color = (high || low) ? AppColors.warn : AppColors.teal;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: CircleAvatar(radius: 5, backgroundColor: color),
      title: Text(log.context, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text(log.whenText), // data e hora
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text('${log.value} mg/dL', style: const TextStyle(fontWeight: FontWeight.w800)),
          Text(high ? 'Acima da meta' : (low ? 'Abaixo da meta' : 'Na meta'), style: TextStyle(fontSize: 11, color: color)),
        ]),
      ]),
    );
  }
}

class GlucoseHistoryScreen extends StatelessWidget {
  const GlucoseHistoryScreen({super.key, required this.logs, this.min = 70, this.max = 140});
  final List<GlucoseLog> logs;
  final int min, max;
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Todos os registros')),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const PageHeading(eyebrow: 'Acompanhamento completo', title: 'Todos os registros', subtitle: 'Consulte seu histórico e a evolução da glicemia.'),
            AppCard(
              padding: const EdgeInsets.all(18),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Eyebrow('Últimas medições'),
                const SizedBox(height: 2),
                const Text('Evolução da glicemia', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                Text('Meta: $min–$max mg/dL', style: const TextStyle(fontSize: 11, color: AppColors.muted)),
                const SizedBox(height: 14),
                GlucoseHistoryChart(logs: logs, height: 220, min: min, max: max),
              ]),
            ),
            AppCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Registros de glicemia', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                if (logs.isEmpty) const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Text('Nenhum registro ainda.', style: TextStyle(fontSize: 12, color: AppColors.muted))),
                for (final e in logs.asMap().entries) _LogRow(e.value, e.key, min, max),
              ]),
            ),
          ],
        ),
      );
}
