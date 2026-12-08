import 'package:flutter/material.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// Histórico completo de alimentos registrados, agrupado por dia
/// (usado pelo paciente e pela nutricionista).
class MealHistoryScreen extends StatelessWidget {
  const MealHistoryScreen({super.key, required this.logs, this.title = 'Histórico de refeições'});
  final List<FoodLog> logs;
  final String title;

  static String _br(String d) => d.split('-').reversed.join('/');

  @override
  Widget build(BuildContext context) {
    final byDay = <String, List<FoodLog>>{};
    for (final f in logs) {
      byDay.putIfAbsent(f.date, () => []).add(f);
    }
    final days = byDay.keys.toList()..sort((a, b) => b.compareTo(a)); // mais recente primeiro
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(16), children: [
          const PageHeading(
            eyebrow: 'Adesão alimentar',
            title: 'Refeições realizadas',
            subtitle: 'Tudo o que foi registrado, dia a dia.',
          ),
          if (days.isEmpty)
            const AppCard(child: Text('Nenhuma refeição registrada.', style: TextStyle(color: AppColors.muted))),
          for (final d in days)
            AppCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text(_br(d), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15))),
                  Text(
                    '${byDay[d]!.fold<int>(0, (s, f) => s + f.kcal)} kcal',
                    style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.teal),
                  ),
                ]),
                const Divider(height: 16),
                for (final f in byDay[d]!)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(f.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                          Text(
                            '${f.meal} · ${f.amount}${f.replaces != null ? ' · no lugar de ${f.replaces}' : ''}',
                            style: const TextStyle(fontSize: 11, color: AppColors.muted),
                          ),
                        ]),
                      ),
                      Text('${f.kcal} kcal', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                    ]),
                  ),
              ]),
            ),
        ]),
      ),
    );
  }
}
