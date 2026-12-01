// taco_db.dart
// Camada de dados da TACO. Colar em lib/data/ e usar. Nao precisa saber SQL.
//
// Dependencias (pubspec.yaml):  sqflite, path
// Asset (pubspec.yaml):         assets/taco.db
//
// Uso:
//   final taco = TacoDb();
//   final lista = await taco.buscar('arroz');
//   final macros = lista.first.porGramas(150);   // macros de 150 g
//   print(macros.kcal);

// taco_db.dart
// Camada de dados da TACO para Android, iOS e Web.

// taco_db.dart
// Camada de dados da TACO para Android, iOS e Web.

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:sqflite/sqflite.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'taco_db_web.dart'
    if (dart.library.io) 'taco_db_andrio.dart';

class Macros {
  final double kcal, proteina, carbo, gordura;
  const Macros({
    this.kcal = 0,
    this.proteina = 0,
    this.carbo = 0,
    this.gordura = 0,
  });

  Macros operator +(Macros o) => Macros(
        kcal: kcal + o.kcal,
        proteina: proteina + o.proteina,
        carbo: carbo + o.carbo,
        gordura: gordura + o.gordura,
      );

  Macros operator *(double f) => Macros(
        kcal: kcal * f,
        proteina: proteina * f,
        carbo: carbo * f,
        gordura: gordura * f,
      );

  @override
  String toString() =>
      'Macros(kcal: ${kcal.toStringAsFixed(1)}, P: ${proteina.toStringAsFixed(1)}, '
      'C: ${carbo.toStringAsFixed(1)}, G: ${gordura.toStringAsFixed(1)})';
}

class Micros {
  final double fibra, calcio, manganes, ferro, sodio, potassio, zinco;
  const Micros({
    this.fibra = 0,
    this.calcio = 0,
    this.manganes = 0,
    this.ferro = 0,
    this.sodio = 0,
    this.potassio = 0,
    this.zinco = 0,
  });

  Micros operator +(Micros o) => Micros(
        fibra: fibra + o.fibra,
        calcio: calcio + o.calcio,
        manganes: manganes + o.manganes,
        ferro: ferro + o.ferro,
        sodio: sodio + o.sodio,
        potassio: potassio + o.potassio,
        zinco: zinco + o.zinco,
      );

  Micros operator *(double f) => Micros(
        fibra: fibra * f,
        calcio: calcio * f,
        manganes: manganes * f,
        ferro: ferro * f,
        sodio: sodio * f,
        potassio: potassio * f,
        zinco: zinco * f,
      );
}

class Alimento {
  final int id;
  final String nome;
  final String? categoria;
  final String? preparo;
  final Macros por100g;
  final Micros micros100g;
  final bool incompleto;
  final Set<String> semDado;

  const Alimento({
    required this.id,
    required this.nome,
    this.categoria,
    this.preparo,
    required this.por100g,
    this.micros100g = const Micros(),
    this.incompleto = false,
    this.semDado = const {},
  });

  Macros porGramas(double gramas) => por100g * (gramas / 100);
  Micros microsPorGramas(double gramas) => micros100g * (gramas / 100);
}

class Porcao {
  final Alimento alimento;
  final double gramas;
  const Porcao(this.alimento, this.gramas);

  Macros get macros => alimento.porGramas(gramas);
  Micros get micros => alimento.microsPorGramas(gramas);
}

class Substituicao {
  final Porcao porcao;
  final double distancia;
  const Substituicao(this.porcao, this.distancia);
}

class TacoDb {
  static const _asset = 'assets/taco.db';
  static const _arquivo = 'taco.db';
  static const _tabelaSupabase = 'alimento';

  Database? _db;

  Future<Database> _abrir() async {
    if (kIsWeb) {
      throw UnsupportedError('SQLite local não suportado na Web.');
    }
    if (_db != null) return _db!;
    _db = await abrirBancoMobile(asset: _asset, arquivo: _arquivo);
    return _db!;
  }

  List _normalizarLinhas(dynamic data) {
    return (data as List<dynamic>)
        .map((item) => Map<String, Object?>.from(item as Map))
        .toList();
  }

  Future<List<Alimento>> buscar(String texto, {int limite = 30}) async {
    final termo = _semAcento(texto);

    if (kIsWeb) {
      final data = await Supabase.instance.client
          .from(_tabelaSupabase)
          .select()
          .ilike('nome_busca', '%$termo%')
          .order('nome_busca', ascending: true)
          .limit(limite);
      final lista = <Alimento>[];
      for (final item in (data as List<dynamic>)) {
        lista.add(_deLinha(Map<String, Object?>.from(item as Map)));
      }
      return lista;
    }

    final db = await _abrir();
    final rows = await db.query(
      'alimento',
      where: 'nome_busca LIKE ?',
      whereArgs: ['%$termo%'],
      orderBy: 'nome_busca',
      limit: limite,
    );
    return rows.map(_deLinha).toList();
  }

  Future<Alimento?> porId(int id) async {
    if (kIsWeb) {
      final data = await Supabase.instance.client
          .from(_tabelaSupabase)
          .select()
          .eq('id', id)
          .limit(1);
      final rows = _normalizarLinhas(data);
      return rows.isEmpty ? null : _deLinha(rows.first);
    }

    final db = await _abrir();
    final rows = await db.query('alimento', where: 'id = ?', whereArgs: [id]);
    return rows.isEmpty ? null : _deLinha(rows.first);
  }

  Future<List<Alimento>> substitutos(
    Alimento original, {
    int limite = 5,
  }) async {
    final kcalAlvo = original.por100g.kcal;

    if (kIsWeb) {
      final dynamic queryBase = Supabase.instance.client
          .from(_tabelaSupabase)
          .select()
          .neq('id', original.id)
          .not('kcal', 'is', null);

      final dynamic queryFiltrada = original.categoria != null
          ? queryBase.eq('categoria', original.categoria!)
          : queryBase;

      final data = await queryFiltrada;
      final lista = <Alimento>[];
      for (final item in (data as List<dynamic>)) {
        lista.add(_deLinha(Map<String, Object?>.from(item as Map)));
      }
      lista.sort(
        (a, b) => (a.por100g.kcal - kcalAlvo)
            .abs()
            .compareTo((b.por100g.kcal - kcalAlvo).abs()),
      );
      return lista.take(limite).toList();
    }

    final db = await _abrir();
    final rows = await db.rawQuery(
      '''
      SELECT * FROM alimento
      WHERE categoria = ? AND id != ? AND kcal IS NOT NULL
      ORDER BY ABS(kcal - ?) ASC
      LIMIT ?
    ''',
      [original.categoria, original.id, kcalAlvo, limite],
    );
    return rows.map(_deLinha).toList();
  }

  Future<List<Substituicao>> substituir(
    Alimento original,
    double gramas, {
    int limite = 5,
    double fatorMin = 0.3,
    double fatorMax = 3.0,
    bool mesmaCategoria = true,
  }) async {
    final kcalAlvo = original.por100g.kcal * gramas / 100;
    if (kcalAlvo <= 0) return [];

    final usaCategoria = mesmaCategoria && original.categoria != null;
    late final List rows;

    if (kIsWeb) {
      final dynamic queryBase = Supabase.instance.client
          .from(_tabelaSupabase)
          .select()
          .neq('id', original.id)
          .not('kcal', 'is', null)
          .gt('kcal', 0);

      final dynamic queryFiltrada = usaCategoria
          ? queryBase.eq('categoria', original.categoria!)
          : queryBase;

      final data = await queryFiltrada;
      rows = _normalizarLinhas(data);
    } else {
      final db = await _abrir();
      rows = await db.rawQuery(
        'SELECT * FROM alimento WHERE id != ? AND kcal IS NOT NULL AND kcal > 0 '
        '${usaCategoria ? 'AND categoria = ?' : ''}',
        [original.id, if (usaCategoria) original.categoria],
      );
    }

    final base = Porcao(original, gramas);
    final resultado = <Substituicao>[];

    for (final r in rows) {
      final a = _deLinha(r);
      final g = ((kcalAlvo / a.por100g.kcal * 100) / 5).round() * 5.0;
      if (g < 5) continue;
      final fator = g / gramas;
      if (fator < fatorMin || fator > fatorMax) continue;

      final cand = Porcao(a, g);
      var dist = 0.0;
      var comparados = 0;
      for (final campo in _referencia.keys) {
        if (original.semDado.contains(campo) || a.semDado.contains(campo)) {
          continue;
        }
        dist +=
            (_valor(cand, campo) - _valor(base, campo)).abs() /
            _referencia[campo]!;
        comparados++;
      }
      if (comparados == 0) continue;
      resultado.add(Substituicao(cand, dist));
    }

    resultado.sort((x, y) => x.distancia.compareTo(y.distancia));
    return resultado.take(limite).toList();
  }

  static const _referencia = <String, double>{
    'proteina_g': 50,
    'carbo_g': 300,
    'gordura_g': 65,
    'fibra_g': 25,
    'calcio_mg': 1000,
    'manganes_mg': 2.3,
    'ferro_mg': 14,
    'sodio_mg': 2300,
    'potassio_mg': 3500,
    'zinco_mg': 7,
  };

  static double _valor(Porcao p, String campo) {
    final m = p.macros, u = p.micros;
    switch (campo) {
      case 'proteina_g':
        return m.proteina;
      case 'carbo_g':
        return m.carbo;
      case 'gordura_g':
        return m.gordura;
      case 'fibra_g':
        return u.fibra;
      case 'calcio_mg':
        return u.calcio;
      case 'manganes_mg':
        return u.manganes;
      case 'ferro_mg':
        return u.ferro;
      case 'sodio_mg':
        return u.sodio;
      case 'potassio_mg':
        return u.potassio;
      default:
        return u.zinco;
    }
  }

  Future<List<String>> categorias() async {
    if (kIsWeb) {
      final data = await Supabase.instance.client
          .from(_tabelaSupabase)
          .select('categoria')
          .not('categoria', 'is', null)
          .order('categoria', ascending: true);
      final unicas = <String>{};
      for (final r in _normalizarLinhas(data)) {
        final cat = r['categoria'] as String?;
        if (cat != null && cat.isNotEmpty) {
          unicas.add(cat);
        }
      }
      return unicas.toList()..sort();
    }

    final db = await _abrir();
    final rows = await db.rawQuery(
      'SELECT DISTINCT categoria FROM alimento WHERE categoria IS NOT NULL ORDER BY categoria',
    );
    return rows.map((r) => r['categoria'] as String).toList();
  }

  Macros somar(List<(Alimento, double)> itens) =>
      itens.fold(const Macros(), (acc, i) => acc + i.$1.porGramas(i.$2));

  Micros somarMicros(List<(Alimento, double)> itens) =>
      itens.fold(const Micros(), (acc, i) => acc + i.$1.microsPorGramas(i.$2));

  Alimento _deLinha(Map<String, Object?> r) {
    double? n(String c) => (r[c] as num?)?.toDouble();
    final k = n('kcal'),
        p = n('proteina_g'),
        c = n('carbo_g'),
        g = n('gordura_g');
    const campos = [
      'kcal',
      'proteina_g',
      'carbo_g',
      'gordura_g',
      'fibra_g',
      'calcio_mg',
      'manganes_mg',
      'ferro_mg',
      'sodio_mg',
      'potassio_mg',
      'zinco_mg',
    ];
    final semDado = {
      for (final campo in campos)
        if (r[campo] == null) campo,
    };
    return Alimento(
      id: (r['id'] as num).toInt(),
      nome: r['nome'] as String,
      categoria: r['categoria'] as String?,
      preparo: r['preparo'] as String?,
      por100g: Macros(
        kcal: k ?? 0,
        proteina: p ?? 0,
        carbo: c ?? 0,
        gordura: g ?? 0,
      ),
      micros100g: Micros(
        fibra: n('fibra_g') ?? 0,
        calcio: n('calcio_mg') ?? 0,
        manganes: n('manganes_mg') ?? 0,
        ferro: n('ferro_mg') ?? 0,
        sodio: n('sodio_mg') ?? 0,
        potassio: n('potassio_mg') ?? 0,
        zinco: n('zinco_mg') ?? 0,
      ),
      incompleto: k == null || p == null || c == null || g == null,
      semDado: semDado,
    );
  }

  static String _semAcento(String t) {
    const de = 'áàâãäéèêëíìîïóòôõöúùûüçñ';
    const para = 'aaaaaeeeeiiiiooooouuuucn';
    final b = StringBuffer();
    for (final ch in t.toLowerCase().trim().split('')) {
      final i = de.indexOf(ch);
      b.write(i >= 0 ? para[i] : ch);
    }
    return b.toString();
  }
}