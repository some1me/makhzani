import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import 'database.dart';

/// Local SQLite export helpers. Restoring is deliberately not exposed here:
/// replacing a live database needs a separately tested recovery/migration flow.
extension DatabaseBackup on AppDatabase {
  Future<File> createBackupCopy() async {
    // Flush WAL changes into the main database before copying its file.
    await db.rawQuery('PRAGMA wal_checkpoint(FULL)');
    final databasePath = p.join(await getDatabasesPath(), 'makhzani.db');
    final source = File(databasePath);
    if (!await source.exists()) throw StateError('Database file was not found');
    final directory = await getTemporaryDirectory();
    final timestamp = DateTime.now().toUtc().toIso8601String().replaceAll(':', '-');
    final destination = File(p.join(directory.path, 'makhzani-backup-$timestamp.db'));
    await source.copy(destination.path);
    return destination;
  }

  Future<List<String>> checkIntegrity() async {
    final rows = await db.rawQuery('PRAGMA integrity_check');
    return rows.map((row) => '${row.values.first}').toList(growable: false);
  }
}
