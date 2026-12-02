import 'dart:async';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/material.dart';
import '../app_state.dart';
import '../auth_service.dart';
import '../clinic_repository.dart';
import '../theme.dart';
import '../widgets/common.dart';

typedef _Contact = ({String name, String initials, String preview, String time, int unread, String? uid});
typedef _Resumo = ({String preview, String time, int unread});

class _Msg {
  _Msg(this.fromMe, this.text, this.time);
  final bool fromMe;
  final String text, time;
}

/// Mensagens. Com o Supabase ligado, as conversas são reais: a nutricionista fala
/// com os pacientes que se cadastraram com o código dela, e o paciente fala com a
/// sua nutricionista. Sem o Supabase, continua a demonstração de antes.
class MessagesScreen extends StatefulWidget {
  const MessagesScreen({super.key, required this.state});
  final AppState state;
  @override
  State<MessagesScreen> createState() => _MessagesScreenState();
}

class _MessagesScreenState extends State<MessagesScreen> {
  String selected = ''; // nome do contato aberto ('' = lista de conversas)
  String? selectedUid; // id do contato aberto (só com Supabase)
  String _lastTarget = '';
  String search = '';
  final input = TextEditingController();
  final scroll = ScrollController();
  Timer? _timer;
  bool sending = false;
  String? error;

  bool get remote => AuthService.enabled;

  // ---- modo demonstração (sem Supabase): igual ao que existia ----
  late final List<_Msg> localMessages = widget.state.role == Role.patient
      ? [_Msg(false, 'Olá, Marina! Como você se sentiu com o novo plano alimentar?', '09:34'), _Msg(true, 'Olá! Estou me adaptando bem. Gostei muito das opções de lanche.', '09:41')]
      : [_Msg(false, 'Olá, doutora! Estou me adaptando bem ao novo plano.', '09:34'), _Msg(true, 'Que bom! Vi que seus registros de glicose também estão ótimos.', '09:41')];

  List<_Contact> get _demoContacts => widget.state.role == Role.patient
      ? [
          (name: 'Dra. Ana Lima', initials: 'AL', preview: 'Que bom! Até amanhã.', time: '09:41', unread: 1, uid: null),
          (name: 'Equipe Nutri+', initials: 'EQ', preview: 'Seu relatório está disponível.', time: 'Ontem', unread: 0, uid: null),
        ]
      : [
          (name: 'Marina Costa', initials: 'MC', preview: 'Estou me adaptando bem ao novo plano.', time: '09:41', unread: 2, uid: null),
          (name: 'Clara Oliveira', initials: 'CO', preview: 'Enviei meus registros da semana.', time: '08:20', unread: 1, uid: null),
          (name: 'Rafael Mendes', initials: 'RM', preview: 'Obrigado pelas novas orientações.', time: 'Ontem', unread: 0, uid: null),
          (name: 'Paulo Nunes', initials: 'PN', preview: 'Podemos ajustar o jantar?', time: 'Seg', unread: 0, uid: null),
        ];

  // ---- modo real (Supabase) ----
  List<_Msg> messages = [];
  final Map<String, _Resumo> resumos = {};

  List<_Contact> get contacts {
    if (!remote) return _demoContacts;
    return [
      for (final c in widget.state.chatContacts)
        (
          name: c.name,
          initials: _initials(c.name),
          preview: resumos[c.uid]?.preview ?? 'Nenhuma mensagem ainda.',
          time: resumos[c.uid]?.time ?? '',
          unread: resumos[c.uid]?.unread ?? 0,
          uid: c.uid,
        ),
    ];
  }

  @override
  void initState() {
    super.initState();
    if (!remote) {
      if (widget.state.role == Role.patient) selected = contacts.first.name;
      return;
    }
    if (widget.state.role == Role.nutritionist) {
      widget.state.reloadPatients(); // pacientes que acabaram de se cadastrar
    } else if (widget.state.chatContacts.length == 1) {
      final c = widget.state.chatContacts.first;
      selected = c.name;
      selectedUid = c.uid;
      _loadMessages(scrollToEnd: true);
    }
    _refreshSummaries();
    _timer = Timer.periodic(const Duration(seconds: 5), (_) => _tick());
  }

  @override
  void dispose() {
    _timer?.cancel();
    input.dispose();
    scroll.dispose();
    super.dispose();
  }

  static String _initials(String name) => name
      .split(' ')
      .where((p) => p.isNotEmpty)
      .map((p) => p[0])
      .take(2)
      .join()
      .toUpperCase();

  static String _hm(DateTime d) => '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  static String _dm(DateTime d) => '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';
  static bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

  /// Para a lista de conversas: hora, "Ontem" ou dia/mês.
  static String _fmtList(Object? iso) {
    final d = DateTime.tryParse('$iso')?.toLocal();
    if (d == null) return '';
    final now = DateTime.now();
    if (_sameDay(d, now)) return _hm(d);
    if (_sameDay(d, now.subtract(const Duration(days: 1)))) return 'Ontem';
    return _dm(d);
  }

  /// Para o balão da mensagem: hora (hoje) ou dia/mês + hora.
  static String _fmtBubble(Object? iso) {
    final d = DateTime.tryParse('$iso')?.toLocal();
    if (d == null) return '';
    return _sameDay(d, DateTime.now()) ? _hm(d) : '${_dm(d)} ${_hm(d)}';
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (scroll.hasClients) scroll.animateTo(scroll.position.maxScrollExtent, duration: const Duration(milliseconds: 200), curve: Curves.easeOut);
    });
  }

  // ---------------- dados reais ----------------
  Future<void> _tick() async {
    if (!mounted) return;
    if (selected.isEmpty) {
      await _refreshSummaries();
    } else {
      await _loadMessages();
    }
  }

  Future<void> _refreshSummaries() async {
    final me = AuthService.user?.id;
    if (me == null) return;
    try {
      final rows = await ClinicRepository.recentMessages(); // da mais nova para a mais antiga
      final map = <String, _Resumo>{};
      for (final r in rows) {
        final de = r['de_id'] as String;
        final para = r['para_id'] as String;
        final other = de == me ? para : de;
        final naoLida = para == me && r['lida_em'] == null ? 1 : 0;
        final atual = map[other];
        if (atual == null) {
          map[other] = (
            preview: '${de == me ? 'Você: ' : ''}${r['texto']}',
            time: _fmtList(r['criado_em']),
            unread: naoLida,
          );
        } else if (naoLida > 0) {
          map[other] = (preview: atual.preview, time: atual.time, unread: atual.unread + 1);
        }
      }
      if (!mounted) return;
      setState(() {
        resumos
          ..clear()
          ..addAll(map);
      });
    } catch (e) {
      debugPrint('[Mensagens] resumo falhou: $e');
    }
  }

  void _open(_Contact c) {
    if (!remote) {
      setState(() => selected = c.name);
      return;
    }
    setState(() {
      selected = c.name;
      selectedUid = c.uid;
      messages = [];
      error = null;
    });
    _loadMessages(scrollToEnd: true);
  }

  Future<void> _loadMessages({bool scrollToEnd = false}) async {
    final other = selectedUid;
    final me = AuthService.user?.id;
    if (other == null || me == null) return;
    try {
      final rows = await ClinicRepository.listMessages(other);
      if (!mounted || selectedUid != other) return; // trocou de conversa no meio
      final list = [
        for (final r in rows) _Msg(r['de_id'] == me, '${r['texto']}', _fmtBubble(r['criado_em'])),
      ];
      final mudou = list.length != messages.length;
      setState(() {
        messages = list;
        error = null;
      });
      if (mudou || scrollToEnd) _scrollToEnd();
      if (rows.any((r) => r['para_id'] == me && r['lida_em'] == null)) {
        ClinicRepository.markRead(other);
      }
    } catch (e) {
      debugPrint('[Mensagens] carregar falhou: $e');
      if (mounted) setState(() => error = 'Não foi possível atualizar a conversa.');
    }
  }

  Future<void> _send() async {
    final t = input.text.trim();
    if (t.isEmpty) return;
    if (!remote) {
      setState(() => localMessages.add(_Msg(true, t, 'Agora')));
      input.clear();
      _scrollToEnd();
      return;
    }
    final to = selectedUid;
    if (to == null || sending) return;
    setState(() {
      sending = true;
      error = null;
    });
    final err = await ClinicRepository.sendMessage(to, t);
    if (!mounted) return;
    setState(() {
      sending = false;
      if (err != null) error = err;
    });
    if (err != null) return;
    input.clear();
    await _loadMessages(scrollToEnd: true);
  }

  // ---------------- telas ----------------
  @override
  Widget build(BuildContext context) {
    final target = widget.state.messageTarget;
    if (target.isNotEmpty && target != _lastTarget) {
      _lastTarget = target;
      selected = target;
      if (remote) {
        final achados = widget.state.chatContacts.where((x) => x.name == target);
        selectedUid = achados.isEmpty ? null : achados.first.uid;
        messages = [];
        if (selectedUid != null) {
          WidgetsBinding.instance.addPostFrameCallback((_) => _loadMessages(scrollToEnd: true));
        }
      }
    } else if (target.isEmpty) {
      _lastTarget = '';
    }
    return selected.isEmpty ? _inbox() : _conversation();
  }

  Widget _inbox() {
    final all = contacts;
    final list = all.where((c) => c.name.toLowerCase().contains(search.toLowerCase())).toList();
    final unread = all.where((c) => c.unread > 0).length;
    final vazio = remote && all.isEmpty;
    return ListView(padding: const EdgeInsets.all(16), children: [
      PageHeading(
        eyebrow: 'Atendimento',
        title: 'Mensagens',
        subtitle: widget.state.role == Role.patient ? 'Converse com sua equipe de cuidado.' : 'Selecione uma conversa para falar com o paciente.',
      ),
      Card(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Todas as mensagens', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              Text('$unread conversas não lidas', style: const TextStyle(fontSize: 11, color: AppColors.muted)),
              const SizedBox(height: 12),
              TextField(
                onChanged: (v) => setState(() => search = v),
                decoration: const InputDecoration(prefixIcon: Icon(Icons.search, size: 18), hintText: 'Buscar conversa', isDense: true),
              ),
            ]),
          ),
          const Divider(height: 1),
          if (vazio)
            Padding(
              padding: const EdgeInsets.all(20),
              child: Text(
                widget.state.role == Role.patient
                    ? 'Você ainda não está vinculado a uma nutricionista.'
                    : 'Você ainda não tem pacientes cadastrados. Crie um código em Pacientes > Adicionar paciente.',
                style: const TextStyle(color: AppColors.muted),
              ),
            ),
          for (final c in list)
            ListTile(
              leading: InitialsAvatar(c.initials),
              title: Text(c.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
              subtitle: Text(c.preview, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
              trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text(c.time, style: const TextStyle(fontSize: 10, color: AppColors.muted)),
                if (c.unread > 0)
                  Container(
                    margin: const EdgeInsets.only(top: 4),
                    width: 18,
                    height: 18,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(color: AppColors.teal, shape: BoxShape.circle),
                    child: Text('${c.unread}', style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w800)),
                  ),
              ]),
              onTap: () => _open(c),
            ),
        ]),
      ),
    ]);
  }

  Widget _conversation() {
    final list = contacts;
    final c = list.firstWhere(
      (x) => x.name == selected,
      orElse: () => (name: selected, initials: selected.isEmpty ? '?' : selected[0], preview: '', time: '', unread: 0, uid: selectedUid),
    );
    final msgs = remote ? messages : localMessages;
    final semContato = remote && selectedUid == null; // ex.: nome que não é de um paciente real
    final maxW = MediaQuery.of(context).size.width * .75;
    return Column(children: [
      Container(
        color: Colors.white,
        padding: const EdgeInsets.fromLTRB(8, 4, 16, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          TextButton(
            onPressed: () {
              widget.state.messageTarget = '';
              setState(() {
                selected = '';
                selectedUid = null;
                messages = [];
                error = null;
              });
              if (remote) _refreshSummaries();
            },
            child: const Text('‹ Voltar para todas as mensagens'),
          ),
          Padding(
            padding: const EdgeInsets.only(left: 8),
            child: Row(children: [
              InitialsAvatar(c.initials),
              const SizedBox(width: 10),
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(c.name, style: const TextStyle(fontWeight: FontWeight.w800)),
                if (remote)
                  Text(widget.state.role == Role.patient ? 'Nutricionista' : 'Paciente', style: const TextStyle(fontSize: 11, color: AppColors.muted))
                else
                  const Row(children: [
                    CircleAvatar(radius: 3, backgroundColor: AppColors.teal),
                    SizedBox(width: 5),
                    Text('Online agora', style: TextStyle(fontSize: 11, color: AppColors.teal)),
                  ]),
              ]),
            ]),
          ),
        ]),
      ),
      const Divider(height: 1),
      Expanded(
        child: semContato
            ? const Center(child: Padding(padding: EdgeInsets.all(24), child: Text('Este contato não está entre os seus pacientes cadastrados.', textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted))))
            : ListView(controller: scroll, padding: const EdgeInsets.all(16), children: [
                if (remote && msgs.isEmpty)
                  const Center(child: Padding(padding: EdgeInsets.only(top: 24), child: Text('Nenhuma mensagem ainda. Escreva a primeira!', style: TextStyle(fontSize: 12, color: AppColors.muted))))
                else if (!remote)
                  const Center(child: Padding(padding: EdgeInsets.only(bottom: 14), child: Text('Hoje', style: TextStyle(fontSize: 11, color: AppColors.muted)))),
                for (final m in msgs)
                  Align(
                    alignment: m.fromMe ? Alignment.centerRight : Alignment.centerLeft,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: maxW),
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Column(crossAxisAlignment: m.fromMe ? CrossAxisAlignment.end : CrossAxisAlignment.start, children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            decoration: BoxDecoration(
                              color: m.fromMe ? AppColors.teal : Colors.white,
                              border: Border.all(color: m.fromMe ? AppColors.teal : AppColors.line),
                              borderRadius: BorderRadius.only(
                                topLeft: Radius.circular(m.fromMe ? 14 : 4),
                                topRight: Radius.circular(m.fromMe ? 4 : 14),
                                bottomLeft: const Radius.circular(14),
                                bottomRight: const Radius.circular(14),
                              ),
                            ),
                            child: Text(m.text, style: TextStyle(fontSize: 13, height: 1.5, color: m.fromMe ? Colors.white : AppColors.text)),
                          ),
                          Padding(padding: const EdgeInsets.only(top: 3), child: Text(m.time, style: const TextStyle(fontSize: 10, color: AppColors.muted))),
                        ]),
                      ),
                    ),
                  ),
              ]),
      ),
      if (error != null)
        Container(
          color: Colors.white,
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
          child: Text(error!, style: const TextStyle(fontSize: 11, color: AppColors.danger)),
        ),
      Container(
        color: Colors.white,
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
        child: Row(children: [
          Expanded(
            child: TextField(
              controller: input,
              enabled: !semContato,
              onSubmitted: (_) => _send(),
              decoration: const InputDecoration(hintText: 'Escreva uma mensagem...', isDense: true),
            ),
          ),
          const SizedBox(width: 8),
          IconButton.filled(
            style: IconButton.styleFrom(backgroundColor: AppColors.teal, foregroundColor: Colors.white),
            onPressed: (semContato || sending) ? null : _send,
            icon: const Icon(Icons.send_rounded, size: 18),
            tooltip: 'Enviar',
          ),
        ]),
      ),
    ]);
  }
}
