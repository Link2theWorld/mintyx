import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:fl_clash/common/exception.dart';
import 'package:fl_clash/common/request.dart';
import 'package:fl_clash/core/controller.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/providers/app.dart';
import 'package:fl_clash/providers/core.dart';
import 'package:fl_clash/state.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:riverpod/riverpod.dart';

import '../helpers/fake_concord.dart';
import '../helpers/preferences.dart';

Matcher _refusedAs(NoRoute reason) => throwsA(
  isA<DioException>().having(
    (error) => (error.error! as NoRouteException).reason,
    'reason',
    reason,
  ),
);

void main() {
  const url = 'https://sub.example.com/token';
  late HttpServer server;
  late FakeConcord concord;
  late ProviderContainer container;
  late LoopbackHttpOverrides network;
  late Request request;
  late List<String> served;
  late FutureOr<void> Function(HttpRequest request) answer;

  setUp(() async {
    globalState.packageInfo = PackageInfo(
      appName: 'Myntra',
      packageName: 'com.follow.clash',
      version: '1.0.0',
      buildNumber: '1',
    );
    await mockPreferences();
    served = [];
    answer = (request) => request.response.write('nodes');
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((request) async {
      final uri = request.uri;
      served.add(
        '${uri.hasAuthority ? uri.host : request.headers.host}'
        '${uri.path}',
      );
      await answer(request);
      await request.response.close();
    });
    concord = await FakeConcord.open(port: 7890);
    container = ProviderContainer(
      overrides: [
        coreHandlerProvider.overrideWithValue(
          CoreController.scoped(concord.service),
        ),
        strictModeSupportedProvider.overrideWithValue(true),
      ],
    );
    addTearDown(container.dispose);
    globalState.container = container;
    network = LoopbackHttpOverrides(container, server.port)..install();
    request = Request()..attach(container.read);
  });

  void redirectTo(String location, {String from = 'sub.example.com'}) {
    answer = (request) {
      if (request.headers.host != from) {
        request.response.write('elsewhere');
        return;
      }
      request.response
        ..statusCode = HttpStatus.found
        ..headers.set(HttpHeaders.locationHeader, location);
    };
  }

  Future<String> direct(String url) async => utf8.decode(
    (await request.getFileResponseForUrl(url, direct: true)).data!,
  );

  Future<void> connect() async {
    await concord.start();
    container.read(runTimeProvider.notifier).value = 1;
  }

  test('with no run up only a download told to goes out', () async {
    await expectLater(
      request.getFileResponseForUrl(url),
      _refusedAs(NoRoute.stopped),
    );
    expect(network.connections, isEmpty);

    expect(await direct(url), 'nodes');
    expect(network.connections, [(host: 'sub.example.com', proxied: false)]);
    expect(served, ['sub.example.com/token']);
  });

  test('nothing else borrows the way out, during or after', () async {
    final arrived = Completer<void>();
    final release = Completer<void>();
    answer = (request) async {
      arrived.complete();
      await release.future;
      request.response.write('nodes');
    };
    final download = direct(url);
    await arrived.future;

    Future<void> refuseTheRest() async {
      for (final other in [
        () => request.getFileResponseForUrl(url),
        () => request.getTextResponseForUrl(url),
        () => request.dio.get<String>(url),
        () => request.releaseDio.get<String>(url),
        () => request.checkForUpdate(UpdateChannel.pre),
      ]) {
        await expectLater(other(), _refusedAs(NoRoute.stopped));
      }
    }

    await refuseTheRest();
    release.complete();
    expect(await download, 'nodes');
    await refuseTheRest();

    expect(network.connections, hasLength(1));
    expect(served, ['sub.example.com/token']);
  });

  test('a redirect to another server is not followed', () async {
    for (final elsewhere in [
      'https://cdn.example.net/token',
      'https://sub.example.com:8443/token',
      'http://sub.example.com/token',
    ]) {
      network.connections.clear();
      redirectTo(elsewhere);
      await expectLater(direct(url), _refusedAs(NoRoute.redirected));
      expect(network.connections, hasLength(1), reason: elsewhere);
    }
  });

  test('a redirect on the same server is followed', () async {
    for (final (from, to) in [
      (url, 'https://sub.example.com/moved'),
      ('http://sub.example.com/token', 'https://sub.example.com/moved'),
    ]) {
      answer = (request) => request.uri.path == '/moved'
          ? request.response.write('moved')
          : (request.response
              ..statusCode = HttpStatus.found
              ..headers.set(HttpHeaders.locationHeader, to));
      expect(await direct(from), 'moved');
    }
    expect(
      {for (final to in network.connections) to.host},
      {'sub.example.com'},
    );
  });

  group('a state that changed after the user agreed', () {
    void guard(GuardState state) =>
        container.read(coreGuardStateProvider.notifier).value = state;

    test('sends it through a run that came up', () async {
      await connect();

      expect(await direct('http://sub.example.com/token'), 'nodes');
      expect(network.connections, [(host: 'sub.example.com', proxied: true)]);
    });

    test('stops it before it goes out', () async {
      for (final (change, reason) in [
        (
          () => container.read(strictModeProvider.notifier).value = true,
          NoRoute.strict,
        ),
        (
          () {
            container.read(strictModeProvider.notifier).value = false;
            guard(GuardState.blocked);
          },
          NoRoute.guarded,
        ),
        (
          () {
            guard(GuardState.off);
            container.read(runTimeProvider.notifier).value = 1;
          },
          NoRoute.starting,
        ),
        (() => guard(GuardState.exposed), NoRoute.guarded),
      ]) {
        change();
        await expectLater(direct(url), _refusedAs(reason));
      }
      expect(network.connections, isEmpty);
    });

    test('stops it between two hops', () async {
      answer = (request) {
        container.read(strictModeProvider.notifier).value = true;
        request.response
          ..statusCode = HttpStatus.found
          ..headers.set(HttpHeaders.locationHeader, '/moved')
          ..persistentConnection = false;
      };

      await expectLater(direct(url), _refusedAs(NoRoute.strict));
      expect(network.connections, hasLength(1));
    });
  });

  group('an update check', () {
    test('goes out to GitHub alone, and only when told to', () async {
      answer = (request) => request.response
        ..headers.contentType = ContentType.json
        ..write(jsonEncode({'tag_name': 'v9.9.9'}));

      await expectLater(
        request.checkForUpdate(UpdateChannel.stable),
        _refusedAs(NoRoute.stopped),
      );
      expect(network.connections, isEmpty);

      final release = await request.checkForUpdate(
        UpdateChannel.stable,
        direct: true,
      );
      expect(release, {'tag_name': 'v9.9.9'});
      expect(network.connections, [(host: 'api.github.com', proxied: false)]);
    });

    test('follows GitHub nowhere else', () async {
      answer = (request) => request.response
        ..statusCode = HttpStatus.found
        ..headers.set(
          HttpHeaders.locationHeader,
          'https://tracker.example.net/',
        );

      await expectLater(
        request.checkForUpdate(UpdateChannel.pre, direct: true),
        _refusedAs(NoRoute.redirected),
      );
      expect(
        {for (final to in network.connections) to.host},
        {'api.github.com', 'github.com'},
      );
    });
  });
}
