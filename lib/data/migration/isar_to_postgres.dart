import 'package:isar/isar.dart';
import 'package:postgres/postgres.dart';

import '../local/isar_service.dart';
import '../models/customer_model.dart';
import '../models/employee_model.dart';
import '../models/history_log_model.dart';
import '../models/player_session_model.dart';
import '../models/reservation_model.dart';
import '../models/table_model.dart';
import '../remote/postgres_service.dart';

/// Göçürmegiň netijesi
class MigrationResult {
  final Map<String, int> moved;
  final String? error;

  const MigrationResult({required this.moved, this.error});

  bool get isOk => error == null;
  int get total => moved.values.fold(0, (a, b) => a + b);
}

/// NUMERIC sütünler NaN/Infinity kabul etmeýär. Isar-da beýle bahalar
/// bar bolsa (meselem boş meýdandan gelen), 0-a getirilýär.
double _safe(double v) => (v.isNaN || v.isInfinite) ? 0.0 : v;

double? _safeOrNull(double? v) => v == null ? null : _safe(v);

Future<Result> _q(
  TxSession tx,
  String sql,
  Map<String, Object?> params,
) =>
    tx.execute(Sql.named(sql), parameters: params);

/// Isar-daky maglumatlary PostgreSQL-e göçürýär.
///
/// Ählisi bir tranzaksiýada: ýarysynda ýalňyşlyk bolsa hiç zat ýazylmaýar,
/// baza öňki durkunda galýar.
///
/// Isar-a degilmeýär, diňe okalýar.
Future<MigrationResult> migrateIsarToPostgres() async {
  try {
    if (!await PostgresService.ping()) {
      return const MigrationResult(
        moved: {},
        error: 'PostgreSQL bilen birikme ýok',
      );
    }

    final notEmpty = await _findNonEmptyTable();
    if (notEmpty != null) {
      return MigrationResult(
        moved: const {},
        error: 'Baza boş däl ("$notEmpty" dolu). Iki gezek göçürilmez ýaly '
            'göçürme togtadyldy.',
      );
    }

    final moved = await PostgresService.transaction(_migrateAll);
    return MigrationResult(moved: moved);
  } catch (e) {
    return MigrationResult(moved: const {}, error: '$e');
  }
}

Future<Map<String, int>> _migrateAll(TxSession tx) async {
  final isar = IsarService.isar;
  final moved = <String, int>{};

  final tableIds = <int, int>{};
  final customerIds = <int, int>{};
  final employeeIds = <int, int>{};
  final sessionIds = <int, int>{};

  // ── Stollar ───────────────────────────────────────────────
  for (final t in await isar.tableModels.where().findAll()) {
    final res = await _q(
      tx,
      '''
      INSERT INTO game_tables (name, price_per_hour, max_users, status, created_at)
      VALUES (@name, @price, @max, @status, @created) RETURNING id
      ''',
      {
        'name': t.name,
        'price': _safe(t.pricePerHour),
        'max': t.maxUsers,
        'status': t.status == TableStatus.active ? 'active' : 'available',
        'created': t.createdAt,
      },
    );
    tableIds[t.id] = res.first.toColumnMap()['id'] as int;
  }
  moved['game_tables'] = tableIds.length;

  // ── Müşderiler ────────────────────────────────────────────
  for (final c in await isar.customerModels.where().findAll()) {
    final res = await _q(
      tx,
      '''
      INSERT INTO customers (name, discount_percentage, phone, created_at)
      VALUES (@name, @disc, @phone, @created) RETURNING id
      ''',
      {
        'name': c.name,
        'disc': _safe(c.discountPercentage).clamp(0.0, 100.0),
        'phone': c.phone,
        'created': c.createdAt,
      },
    );
    customerIds[c.id] = res.first.toColumnMap()['id'] as int;
  }
  moved['customers'] = customerIds.length;

  // ── Işgärler ──────────────────────────────────────────────
  for (final e in await isar.employeeModels.where().findAll()) {
    final res = await _q(
      tx,
      '''
      INSERT INTO employees (name, phone, category, created_at)
      VALUES (@name, @phone, @cat, @created) RETURNING id
      ''',
      {
        'name': e.name,
        'phone': e.phone,
        'cat': e.category.label,
        'created': e.createdAt,
      },
    );
    employeeIds[e.id] = res.first.toColumnMap()['id'] as int;
  }
  moved['employees'] = employeeIds.length;

  // ── Sessiýalar ────────────────────────────────────────────
  for (final s in await isar.playerSessionModels.where().findAll()) {
    final newTableId = tableIds[s.tableId];
    if (newTableId == null) continue; // stoly pozulan sessiýa
    final res = await _q(
      tx,
      '''
      INSERT INTO player_sessions
        (table_id, player_name, session_code, start_time, end_time, status,
         accumulated_cost, last_checkpoint_time, total_price,
         customer_id, discount_percentage, reminder_minutes)
      VALUES (@t, @name, @code, @start, @end, @status,
              @acc, @cp, @total, @cust, @disc, @rem)
      RETURNING id
      ''',
      {
        't': newTableId,
        'name': s.playerName,
        'code': s.sessionCode,
        'start': s.startTime,
        'end': s.endTime,
        'status': s.status == SessionStatus.finished ? 'finished' : 'active',
        'acc': _safe(s.accumulatedCost),
        'cp': s.lastCheckpointTime,
        'total': _safe(s.totalPrice),
        'cust': s.customerId == null ? null : customerIds[s.customerId],
        'disc': _safe(s.discountPercentage).clamp(0.0, 100.0),
        'rem': s.reminderMinutes,
      },
    );
    sessionIds[s.id] = res.first.toColumnMap()['id'] as int;
  }
  moved['player_sessions'] = sessionIds.length;

  // ── Taryh ─────────────────────────────────────────────────
  var historyCount = 0;
  for (final h in await isar.historyLogModels.where().findAll()) {
    await _q(
      tx,
      '''
      INSERT INTO history_logs
        (table_id, table_name, session_id, session_code, player_name,
         start_time, end_time, total_price, discount_percentage,
         discount_amount, created_at)
      VALUES (@t, @tname, @sid, @code, @player,
              @start, @end, @total, @dp, @da, @created)
      ''',
      {
        // Stol pozulan bolsa köne id galdyrylýar — taryh ýitmeli däl
        't': tableIds[h.tableId] ?? h.tableId,
        'tname': h.tableName,
        'sid': sessionIds[h.sessionId] ?? h.sessionId,
        'code': h.sessionCode,
        'player': h.playerName,
        'start': h.startTime,
        'end': h.endTime,
        'total': _safe(h.totalPrice),
        'dp': _safeOrNull(h.discountPercentage),
        'da': _safeOrNull(h.discountAmount),
        'created': h.createdAt,
      },
    );
    historyCount++;
  }
  moved['history_logs'] = historyCount;

  // ── Bronlar ───────────────────────────────────────────────
  var reservationCount = 0;
  for (final r in await isar.reservationModels.where().findAll()) {
    final newTableId = tableIds[r.tableId];
    if (newTableId == null) continue;
    await _q(
      tx,
      '''
      INSERT INTO reservations
        (table_id, title, customer_id, employee_id,
         start_time, end_time, status, created_at)
      VALUES (@t, @title, @cust, @emp, @start, @end, @status, @created)
      ''',
      {
        't': newTableId,
        'title': r.title,
        'cust': r.customerId == null ? null : customerIds[r.customerId],
        'emp': r.employeeId == null ? null : employeeIds[r.employeeId],
        'start': r.startTime,
        'end': r.endTime,
        'status':
            r.status == ReservationStatus.started ? 'started' : 'pending',
        'created': r.createdAt,
      },
    );
    reservationCount++;
  }
  moved['reservations'] = reservationCount;

  return moved;
}

/// Boş däl tablisany tapýar (bar bolsa adyny gaýtarýar)
Future<String?> _findNonEmptyTable() async {
  const names = [
    'game_tables',
    'customers',
    'employees',
    'player_sessions',
    'history_logs',
    'reservations',
  ];
  for (final name in names) {
    final res = await PostgresService.query('SELECT count(*) AS c FROM $name');
    if ((res.first.toColumnMap()['c'] as int) > 0) return name;
  }
  return null;
}
