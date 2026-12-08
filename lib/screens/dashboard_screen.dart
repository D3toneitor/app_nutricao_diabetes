import 'package:flutter/material.dart';

import '../app_state.dart';
import '../data.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/confetti.dart';
import '../widgets/glucose_chart.dart';
import '../widgets/sheets.dart';
import 'glucose_screen.dart';
import '../nutrition.dart';

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key, required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      FutureBuilder<void>(
        future: Nutrition.instance.init(),
        builder: (context, snap) {
          if (snap.hasError) {
            return Center(
              child: Text('Erro ao abrir o banco da TACO:\n${snap.error}'),
            );
          }
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          return _content(context);
        },
      ),
      if (state.confetti)
        Positioned.fill(
          child: IgnorePointer(child: ConfettiLayer(onDone: state.endConfetti)),
        ),
    ],
  );

  Widget _content(BuildContext context) {
    final today = dateKey(DateTime.now());
    // Meta do dia = soma do plano (TACO). Consumido = o que foi registrado hoje.
    final goal = Nutrition.instance.dayMacros();
    final goalFiber = Nutrition.instance.dayMicros().fibra;
    final goalKcal = goal.kcal.round();
    final todays = state.foodLogs.where((f) => f.date == today).toList();
    final eaten = todays.fold<int>(0, (s, f) => s + f.kcal);
    final eatenP = todays.fold<double>(0, (s, f) => s + f.protein);
    final eatenC = todays.fold<double>(0, (s, f) => s + f.carbs);
    final eatenG = todays.fold<double>(0, (s, f) => s + f.fat);
    final eatenF = todays.fold<double>(0, (s, f) => s + f.fiber);
    final lastG = state.glucoseLogs.isNotEmpty ? state.glucoseLogs.first.value : null;
    final gHigh = lastG != null && lastG > state.glucoseMax;
    final gLow = lastG != null && lastG < state.glucoseMin;
    final ratio = goalKcal == 0
        ? 0.0
        : (eaten / goalKcal).clamp(0.0, 1.0).toDouble();
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        PageHeading(
          eyebrow: 'Hoje',
          title: 'Olá, ${_firstName(state.profile.name)}!',
          subtitle: 'Seu dia está indo muito bem. Continue assim.',
        ),
        FilledButton.icon(
          onPressed: () => showAddGlucoseSheet(context, state),
          icon: const Icon(Icons.add),
          label: const Text('Registrar glicose'),
        ),
        const SizedBox(height: 16),
        // Calorias
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const IconBubble(Icons.bar_chart_rounded),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Calorias',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => state.setTab(1),
                    child: const Text('Ver detalhes'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  SizedBox(
                    width: 110,
                    height: 110,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        SizedBox.expand(
                          child: CircularProgressIndicator(
                            value: ratio,
                            strokeWidth: 10,
                            backgroundColor: AppColors.mint,
                            color: AppColors.teal,
                          ),
                        ),
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _thousands(eaten),
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 20,
                              ),
                            ),
                            Text(
                              'de ${_thousands(goalKcal)} kcal',
                              style: const TextStyle(
                                fontSize: 10,
                                color: AppColors.muted,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 20),
                  Expanded(
                    child: Column(
                      children: [
                        _Macro(
                          'Proteínas',
                          eatenP,
                          goal.proteina,
                          AppColors.coral,
                        ),
                        _Macro(
                          'Carboidratos',
                          eatenC,
                          goal.carbo,
                          AppColors.amber,
                        ),
                        _Macro(
                          'Gorduras',
                          eatenG,
                          goal.gordura,
                          AppColors.purple,
                        ),
                        _Macro(
                          'Fibras',
                          eatenF,
                          goalFiber,
                          AppColors.teal,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        // Glicemia
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const IconBubble(
                    Icons.water_drop_outlined,
                    color: AppColors.lime,
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Glicemia',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => GlucoseHistoryScreen(
                          logs: state.glucoseLogs,
                          min: state.glucoseMin,
                          max: state.glucoseMax,
                        ),
                      ),
                    ),
                    child: const Text('Histórico'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    state.glucoseLogs.isNotEmpty ? '${state.glucoseLogs.first.value}' : '—',
                    style: const TextStyle(fontSize: 36, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(width: 6),
                  const Padding(
                    padding: EdgeInsets.only(bottom: 6),
                    child: Text(
                      'mg/dL',
                      style: TextStyle(color: AppColors.muted),
                    ),
                  ),
                  const Spacer(),
                  if (lastG != null)
                    Chip(
                      label: Text(gHigh ? 'Acima da meta' : (gLow ? 'Abaixo da meta' : 'Na meta')),
                      backgroundColor: (gHigh || gLow) ? AppColors.warn.withValues(alpha: .15) : AppColors.mint,
                      side: BorderSide.none,
                      labelStyle: TextStyle(
                        color: (gHigh || gLow) ? AppColors.warn : AppColors.teal,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              GlucoseHistoryChart(logs: state.glucoseLogs, height: 150, min: state.glucoseMin, max: state.glucoseMax),
            ],
          ),
        ),
        // Refeições do dia
        const Padding(
          padding: EdgeInsets.only(top: 8, bottom: 8),
          child: Eyebrow('Plano de hoje'),
        ),
        for (final m in meals)
          AppCard(
            child: Row(
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    IconBubble(Icons.restaurant, color: mealColor(m.color)),
                    if (state.foodLogs.any(
                      (f) => f.meal == m.key && f.date == today,
                    ))
                      const Positioned(
                        right: -4,
                        top: -4,
                        child: CircleAvatar(
                          radius: 8,
                          backgroundColor: AppColors.teal,
                          child: Icon(
                            Icons.check,
                            size: 11,
                            color: Colors.white,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${m.key} · ${state.mealTime(m.key, m.time)}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.muted,
                        ),
                      ),
                      Text(
                        Nutrition.instance.titleFor(m.key, m.title),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      Text(
                        '${Nutrition.instance.mealMacros(m.key).kcal.round()} kcal · ${Nutrition.instance.portions(m.key).length} itens',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Registrar refeição',
                  icon: const Icon(
                    Icons.add_circle_outline,
                    color: AppColors.teal,
                  ),
                  onPressed: () => showAddFoodSheet(
                    context,
                    state,
                    meal: m.key,
                    date: today,
                  ),
                ),
              ],
            ),
          ),
        // Hidratação
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const IconBubble(
                    Icons.local_drink_outlined,
                    color: AppColors.blue,
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Hidratação',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                      ),
                    ),
                  ),
                  if (state.water * 1000 >= state.notif.waterGoalMl)
                    const Icon(Icons.star, color: Color(0xFFD4A928)),
                  Text(
                    '${_thousands((state.water * 1000).round())} mL / ${_thousands(state.notif.waterGoalMl)} mL',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: (state.water * 1000 / state.notif.waterGoalMl).clamp(0.0, 1.0).toDouble(),
                  minHeight: 10,
                  color: AppColors.blue,
                  backgroundColor: const Color(0xFFE6F0FB),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${_thousands((state.water * 1000).round())} mL bebidos${state.water * 1000 >= state.notif.waterGoalMl ? ' · Meta alcançada' : ''}',
                      style: const TextStyle(
                        color: AppColors.muted,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => showAddWaterSheet(context, state),
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('Registrar água'),
                  ),
                ],
              ),
            ],
          ),
        ),
        // Próximo lembrete de medicação (do check-up de hoje)
        if (state.medications.isNotEmpty)
          Builder(builder: (context) {
            final next = state.nextMedication;
            return AppCard(
              onTap: () => state.setTab(2),
              child: Row(
                children: [
                  const IconBubble(Icons.medication_outlined, color: AppColors.purple),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          next == null ? 'MEDICAÇÃO' : 'PRÓXIMO LEMBRETE',
                          style: const TextStyle(fontSize: 10, color: AppColors.muted, fontWeight: FontWeight.w700),
                        ),
                        Text(
                          next == null ? 'Tudo tomado hoje' : next.name,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        if (next != null)
                          Text(
                            '${next.dose} · ${next.type}',
                            style: const TextStyle(fontSize: 12, color: AppColors.muted),
                          ),
                      ],
                    ),
                  ),
                  if (next != null) ...[
                    Text(next.time, style: const TextStyle(fontWeight: FontWeight.w800)),
                    const SizedBox(width: 6),
                    TextButton(onPressed: () => state.toggleMedTaken(next.id), child: const Text('Tomei')),
                  ] else
                    const Icon(Icons.check_circle, color: AppColors.teal),
                ],
              ),
            );
          }),
      ],
    );
  }
}

class _Macro extends StatelessWidget {
  const _Macro(this.label, this.value, this.goal, this.color);
  final String label;
  final double value, goal;
  final Color color;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: const TextStyle(fontSize: 12, color: AppColors.muted),
              ),
            ),
            Text(
              '${value.round()}g / ${goal.round()}g',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
            ),
          ],
        ),
        const SizedBox(height: 3),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: goal == 0 ? 0.0 : (value / goal).clamp(0.0, 1.0).toDouble(),
            minHeight: 6,
            color: color,
            backgroundColor: color.withValues(alpha: .15),
          ),
        ),
      ],
    ),
  );
}

/// 1280 -> "1.280"
String _thousands(int n) =>
    n.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '.');

/// "Marina Costa" -> "Marina"
String _firstName(String full) {
  final parts = full.trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
  return parts.isEmpty ? 'tudo bem' : parts.first;
}
