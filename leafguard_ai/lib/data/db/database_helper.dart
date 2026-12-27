import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

class DatabaseHelper {
  DatabaseHelper._();
  static final DatabaseHelper instance = DatabaseHelper._();

  static const String _dbName = 'leafguard_ai.db';
  static const int _dbVersion = 1;

  Database? _db;

  Future<Database> get database async {
    if (_db != null) return _db!;
    _db = await _initDb();
    return _db!;
  }

  Future<Database> _initDb() async {
    final dbPath = await getDatabasesPath();
    final fullPath = p.join(dbPath, _dbName);
    return openDatabase(
      fullPath,
      version: _dbVersion,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE scans (
        id TEXT PRIMARY KEY,
        report_id TEXT NOT NULL,
        created_at INTEGER NOT NULL,
        source TEXT NOT NULL,
        filename TEXT NOT NULL,
        width INTEGER NOT NULL,
        height INTEGER NOT NULL,
        disease TEXT NOT NULL,
        confidence REAL NOT NULL,
        probs_json TEXT NOT NULL,
        affected_pct REAL NOT NULL,
        severity TEXT NOT NULL,
        low_confidence INTEGER NOT NULL,
        original_path TEXT NOT NULL,
        processed_path TEXT NOT NULL,
        thumb_path TEXT NOT NULL,
        model_name TEXT NOT NULL,
        model_version TEXT NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX idx_scans_created_at ON scans (created_at DESC)',
    );
    await db.execute(
      'CREATE INDEX idx_scans_disease ON scans (disease)',
    );
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    // Migration-ready hook for future schema versions.
  }
}
