import 'package:flutter/material.dart';
import '../analytics.dart';
import '../models.dart';
import '../app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/account_sheets.dart';
import 'edit_profile_screen.dart';
import 'terms_screen.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key, required this.state});
  final AppState state;

  static const _goals = [1500, 2000, 2500, 3000, 3500];

  /// Muda uma preferência de notificação e salva.
  void _setNotif(void Function(NotificationPrefs) change) {
    final d = state.notif.copy();
    change(d);
    state.saveNotif(d);
  }

  @override
  Widget build(BuildContext context) {
    final role = state.role;
    final patient = role == Role.patient;
    final p = state.profile;
    final parts = p.name.trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
    final initials = parts.isEmpty
        ? '?'
        : (parts.length == 1 ? parts.first[0] : '${parts.first[0]}${parts.last[0]}').toUpperCase();
    final details = patient
        ? [('Altura', p.detail1.isEmpty ? '—' : p.detail1), ('Peso atual', p.detail2.isEmpty ? '—' : p.detail2), ('Meta de peso', p.detail3.isEmpty ? '—' : p.detail3), ('IMC', bmiText(p.detail1, p.detail2)), ('Acompanhamento desde', _since(state.accountCreatedAt)),]
        : [('CRN', p.detail1.isEmpty ? '—' : p.detail1), ('Especialidade', p.detail2.isEmpty ? '—' : p.detail2), ('Pacientes ativos', '${state.activePatients}'), ('Atendimentos', p.detail3.isEmpty ? '—' : p.detail3),];

    return ListView(padding: const EdgeInsets.all(16), children: [
      const PageHeading(eyebrow: 'Conta', title: 'Meu perfil', subtitle: 'Mantenha seus dados e preferências atualizados.'),
      FilledButton(
        onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => EditProfileScreen(state: state))),
        child: const Text('Editar informações'),
      ),
      const SizedBox(height: 16),
      AppCard(
        padding: const EdgeInsets.all(20),
        child: Row(children: [
          InitialsAvatar(initials, radius: 36),
          const SizedBox(width: 16),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(p.name.isEmpty ? 'Sem nome' : p.name, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text(patient ? 'Paciente' : (p.detail1.isEmpty ? 'Nutricionista' : 'Nutricionista · CRN ${p.detail1}'), style: const TextStyle(fontSize: 12, color: AppColors.muted)),
              if ((patient && p.diabetes.isNotEmpty) || (!patient && p.detail2.isNotEmpty)) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(color: AppColors.mint, borderRadius: BorderRadius.circular(10)),
                child: Text(patient ? p.diabetes : p.detail2, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: AppColors.olive)),
                ),
              ],
            ]),
          ),
        ]),
      ),
      _InfoCard('Informações pessoais', [('E-mail', p.email), ('Telefone', formatPhone(p.phone)), ('Data de nascimento', p.birthDate), ('Cidade', p.city)]),
      _InfoCard(patient ? 'Dados de saúde' : 'Dados profissionais', details),
      AppCard(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Eyebrow('Preferências'),
          const SizedBox(height: 2),
          const Text('Configurações', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
          if (patient) ...[
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Lembretes de refeição', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
              subtitle: const Text('Avisar no horário de cada refeição do seu plano.'),
              value: state.notif.meals,
              onChanged: (v) => _setNotif((d) => d.meals = v),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Lembretes de medicação', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
              subtitle: const Text('Avisar na hora dos medicamentos, vitaminas e suplementos.'),
              value: state.notif.medication,
              onChanged: (v) => _setNotif((d) => d.medication = v),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Lembrete de água', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
              subtitle: const Text('Avisar se nenhuma água for registrada no período.'),
              trailing: DropdownButton<String>(
                value: state.notif.waterInterval,
                underline: const SizedBox.shrink(),
                items: const [
                  DropdownMenuItem(value: '1', child: Text('1 h')),
                  DropdownMenuItem(value: '2', child: Text('2 h')),
                  DropdownMenuItem(value: '3', child: Text('3 h')),
                  DropdownMenuItem(value: '4', child: Text('4 h')),
                  DropdownMenuItem(value: '0', child: Text('Desligado')),
                ],
                onChanged: (v) => _setNotif((d) => d.waterInterval = v ?? d.waterInterval),
              ),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Meta diária de água', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
              trailing: DropdownButton<int>(
                value: _goals.contains(state.notif.waterGoalMl) ? state.notif.waterGoalMl : 2500,
                underline: const SizedBox.shrink(),
                items: [for (final g in _goals) DropdownMenuItem(value: g, child: Text('$g mL'))],
                onChanged: (v) => _setNotif((d) => d.waterGoalMl = v ?? d.waterGoalMl),
              ),
            ),
          ],
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Novas mensagens', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
            subtitle: const Text('Avisar quando houver uma nova mensagem da equipe.'),
            value: state.setting(role, 'messages'),
            onChanged: (_) => state.toggleSetting(role, 'messages'),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Resumo semanal', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
            subtitle: const Text('Receber um resumo da evolução toda segunda-feira.'),
            value: state.setting(role, 'weekly'),
            onChanged: (_) => state.toggleSetting(role, 'weekly'),
          ),
        ]),
      ),
      const SizedBox(height: 8),
      OutlinedButton.icon(
        onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const TermsScreen())),
        icon: const Icon(Icons.description_outlined, size: 18),
        label: const Text('Termos de uso e privacidade'),
      ),
      const SizedBox(height: 8),
      OutlinedButton(
        style: OutlinedButton.styleFrom(foregroundColor: AppColors.danger, side: const BorderSide(color: Color(0xFFF0D8D2)), backgroundColor: const Color(0xFFFFF3F0)),
        onPressed: state.logout,
        child: const Text('Sair do perfil'),
      ),
      const SizedBox(height: 8),
      TextButton(
        style: TextButton.styleFrom(foregroundColor: AppColors.danger),
        onPressed: () => confirmDeleteAccount(context, state),
        child: const Text('Excluir minha conta'),
      ),
      const SizedBox(height: 16),
    ]);
  }
}

/// Data de criação da conta, como dd/mm/aaaa.
String _since(DateTime? d) => d == null
    ? '—'
    : '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

class _InfoCard extends StatelessWidget {
  const _InfoCard(this.title, this.rows);
  final String title;
  final List<(String, String)> rows;
  @override
  Widget build(BuildContext context) => AppCard(
        padding: const EdgeInsets.all(20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Eyebrow(title),
          const SizedBox(height: 6),
          for (final r in rows) ...[
            const Divider(height: 20),
            Text(r.$1, style: const TextStyle(fontSize: 11, color: AppColors.muted)),
            const SizedBox(height: 2),
            Text(r.$2, style: const TextStyle(fontWeight: FontWeight.w700)),
          ],
        ]),
      );
}
