import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'data.dart';
import 'models.dart';
import 'auth_service.dart';
import 'clinic_repository.dart';
import 'nutrition.dart';

enum Role { patient, nutritionist }

String dateKey(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Equivale aos useState/localStorage do App() no React.
/// Qualquer mudança chama notifyListeners() e é salva no aparelho (shared_preferences).
class AppState extends ChangeNotifier {
  static const _storageKey = 'nutrimais_state_v1';
  SharedPreferences? _prefs;

  static Future<AppState> load() async {
    final s = AppState();
    s._prefs = await SharedPreferences.getInstance();
    s._restore();
    return s;
  }

  // ---- Sessão e navegação ----
  bool authenticated = false;
  Role role = Role.patient;
  int tab = 0;
  String messageTarget = ''; // contato a abrir na aba Mensagens

  // ---- Paciente ----
  double water = 0;
  bool confetti = false;
  final List<FoodLog> foodLogs = [];
  final List<GlucoseLog> glucoseLogs = initialGlucose();
  final List<Medication> medications = initialMedications();
  NotificationPrefs notif = NotificationPrefs();

  /// Faixa de glicemia definida pela nutricionista (padrão 70–140).
  int glucoseMin = 70;
  int glucoseMax = 140;

  /// Data de criação da conta (acompanhamento).
  DateTime? accountCreatedAt;

  /// Horário que o paciente escolheu para cada refeição (ex.: 'Almoço' -> '12:30').
  final Map<String, String> mealTimes = {};
  static const _defaultTimes = {
    'Café da manhã': '07:30',
    'Almoço': '12:00',
    'Lanche': '16:00',
    'Jantar': '19:30',
  };

  /// Horário da refeição: o escolhido pelo paciente, senão o padrão.
  String mealTime(String key, [String fallback = '']) =>
      mealTimes[key] ??
      (fallback.isNotEmpty && fallback != '00:00' ? fallback : (_defaultTimes[key] ?? fallback));

  void setMealTime(String key, String hhmm) {
    mealTimes[key] = hhmm;
    notifyListeners();
  }

  // ---- Nutricionista ----
  final List<Patient> patients = [...initialPatients];
  final Map<int, Map<String, DietEntry>> _diets = {};
  final List<Consulta> appointments = [];
  

  // ---- Perfis e configurações ----
  final Map<Role, ProfileInfo> profiles = {
    Role.patient: const ProfileInfo(
      name: '',
      email: '',
      phone: '',
      birthDate: '',
      city: '',
      detail1: '',
      detail2: '',
      detail3: '',
      diabetes: '',
    ),
    Role.nutritionist: const ProfileInfo(
      name: '',
      email: '',
      phone: '',
      birthDate: '',
      city: '',
      detail1: '',
      detail2: '',
      detail3: '',
    ),
  };
  final Map<String, Map<String, bool>> settings = {
    'patient': {'reminders': true, 'messages': true, 'weekly': false},
    'nutritionist': {'reminders': true, 'messages': true, 'weekly': false},
  };

  ProfileInfo get profile => profiles[role]!;

  // ---- Ações: sessão ----
  void authenticate(
    Role r, {
    bool creating = false,
    String name = '',
    String email = '',
    String phone = '',
    String birthDate = '',
    String city = '',
    String detail1 = '',
    String detail2 = '',
    String detail3 = '',
    String diabetes = '',
  }) {
    if (creating) {
      profiles[r] = profiles[r]!.copyWith(
        name: name,
        email: email,
        phone: phone,
        birthDate: birthDate,
        city: city,
        detail1: detail1,
        detail2: detail2,
        detail3: detail3,
        diabetes: diabetes,
      );
    }
    role = r;
    tab = 0;
    authenticated = true;
    notifyListeners();
  }

  void logout() {
    AuthService.signOut();
    if (AuthService.enabled) patients.clear(); // lista de pacientes não fica no aparelho
    nutritionistUid = null;
    nutritionistName = null;
    authenticated = false;
    role = Role.patient;
    tab = 0;
    messageTarget = '';
    notifyListeners();
  }

  void setRole(Role r) {
    role = r;
    tab = 0;
    messageTarget = '';
    notifyListeners();
  }

  void setTab(int i) {
    tab = i;
    messageTarget = '';
    notifyListeners();
    if (role == Role.patient && i <= 1) refreshPlan(); // dieta pode ter mudado
    if (role == Role.nutritionist && i == 0) reloadPatients();
  }

  /// Abre a aba Mensagens já na conversa com [name].
  void openChat(String name) {
    messageTarget = name;
    tab = role == Role.patient ? 3 : 1;
    notifyListeners();
  }

  //Adiciona consulta
  void addAppointment(Consulta c) {
    appointments.add(c);
    notifyListeners();
  }

  // ---- Ações: conta (Supabase) ----
  /// Cria a conta. O paciente só consegue com um código de convite criado pela
  /// nutricionista (o servidor confere de novo). Sem Supabase, cadastro local.
  Future<AuthResult> signUp(
    Role r, {
    required String name,
    required String email,
    required String password,
    String phone = '',
    String birthDate = '',
    String city = '',
    String inviteCode = '',
  }) async {
    debugPrint(
      '[Auth] signUp chamado. Supabase ${AuthService.enabled ? 'LIGADO' : 'DESLIGADO (cadastro só local, nada vai ao Supabase)'}',
    );
    notice = null;
    if (!AuthService.enabled) {
      authenticate(
        r,
        creating: true,
        name: name,
        email: email,
        phone: phone,
        birthDate: birthDate,
        city: city,
      );
      return const AuthResult(ok: true);
    }
    final code = ClinicRepository.normalizeCode(inviteCode);
    if (r == Role.patient) {
      if (!ClinicRepository.validCodeFormat(code)) {
        return const AuthResult(ok: false, message: 'O código de convite tem 6 letras ou números.');
      }
      final valid = await ClinicRepository.checkInvite(code);
      if (valid == null) {
        return const AuthResult(ok: false, message: 'Não foi possível validar o código. Verifique a internet.');
      }
      if (!valid) {
        return const AuthResult(
          ok: false,
          message: 'Código de convite inválido, vencido ou já usado. Peça um novo à sua nutricionista.',
        );
      }
    }
    final res = await AuthService.signUp(
      email: email,
      password: password,
      name: name,
      role: r == Role.patient ? 'paciente' : 'nutricionista',
      phone: phone,
      birthDate: birthDate,
      city: city,
      inviteCode: code,
    );
    if (res.ok && !res.needsConfirmation) {
      final uid = AuthService.user?.id;
      if (r == Role.patient && uid != null) {
        _wipePatientData(); // conta nova começa sem dados de outra pessoa
        dataOwner = uid;
      }
      await _loadRemoteData(r);
      authenticate(
        r,
        creating: true,
        name: name,
        email: email,
        phone: phone,
        birthDate: birthDate,
        city: city,
      );
    }
    return res;
  }

  /// Entra na conta. O papel (paciente/nutricionista) vem do banco; [fallbackRole] só vale sem Supabase.
  Future<AuthResult> signIn({
    required String email,
    required String password,
    Role? fallbackRole,
  }) async {
    debugPrint(
      '[Auth] signIn chamado. Supabase ${AuthService.enabled ? 'LIGADO' : 'DESLIGADO (login só local)'}',
    );
    notice = null;
    if (!AuthService.enabled) {
      authenticate(fallbackRole ?? role);
      return const AuthResult(ok: true);
    }
    final res = await AuthService.signIn(email: email, password: password);
    if (!res.ok) return res;
    final found = await _applyPerfil(fallbackRole ?? role);
    if (!found) {
      await AuthService.signOut();
      return const AuthResult(
        ok: false,
        message: 'Esta conta não existe mais. Se você é paciente, peça um novo código à sua nutricionista.',
      );
    }
    return res;
  }

  /// Chamar no main(): confere se ainda existe sessão no Supabase.
  Future<void> syncSession() async {
    if (!AuthService.enabled) return;
    if (!AuthService.hasSession) {
      if (authenticated) {
        authenticated = false;
        notifyListeners();
      }
      return;
    }
    final found = await _applyPerfil(role);
    if (!found) await _accountRemoved();
  }

  /// Lê o perfil no servidor e entra. Devolve false se a conta não existe mais.
  Future<bool> _applyPerfil(Role fallback) async {
    Map<String, dynamic>? p;
    var offline = false;
    try {
      p = await ClinicRepository.perfilStrict();
    } catch (e) {
      offline = true; // sem internet: segue com o que está salvo no aparelho
      debugPrint('[Auth] não foi possível ler o perfil: $e');
    }
    if (!offline && p == null) return false;
    var r = fallback;
    if (p != null) {
      r = p['papel'] == 'nutricionista' ? Role.nutritionist : Role.patient;
      String? nz(Object? v) => (v is String && v.trim().isNotEmpty) ? v : null;
      profiles[r] = profiles[r]!.copyWith(
        name: nz(p['nome']),
        email: nz(p['email']),
        phone: nz(p['telefone']),
        birthDate: nz(p['data_nascimento']),
        city: nz(p['cidade']),
        detail1: nz(p['detalhe1']),
        detail2: nz(p['detalhe2']),
        detail3: nz(p['detalhe3']),
        diabetes: nz(p['diabetes']),
      );
      if (r == Role.patient) _claimLocalData(p['id'] as String);
      _syncOldProfileUp(p, profiles[r]!);
      glucoseMin = (p['glicemia_min'] as num?)?.toInt() ?? glucoseMin;
      glucoseMax = (p['glicemia_max'] as num?)?.toInt() ?? glucoseMax;
      accountCreatedAt = DateTime.tryParse('${p['criado_em']}')?.toLocal() ?? accountCreatedAt;
    }
    await _loadRemoteData(r);
    authenticate(r);
    return true;
  }

  /// Contas antigas guardavam altura, peso, CRN etc. só no aparelho.
  /// Se o servidor ainda está vazio e o e-mail confere, envia o que está aqui.
  void _syncOldProfileUp(Map<String, dynamic> server, ProfileInfo local) {
    bool empty(Object? v) => !(v is String && v.trim().isNotEmpty);
    final serverEmpty = empty(server['detalhe1']) && empty(server['detalhe2']) &&
        empty(server['detalhe3']) && empty(server['diabetes']);
    final localHas = local.detail1.isNotEmpty || local.detail2.isNotEmpty ||
        local.detail3.isNotEmpty || local.diabetes.isNotEmpty;
    final sameAccount = (server['email'] as String? ?? '').toLowerCase() == AuthService.user?.email?.toLowerCase();
    if (serverEmpty && localHas && sameAccount) {
      ClinicRepository.updateMyProfile(local).catchError((e) => debugPrint('[Clinic] sync perfil: $e'));
    }
  }

  // ---- Esqueci a senha (DEMONSTRAÇÃO) ----
  /// Troca a senha direto, sem e-mail: só informa e-mail + nova senha.
  /// ATENÇÃO: só para demonstração. Em produção, a troca precisa de confirmação por e-mail.
  Future<AuthResult> requestPasswordReset(String email, String newPassword) =>
      AuthService.resetPasswordDemo(email, newPassword);

  // ---- Conta removida pela nutricionista ----
  /// Mensagem mostrada na tela de login (ex.: conta removida).
  String? notice;

  /// Id da conta dona dos dados guardados neste aparelho (refeições, glicemia...).
  String? dataOwner;

  /// Nutricionista do paciente (para a aba Mensagens).
  String? nutritionistUid;
  String? nutritionistName;

  /// Com quem a pessoa pode conversar (só com Supabase):
  /// nutricionista -> os pacientes que se cadastraram com o código dela;
  /// paciente -> a sua nutricionista.
  List<({String uid, String name})> get chatContacts {
    if (!AuthService.enabled) return const [];
    if (role == Role.nutritionist) {
      return [
        for (final p in patients)
          if (p.uid != null) (uid: p.uid!, name: p.name),
      ];
    }
    final u = nutritionistUid;
    return u == null ? const [] : [(uid: u, name: nutritionistName ?? 'Sua nutricionista')];
  }

  Future<void> _accountRemoved() async {
    await AuthService.signOut();
    _wipePatientData();
    dataOwner = null;
    nutritionistUid = null;
    nutritionistName = null;
    patients.clear();
    notice = 'Sua conta foi removida pela nutricionista. Para voltar, peça um novo código de convite.';
    authenticated = false;
    role = Role.patient;
    tab = 0;
    messageTarget = '';
    notifyListeners();
  }

  /// Limpa os dados do paciente guardados no aparelho (volta ao estado de app novo).
  void _wipePatientData() {
    foodLogs.clear();
    glucoseLogs
      ..clear()
      ..addAll(initialGlucose());
    medications
      ..clear()
      ..addAll(initialMedications());
    water = 0;
    confetti = false;
  }

  /// Se outra pessoa usou este aparelho antes, os dados dela são apagados.
  void _claimLocalData(String uid) {
    if (dataOwner != null && dataOwner != uid) _wipePatientData();
    dataOwner = uid;
  }

  // ---- Dados que vêm do servidor ----
  Future<void> _loadRemoteData(Role r) async {
    if (!AuthService.enabled) return;
    try {
      if (r == Role.patient) {
        await Nutrition.instance.setPlan(await ClinicRepository.loadPlan(AuthService.user!.id));
        // quem é a nutricionista dele (aba Mensagens)
        nutritionistUid = (await ClinicRepository.perfilStrict())?['nutricionista_id'] as String?;
        nutritionistName = nutritionistUid == null ? null : await ClinicRepository.nutritionistName(nutritionistUid!);
        await _pullPatientData(migrate: true); // glicemia e refeições registradas
      } else {
        await _loadPatients();
      }
    } catch (e) {
      debugPrint('[Clinic] não foi possível carregar os dados: $e');
      // paciente sem internet no 1º acesso: não mostra o plano de exemplo
      if (r == Role.patient && Nutrition.instance.usingExample) {
        await Nutrition.instance.setPlan(<String, List<PlanItem>>{});
      }
    }
  }

  DateTime? _lastPlanRefresh;

  /// Paciente: busca de novo a dieta (a nutricionista pode ter mudado).
  /// Também confere se a conta ainda existe.
  Future<void> refreshPlan({bool force = false}) async {
    if (!AuthService.enabled || role != Role.patient || !authenticated) return;
    final now = DateTime.now();
    if (!force && _lastPlanRefresh != null && now.difference(_lastPlanRefresh!).inSeconds < 20) return;
    _lastPlanRefresh = now;
    try {
      final perfil = await ClinicRepository.perfilStrict();
      if (perfil == null) {
        await _accountRemoved();
        return;
      }
      final newMin = (perfil['glicemia_min'] as num?)?.toInt() ?? glucoseMin;
      final newMax = (perfil['glicemia_max'] as num?)?.toInt() ?? glucoseMax;
      final limitsChanged = newMin != glucoseMin || newMax != glucoseMax;
      glucoseMin = newMin;
      glucoseMax = newMax;
      final plan = await ClinicRepository.loadPlan(AuthService.user!.id);
      if (await Nutrition.instance.setPlan(plan) || limitsChanged) notifyListeners();
    } catch (e) {
      debugPrint('[Clinic] refreshPlan falhou: $e');
    }
  }

  // ---- Nutricionista: pacientes, convites e dieta ----
  /// Pacientes com conta (os convites pendentes não contam).
  int get activePatients => patients.where((p) => p.inviteCode == null && p.status != 'Pendente').length;
  int get patientCount => activePatients;

  /// Consultas agendadas de segunda a domingo da semana atual.
  int get appointmentsThisWeek {
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day).subtract(Duration(days: now.weekday - 1));
    final end = start.add(const Duration(days: 7));
    return appointments.where((a) => !a.date.isBefore(start) && a.date.isBefore(end)).length;
  }

  static String _initialsOf(String name) => name
      .split(' ')
      .where((p) => p.isNotEmpty)
      .map((p) => p[0])
      .take(2)
      .join()
      .toUpperCase();

  static String _fmtDate(Object? iso) {
    final d = DateTime.tryParse('$iso')?.toLocal();
    if (d == null) return '—';
    return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
  }

  Patient _patientFromRow(Map<String, dynamic> r, GlucoseLog? lastGlucose) {
    final uid = r['id'] as String;
    final n = ((r['nome'] as String?) ?? '').trim();
    final shown = n.isEmpty ? ((r['email'] as String?) ?? 'Paciente') : n;
    String s(Object? v) => (v is String) ? v.trim() : '';
    final gMin = (r['glicemia_min'] as num?)?.toInt() ?? 70;
    final gMax = (r['glicemia_max'] as num?)?.toInt() ?? 140;
    final g = lastGlucose?.value ?? 0;
    final out = g > 0 && (g < gMin || g > gMax); // fora da faixa da nutricionista
    return Patient(
      id: uid.hashCode & 0x7fffffff,
      name: shown,
      initials: _initialsOf(shown),
      condition: s(r['diabetes']).isEmpty ? 'Paciente' : s(r['diabetes']),
      last: 'Cadastro em ${_fmtDate(r['criado_em'])}',
      glucose: g,
      status: out ? 'Atenção' : 'Ativo',
      uid: uid,
      glicMin: gMin,
      glicMax: gMax,
      height: s(r['detalhe1']),
      weight: s(r['detalhe2']),
      diabetes: s(r['diabetes']),
      createdAt: DateTime.tryParse('${r['criado_em']}')?.toLocal(),
    );
  }

  Patient _inviteAsPatient(Map<String, dynamic> r) {
    final code = r['codigo'] as String;
    final n = ((r['nome_paciente'] as String?) ?? '').trim();
    final shown = n.isEmpty ? 'Convite $code' : n;
    return Patient(
      id: code.hashCode & 0x7fffffff,
      name: shown,
      initials: _initialsOf(shown),
      condition: 'Aguardando cadastro',
      last: 'Código $code',
      glucose: 0,
      status: 'Pendente',
      inviteCode: code,
    );
  }

  Future<void> _loadPatients() async {
    final rows = await ClinicRepository.listPatients();
    final invites = await ClinicRepository.listInvites();
    Map<String, GlucoseLog> lastGlucose = {};
    try {
      lastGlucose = await ClinicRepository.lastGlucoseOfMyPatients();
    } catch (e) {
      debugPrint('[Clinic] última glicemia indisponível (rodou o supabase_pacote2.sql?): $e');
    }
    final list = <Patient>[
      for (final r in rows) _patientFromRow(r, lastGlucose[r['id'] as String]),
      for (final i in invites) _inviteAsPatient(i),
    ];
    patients
      ..clear()
      ..addAll(list);
  }

  /// Atualiza a lista de pacientes e convites (também usada no "puxar para atualizar").
  Future<void> reloadPatients() async {
    if (!AuthService.enabled || role != Role.nutritionist || !authenticated) return;
    try {
      await _loadPatients();
      notifyListeners();
    } catch (e) {
      debugPrint('[Clinic] reloadPatients falhou: $e');
    }
  }

  /// Cria o código de cadastro de um paciente. Devolve null se deu certo, ou o erro.
  Future<String?> createInvite({required String code, required String patientName}) async {
    final c = ClinicRepository.normalizeCode(code);
    if (!ClinicRepository.validCodeFormat(c)) return 'O código precisa ter 6 letras ou números.';
    final n = patientName.trim();
    if (!AuthService.enabled) {
      patients.add(Patient(
        id: DateTime.now().millisecondsSinceEpoch,
        name: n,
        initials: _initialsOf(n),
        condition: 'Aguardando cadastro',
        last: 'Código $c',
        glucose: 0,
        status: 'Pendente',
        inviteCode: c,
      ));
      notifyListeners();
      return null;
    }
    final err = await ClinicRepository.createInvite(code: c, patientName: n);
    if (err == null) await reloadPatients();
    return err;
  }

  /// Exclui o paciente (apaga a conta dele) ou cancela um convite pendente.
  Future<String?> deletePatient(Patient p) async {
    if (!AuthService.enabled) {
      patients.removeWhere((x) => x.id == p.id);
      notifyListeners();
      return null;
    }
    final String? err;
    if (p.inviteCode != null) {
      err = await ClinicRepository.cancelInvite(p.inviteCode!);
    } else if (p.uid != null) {
      err = await ClinicRepository.deletePatient(p.uid!);
    } else {
      err = 'Este paciente não tem conta no servidor.';
    }
    if (err == null) await reloadPatients();
    return err;
  }

  /// Glicemia e refeições registradas por um paciente (vistas pela nutricionista).
  Future<({List<GlucoseLog> glucose, List<FoodLog> foods})> loadPatientData(Patient p) async {
    if (!AuthService.enabled || p.uid == null) {
      return (glucose: List<GlucoseLog>.of(glucoseLogs), foods: List<FoodLog>.of(foodLogs)); // demonstração
    }
    return (
      glucose: await ClinicRepository.listGlucose(p.uid!),
      foods: await ClinicRepository.listFoodLogs(p.uid!),
    );
  }

  /// A nutricionista muda a faixa de glicemia do paciente. Devolve null se deu certo, ou o erro.
  Future<String?> setPatientThresholds(Patient p, int min, int max) async {
    if (min < 40 || max > 400 || min >= max) return 'Valores inválidos: o mínimo precisa ser menor que o máximo.';
    if (!AuthService.enabled || p.uid == null) return 'Disponível só com o Supabase ligado.';
    final err = await ClinicRepository.setThresholds(p.uid!, min, max);
    if (err == null) await reloadPatients();
    return err;
  }

  /// Dieta de um paciente (lida pela nutricionista na tela de dieta).
  Future<Map<String, List<PlanItem>>> loadPatientPlan(Patient p) async {
    if (!AuthService.enabled || p.uid == null) return Nutrition.instance.currentPlan;
    return ClinicRepository.loadPlan(p.uid!);
  }

  /// Salva a dieta. Devolve null se deu certo, ou o erro.
  Future<String?> savePatientPlan(Patient p, Map<String, List<PlanItem>> plan) async {
    if (!AuthService.enabled || p.uid == null) {
      await Nutrition.instance.setPlan(plan); // modo local: o "paciente" deste aparelho vê a mudança
      notifyListeners();
      return null;
    }
    return ClinicRepository.savePlan(p.uid!, plan);
  }

  // ---- Ações: paciente ----
  void addWater() {
    final before = water;
    water = double.parse((water + 0.25).toStringAsFixed(2));
    if (before < 2.5 && water >= 2.5) confetti = true;
    notifyListeners();
  }

  void endConfetti() {
    confetti = false;
    notifyListeners();
  }

  /// Registra água em mL (ex.: 250). `water` continua guardado em litros.
  void addWaterMl(int ml) {
    final before = water;
    water = double.parse((water + ml / 1000).toStringAsFixed(3));
    if (before < 2.5 && water >= 2.5) confetti = true;
    notifyListeners();
  }

  // ---- Sincronização dos registros do paciente com o servidor ----
  int _pending = 0;

  /// Envia um registro; quando não há mais nada pendente, busca tudo de novo
  /// (assim os ids locais viram os ids do servidor).
  Future<void> _push(Future<String?> Function() send) async {
    if (!AuthService.enabled || role != Role.patient) return;
    _pending++;
    try {
      final err = await send();
      if (err != null) debugPrint('[Clinic] $err');
    } finally {
      _pending--;
    }
    if (_pending == 0) await _pullPatientData();
  }

  /// Busca no servidor a glicemia e as refeições registradas pelo paciente.
  /// [migrate]: contas antigas que só tinham dados no aparelho enviam o que já existe.
  Future<void> _pullPatientData({bool migrate = false}) async {
    final uid = AuthService.user?.id;
    if (uid == null) return;
    try {
      var g = await ClinicRepository.listGlucose(uid);
      var f = await ClinicRepository.listFoodLogs(uid);
      if (migrate && g.isEmpty && f.isEmpty && dataOwner == uid && (glucoseLogs.isNotEmpty || foodLogs.isNotEmpty)) {
        for (final x in glucoseLogs.reversed) {
          await ClinicRepository.addGlucose(x);
        }
        for (final x in foodLogs) {
          await ClinicRepository.addFoodLog(x);
        }
        g = await ClinicRepository.listGlucose(uid);
        f = await ClinicRepository.listFoodLogs(uid);
      }
      glucoseLogs
        ..clear()
        ..addAll(g);
      foodLogs
        ..clear()
        ..addAll(f);
      notifyListeners();
    } catch (e) {
      debugPrint('[Clinic] não foi possível buscar glicemia/refeições (rodou o supabase_pacote2.sql?): $e');
    }
  }

  void addFood(FoodLog f) {
    foodLogs.add(f);
    notifyListeners();
    _push(() => ClinicRepository.addFoodLog(f));
  }

  /// Exclui um alimento já registrado (ex.: registrou errado).
  void removeFood(int id) {
    foodLogs.removeWhere((f) => f.id == id);
    notifyListeners();
    if (AuthService.enabled && role == Role.patient) ClinicRepository.deleteFoodLog(id);
  }

  void addGlucose(GlucoseLog g) {
    glucoseLogs.insert(0, g);
    notifyListeners();
    _push(() => ClinicRepository.addGlucose(g));
  }

  void addMedication(Medication m) {
    medications.add(m);
    notifyListeners();
  }

  void removeMedication(int id) {
    medications.removeWhere((m) => m.id == id);
    notifyListeners();
  }

  void saveNotif(NotificationPrefs p) {
    notif = p.copy();
    notifyListeners();
  }

  // ---- Ações: nutricionista ----
  void addPatient(Patient p) {
    patients.add(p);
    notifyListeners();
  }

  /// Dieta do paciente (se ainda não foi editada, usa o plano padrão).
  Map<String, DietEntry> dietFor(int patientId) =>
      _diets[patientId] ??
      {
        for (final m in meals)
          m.key: DietEntry(
            time: m.time,
            title: m.title,
            items: m.items.join('\n'),
          ),
      };

  void saveDiet(int patientId, Map<String, DietEntry> plan) {
    _diets[patientId] = {for (final e in plan.entries) e.key: e.value.copy()};
    notifyListeners();
  }

  // ---- Ações: perfil ----
  void saveProfile(Role r, ProfileInfo p) {
    profiles[r] = p;
    notifyListeners();
    if (AuthService.enabled && authenticated) {
      ClinicRepository.updateMyProfile(p).catchError((e) => debugPrint('[Clinic] updateMyProfile: $e'));
    }
  }

  /// Exclui a própria conta. Devolve null se deu certo, ou o erro.
  Future<String?> deleteMyAccount() async {
    if (AuthService.enabled) {
      final err = await ClinicRepository.deleteMyAccount();
      if (err != null) return err;
      await AuthService.signOut();
    }
    _wipePatientData();
    _diets.clear();
    patients.clear();
    appointments.clear();
    for (final r in Role.values) {
      profiles[r] = const ProfileInfo(
        name: '', email: '', phone: '', birthDate: '', city: '',
        detail1: '', detail2: '', detail3: '',
      );
    }
    dataOwner = null;
    nutritionistUid = null;
    nutritionistName = null;
    authenticated = false;
    role = Role.patient;
    tab = 0;
    messageTarget = '';
    notice = 'Sua conta foi excluída.';
    notifyListeners();
    return null;
  }

  bool setting(Role r, String key) => settings[r.name]![key] ?? false;
  void toggleSetting(Role r, String key) {
    settings[r.name]![key] = !setting(r, key);
    notifyListeners();
  }

  // ---- Persistência ----
  @override
  void notifyListeners() {
    super.notifyListeners();
    _persist();
  }

  void _persist() {
    final p = _prefs;
    if (p == null) return;
    p.setString(_storageKey, jsonEncode(_toJson()));
  }

  Map<String, dynamic> _toJson() => {
    'authenticated': authenticated,
    'role': role.name,
    'water': water,
    'foodLogs': foodLogs.map((e) => e.toJson()).toList(),
    'glucoseLogs': glucoseLogs.map((e) => e.toJson()).toList(),
    'medications': medications.map((e) => e.toJson()).toList(),
    'patients': patients.map((e) => e.toJson()).toList(),
    'diets': _diets.map(
      (k, v) => MapEntry('$k', v.map((mk, e) => MapEntry(mk, e.toJson()))),
    ),
    'profiles': {
      for (final e in profiles.entries) e.key.name: e.value.toJson(),
    },
    'settings': settings,
    'notif': notif.toJson(),
    'dataOwner': dataOwner,
    'mealTimes': mealTimes,
    'glucoseMin': glucoseMin,
    'glucoseMax': glucoseMax,
    'accountCreatedAt': accountCreatedAt?.toIso8601String(),
  };

  void _restore() {
    final raw = _prefs?.getString(_storageKey);
    if (raw == null) return;
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      authenticated = j['authenticated'] == true;
      role = j['role'] == 'nutritionist' ? Role.nutritionist : Role.patient;
      water = (j['water'] as num?)?.toDouble() ?? water;
      dataOwner = j['dataOwner'] as String?;
      glucoseMin = (j['glucoseMin'] as num?)?.toInt() ?? glucoseMin;
      glucoseMax = (j['glucoseMax'] as num?)?.toInt() ?? glucoseMax;
      accountCreatedAt = DateTime.tryParse((j['accountCreatedAt'] as String?) ?? '');
      (j['mealTimes'] as Map?)?.forEach((k, v) => mealTimes['$k'] = '$v');

      List<T> list<T>(String k, T Function(Map<String, dynamic>) f) =>
          (j[k] as List)
              .map((e) => f(Map<String, dynamic>.from(e as Map)))
              .toList();

      if (j['foodLogs'] != null) {
        foodLogs
          ..clear()
          ..addAll(list('foodLogs', FoodLog.fromJson));
      }
      if (j['glucoseLogs'] != null) {
        glucoseLogs
          ..clear()
          ..addAll(list('glucoseLogs', GlucoseLog.fromJson));
      }
      if (j['medications'] != null) {
        medications
          ..clear()
          ..addAll(list('medications', Medication.fromJson));
      }
      if (j['patients'] != null) {
        patients
          ..clear()
          ..addAll(list('patients', Patient.fromJson));
      }

      (j['diets'] as Map?)?.forEach((k, v) {
        _diets[int.parse(k as String)] = {
          for (final e in (v as Map).entries)
            e.key as String: DietEntry.fromJson(
              Map<String, dynamic>.from(e.value as Map),
            ),
        };
      });
      final pr = j['profiles'] as Map?;
      if (pr != null) {
        for (final r in Role.values) {
          final v = pr[r.name];
          if (v != null) {
            profiles[r] = ProfileInfo.fromJson(
              Map<String, dynamic>.from(v as Map),
            );
          }
        }
      }
      final st = j['settings'] as Map?;
      if (st != null) {
        for (final e in st.entries) {
          settings[e.key as String] = {
            for (final x in (e.value as Map).entries)
              x.key as String: x.value == true,
          };
        }
      }
      if (j['notif'] != null) {
        notif = NotificationPrefs.fromJson(
          Map<String, dynamic>.from(j['notif'] as Map),
        );
      }
    } catch (_) {
      // dado salvo inválido: ignora e usa os valores padrão
    }
  }
}
