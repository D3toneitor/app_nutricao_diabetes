import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../app_state.dart';
import '../clinic_repository.dart';
import '../models.dart';
import '../theme.dart';
import 'common.dart';

const _wd = ['Segunda', 'Terça', 'Quarta', 'Quinta', 'Sexta', 'Sábado', 'Domingo'];
const _mo = ['janeiro', 'fevereiro', 'março', 'abril', 'maio', 'junho', 'julho', 'agosto', 'setembro', 'outubro', 'novembro', 'dezembro'];
String ptDate(DateTime d) => '${_wd[d.weekday - 1]}, ${d.day} de ${_mo[d.month - 1]}';

Future<void> _sheet(BuildContext context, Widget child) => showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(ctx).viewInsets.bottom),
        child: SingleChildScrollView(child: child),
      ),
    );

class _Title extends StatelessWidget {
  const _Title(this.eyebrow, this.title);
  final String eyebrow, title;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Eyebrow(eyebrow),
          const SizedBox(height: 4),
          Text(title, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
        ]),
      );
}

// ---------- Calendário de consultas ----------
void showAppointmentsSheet(BuildContext context) {
  final today = DateTime.now();
  final items = [
    (1, '09:00', 'Marina Costa', 'Retorno'),
    (1, '14:30', 'Rafael Mendes', 'Primeira consulta'),
    (2, '10:00', 'Clara Oliveira', 'Acompanhamento'),
    (3, '08:30', 'Paulo Nunes', 'Retorno'),
    (3, '16:00', 'Marina Costa', 'Ajuste de plano'),
    (4, '11:00', 'Rafael Mendes', 'Acompanhamento'),
  ];
  _sheet(
    context,
    Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const _Title('Agenda', 'Calendário de consultas'),
      for (var i = 0; i < items.length; i++) ...[
        if (i == 0 || items[i - 1].$1 != items[i].$1)
          Padding(
            padding: const EdgeInsets.only(top: 10, bottom: 4),
            child: Text(ptDate(today.add(Duration(days: items[i].$1))), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.teal)),
          ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Text(items[i].$2, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
          title: Text(items[i].$3, style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text(items[i].$4),
        ),
      ],
    ]),
  );
}

// ---------- Pacientes que precisam de atenção ----------
void showAttentionSheet(BuildContext context) {
  const rows = [
    ('CO', 'Clara Oliveira', 'Glicemia de 164 mg/dL, acima da meta definida.'),
    ('RM', 'Rafael Mendes', 'Não registra refeições há 3 dias.'),
    ('PN', 'Paulo Nunes', 'Adesão ao plano caiu para 58% nesta semana.'),
  ];
  _sheet(
    context,
    Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const _Title('Atenção', 'Pacientes que precisam de atenção'),
      for (final r in rows)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: InitialsAvatar(r.$1),
          title: Text(r.$2, style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text(r.$3),
        ),
    ]),
  );
}

// ---------- Sino: alertas clínicos ----------
const clinicalAlertCount = 3;

void showClinicalAlertsSheet(BuildContext context, AppState state) {
  const alerts = [
    ('CO', 'Clara Oliveira', 'Pico de Glicemia', '164 mg/dL após o almoço'),
    ('RM', 'Rafael Mendes', 'Baixo Consumo de Água', 'Apenas 500 ml registrados hoje'),
    ('PN', 'Paulo Nunes', 'Pouca Ingestão de Alimentos', 'Nenhuma refeição registrada desde ontem'),
  ];
  _sheet(
    context,
    Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const _Title('Central clínica', 'Alertas de pacientes'),
      for (final a in alerts)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: InitialsAvatar(a.$1),
          title: Text(a.$2, style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(a.$3, style: const TextStyle(color: AppColors.warn, fontWeight: FontWeight.w700)),
            Text(a.$4),
          ]),
          trailing: TextButton(
            onPressed: () {
              Navigator.pop(context);
              state.openChat(a.$2);
            },
            child: const Text('Abrir chat'),
          ),
        ),
    ]),
  );
}

// ---------- Adicionar paciente (gera o código de cadastro) ----------
void showAddPatientSheet(BuildContext context, AppState state) => _sheet(context, _AddPatientForm(state: state));

class _AddPatientForm extends StatefulWidget {
  const _AddPatientForm({required this.state});
  final AppState state;
  @override
  State<_AddPatientForm> createState() => _AddPatientFormState();
}

class _AddPatientFormState extends State<_AddPatientForm> {
  final _key = GlobalKey<FormState>();
  final name = TextEditingController();
  late final code = TextEditingController(text: ClinicRepository.generateCode());
  bool saving = false;
  String? created; // código criado: mostra a tela de sucesso
  String? error;

  @override
  void dispose() { name.dispose(); code.dispose(); super.dispose(); }

  Future<void> _create() async {
    if (!_key.currentState!.validate()) return;
    setState(() { saving = true; error = null; });
    final c = ClinicRepository.normalizeCode(code.text);
    final err = await widget.state.createInvite(code: c, patientName: name.text);
    if (!mounted) return;
    setState(() {
      saving = false;
      if (err == null) { created = c; } else { error = err; }
    });
  }

  @override
  Widget build(BuildContext context) => created != null ? _done(context, created!) : _form(context);

  Widget _form(BuildContext context) => Form(
        key: _key,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const _Title('Novo registro', 'Adicionar novo paciente'),
          TextFormField(
            controller: name,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Nome do paciente', hintText: 'Ex.: João da Silva'),
            validator: (v) => (v ?? '').trim().isEmpty ? 'Obrigatório' : null,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: code,
            textCapitalization: TextCapitalization.characters,
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9]')), LengthLimitingTextInputFormatter(6)],
            decoration: InputDecoration(
              labelText: 'Código de cadastro',
              helperText: '6 letras ou números. Pode trocar pelo que preferir.',
              suffixIcon: IconButton(
                tooltip: 'Gerar outro',
                icon: const Icon(Icons.refresh),
                onPressed: () => setState(() => code.text = ClinicRepository.generateCode()),
              ),
            ),
            validator: (v) => ClinicRepository.validCodeFormat(ClinicRepository.normalizeCode(v ?? '')) ? null : 'Use exatamente 6 letras ou números',
          ),
          const SizedBox(height: 12),
          const Text('O paciente digita este código ao criar a conta. Vale por 7 dias e só pode ser usado uma vez.', style: TextStyle(fontSize: 12, color: AppColors.muted)),
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(error!, style: const TextStyle(fontSize: 12, color: AppColors.danger)),
            ),
          const SizedBox(height: 16),
          Row(mainAxisAlignment: MainAxisAlignment.end, children: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
            const SizedBox(width: 8),
            FilledButton(onPressed: saving ? null : _create, child: Text(saving ? 'Criando...' : 'Criar código')),
          ]),
        ]),
      );

  Widget _done(BuildContext context, String c) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const _Title('Tudo certo', 'Código criado'),
        _CodeBox(c),
        const SizedBox(height: 12),
        Text('Passe este código para ${name.text.trim()}. Ele vale por 7 dias e só pode ser usado uma vez.', style: const TextStyle(fontSize: 12, color: AppColors.muted)),
        const SizedBox(height: 16),
        Row(mainAxisAlignment: MainAxisAlignment.end, children: [
          OutlinedButton.icon(onPressed: () => _copy(context, c), icon: const Icon(Icons.copy, size: 16), label: const Text('Copiar')),
          const SizedBox(width: 8),
          FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Concluir')),
        ]),
      ]);
}

Future<void> _copy(BuildContext context, String code) async {
  await Clipboard.setData(ClipboardData(text: code));
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Código copiado.')));
  }
}

class _CodeBox extends StatelessWidget {
  const _CodeBox(this.code);
  final String code;
  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 18),
        decoration: BoxDecoration(color: AppColors.mint, borderRadius: BorderRadius.circular(14)),
        child: Center(
          child: SelectableText(code, style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w800, letterSpacing: 6, color: AppColors.deep)),
        ),
      );
}

// ---------- Convite que ainda não foi usado ----------
void showInviteSheet(BuildContext context, AppState state, Patient p) =>
    _sheet(context, _InviteDetail(state: state, patient: p));

class _InviteDetail extends StatelessWidget {
  const _InviteDetail({required this.state, required this.patient});
  final AppState state;
  final Patient patient;
  @override
  Widget build(BuildContext context) {
    final code = patient.inviteCode ?? '';
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _Title('Aguardando cadastro', patient.name),
      _CodeBox(code),
      const SizedBox(height: 12),
      const Text('O paciente ainda não criou a conta. Passe este código para ele digitar no cadastro.', style: TextStyle(fontSize: 12, color: AppColors.muted)),
      const SizedBox(height: 16),
      Row(mainAxisAlignment: MainAxisAlignment.end, children: [
        TextButton(
          onPressed: () async {
            final err = await state.deletePatient(patient);
            if (!context.mounted) return;
            Navigator.pop(context);
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err ?? 'Convite cancelado.')));
          },
          child: const Text('Cancelar convite', style: TextStyle(color: AppColors.danger)),
        ),
        const SizedBox(width: 8),
        FilledButton.icon(onPressed: () => _copy(context, code), icon: const Icon(Icons.copy, size: 16), label: const Text('Copiar')),
      ]),
    ]);
  }
}

// ---------- Excluir paciente ----------
/// Pergunta antes de excluir. Se [closeScreen] for true, fecha a tela de detalhes depois.
Future<void> confirmDeletePatient(BuildContext context, AppState state, Patient p, {bool closeScreen = false}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('Excluir ${p.name}?'),
      content: const Text('O paciente perde o acesso e a conta é apagada. Para voltar, ele precisará de um novo código. Isso não pode ser desfeito.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Excluir'),
        ),
      ],
    ),
  );
  if (ok != true || !context.mounted) return;
  final err = await state.deletePatient(p);
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err ?? '${p.name} foi excluído.')));
  if (err == null && closeScreen) Navigator.of(context).pop();
}
