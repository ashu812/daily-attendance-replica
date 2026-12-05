import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

import 'model.dart';

enum _BookData { businesses, workers, cash, days, preferences, snapshots }

typedef _BackupSnapshot = ({String content, int workers, int records});

class StaffContactAlreadyAdded implements Exception {
  const StaffContactAlreadyAdded();
}

class BookStore extends ChangeNotifier {
  BookStore._(this._db);
  final Database _db;
  List<Business> businesses = [];
  List<Worker> workers = [];
  List<CashEntry> cash = [];
  final Map<int, Map<String, DayRecord>> _days = {};
  Map<String, String> _preferences = {};
  List<DbRow> snapshots = [];
  Future<void> _pendingWrite = Future<void>.value();
  Future<void>? _closing;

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

  Future<void> close() => _closing ??= _close();

  Future<void> _close() async {
    await _pendingWrite;
    await _db.close();
    dispose();
  }

  Future<void> _reload() async {
    final data = await _db.transaction((db) => _read(db, _BookData.values));
    _publish(data);
  }

  Future<Map<_BookData, List<DbRow>>> _read(
    Transaction db,
    List<_BookData> sections, {
    int? daysForWorker,
  }) async => {
    if (sections.contains(_BookData.businesses))
      _BookData.businesses: await db.query('businesses', orderBy: 'id'),
    if (sections.contains(_BookData.workers))
      _BookData.workers: await db.query('workers', orderBy: 'id DESC'),
    if (sections.contains(_BookData.cash))
      _BookData.cash: await db.query('cash', orderBy: 'date DESC, id'),
    if (sections.contains(_BookData.days))
      _BookData.days: await db.query(
        'days',
        where: daysForWorker == null ? null : 'worker_id = ?',
        whereArgs: daysForWorker == null ? null : [daysForWorker],
      ),
    if (sections.contains(_BookData.preferences))
      _BookData.preferences: await db.query('prefs'),
    if (sections.contains(_BookData.snapshots))
      _BookData.snapshots: await db.query(
        'snapshots',
        columns: ['id', 'stamp', 'workers', 'records', 'automatic'],
        orderBy: 'id DESC',
      ),
  };

  Future<T> _write<T>(
    List<_BookData> sections,
    Future<T> Function(Transaction) change, {
    bool autoBackup = false,
    int? daysForWorker,
  }) {
    if (_closing != null) {
      return Future.error(StateError('The store is closing.'));
    }
    // Commit and publish each change before the next write reads our cache.
    final operation = _pendingWrite.then((_) async {
      final (value, data) = await _db.transaction((db) async {
        final value = await change(db);
        final makeSnapshot =
            autoBackup && preference('auto_backup', 'false') == 'true';
        if (makeSnapshot) await _autoBackup(db);
        final data = await _read(
          db,
          makeSnapshot ? [...sections, _BookData.snapshots] : sections,
          daysForWorker: daysForWorker,
        );
        return (value, data);
      });
      _publish(data, daysForWorker: daysForWorker);
      return value;
    });
    _pendingWrite = operation.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return operation;
  }

  void _publish(Map<_BookData, List<DbRow>> data, {int? daysForWorker}) {
    if (data[_BookData.businesses] case final rows?) {
      businesses = rows.map(Business.fromRow).toList();
    }
    if (data[_BookData.workers] case final rows?) {
      workers = rows.map(Worker.fromRow).toList();
    }
    if (data[_BookData.cash] case final rows?) {
      cash = rows.map(CashEntry.fromRow).toList();
    }
    if (data[_BookData.days] case final rows?) {
      if (daysForWorker == null) {
        _days.clear();
      } else {
        _days.remove(daysForWorker);
      }
      for (final row in rows) {
        final day = DayRecord.fromRow(row);
        (_days[day.workerId] ??= {})[dayKey(day.date)] = day;
      }
    }
    if (data[_BookData.preferences] case final rows?) {
      _preferences = {
        for (final row in rows)
          stringValue(row['key']): stringValue(row['value']),
      };
    }
    if (data[_BookData.snapshots] case final rows?) {
      snapshots = rows;
    }
    notifyListeners();
  }

  String preference(String key, String fallback) =>
      _preferences[key] ?? fallback;
  Business get selected {
    final selectedId = preference('business', '');
    return businesses
            .where((business) => '${business.id}' == selectedId)
            .firstOrNull ??
        businesses.first;
  }

  List<Worker> get staff {
    if (workers.isEmpty) return [];
    final businessId = selected.id;
    return workers.where((worker) => worker.businessId == businessId).toList();
  }

  DayRecord record(int workerId, DateTime date) =>
      _days[workerId]?[dayKey(date)] ??
      DayRecord(workerId: workerId, date: date);
  Iterable<DayRecord> days(int workerId, DateTime start, DateTime end) =>
      (_days[workerId]?.values ?? const <DayRecord>[]).where(
        (day) => inRange(day.date, start, end),
      );
  Worker? worker(int id) =>
      workers.where((worker) => worker.id == id).firstOrNull;

  Future<void> setPreference(String key, String value) =>
      _write(const [_BookData.preferences], (db) async {
        await db.insert('prefs', {
          'key': key,
          'value': value,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      });

  Future<void> businessName(String name, {int? id}) => _write(
    id == null
        ? const [_BookData.businesses, _BookData.preferences]
        : const [_BookData.businesses],
    (db) async {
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
    },
    autoBackup: true,
  );

  Future<void> saveWorker(Worker worker, {bool fromContact = false}) =>
      _write(const [_BookData.workers], (db) async {
        if (worker.id == 0) {
          if (fromContact) {
            final phone = normalizeStaffPhone(worker.phone);
            final staff = await db.query(
              'workers',
              columns: ['phone'],
              where: 'business_id = ?',
              whereArgs: [worker.businessId],
            );
            if (phone.isNotEmpty &&
                staff.any(
                  (row) =>
                      normalizeStaffPhone(stringValue(row['phone'])) == phone,
                )) {
              throw const StaffContactAlreadyAdded();
            }
          }
          await db.insert('workers', worker.toRow());
        } else {
          await db.update(
            'workers',
            worker.toRow(),
            where: 'id = ? AND business_id = ?',
            whereArgs: [worker.id, worker.businessId],
          );
        }
      }, autoBackup: true);

  Future<void> removeWorker(Worker worker) => _write(
    const [_BookData.workers, _BookData.days],
    (db) async {
      await db.delete(
        'workers',
        where: 'id = ? AND business_id = ?',
        whereArgs: [worker.id, worker.businessId],
      );
    },
    autoBackup: true,
    daysForWorker: worker.id,
  );

  Future<void> saveDay(DayRecord day) => _write(
    const [_BookData.days],
    (db) async {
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
    },
    autoBackup: true,
    daysForWorker: day.workerId,
  );

  Future<void> saveCash(CashEntry entry) =>
      _write(const [_BookData.cash], (db) async {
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
      }, autoBackup: true);

  Future<void> removeCash(CashEntry entry) =>
      _write(const [_BookData.cash], (db) async {
        await db.delete(
          'cash',
          where: 'id = ? AND business_id = ?',
          whereArgs: [entry.id, entry.businessId],
        );
      }, autoBackup: true);

  static const _backupTables = ['businesses', 'workers', 'days', 'cash'];
  Future<_BackupSnapshot> _capture(DatabaseExecutor db) async {
    final tables = {
      for (final table in _backupTables) table: await db.query(table),
    };
    return (
      content: jsonEncode({
        'format': 'daily-attendance',
        'version': 1,
        ...tables,
      }),
      workers: tables['workers']!.length,
      records: tables['days']!.length + tables['cash']!.length,
    );
  }

  Future<String> makeBackup() =>
      _write(const [_BookData.snapshots], (db) async {
        final snapshot = await _capture(db);
        await _storeSnapshot(db, snapshot, false);
        return snapshot.content;
      });

  Future<void> _autoBackup(Transaction db) async {
    final snapshot = await _capture(db);
    await db.delete('snapshots', where: 'automatic = 1');
    await _storeSnapshot(db, snapshot, true);
  }

  Future<void> _storeSnapshot(
    DatabaseExecutor db,
    _BackupSnapshot snapshot,
    bool automatic,
  ) async {
    await db.insert('snapshots', {
      'stamp': DateTime.now().toIso8601String(),
      'content': snapshot.content,
      'workers': snapshot.workers,
      'records': snapshot.records,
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

  Future<void> deleteSnapshot(int id) =>
      _write(const [_BookData.snapshots], (db) async {
        await db.delete('snapshots', where: 'id = ?', whereArgs: [id]);
      });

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
    await _write(_BookData.values, (db) async {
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
  }
}
