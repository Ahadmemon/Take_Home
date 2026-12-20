import 'dart:io';

import 'package:field_visits/visits.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Visit sample(String id, DateTime date) => Visit(
  id: id,
  shop: 'Riverside Market',
  outcome: VisitOutcome.followUp,
  note: 'Return on Friday',
  createdAt: date,
);

class MemoryStore implements VisitStore {
  final rows = <String, Visit>{};

  @override
  Future<void> insert(Visit visit) async => rows[visit.id] = visit;

  @override
  Future<List<Visit>> forDay(DateTime day) async => rows.values
      .where(
        (v) =>
            v.createdAt.year == day.year &&
            v.createdAt.month == day.month &&
            v.createdAt.day == day.day,
      )
      .toList();

  @override
  Future<List<Visit>> pending() async =>
      rows.values.where((v) => !v.synced).toList();

  @override
  Future<void> markSynced(String id) async {
    final v = rows[id]!;
    rows[id] = Visit(
      id: v.id,
      shop: v.shop,
      outcome: v.outcome,
      note: v.note,
      createdAt: v.createdAt,
      synced: true,
    );
  }
}

class FlakyEndpoint implements VisitEndpoint {
  bool failing = true;
  final attempts = <String>[];

  @override
  Future<void> send(Visit visit) async {
    attempts.add(visit.id);
    if (failing) throw StateError('offline');
  }
}

void main() {
  test('failed sends stay pending and retry with the same ID', () async {
    final store = MemoryStore();
    final endpoint = FlakyEndpoint();
    final controller = VisitController(store, endpoint);
    addTearDown(controller.dispose);
    await store.insert(sample('one', DateTime.now()));

    await controller.sync();
    expect(controller.syncFailed, isTrue);
    expect(controller.pendingCount, 1);
    expect((await store.pending()).single.id, 'one');

    endpoint.failing = false;
    await controller.sync();
    expect(endpoint.attempts, ['one', 'one']);
    expect(await store.pending(), isEmpty);
    expect(controller.visits.single.synced, isTrue);
    expect(controller.syncFailed, isFalse);
  });

  test('SQLite retains visits and sync state across reopening', () async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final directory = await Directory.systemTemp.createTemp('fieldbook-test-');
    addTearDown(() => directory.delete(recursive: true));
    final path = p.join(directory.path, 'test.db');
    final day = DateTime(2025, 6, 10, 12);
    var store = await SqliteVisitStore.open(path: path);
    await store.insert(sample('today', day));
    await store.insert(sample('yesterday', DateTime(2025, 6, 9, 23, 59)));
    await store.markSynced('today');
    await store.db.close();

    store = await SqliteVisitStore.open(path: path);
    final today = await store.forDay(day);
    expect(today.single.id, 'today');
    expect(today.single.synced, isTrue);
    expect((await store.pending()).single.id, 'yesterday');
    await store.db.close();
  });

  test('LocalVisitEndpoint deduplicates repeated IDs', () async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final directory = await Directory.systemTemp.createTemp('fieldbook-idem-');
    addTearDown(() => directory.delete(recursive: true));
    final path = p.join(directory.path, 'test.db');
    final store = await SqliteVisitStore.open(path: path);
    addTearDown(store.db.close);

    final endpoint = LocalVisitEndpoint(store);
    final visit = sample('dup-id', DateTime(2025, 6, 10, 12));
    await endpoint.send(visit);
    await endpoint.send(visit);

    final receipts = await store.db.query('stub_receipts');
    expect(receipts, hasLength(1));
    expect(receipts.single['id'], 'dup-id');
  });

  test('forDay orders newest first and excludes next midnight', () async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final directory = await Directory.systemTemp.createTemp('fieldbook-day-');
    addTearDown(() => directory.delete(recursive: true));
    final path = p.join(directory.path, 'test.db');
    final store = await SqliteVisitStore.open(path: path);
    addTearDown(store.db.close);

    await store.insert(sample('start', DateTime(2025, 6, 10, 0, 0)));
    await store.insert(sample('mid', DateTime(2025, 6, 10, 12, 0)));
    await store.insert(sample('end', DateTime(2025, 6, 10, 23, 59, 59)));
    await store.insert(sample('next', DateTime(2025, 6, 11, 0, 0)));

    final results = await store.forDay(DateTime(2025, 6, 10));
    expect(results.map((v) => v.id).toList(), ['end', 'mid', 'start']);
  });

  test('partial sync failure keeps only failed visits pending', () async {
    final store = MemoryStore();
    final endpoint = _SelectiveEndpoint(failIds: {'two'});
    final controller = VisitController(store, endpoint);
    addTearDown(controller.dispose);

    final now = DateTime.now();
    await store.insert(sample('one', now));
    await store.insert(sample('two', now));

    await controller.sync();
    expect(controller.syncFailed, isTrue);
    expect(controller.pendingCount, 1);
    expect((await store.pending()).single.id, 'two');

    endpoint.failIds.clear();
    await controller.sync();
    expect(controller.syncFailed, isFalse);
    expect(controller.pendingCount, 0);
    expect(endpoint.attempts, ['one', 'two', 'two']);
  });

  test('log trims fields and saves locally before syncing', () async {
    final store = MemoryStore();
    final endpoint = FlakyEndpoint();
    final controller = VisitController(store, endpoint);
    addTearDown(controller.dispose);

    await controller.log(
      '  Riverside Market  ',
      VisitOutcome.closed,
      '  Back tomorrow  ',
    );

    expect(controller.visits, hasLength(1));
    final saved = controller.visits.single;
    expect(saved.shop, 'Riverside Market');
    expect(saved.note, 'Back tomorrow');
    expect(saved.outcome, VisitOutcome.closed);
    expect(saved.synced, isFalse);
    expect(controller.pendingCount, 1);
  });

  test('sync stops sending remaining visits after dispose', () async {
    final store = MemoryStore();
    final endpoint = _DisposingEndpoint();
    final controller = VisitController(store, endpoint);
    endpoint.onFirstSend = controller.dispose;

    final now = DateTime.now();
    await store.insert(sample('one', now));
    await store.insert(sample('two', now));

    await controller.sync();
    expect(endpoint.attempts, ['one']);
  });

  test('refresh rolls over to the next day using injected clock', () async {
    final store = MemoryStore();
    var now = DateTime(2025, 6, 10, 23, 59);
    final controller = VisitController(
      store,
      FlakyEndpoint(),
      clock: () => now,
    );
    addTearDown(controller.dispose);

    await controller.log('Late Night Shop', VisitOutcome.completed, 'Closed');
    expect(controller.visits.map((v) => v.shop), ['Late Night Shop']);

    now = DateTime(2025, 6, 11, 0, 1);
    await controller.refresh();
    expect(controller.visits, isEmpty);
    expect(controller.pendingCount, 1);
  });
}

class _SelectiveEndpoint implements VisitEndpoint {
  _SelectiveEndpoint({required this.failIds});
  final Set<String> failIds;
  final attempts = <String>[];

  @override
  Future<void> send(Visit visit) async {
    attempts.add(visit.id);
    if (failIds.contains(visit.id)) throw StateError('offline');
  }
}

class _DisposingEndpoint implements VisitEndpoint {
  final attempts = <String>[];
  void Function()? onFirstSend;

  @override
  Future<void> send(Visit visit) async {
    attempts.add(visit.id);
    if (attempts.length == 1) onFirstSend?.call();
  }
}
