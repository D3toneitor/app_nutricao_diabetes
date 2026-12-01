import 'package:sqflite/sqflite.dart';

Future<Database> abrirBancoMobile({
  required String asset,
  required String arquivo,
}) {
  throw UnsupportedError('Banco SQLite local não suportado nesta plataforma.');
}