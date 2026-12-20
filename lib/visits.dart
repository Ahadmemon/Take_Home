import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

enum VisitOutcome {
  completed('Completed'),
  followUp('Follow-up'),
  closed('Shop closed');

  const VisitOutcome(this.label);
  final String label;
}

class Visit {
  const Visit({
    required this.id,
    required this.shop,
    required this.outcome,
    required this.note,
    required this.createdAt,
    this.synced = false,
  });

  final String id;
  final String shop;
  final VisitOutcome outcome;
  final String note;
  final DateTime createdAt;
  final bool synced;

  Map<String, Object?> toRow() => {
    'id': id,
    'shop': shop,
    'outcome': outcome.name,
    'note': note,
    'created_at': createdAt.millisecondsSinceEpoch,
    'synced': synced ? 1 : 0,
  };

  factory Visit.fromRow(Map<String, Object?> row) => Visit(
    id: row['id'] as String,
    shop: row['shop'] as String,
    outcome: VisitOutcome.values.byName(row['outcome'] as String),
    note: row['note'] as String,
    createdAt: DateTime.fromMillisecondsSinceEpoch(row['created_at'] as int),
    synced: row['synced'] == 1,
  );
}

abstract interface class VisitStore {
  Future<void> insert(Visit visit);
  Future<List<Visit>> forDay(DateTime day);
  Future<List<Visit>> pending();
  Future<void> markSynced(String id);
}

class SqliteVisitStore implements VisitStore {
  SqliteVisitStore(this.db);
  final Database db;

  static Future<SqliteVisitStore> open({String? path}) async {
    final databasePath =
        path ?? p.join(await getDatabasesPath(), 'fieldbook.db');
    final db = await openDatabase(
      databasePath,
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE visits (
            id TEXT PRIMARY KEY,
            shop TEXT NOT NULL,
            outcome TEXT NOT NULL,
            note TEXT NOT NULL,
            created_at INTEGER NOT NULL,
            synced INTEGER NOT NULL DEFAULT 0
          )
        ''');
        await db.execute('CREATE INDEX visits_created ON visits(created_at)');
        await db.execute(
          'CREATE TABLE stub_receipts (id TEXT PRIMARY KEY, payload TEXT NOT NULL)',
        );
      },
    );
    return SqliteVisitStore(db);
  }

  @override
  Future<void> insert(Visit visit) async {
    await db.insert('visits', visit.toRow());
  }

  @override
  Future<List<Visit>> forDay(DateTime day) async {
    // Construct local midnights separately to handle daylight-saving changes.
    final start = DateTime(day.year, day.month, day.day);
    final end = DateTime(day.year, day.month, day.day + 1);
    final rows = await db.query(
      'visits',
      where: 'created_at >= ? AND created_at < ?',
      whereArgs: [start.millisecondsSinceEpoch, end.millisecondsSinceEpoch],
      orderBy: 'created_at DESC, id DESC',
    );
    return rows.map(Visit.fromRow).toList();
  }

  @override
  Future<List<Visit>> pending() async {
    final rows = await db.query(
      'visits',
      where: 'synced = 0',
      orderBy: 'created_at ASC',
    );
    return rows.map(Visit.fromRow).toList();
  }

  @override
  Future<void> markSynced(String id) async {
    await db.update('visits', {'synced': 1}, where: 'id = ?', whereArgs: [id]);
  }
}

abstract interface class VisitEndpoint {
  Future<void> send(Visit visit);
}

/// A local stand-in for a server. IDs are idempotency keys.
class LocalVisitEndpoint implements VisitEndpoint {
  LocalVisitEndpoint(this.store, {this.fail = false});
  final SqliteVisitStore store;
  final bool fail;

  @override
  Future<void> send(Visit visit) async {
    await Future<void>.delayed(const Duration(milliseconds: 600));
    if (fail) throw StateError('Simulated connection failure');
    await store.db.insert('stub_receipts', {
      'id': visit.id,
      'payload': jsonEncode(visit.toRow()),
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
  }
}

class VisitController extends ChangeNotifier {
  VisitController(
    this.store,
    this.endpoint, {
    this.retryInterval = const Duration(seconds: 20),
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final VisitStore store;
  final VisitEndpoint endpoint;
  final Duration retryInterval;
  final DateTime Function() _clock;
  final Random _random = Random.secure();
  Timer? _timer;
  bool _running = false;
  bool _requested = false;
  bool _disposed = false;
  Future<void>? _refreshFuture;
  bool _refreshAgain = false;
  List<Visit> visits = [];
  int pendingCount = 0;
  bool syncFailed = false;
  bool syncing = false;
  String? error;

  DateTime now() => _clock();

  void _update() {
    if (!_disposed) notifyListeners();
  }

  Future<void> refresh() {
    if (_refreshFuture != null) {
      _refreshAgain = true;
      return _refreshFuture!;
    }
    return _refreshFuture = _runRefresh();
  }

  Future<void> _runRefresh() async {
    try {
      do {
        _refreshAgain = false;
        try {
          final today = await store.forDay(_clock());
          final pending = await store.pending();
          visits = today;
          pendingCount = pending.length;
          error = null;
        } catch (_) {
          error = 'Could not read visits on this device. Please try again.';
        }
        _update();
      } while (_refreshAgain && !_disposed);
    } finally {
      _refreshFuture = null;
    }
  }

  Future<void> start() async {
    await refresh();
    if (_disposed) return;
    _timer ??= Timer.periodic(retryInterval, (_) {
      unawaited(refresh());
      unawaited(sync());
    });
    unawaited(sync());
  }

  Future<void> log(String shop, VisitOutcome outcome, String note) async {
    final createdAt = _clock();
    final id =
        '${createdAt.microsecondsSinceEpoch}-${_random.nextInt(1 << 32)}';
    await store.insert(
      Visit(
        id: id,
        shop: shop.trim(),
        outcome: outcome,
        note: note.trim(),
        createdAt: createdAt,
      ),
    );
    await refresh();
    unawaited(sync());
  }

  Future<void> sync() async {
    _requested = true;
    if (_running) return;
    _running = true;
    try {
      while (_requested && !_disposed) {
        _requested = false;
        final pending = await store.pending();
        syncing = pending.isNotEmpty;
        syncFailed = false;
        _update();
        for (final visit in pending) {
          if (_disposed) break;
          try {
            await endpoint.send(visit).timeout(const Duration(seconds: 10));
            await store.markSynced(visit.id);
          } catch (_) {
            // Keep the row pending. A later attempt uses the same ID.
            syncFailed = true;
          }
        }
        syncing = false;
        await refresh();
      }
    } catch (_) {
      syncFailed = true;
      error = 'Could not access the sync queue. Please try again.';
    } finally {
      _running = false;
      syncing = false;
      _update();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    super.dispose();
  }
}
