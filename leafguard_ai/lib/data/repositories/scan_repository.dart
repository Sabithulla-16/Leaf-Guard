import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';
import '../db/database_helper.dart';
import '../models/scan_record.dart';

class ScanStats {
  final int total;
  final int healthy;
  final int diseased;

  const ScanStats({
    required this.total,
    required this.healthy,
    required this.diseased,
  });
}

class ScanRepository {
  final DatabaseHelper _dbHelper;
  final Future<Directory> Function()? _docsDirProvider;

  ScanRepository({
    DatabaseHelper? dbHelper,
    Future<Directory> Function()? docsDirProvider,
  })  : _dbHelper = dbHelper ?? DatabaseHelper.instance,
        _docsDirProvider = docsDirProvider;

  Future<Directory> _getScansRoot() async {
    final docs = _docsDirProvider != null
        ? await _docsDirProvider()
        : await getApplicationDocumentsDirectory();
    final root = Directory(p.join(docs.path, 'scans'));
    if (!await root.exists()) {
      await root.create(recursive: true);
    }
    return root;
  }

  Future<Directory> getScanDir(String scanId) async {
    final root = await _getScansRoot();
    final dir = Directory(p.join(root.path, scanId));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<void> insertScan(ScanRecord record) async {
    final db = await _dbHelper.database;
    await db.insert(
      'scans',
      record.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<ScanRecord>> getAllScans({
    String? diseaseFilter,
    String? searchQuery,
    int? limit,
  }) async {
    final db = await _dbHelper.database;
    final whereParts = <String>[];
    final whereArgs = <Object?>[];

    if (diseaseFilter != null && diseaseFilter.isNotEmpty) {
      whereParts.add('disease = ?');
      whereArgs.add(diseaseFilter);
    }
    if (searchQuery != null && searchQuery.trim().isNotEmpty) {
      final q = '%${searchQuery.trim().toLowerCase()}%';
      whereParts.add(
        '(LOWER(disease) LIKE ? OR LOWER(report_id) LIKE ? OR LOWER(filename) LIKE ?)',
      );
      whereArgs.addAll([q, q, q]);
    }

    final rows = await db.query(
      'scans',
      where: whereParts.isEmpty ? null : whereParts.join(' AND '),
      whereArgs: whereArgs.isEmpty ? null : whereArgs,
      orderBy: 'created_at DESC',
      limit: limit,
    );
    return rows.map(ScanRecord.fromMap).toList();
  }

  Future<ScanRecord?> getScanById(String id) async {
    final db = await _dbHelper.database;
    final rows = await db.query(
      'scans',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return ScanRecord.fromMap(rows.first);
  }

  Future<ScanStats> getStats() async {
    final db = await _dbHelper.database;
    final totalRes = await db.rawQuery('SELECT COUNT(*) as c FROM scans');
    final healthyRes = await db.rawQuery(
      "SELECT COUNT(*) as c FROM scans WHERE disease = 'Tomato___healthy'",
    );
    final total = (totalRes.first['c'] as int?) ?? 0;
    final healthy = (healthyRes.first['c'] as int?) ?? 0;
    return ScanStats(
      total: total,
      healthy: healthy,
      diseased: total - healthy,
    );
  }

  Future<void> deleteScan(String id) async {
    final db = await _dbHelper.database;
    await db.delete('scans', where: 'id = ?', whereArgs: [id]);
    try {
      final root = await _getScansRoot();
      final dir = Directory(p.join(root.path, id));
      if (await dir.exists()) {
        await dir.delete(recursive: true);
      }
    } catch (_) {
      // Best-effort file cleanup
    }
  }

  Future<void> clearAllScans() async {
    final db = await _dbHelper.database;
    await db.delete('scans');
    try {
      final root = await _getScansRoot();
      if (await root.exists()) {
        await root.delete(recursive: true);
      }
    } catch (_) {}
  }

  /// Returns total bytes used by saved scan files on disk.
  Future<int> getStorageUsageBytes() async {
    try {
      final root = await _getScansRoot();
      if (!await root.exists()) return 0;
      var total = 0;
      await for (final entity in root.list(recursive: true, followLinks: false)) {
        if (entity is File) {
          total += await entity.length();
        }
      }
      return total;
    } catch (_) {
      return 0;
    }
  }
}
