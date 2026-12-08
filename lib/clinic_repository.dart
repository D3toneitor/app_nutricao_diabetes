// clinic_repository.dart
// Convites, pacientes e dieta no Supabase (usado pela nutricionista e pelo paciente).
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth_service.dart';
import 'models.dart';
import 'nutrition.dart';

class ClinicRepository {
  ClinicRepository._();
  static SupabaseClient get _c => Supabase.instance.client;

  // ---------------- código de convite ----------------
  // Sem I, O, 0 e 1 para não confundir quando o código é ditado.
  static const _alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  static final _format = RegExp(r'^[A-Z0-9]{6}$');

  static String generateCode() {
    final r = Random.secure();
    return String.fromCharCodes(
      List.generate(6, (_) => _alphabet.codeUnitAt(r.nextInt(_alphabet.length))),
    );
  }

  /// Link para o paciente abrir o app já no cadastro, com o código preenchido.
  static String inviteLink(String code) {
    final base = kIsWeb && Uri.base.origin.startsWith('http') ? Uri.base.origin : 'https://nutrimais-e5224.web.app';
    return '$base/?convite=${normalizeCode(code)}';
  }

  static String normalizeCode(String s) => s.trim().toUpperCase();
  static bool validCodeFormat(String s) => _format.hasMatch(s);

  /// O código existe, não venceu e não foi usado? null = não deu para verificar.
  static Future<bool?> checkInvite(String code) async {
    try {
      final r = await _c.rpc('validar_convite', params: {'p_codigo': normalizeCode(code)});
      return r == true;
    } catch (e) {
      debugPrint('[Clinic] checkInvite falhou: $e');
      return null;
    }
  }

  // ---------------- nutricionista: convites ----------------
  /// Devolve null se deu certo, ou a mensagem de erro.
  static Future<String?> createInvite({required String code, required String patientName}) async {
    final uid = AuthService.user?.id;
    if (uid == null) return 'Você precisa estar logada.';
    try {
      await _c.from('convite').insert({
        'codigo': code,
        'nutricionista_id': uid,
        'nome_paciente': patientName,
      });
      return null;
    } on PostgrestException catch (e) {
      debugPrint('[Clinic] createInvite: ${e.code} ${e.message}');
      if (e.code == '23505') return 'Esse código já existe ou já foi usado. Escolha outro.';
      return 'Não foi possível criar o código: ${e.message}';
    } catch (e) {
      debugPrint('[Clinic] createInvite falhou: $e');
      return 'Sem conexão. Tente de novo.';
    }
  }

  /// Convites ainda válidos (não usados e não vencidos).
  static Future<List<Map<String, dynamic>>> listInvites() async {
    final uid = AuthService.user?.id;
    if (uid == null) return [];
    final rows = await _c
        .from('convite')
        .select('codigo, nome_paciente, expira_em, usado_em')
        .eq('nutricionista_id', uid)
        .order('criado_em', ascending: false);
    final now = DateTime.now();
    return [
      for (final r in rows)
        if (r['usado_em'] == null &&
            (DateTime.tryParse('${r['expira_em']}')?.isAfter(now) ?? false))
          Map<String, dynamic>.from(r),
    ];
  }

  static Future<String?> cancelInvite(String code) async {
    try {
      await _c.from('convite').delete().eq('codigo', code);
      return null;
    } catch (e) {
      debugPrint('[Clinic] cancelInvite falhou: $e');
      return 'Não foi possível cancelar o convite.';
    }
  }

  // ---------------- nutricionista: pacientes ----------------
  static Future<List<Map<String, dynamic>>> listPatients() async {
    final uid = AuthService.user?.id;
    if (uid == null) return [];
    final rows = await _c
        .from('perfil')
        .select('id, nome, email, criado_em, detalhe1, detalhe2, diabetes, glicemia_min, glicemia_max')
        .eq('nutricionista_id', uid)
        .order('nome');
    return [for (final r in rows) Map<String, dynamic>.from(r)];
  }

  /// Apaga a conta do paciente (só funciona para os pacientes dela).
  static Future<String?> deletePatient(String patientUid) async {
    try {
      await _c.rpc('excluir_paciente', params: {'p_paciente': patientUid});
      return null;
    } on PostgrestException catch (e) {
      debugPrint('[Clinic] deletePatient: ${e.code} ${e.message}');
      if (e.message.contains('sem_permissao')) {
        return 'Você não tem permissão para excluir este paciente.';
      }
      return 'Não foi possível excluir: ${e.message}';
    } catch (e) {
      debugPrint('[Clinic] deletePatient falhou: $e');
      return 'Sem conexão. Tente de novo.';
    }
  }

  // ---------------- glicemia ----------------
  /// Medições do paciente [uid], da mais nova para a mais antiga.
  static Future<List<GlucoseLog>> listGlucose(String uid, {int limit = 500}) async {
    final rows = await _c
        .from('glicemia')
        .select('id, valor, contexto, medido_em')
        .eq('paciente_id', uid)
        .order('medido_em', ascending: false)
        .limit(limit);
    return [for (final r in rows) GlucoseLog.fromRow(Map<String, dynamic>.from(r))];
  }

  /// Última medição de cada paciente da nutricionista (uid -> medição).
  static Future<Map<String, GlucoseLog>> lastGlucoseOfMyPatients() async {
    final rows = await _c
        .from('glicemia')
        .select('id, paciente_id, valor, contexto, medido_em')
        .order('medido_em', ascending: false)
        .limit(1000);
    final out = <String, GlucoseLog>{};
    for (final r in rows) {
      out.putIfAbsent(r['paciente_id'] as String, () => GlucoseLog.fromRow(Map<String, dynamic>.from(r)));
    }
    return out;
  }

  static Future<String?> addGlucose(GlucoseLog g) async {
    try {
      await _c.from('glicemia').insert({
        'valor': g.value,
        'contexto': g.context,
        'medido_em': (g.at ?? DateTime.now()).toUtc().toIso8601String(),
      });
      return null;
    } catch (e) {
      debugPrint('[Clinic] addGlucose falhou: $e');
      return 'Não foi possível salvar a medição no servidor.';
    }
  }

  /// A nutricionista define a faixa de glicemia do paciente. null = deu certo.
  static Future<String?> setThresholds(String patientUid, int min, int max) async {
    try {
      await _c.rpc('definir_limiares', params: {'p_paciente': patientUid, 'p_min': min, 'p_max': max});
      return null;
    } on PostgrestException catch (e) {
      debugPrint('[Clinic] setThresholds: ${e.code} ${e.message}');
      if (e.message.contains('sem_permissao')) return 'Você não tem permissão para alterar este paciente.';
      if (e.message.contains('limiares_invalidos')) return 'Valores inválidos: o mínimo precisa ser menor que o máximo.';
      return 'Não foi possível salvar: ${e.message}';
    } catch (e) {
      return 'Sem conexão. Tente de novo.';
    }
  }

  // ---------------- refeições registradas ----------------
  /// Alimentos registrados pelo paciente [uid] nos últimos [days] dias.
  static Future<List<FoodLog>> listFoodLogs(String uid, {int days = 120}) async {
    final from = DateTime.now().subtract(Duration(days: days));
    final rows = await _c
        .from('refeicao_registro')
        .select()
        .eq('paciente_id', uid)
        .gte('data', '${from.year}-${from.month.toString().padLeft(2, '0')}-${from.day.toString().padLeft(2, '0')}')
        .order('data', ascending: false)
        .order('criado_em', ascending: false)
        .limit(3000);
    return [for (final r in rows) FoodLog.fromRow(Map<String, dynamic>.from(r))];
  }

  static Future<String?> addFoodLog(FoodLog f) async {
    try {
      await _c.from('refeicao_registro').insert({
        'data': f.date,
        'refeicao': f.meal,
        'nome': f.name,
        'quantidade': f.amount,
        'kcal': f.kcal,
        'proteina': f.protein,
        'carbo': f.carbs,
        'gordura': f.fat,
        'fibra': f.fiber,
        'taco_id': f.tacoId,
        'gramas': f.grams,
        'substitui': f.replaces,
      });
      return null;
    } catch (e) {
      debugPrint('[Clinic] addFoodLog falhou: $e');
      return 'Não foi possível salvar a refeição no servidor.';
    }
  }

  static Future<void> deleteFoodLog(int id) async {
    try {
      await _c.from('refeicao_registro').delete().eq('id', id);
    } catch (e) {
      debugPrint('[Clinic] deleteFoodLog falhou: $e');
    }
  }

  // ---------------- dieta ----------------
  /// Dieta de um paciente (o paciente lê a própria; a nutricionista lê a dos seus).
  static Future<Map<String, List<PlanItem>>> loadPlan(String patientUid) async {
    final rows = await _c
        .from('dieta_item')
        .select('refeicao, taco_id, gramas, ordem')
        .eq('paciente_id', patientUid)
        .order('ordem');
    final plan = <String, List<PlanItem>>{
      for (final k in planByMeal.keys) k: <PlanItem>[],
    };
    for (final r in rows) {
      plan.putIfAbsent(r['refeicao'] as String, () => <PlanItem>[]).add(
            PlanItem((r['taco_id'] as num).toInt(), (r['gramas'] as num).toDouble()),
          );
    }
    return plan;
  }

  /// Só a nutricionista do paciente consegue gravar (o banco confere).
  static Future<String?> savePlan(String patientUid, Map<String, List<PlanItem>> plan) async {
    final itens = [
      for (final e in plan.entries)
        for (final i in e.value) {'refeicao': e.key, 'taco_id': i.tacoId, 'gramas': i.grams},
    ];
    try {
      await _c.rpc('salvar_dieta', params: {'p_paciente': patientUid, 'p_itens': itens});
      return null;
    } on PostgrestException catch (e) {
      debugPrint('[Clinic] savePlan: ${e.code} ${e.message}');
      if (e.message.contains('sem_permissao')) return 'Você não tem permissão para alterar esta dieta.';
      return 'Não foi possível salvar: ${e.message}';
    } catch (e) {
      debugPrint('[Clinic] savePlan falhou: $e');
      return 'Sem conexão. Tente de novo.';
    }
  }

  // ---------------- mensagens ----------------
  /// Nome da nutricionista do paciente (o paciente pode ler o perfil dela).
  static Future<String?> nutritionistName(String uid) async {
    final r = await _c.from('perfil').select('nome').eq('id', uid).maybeSingle();
    final n = ((r?['nome'] as String?) ?? '').trim();
    return n.isEmpty ? null : n;
  }

  /// Conversa com [otherUid], da mais antiga para a mais nova.
  static Future<List<Map<String, dynamic>>> listMessages(String otherUid) async {
    final rows = await _c
        .from('mensagem')
        .select('de_id, para_id, texto, criado_em, lida_em')
        .or('de_id.eq.$otherUid,para_id.eq.$otherUid')
        .order('criado_em', ascending: false)
        .limit(300);
    return [for (final r in rows.reversed) Map<String, dynamic>.from(r)];
  }

  /// Últimas mensagens que envolvem quem está logado (para a prévia e as "não lidas").
  static Future<List<Map<String, dynamic>>> recentMessages() async {
    final rows = await _c
        .from('mensagem')
        .select('de_id, para_id, texto, criado_em, lida_em')
        .order('criado_em', ascending: false)
        .limit(300);
    return [for (final r in rows) Map<String, dynamic>.from(r)];
  }

  /// Devolve null se enviou, ou a mensagem de erro.
  static Future<String?> sendMessage(String toUid, String text) async {
    try {
      await _c.from('mensagem').insert({'para_id': toUid, 'texto': text});
      return null;
    } on PostgrestException catch (e) {
      debugPrint('[Clinic] sendMessage: ${e.code} ${e.message}');
      return 'Não foi possível enviar: ${e.message}';
    } catch (e) {
      debugPrint('[Clinic] sendMessage falhou: $e');
      return 'Sem conexão. Tente de novo.';
    }
  }

  /// Marca como lidas as mensagens que [otherUid] enviou para mim.
  static Future<void> markRead(String otherUid) async {
    final me = AuthService.user?.id;
    if (me == null) return;
    try {
      await _c
          .from('mensagem')
          .update({'lida_em': DateTime.now().toUtc().toIso8601String()})
          .eq('de_id', otherUid)
          .eq('para_id', me)
          .filter('lida_em', 'is', null);
    } catch (e) {
      debugPrint('[Clinic] markRead falhou: $e');
    }
  }

  // ---------------- conta ----------------
  /// Grava no servidor os dados do perfil que a pessoa pode editar.
  static Future<void> updateMyProfile(ProfileInfo p) async {
    final uid = AuthService.user?.id;
    if (uid == null) return;
    await _c.from('perfil').update({
      'nome': p.name,
      'telefone': p.phone,
      'data_nascimento': p.birthDate,
      'cidade': p.city,
      'detalhe1': p.detail1,
      'detalhe2': p.detail2,
      'detalhe3': p.detail3,
      'diabetes': p.diabetes,
    }).eq('id', uid);
  }

  /// Apaga a própria conta e os dados dela. Devolve null se deu certo, ou o erro.
  static Future<String?> deleteMyAccount() async {
    try {
      await _c.rpc('excluir_minha_conta');
      return null;
    } on PostgrestException catch (e) {
      debugPrint('[Clinic] deleteMyAccount: ${e.code} ${e.message}');
      return 'Não foi possível excluir a conta: ${e.message}';
    } catch (e) {
      debugPrint('[Clinic] deleteMyAccount falhou: $e');
      return 'Sem conexão. Tente de novo.';
    }
  }

  /// Perfil do usuário logado. null = a conta não existe mais (foi excluída).
  /// Lança exceção se não deu para consultar (ex.: sem internet).
  static Future<Map<String, dynamic>?> perfilStrict() async {
    final u = AuthService.user;
    if (u == null) return null;
    final r = await _c.from('perfil').select().eq('id', u.id).maybeSingle();
    return r == null ? null : Map<String, dynamic>.from(r);
  }
}
