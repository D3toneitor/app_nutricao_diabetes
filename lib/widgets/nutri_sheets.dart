import '../models.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../clinic_repository.dart';
import '../app_state.dart';
import '../theme.dart';
import 'common.dart';

const _wd = ['Segunda', 'Terça', 'Quarta', 'Quinta', 'Sexta', 'Sábado', 'Domingo'];
const _mo = [
  'janeiro', 'fevereiro', 'março', 'abril', 'maio', 'junho',
  'julho', 'agosto', 'setembro', 'outubro', 'novembro', 'dezembro',
];

String ptDate(DateTime d) => '${_wd[d.weekday - 1]}, ${d.day} de ${_mo[d.month - 1]}';

String _dateKey(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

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
void showAppointmentsSheet(BuildContext context, AppState state) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => AnimatedBuilder(
      animation: state,
      builder: (context, _) {
        final list = List<Consulta>.from(state.appointments)
          ..sort((a, b) {
            final byDate = a.date.compareTo(b.date);
            if (byDate != 0) return byDate;
            return a.time.compareTo(b.time);
          });

        return Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(child: _Title('Agenda', 'Calendário de consultas')),
                    FilledButton.icon(
                      onPressed: () => showAddAppointmentSheet(context, state),
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('Nova consulta'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (list.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: Center(
                      child: Text(
                        'Nenhuma consulta agendada no momento.',
                        style: TextStyle(color: AppColors.muted, fontSize: 13),
                      ),
                    ),
                  )
                else
                  for (var i = 0; i < list.length; i++) ...[
                    if (i == 0 || _dateKey(list[i - 1].date) != _dateKey(list[i].date))
                      Padding(
                        padding: const EdgeInsets.only(top: 10, bottom: 4),
                        child: Text(
                          ptDate(list[i].date),
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: AppColors.teal,
                          ),
                        ),
                      ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Text(
                        list[i].time,
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                      ),
                      title: Text(
                        list[i].patientName,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(list[i].typeLabel),
                    ),
                  ],
              ],
            ),
          ),
        );
      },
    ),
  );
}

// ---------- Adicionar consulta ----------
void showAddAppointmentSheet(BuildContext context, AppState state) =>
    _sheet(context, _AddAppointmentForm(state: state));

class _AddAppointmentForm extends StatefulWidget {
  const _AddAppointmentForm({required this.state});
  final AppState state;

  @override
  State<_AddAppointmentForm> createState() => _AddAppointmentFormState();
}

class _AddAppointmentFormState extends State<_AddAppointmentForm> {
  static const _types = [
    'Primeira consulta',
    'Retorno',
    'Acompanhamento',
    'Ajuste de plano',
  ];

  final _formKey = GlobalKey<FormState>();
  DateTime _selectedDate = DateTime.now();
  TimeOfDay _selectedTime = const TimeOfDay(hour: 9, minute: 0);
  String? _selectedPatient;
  String _selectedType = 'Primeira consulta';

  @override
  void initState() {
    super.initState();
    if (widget.state.patients.isNotEmpty) {
      _selectedPatient = widget.state.patients.first.name;
    }
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 3),
    );
    if (picked != null) {
      setState(() => _selectedDate = picked);
    }
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _selectedTime,
    );
    if (picked != null) {
      setState(() => _selectedTime = picked);
    }
  }

  String _formatTime(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  String _formatShortDate(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

  @override
  Widget build(BuildContext context) {
    final patientNames = widget.state.patients.map((p) => p.name).toList();

    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _Title('Novo agendamento', 'Adicionar consulta'),
          Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: _pickDate,
                  child: InputDecorator(
                    decoration: const InputDecoration(
                      labelText: 'Data',
                      prefixIcon: Icon(Icons.calendar_today_outlined, size: 18),
                    ),
                    child: Text(_formatShortDate(_selectedDate)),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: InkWell(
                  onTap: _pickTime,
                  child: InputDecorator(
                    decoration: const InputDecoration(
                      labelText: 'Hora',
                      prefixIcon: Icon(Icons.schedule, size: 18),
                    ),
                    child: Text(_formatTime(_selectedTime)),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            value: patientNames.contains(_selectedPatient) ? _selectedPatient : null,
            decoration: const InputDecoration(labelText: 'Paciente'),
            hint: const Text('Selecione um paciente'),
            items: [
              for (final name in patientNames)
                DropdownMenuItem(value: name, child: Text(name)),
            ],
            validator: (v) => (v == null || v.isEmpty) ? 'Selecione um paciente' : null,
            onChanged: (v) => setState(() => _selectedPatient = v),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            value: _selectedType,
            decoration: const InputDecoration(labelText: 'Tipo de consulta'),
            items: [
              for (final t in _types)
                DropdownMenuItem(value: t, child: Text(t)),
            ],
            onChanged: (v) {
              if (v != null) setState(() => _selectedType = v);
            },
          ),
          const SizedBox(height: 18),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancelar'),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: () {
                  if (!_formKey.currentState!.validate()) return;
                  widget.state.addAppointment(
                    Consulta(
                      id: DateTime.now().millisecondsSinceEpoch,
                      patientName: _selectedPatient!,
                      date: DateTime(_selectedDate.year, _selectedDate.month, _selectedDate.day),
                      time: _formatTime(_selectedTime),
                      typeLabel: _selectedType,
                    ),
                  );
                  Navigator.pop(context);
                },
                child: const Text('Salvar consulta'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Paciente em alerta: marcado como Atenção, ou última glicemia fora da faixa
/// que a nutricionista definiu para ele.
bool _isAlert(Patient p) =>
    p.status.toLowerCase().contains('aten') ||
    (p.glucose > 0 && (p.glucose > p.glicMax || p.glucose < p.glicMin));

// ---------- Pacientes que precisam de atenção ----------
void showAttentionSheet(BuildContext context, AppState state) {
  final attentionPatients = state.patients
      .where((p) => _isAlert(p))
      .toList();

  _sheet(
    context,
    Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const _Title('Atenção', 'Pacientes que precisam de atenção'),
      if (attentionPatients.isEmpty)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 16),
          child: Text('Nenhum paciente em alerta no momento.', style: TextStyle(color: AppColors.muted, fontSize: 13)),
        )
      else
        for (final p in attentionPatients)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: InitialsAvatar(p.initials),
            title: Text(p.name, style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text(
              (p.glucose > p.glicMax || (p.glucose > 0 && p.glucose < p.glicMin))
                  ? 'Última glicemia: ${p.glucose} mg/dL (${p.glucose > p.glicMax ? 'acima' : 'abaixo'} da meta ${p.glicMin}–${p.glicMax})'
                  : p.condition,
            ),
          ),
    ]),
  );
}

// ---------- Sino: alertas clínicos ----------
int clinicalAlertCountFor(AppState state) => state.patients
    .where((p) => _isAlert(p))
    .length;

void showClinicalAlertsSheet(BuildContext context, AppState state) {
  final alerts = state.patients
      .where((p) => _isAlert(p))
      .toList();

  _sheet(
    context,
    Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const _Title('Central clínica', 'Alertas de pacientes'),
      if (alerts.isEmpty)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 16),
          child: Text('Sem alertas clínicos pendentes.', style: TextStyle(color: AppColors.muted, fontSize: 13)),
        )
      else
        for (final p in alerts)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: InitialsAvatar(p.initials),
            title: Text(p.name, style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Alerta clínico', style: TextStyle(color: AppColors.warn, fontWeight: FontWeight.w700)),
              Text(p.glucose > 0 ? 'Glicemia registrada: ${p.glucose} mg/dL' : p.condition),
            ]),
            trailing: TextButton(
              onPressed: () {
                Navigator.pop(context);
                state.openChat(p.name);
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
        const SizedBox(height: 12),
        _LinkBox(c),
        const SizedBox(height: 16),
        Row(mainAxisAlignment: MainAxisAlignment.end, children: [
          OutlinedButton.icon(onPressed: () => _copy(context, c, 'Código copiado.'), icon: const Icon(Icons.copy, size: 16), label: const Text('Copiar código')),
          const SizedBox(width: 8),
          FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Concluir')),
        ]),
      ]);
}

Future<void> _copy(BuildContext context, String text, String msg) async {
  await Clipboard.setData(ClipboardData(text: text));
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }
}

/// Link que abre o app/site já no cadastro, com o código preenchido.
class _LinkBox extends StatelessWidget {
  const _LinkBox(this.code);
  final String code;
  @override
  Widget build(BuildContext context) {
    final link = ClinicRepository.inviteLink(code);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(border: Border.all(color: AppColors.mint, width: 2), borderRadius: BorderRadius.circular(12)),
      child: Row(children: [
        const Icon(Icons.link, size: 18, color: AppColors.teal),
        const SizedBox(width: 8),
        Expanded(child: SelectableText(link, style: const TextStyle(fontSize: 12))),
        IconButton(
          tooltip: 'Copiar link',
          icon: const Icon(Icons.copy, size: 18),
          onPressed: () => _copy(context, link, 'Link copiado.'),
        ),
      ]),
    );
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
      const Text('O paciente ainda não criou a conta. Passe o código ou o link abaixo para ele.', style: TextStyle(fontSize: 12, color: AppColors.muted)),
      const SizedBox(height: 12),
      _LinkBox(code),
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
        FilledButton.icon(onPressed: () => _copy(context, code, 'Código copiado.'), icon: const Icon(Icons.copy, size: 16), label: const Text('Copiar código')),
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
