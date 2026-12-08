class GlucoseLog {
  GlucoseLog({
    required this.id,
    required this.value,
    required this.context,
    required this.time,
    this.at,
  });
  final int id;
  final int value;
  final String context;
  final String time; // HH:mm
  final DateTime? at; // data e hora da medição (registros antigos não têm)

  /// "08/12/2026 · 14:30" (ou só a hora, nos registros antigos).
  String get whenText {
    final d = at;
    if (d == null) return time;
    return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year} · $time';
  }

  /// "08/12" (vazio nos registros antigos).
  String get dayText {
    final d = at;
    if (d == null) return '';
    return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';
  }

  /// Agora, com data e hora.
  factory GlucoseLog.now({required int id, required int value, required String context}) {
    final n = DateTime.now();
    return GlucoseLog(
      id: id,
      value: value,
      context: context,
      time: '${n.hour.toString().padLeft(2, '0')}:${n.minute.toString().padLeft(2, '0')}',
      at: n,
    );
  }

  /// Linha da tabela `glicemia` do Supabase.
  factory GlucoseLog.fromRow(Map<String, dynamic> r) {
    final d = DateTime.tryParse('${r['medido_em']}')?.toLocal() ?? DateTime.now();
    return GlucoseLog(
      id: (r['id'] as num).toInt(),
      value: (r['valor'] as num).toInt(),
      context: (r['contexto'] as String?) ?? '',
      time: '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}',
      at: d,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'value': value,
    'context': context,
    'time': time,
    'at': at?.toIso8601String(),
  };
  factory GlucoseLog.fromJson(Map<String, dynamic> j) => GlucoseLog(
    id: j['id'] as int,
    value: j['value'] as int,
    context: j['context'] as String,
    time: j['time'] as String,
    at: DateTime.tryParse((j['at'] as String?) ?? ''),
  );
}

class FoodLog {
  FoodLog({
    required this.id,
    required this.meal,
    required this.name,
    required this.amount,
    required this.kcal,
    required this.date,
    this.protein = 0,
    this.carbs = 0,
    this.fat = 0,
    this.fiber = 0,
    this.tacoId,
    this.grams,
    this.replaces,
  });
  final int id;
  final String meal;
  final String name;
  final String amount;
  final int kcal;
  final String date; // yyyy-MM-dd
  final double protein; // g
  final double carbs; // g
  final double fat; // g
  final double fiber; // g
  final int? tacoId; // id do alimento na TACO
  final double? grams; // quantidade em gramas
  final String? replaces; // item da dieta que este registro substituiu
  Map<String, dynamic> toJson() => {
    'id': id,
    'meal': meal,
    'name': name,
    'amount': amount,
    'kcal': kcal,
    'date': date,
    'protein': protein,
    'carbs': carbs,
    'fat': fat,
    'fiber': fiber,
    'tacoId': tacoId,
    'grams': grams,
    'replaces': replaces,
  };
  /// Linha da tabela `refeicao_registro` do Supabase.
  factory FoodLog.fromRow(Map<String, dynamic> r) => FoodLog(
    id: (r['id'] as num).toInt(),
    meal: r['refeicao'] as String,
    name: r['nome'] as String,
    amount: (r['quantidade'] as String?) ?? '',
    kcal: (r['kcal'] as num?)?.toInt() ?? 0,
    date: '${r['data']}'.substring(0, 10),
    protein: (r['proteina'] as num?)?.toDouble() ?? 0,
    carbs: (r['carbo'] as num?)?.toDouble() ?? 0,
    fat: (r['gordura'] as num?)?.toDouble() ?? 0,
    fiber: (r['fibra'] as num?)?.toDouble() ?? 0,
    tacoId: (r['taco_id'] as num?)?.toInt(),
    grams: (r['gramas'] as num?)?.toDouble(),
    replaces: r['substitui'] as String?,
  );

  factory FoodLog.fromJson(Map<String, dynamic> j) => FoodLog(
    id: j['id'] as int,
    meal: j['meal'] as String,
    name: j['name'] as String,
    amount: j['amount'] as String,
    kcal: j['kcal'] as int,
    date: j['date'] as String,
    protein: (j['protein'] as num?)?.toDouble() ?? 0,
    carbs: (j['carbs'] as num?)?.toDouble() ?? 0,
    fat: (j['fat'] as num?)?.toDouble() ?? 0,
    fiber: (j['fiber'] as num?)?.toDouble() ?? 0,
    tacoId: j['tacoId'] as int?,
    grams: (j['grams'] as num?)?.toDouble(),
    replaces: j['replaces'] as String?,
  );
}

class Medication {
  Medication({
    required this.id,
    required this.name,
    required this.dose,
    required this.time,
    required this.type,
    this.done = false,
    this.prescriber = '',
    List<String>? takenDates,
  }) : takenDates = takenDates ?? [];
  final int id;
  final String name;
  final String dose;
  final String time;
  final String type;
  bool done;
  final String prescriber; // quem fez a receita (nome cadastrado)
  final List<String> takenDates; // dias (yyyy-MM-dd) em que foi tomado

  bool takenOn(String dateKey) => takenDates.contains(dateKey);

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'dose': dose,
    'time': time,
    'type': type,
    'done': done,
    'prescriber': prescriber,
    'takenDates': takenDates,
  };
  factory Medication.fromJson(Map<String, dynamic> j) => Medication(
    id: j['id'] as int,
    name: j['name'] as String,
    dose: j['dose'] as String,
    time: j['time'] as String,
    type: j['type'] as String,
    done: j['done'] == true,
    prescriber: (j['prescriber'] as String?) ?? '',
    takenDates: [for (final d in (j['takenDates'] as List?) ?? const []) '$d'],
  );
}

class Meal {
  const Meal({
    required this.key,
    required this.time,
    required this.title,
    required this.kcal,
    required this.done,
    required this.color,
    required this.items,
    required this.itemAlternatives,
    required this.alternatives,
  });
  final String key;
  final String time;
  final String title;
  final int kcal;
  final bool done;
  final String color;
  final List<String> items;
  final List<List<String>> itemAlternatives;
  final List<String> alternatives;
}

class Patient {
  const Patient({
    required this.id,
    required this.name,
    required this.initials,
    required this.condition,
    required this.last,
    required this.glucose,
    required this.status,
    this.uid,
    this.inviteCode,
    this.glicMin = 70,
    this.glicMax = 140,
    this.height = '',
    this.weight = '',
    this.diabetes = '',
    this.createdAt,
  });
  final int glicMin; // limiares de glicemia definidos pela nutricionista
  final int glicMax;
  final String height, weight, diabetes; // do perfil do paciente
  final DateTime? createdAt; // criação da conta do paciente
  final int id;
  final String name;
  final String initials;
  final String condition;
  final String last;
  final int glucose;
  final String status;
  final String? uid; // id da conta no Supabase (null = paciente de demonstração)
  final String? inviteCode; // preenchido quando é um convite ainda não usado
  Map<String, dynamic> toJson() => {
    'uid': uid,
    'inviteCode': inviteCode,
    'id': id,
    'name': name,
    'initials': initials,
    'condition': condition,
    'last': last,
    'glucose': glucose,
    'status': status,
    'glicMin': glicMin,
    'glicMax': glicMax,
    'height': height,
    'weight': weight,
    'diabetes': diabetes,
    'createdAt': createdAt?.toIso8601String(),
  };
  factory Patient.fromJson(Map<String, dynamic> j) => Patient(
    id: j['id'] as int,
    name: j['name'] as String,
    initials: j['initials'] as String,
    condition: j['condition'] as String,
    last: j['last'] as String,
    glucose: j['glucose'] as int,
    status: j['status'] as String,
    uid: j['uid'] as String?,
    inviteCode: j['inviteCode'] as String?,
    glicMin: (j['glicMin'] as num?)?.toInt() ?? 70,
    glicMax: (j['glicMax'] as num?)?.toInt() ?? 140,
    height: (j['height'] as String?) ?? '',
    weight: (j['weight'] as String?) ?? '',
    diabetes: (j['diabetes'] as String?) ?? '',
    createdAt: DateTime.tryParse((j['createdAt'] as String?) ?? ''),
  );
}

/// Uma refeição do plano alimentar editável pela nutricionista.
class DietEntry {
  DietEntry({required this.time, required this.title, required this.items});
  String time;
  String title;
  String items; // um alimento por linha
  DietEntry copy() => DietEntry(time: time, title: title, items: items);
  Map<String, dynamic> toJson() => {
    'time': time,
    'title': title,
    'items': items,
  };
  factory DietEntry.fromJson(Map<String, dynamic> j) => DietEntry(
    time: j['time'] as String,
    title: j['title'] as String,
    items: j['items'] as String,
  );
}

class ProfileInfo {
  const ProfileInfo({
    required this.name,
    required this.email,
    required this.phone,
    required this.birthDate,
    required this.city,
    required this.detail1,
    required this.detail2,
    required this.detail3,
    this.diabetes = '',
  });
  final String name,
      email,
      phone,
      birthDate,
      city,
      detail1,
      detail2,
      detail3,
      diabetes;

  ProfileInfo copyWith({
    String? name,
    String? email,
    String? phone,
    String? birthDate,
    String? city,
    String? detail1,
    String? detail2,
    String? detail3,
    String? diabetes,
  }) => ProfileInfo(
    name: name ?? this.name,
    email: email ?? this.email,
    phone: phone ?? this.phone,
    birthDate: birthDate ?? this.birthDate,
    city: city ?? this.city,
    detail1: detail1 ?? this.detail1,
    detail2: detail2 ?? this.detail2,
    detail3: detail3 ?? this.detail3,
    diabetes: diabetes ?? this.diabetes,
  );

  Map<String, dynamic> toJson() => {
    'name': name,
    'email': email,
    'phone': phone,
    'birthDate': birthDate,
    'city': city,
    'detail1': detail1,
    'detail2': detail2,
    'detail3': detail3,
    'diabetes': diabetes,
  };
  factory ProfileInfo.fromJson(Map<String, dynamic> j) => ProfileInfo(
    name: j['name'] as String,
    email: j['email'] as String,
    phone: j['phone'] as String,
    birthDate: j['birthDate'] as String,
    city: j['city'] as String,
    detail1: j['detail1'] as String,
    detail2: j['detail2'] as String,
    detail3: j['detail3'] as String,
    diabetes: (j['diabetes'] as String?) ?? '',
  );
}

class NotificationPrefs {
  NotificationPrefs({
    this.meals = true,
    this.medication = true,
    this.waterInterval = '2',
    this.waterGoalMl = 2500,
  });
  bool meals;
  bool medication;
  String waterInterval; // horas; '0' = desativado
  int waterGoalMl; // meta diária de água
  NotificationPrefs copy() => NotificationPrefs(
    meals: meals,
    medication: medication,
    waterInterval: waterInterval,
    waterGoalMl: waterGoalMl,
  );
  Map<String, dynamic> toJson() => {
    'meals': meals,
    'medication': medication,
    'waterInterval': waterInterval,
    'waterGoalMl': waterGoalMl,
  };
  factory NotificationPrefs.fromJson(Map<String, dynamic> j) =>
      NotificationPrefs(
        meals: j['meals'] != false,
        medication: j['medication'] != false,
        waterInterval: (j['waterInterval'] as String?) ?? '2',
        waterGoalMl: (j['waterGoalMl'] as num?)?.toInt() ?? 2500,
      );
}
class HydrationLog {
  HydrationLog({required this.id, required this.ml, required this.date, required this.time});
  final int id;
  final int ml;
  final String date; // yyyy-MM-dd
  final String time; // HH:mm
  Map<String, dynamic> toJson() => {'id': id, 'ml': ml, 'date': date, 'time': time};
  factory HydrationLog.fromJson(Map<String, dynamic> j) =>
      HydrationLog(id: j['id'] as int, ml: j['ml'] as int, date: j['date'] as String, time: j['time'] as String);
}

class Consulta {
  const Consulta({
    required this.id,
    required this.patientName,
    required this.date,
    required this.time,
    required this.typeLabel,
  });

  final int id;
  final String patientName;
  final DateTime date;
  final String time;
  final String typeLabel;

  Map<String, dynamic> toJson() => {
        'id': id,
        'patientName': patientName,
        'date': date.toIso8601String(),
        'time': time,
        'typeLabel': typeLabel,
      };

  factory Consulta.fromJson(Map<String, dynamic> j) => Consulta(
        id: (j['id'] as num?)?.toInt() ?? 0,
        patientName: (j['patientName'] as String?) ?? '',
        date: DateTime.tryParse((j['date'] as String?) ?? '') ?? DateTime.now(),
        time: (j['time'] as String?) ?? '',
        typeLabel: (j['typeLabel'] as String?) ?? '',
      );
}

/// Uma notificação da central (sininho).
/// [kind]: 'meal' | 'med' | 'water' | 'message' | 'alert'.
class AppNotification {
  AppNotification({
    required this.id,
    required this.kind,
    required this.title,
    required this.body,
    required this.at,
    this.read = false,
    this.target,
  });
  final int id;
  final String kind;
  final String title;
  final String body;
  final DateTime at;
  bool read;
  final String? target; // nome do contato (mensagens), para abrir a conversa

  Map<String, dynamic> toJson() => {
    'id': id,
    'kind': kind,
    'title': title,
    'body': body,
    'at': at.toIso8601String(),
    'read': read,
    'target': target,
  };
  factory AppNotification.fromJson(Map<String, dynamic> j) => AppNotification(
    id: (j['id'] as num).toInt(),
    kind: j['kind'] as String,
    title: j['title'] as String,
    body: (j['body'] as String?) ?? '',
    at: DateTime.tryParse((j['at'] as String?) ?? '') ?? DateTime.now(),
    read: j['read'] == true,
    target: j['target'] as String?,
  );
}
