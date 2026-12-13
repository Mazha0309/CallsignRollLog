import 'package:flutter_test/flutter_test.dart';
import 'package:openlogtool/models/account_share_dto.dart';
import 'package:openlogtool/providers/account_share_provider.dart';
import 'package:openlogtool/providers/shared_workbench_provider.dart';

SharedSessionDto _shared({bool delete = true}) => SharedSessionDto(
      source: 'collaboration',
      sessionId: 'same-local-id',
      title: 'Shared',
      status: 'active',
      grantorUsername: 'owner',
      grantorUserId: 'owner-id',
      grantId: 'grant',
      canJoin: false,
      createdAt: '2026-10-04T10:00:00Z',
      updatedAt: '2026-10-04T10:00:00Z',
      canEditLogs: true,
      canDeleteLogs: delete,
    );

class _HistoryShareFixture extends AccountShareProvider {
  String scope = 'one';
  List<SharedSessionDto> catalog = [_shared()];
  final Map<String, Map<String, Object?>> rows = {
    'record': {
      'sync_id': 'record',
      'version': 1,
      'session_id': 'same-local-id',
      'time': '2026-10-04T10:12:34Z',
      'controller': 'BG5CRL',
      'callsign': 'OLD',
      'rstSent': '59',
      'rstRcvd': '59',
    },
  };
  final Map<String, Map<String, Object?>> deleted = {};
  final writes = <Map<String, Object?>>[];

  @override
  String? get accountScope => scope;

  @override
  List<SharedSessionDto> get sharedSessions => catalog;

  @override
  Future<SharedRecordsPage> loadSharedRecords(
    SharedSessionDto session, {
    int page = 1,
    String query = '',
    required String? expectedScope,
  }) async {
    final items = rows.values
        .map((row) => Map<String, Object?>.from(row))
        .toList(growable: false);
    return SharedRecordsPage(
      session: catalog.first,
      page: 1,
      total: items.length,
      totalPages: 1,
      items: items,
    );
  }

  @override
  Future<void> mutateSharedRecord(
    SharedSessionDto session,
    Map<String, Object?> body, {
    required String? expectedScope,
  }) async {
    expect(expectedScope, scope);
    writes.add(Map<String, Object?>.from(body));
    final id = body['syncId'] as String;
    final operation = body['operation'] as String;
    final baseVersion = (body['baseVersion'] as num?)?.toInt();

    if (operation == 'create') {
      if (rows.containsKey(id)) throw StateError('VERSION_CONFLICT');
      final value = (body['value'] as Map).cast<String, Object?>();
      rows[id] = {
        ...value,
        'sync_id': id,
        'version': 1,
        'session_id': session.sessionId,
      };
      return;
    }

    final current = rows[id] ?? deleted[id];
    if (current == null) throw StateError('NOT_FOUND');
    if (baseVersion != (current['version'] as num).toInt()) {
      throw StateError('VERSION_CONFLICT');
    }
    final nextVersion = baseVersion! + 1;
    if (operation == 'update') {
      final patch = (body['patch'] as Map).cast<String, Object?>();
      rows[id] = {
        ...current,
        ...patch,
        'version': nextVersion,
      };
      return;
    }
    if (operation == 'delete') {
      deleted[id] = {...current, 'version': nextVersion};
      rows.remove(id);
      return;
    }
    if (operation == 'restore') {
      if (body['confirm'] != true) throw StateError('VALIDATION_FAILED');
      rows[id] = {...current, 'version': nextVersion};
      deleted.remove(id);
      return;
    }
    throw StateError('UNSUPPORTED_OPERATION');
  }
}

Future<SharedWorkbenchProvider> _setup(_HistoryShareFixture sharing) async {
  final provider = SharedWorkbenchProvider(sharing, sharing.catalog.first);
  addTearDown(provider.dispose);
  addTearDown(sharing.dispose);
  await Future<void>.delayed(Duration.zero);
  return provider;
}

void main() {
  test('shared update undo and redo use the current record version', () async {
    final sharing = _HistoryShareFixture();
    final provider = await _setup(sharing);
    final original = provider.logs.single;

    await provider.updateLogFromOriginal(
      original,
      original.copyWith(callsign: 'NEW'),
    );
    expect(provider.logs.single.callsign, 'NEW');
    expect(provider.canUndo, isTrue);

    await provider.undoLastLog();
    expect(provider.logs.single.callsign, 'OLD');
    expect(provider.canRedo, isTrue);

    await provider.redoLastLog();
    expect(provider.logs.single.callsign, 'NEW');
    expect(
      sharing.writes.map((body) => body['operation']),
      ['update', 'update', 'update'],
    );
    expect(sharing.writes[1]['baseVersion'], 2);
    expect(sharing.writes[2]['baseVersion'], 3);
  });

  test('shared delete undo restores at the deleted version and redo deletes it',
      () async {
    final sharing = _HistoryShareFixture()..catalog = [_shared()];
    final provider = await _setup(sharing);
    final original = provider.logs.single;

    await provider.deleteLogFromOriginal(original);
    expect(provider.logs, isEmpty);
    expect(provider.canUndo, isTrue);

    await provider.undoLastLog();
    expect(provider.logs.single.callsign, 'OLD');
    expect(sharing.writes.last['operation'], 'restore');
    expect(sharing.writes.last['baseVersion'], 2);
    expect(sharing.writes.last['confirm'], isTrue);
    expect(provider.canRedo, isTrue);

    await provider.redoLastLog();
    expect(provider.logs, isEmpty);
    expect(sharing.writes.last['operation'], 'delete');
  });

  test('shared add clears redo but does not enter undo history', () async {
    final sharing = _HistoryShareFixture();
    final provider = await _setup(sharing);
    final original = provider.logs.single;

    await provider.deleteLogFromOriginal(original);
    await provider.undoLastLog();
    expect(provider.canRedo, isTrue);

    await provider.addLog(original.copyWith(id: 'new-record'));
    expect(provider.logs.any((log) => log.id == 'new-record'), isTrue);
    expect(provider.canRedo, isFalse);
    expect(provider.canUndo, isFalse);
  });
}
