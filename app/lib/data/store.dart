import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'analytics.dart';

class Store {
  Store._(this.db);
  final Database db;

  static Future<Store> open({String? path}) async {
    final file = path ?? p.join(await getDatabasesPath(), 'solar_one.db');
    return Store._(await openDatabase(file, version: 1, onCreate: (d, _) async {
      await d.execute('CREATE TABLE samples(t INTEGER PRIMARY KEY, pvW REAL, outW REAL, state INTEGER, yieldWh INTEGER, '
          'batW REAL, soc INTEGER, batV REAL, temp REAL, spread REAL)');
      await d.execute('CREATE TABLE kv(k TEXT PRIMARY KEY, v TEXT)');
      await d.execute('CREATE TABLE events(t INTEGER, kind TEXT, title TEXT, body TEXT)');
    }));
  }

  Future<void> addSample(Sample s) => db.insert('samples', s.toRow(), conflictAlgorithm: ConflictAlgorithm.replace);

  Future<List<Sample>> between(DateTime a, DateTime b) async => (await db.query('samples',
          where: 't >= ? AND t < ?', whereArgs: [a.millisecondsSinceEpoch, b.millisecondsSinceEpoch], orderBy: 't'))
      .map(Sample.fromRow).toList();

  Future<Sample?> lastYieldBefore(DateTime a) async {
    final r = await db.query('samples', where: 't < ? AND yieldWh IS NOT NULL', whereArgs: [a.millisecondsSinceEpoch], orderBy: 't DESC', limit: 1);
    return r.isEmpty ? null : Sample.fromRow(r.first);
  }

  Future<Sample?> lastSoc() async {
    final r = await db.query('samples', where: 'soc IS NOT NULL', orderBy: 't DESC', limit: 1);
    return r.isEmpty ? null : Sample.fromRow(r.first);
  }

  Future<Map<String, String>> settings() async =>
      {for (final r in await db.query('kv')) r['k'] as String: r['v'] as String};
  Future<void> set(String k, String v) => db.insert('kv', {'k': k, 'v': v}, conflictAlgorithm: ConflictAlgorithm.replace);
  Future<void> unset(String k) => db.delete('kv', where: 'k = ?', whereArgs: [k]);

  Future<void> addEvent(String kind, String title, String body) =>
      db.insert('events', {'t': DateTime.now().millisecondsSinceEpoch, 'kind': kind, 'title': title, 'body': body});
  Future<List<Map<String, Object?>>> events() => db.query('events', orderBy: 't DESC', limit: 50);
}
