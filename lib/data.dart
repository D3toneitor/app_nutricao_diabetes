import 'models.dart';

const meals = <Meal>[
  Meal(key: 'Café da manhã', time: '00:00', title: '', kcal: 0, done: true, color: 'peach',
    items: [''],
    itemAlternatives: [['']],
    alternatives: ['']),
  Meal(key: 'Almoço', time: '00:00', title: '', kcal: 0, done: true, color: 'green',
    items: [''],
    itemAlternatives: [['']],
    alternatives: ['']),
  Meal(key: 'Lanche', time: '00:00', title: '', kcal: 0, done: false, color: 'yellow',
    items: [''],
    itemAlternatives: [['']],
    alternatives: ['']),
  Meal(key: 'Jantar', time: '00:00', title: '', kcal: 0, done: false, color: 'purple',
    items: [''],
    itemAlternatives: [['']],
    alternatives: ['']),
];

List<GlucoseLog> initialGlucose() => [];

List<Medication> initialMedications() => [];

const initialPatients = <Patient>[];
