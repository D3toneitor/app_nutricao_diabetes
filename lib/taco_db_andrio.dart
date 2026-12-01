import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

Future<Database> abrirBancoMobile({
  required String asset,
  required String arquivo,
}) async {
  final dir = await getDatabasesPath();
  final caminho = join(dir, arquivo);
  if (!await File(caminho).exists()) {
    final bytes = await rootBundle.load(asset);
    await File(caminho).writeAsBytes(
      bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
      flush: true,
    );
  }
  return openDatabase(caminho, readOnly: true);
}