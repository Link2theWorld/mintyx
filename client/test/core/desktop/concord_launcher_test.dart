import 'package:fl_clash/core/desktop/concord_transport.dart';
import 'package:fl_clash/core/desktop/launcher.dart';
import 'package:fl_clash/core/desktop/model.dart';
import 'package:fl_clash/core/method.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_concord_helper.dart';
import 'fakes.dart';

final class _HelperLease implements CoreProcessLease {
  final List<String> log;

  _HelperLease(this.sessionId, this.log);

  @override
  final String sessionId;

  @override
  int get pid => 42;

  @override
  CoreProcessOwner get owner => CoreProcessOwner.helper;

  @override
  Future<CoreProcessStopResult> stop(Duration timeout) async {
    log.add('kill');
    return const CoreProcessStopResult(stopped: true, exitConfirmed: true);
  }
}

final class _HelperLauncher implements CoreProcessLauncher {
  final log = <String>[];

  @override
  Future<CoreProcessLease> start({
    required String sessionId,
    required String address,
  }) async => _HelperLease(sessionId, log);
}

void main() {
  test('a Core the Helper started still proves who it is', () async {
    final transport = ConcordTransport(bind: (_) async => FakeIpcServer());
    addTearDown(transport.close);
    await transport.open();
    final lease = await ConcordHelperLauncher(
      _HelperLauncher(),
      transport,
    ).start(sessionId: 'a' * 32, address: transport.address);
    expect(int.tryParse(transport.address), isNull);
    expect(lease.sessionId, 'a' * 32);
    expect(lease.owner, CoreProcessOwner.helper);
  });

  test('no Core starts past the Helper while a block stands', () async {
    final transport = ConcordTransport(bind: (_) async => FakeIpcServer());
    addTearDown(transport.close);
    final gone = FakeConcordHelper()..reachable = false;
    var held = true;
    final launcher = ConcordLauncher(
      'concord',
      transport,
      helper: gone.helper,
      held: () => held,
    );
    await expectLater(
      launcher.resolve(),
      throwsA(
        isA<CoreMethodException>().having(
          (error) => error.code,
          'code',
          'helper_gone',
        ),
      ),
    );
    held = false;
    expect(await launcher.resolve(), same(launcher));
  });

  test('the Core gets to clean up before the Helper kills it', () async {
    final log = <String>[];
    var probes = 2;
    final lease = ConcordHelperLease(
      _HelperLease('session', log),
      () => log.add('hang up'),
      isAlive: (pid) async {
        log.add('alive $pid');
        return --probes > 0;
      },
    );
    await lease.stop(const Duration(seconds: 1));
    expect(log, ['hang up', 'alive 42', 'alive 42', 'kill']);
  });
}
