import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

import 'model.dart';

class BookStore extends ChangeNotifier {
  BookStore._(this._db);
  final Database _db;
  List<Business> businesses = [];
  List<Worker> workers = [];
  List<CashEntry> cash = [];
  final Map<int, Map<String, DayRecord>> _days = {};
  Map<String, String> _preferences = {};
  List<DbRow> snapshots = [];

  static Future<BookStore> open({required String account}) async {
    if (!RegExp(r'^[a-f0-9]{64}$').hasMatch(account)) {
      throw ArgumentError('Invalid attendance account.');
    }
    final root = await getDatabasesPath();
    final db = await openDatabase(
      '$root/staff_book_$account.db',
      version: 1,
      onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
      onCreate: (db, _) async {
        final statements = [
          'CREATE TABLE businesses (id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL)',
          'CREATE TABLE workers (id INTEGER PRIMARY KEY AUTOINCREMENT, business_id INTEGER NOT NULL REFERENCES businesses(id) ON DELETE CASCADE, name TEXT NOT NULL, phone TEXT NOT NULL, salary_type INTEGER NOT NULL, salary INTEGER NOT NULL, overtime_rate INTEGER NOT NULL, order_rate INTEGER NOT NULL, working_days INTEGER NOT NULL, bank TEXT NOT NULL)',
          'CREATE INDEX staff_business ON workers(business_id)',
          'CREATE TABLE days (worker_id INTEGER NOT NULL REFERENCES workers(id) ON DELETE CASCADE, date TEXT NOT NULL, status INTEGER NOT NULL, units REAL NOT NULL, overtime INTEGER NOT NULL, orders INTEGER NOT NULL, order_rate INTEGER, adjustment INTEGER NOT NULL, adjustment_kind INTEGER NOT NULL, adjustment_notes TEXT NOT NULL, note TEXT NOT NULL, check_in TEXT NOT NULL, check_out TEXT NOT NULL, PRIMARY KEY(worker_id,date))',
          'CREATE TABLE cash (id INTEGER PRIMARY KEY AUTOINCREMENT, business_id INTEGER NOT NULL REFERENCES businesses(id) ON DELETE CASCADE, date TEXT NOT NULL, description TEXT NOT NULL, amount INTEGER NOT NULL, kind INTEGER NOT NULL)',
          'CREATE INDEX cash_month ON cash(business_id,date)',
          'CREATE TABLE prefs (key TEXT PRIMARY KEY, value TEXT NOT NULL)',
          'CREATE TABLE snapshots (id INTEGER PRIMARY KEY AUTOINCREMENT, stamp TEXT NOT NULL, content TEXT NOT NULL, workers INTEGER NOT NULL, records INTEGER NOT NULL, automatic INTEGER NOT NULL)',
        ];
        for (final statement in statements) {
          await db.execute(statement);
        }
        final id = await db.insert('businesses', {'name': 'Business Name'});
        await db.insert('prefs', {'key': 'business', 'value': '$id'});
      },
    );
    final store = BookStore._(db);
    await store._reload();
    return store;
  }

  Future<void> close() async {
    await _db.close();
    dispose();
  }

  Future<void> _reload() async {
    final data = await _db.transaction(
      (db) async => [
        await db.query('businesses', orderBy: 'id'),
        await db.query('workers', orderBy: 'id DESC'),
        await db.query('cash', orderBy: 'date DESC, id'),
        await db.query('days'),
        await db.query('prefs'),
        await db.query(
          'snapshots',
          columns: ['id', 'stamp', 'workers', 'records', 'automatic'],
          orderBy: 'id DESC',
        ),
      ],
    );
    businesses = data[0].map(Business.fromRow).toList();
    workers = data[1].map(Worker.fromRow).toList();
    cash = data[2].map(CashEntry.fromRow).toList();
    _days.clear();
    for (final row in data[3]) {
      final day = DayRecord.fromRow(row);
      (_days[day.workerId] ??= {})[dayKey(day.date)] = day;
    }
    _preferences = {
      for (final row in data[4])
        stringValue(row['key']): stringValue(row['value']),
    };
    snapshots = data[5];
    notifyListeners();
  }

  String preference(String key, String fallback) =>
      _preferences[key] ?? fallback;
  Business get selected =>
      businesses
          .where((business) => '${business.id}' == preference('business', ''))
          .firstOrNull ??
      businesses.first;
  List<Worker> get staff =>
      workers.where((worker) => worker.businessId == selected.id).toList();
  DayRecord record(int workerId, DateTime date) =>
      _days[workerId]?[dayKey(date)] ??
      DayRecord(workerId: workerId, date: date);
  Iterable<DayRecord> days(int workerId, DateTime start, DateTime end) =>
      (_days[workerId]?.values ?? const <DayRecord>[]).where(
        (day) => inRange(day.date, start, end),
      );
  Worker? worker(int id) =>
      workers.where((worker) => worker.id == id).firstOrNull;

  Future<void> setPreference(String key, String value) async {
    await _db.insert('prefs', {
      'key': key,
      'value': value,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    await _reload();
  }

  Future<void> businessName(String name, {int? id}) async {
    await _db.transaction((db) async {
      if (id != null) {
        await db.update(
          'businesses',
          {'name': name},
          where: 'id = ?',
          whereArgs: [id],
        );
      } else {
        final newId = await db.insert('businesses', {'name': name});
        await db.insert('prefs', {
          'key': 'business',
          'value': '$newId',
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
      await _autoBackup(db);
    });
    await _reload();
  }

  Future<void> saveWorker(Worker worker) async {
    await _db.transaction((db) async {
      if (worker.id == 0) {
        await db.insert('workers', worker.toRow());
      } else {
        await db.update(
          'workers',
          worker.toRow(),
          where: 'id = ? AND business_id = ?',
          whereArgs: [worker.id, worker.businessId],
        );
      }
      await _autoBackup(db);
    });
    await _reload();
  }

  Future<void> removeWorker(Worker worker) async {
    await _db.transaction((db) async {
      await db.delete(
        'workers',
        where: 'id = ? AND business_id = ?',
        whereArgs: [worker.id, worker.businessId],
      );
      await _autoBackup(db);
    });
    await _reload();
  }

  Future<void> saveDay(DayRecord day) async {
    await _db.transaction((db) async {
      if (day.isEmpty) {
        await db.delete(
          'days',
          where: 'worker_id = ? AND date = ?',
          whereArgs: [day.workerId, dayKey(day.date)],
        );
      } else {
        await db.insert(
          'days',
          day.toRow(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      await _autoBackup(db);
    });
    await _reload();
  }

  Future<void> saveCash(CashEntry entry) async {
    await _db.transaction((db) async {
      if (entry.id == 0) {
        await db.insert('cash', entry.toRow());
      } else {
        await db.update(
          'cash',
          entry.toRow(),
          where: 'id = ? AND business_id = ?',
          whereArgs: [entry.id, entry.businessId],
        );
      }
      await _autoBackup(db);
    });
    await _reload();
  }

  Future<void> removeCash(CashEntry entry) async {
    await _db.transaction((db) async {
      await db.delete(
        'cash',
        where: 'id = ? AND business_id = ?',
        whereArgs: [entry.id, entry.businessId],
      );
      await _autoBackup(db);
    });
    await _reload();
  }

  static const _backupTables = ['businesses', 'workers', 'days', 'cash'];
  Future<String> _capture(DatabaseExecutor db) async => jsonEncode({
    'format': 'daily-attendance',
    'version': 1,
    for (final table in _backupTables) table: await db.query(table),
  });
  Future<String> makeBackup() async {
    final content = await _db.transaction((db) async {
      final content = await _capture(db);
      await _storeSnapshot(db, content, false);
      return content;
    });
    await _reload();
    return content;
  }

  Future<void> _autoBackup(Transaction db) async {
    if (preference('auto_backup', 'false') == 'true') {
      final content = await _capture(db);
      await db.delete('snapshots', where: 'automatic = 1');
      await _storeSnapshot(db, content, true);
    }
  }

  Future<void> _storeSnapshot(
    DatabaseExecutor db,
    String content,
    bool automatic,
  ) async {
    final decoded = jsonDecode(content) as Map<String, dynamic>;
    await db.insert('snapshots', {
      'stamp': DateTime.now().toIso8601String(),
      'content': content,
      'workers': (decoded['workers'] as List).length,
      'records':
          (decoded['days'] as List).length + (decoded['cash'] as List).length,
      'automatic': automatic ? 1 : 0,
    });
  }

  Future<void> restoreSnapshot(int id) async {
    final rows = await _db.query(
      'snapshots',
      columns: ['content'],
      where: 'id = ?',
      whereArgs: [id],
    );
    if (rows.isEmpty) throw StateError('The backup was removed.');
    await restoreBackup(stringValue(rows.single['content']));
  }

  Future<void> deleteSnapshot(int id) async {
    await _db.delete('snapshots', where: 'id = ?', whereArgs: [id]);
    await _reload();
  }

  Future<void> restoreBackup(String content) async {
    final decoded = jsonDecode(content);
    if (decoded is! Map ||
        decoded['format'] != 'daily-attendance' ||
        decoded['version'] != 1) {
      throw const FormatException(
        'This file is not a Daily Attendance backup.',
      );
    }
    final tables = <String, List<DbRow>>{};
    for (final table in _backupTables) {
      final list = decoded[table];
      if (list is! List) {
        throw const FormatException('The backup is incomplete.');
      }
      tables[table] = list
          .map((row) => Map<String, Object?>.from(row as Map))
          .toList();
    }
    if (tables['businesses']!.isEmpty) {
      throw const FormatException('The backup has no business.');
    }
    for (final row in tables['workers']!) {
      Worker.fromRow(row);
    }
    for (final row in tables['days']!) {
      DayRecord.fromRow(row);
    }
    for (final row in tables['cash']!) {
      final amount = row['amount'];
      if (amount is! int || amount <= 0) {
        throw const FormatException(
          'The backup contains an invalid Cashbook amount.',
        );
      }
      CashEntry.fromRow(row);
    }
    await _db.transaction((db) async {
      for (final table in _backupTables.reversed) {
        await db.delete(table);
      }
      for (final table in _backupTables) {
        for (final row in tables[table]!) {
          await db.insert(table, row);
        }
      }
      await db.insert('prefs', {
        'key': 'business',
        'value': '${tables['businesses']!.first['id']}',
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    });
    await _reload();
  }
}
