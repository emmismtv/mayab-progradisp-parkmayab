import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Base SQLite local (singleton). Guarda una copia de los datos del servidor
/// para usar la app sin conexión, más la foto de cada reserva.
///
/// Entidades: slots, reservations y vehicles.
/// (Los permisos no se guardan: se consultan siempre al servidor.)
class AppDatabase {
  AppDatabase._();
  static final AppDatabase instance = AppDatabase._();

  static const _version = 3;
  Database? _db;

  Future<Database> get database async => _db ??= await _open();

  Future<Database> _open() async {
    final path = p.join(await getDatabasesPath(), 'parkmayab.db');
    return openDatabase(
      path,
      version: _version,
      onCreate: (db, _) => _createTables(db),
      // v1 (Parcial 2) guardaba todo localmente; v2 no tenía tipo de cajón.
      // Como es una copia del servidor, se recrean las tablas.
      onUpgrade: (db, oldVersion, _) async {
        if (oldVersion < 3) {
          await db.execute('DROP TABLE IF EXISTS slots');
          await db.execute('DROP TABLE IF EXISTS reservations');
          await db.execute('DROP TABLE IF EXISTS vehicles');
          await _createTables(db);
        }
      },
    );
  }

  Future<void> _createTables(Database db) async {
    await db.execute('''
      CREATE TABLE slots(
        id INTEGER PRIMARY KEY,
        floor INTEGER NOT NULL,
        wing TEXT NOT NULL,
        number INTEGER NOT NULL,
        status INTEGER NOT NULL,
        kind INTEGER NOT NULL DEFAULT 0,
        mine INTEGER NOT NULL DEFAULT 0
      )''');
    await db.execute('''
      CREATE TABLE reservations(
        id INTEGER PRIMARY KEY,
        slot_id INTEGER NOT NULL,
        slot_code TEXT NOT NULL,
        floor INTEGER NOT NULL,
        wing TEXT NOT NULL,
        slot_kind INTEGER NOT NULL DEFAULT 0,
        vehicle_id INTEGER,
        plate TEXT NOT NULL,
        status INTEGER NOT NULL,
        estimated_hours INTEGER NOT NULL,
        needs_accessible INTEGER NOT NULL DEFAULT 0,
        note TEXT,
        lat REAL NOT NULL,
        lng REAL NOT NULL,
        distance_m INTEGER NOT NULL DEFAULT 0,
        created_at INTEGER NOT NULL,
        expires_at INTEGER NOT NULL,
        checked_in_at INTEGER,
        checked_out_at INTEGER,
        photo_file TEXT
      )''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS vehicles(
        id INTEGER PRIMARY KEY,
        plate TEXT NOT NULL,
        brand TEXT NOT NULL,
        model TEXT NOT NULL,
        color TEXT NOT NULL,
        year INTEGER NOT NULL,
        is_electric INTEGER NOT NULL DEFAULT 0,
        insurance_expires TEXT NOT NULL
      )''');
  }
}
