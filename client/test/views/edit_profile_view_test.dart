import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/pages/editor.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/ui/ui.dart' show AlertDialog;
import 'package:fl_clash/views/profiles/edit.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/app_paths.dart';
import '../helpers/context_menu.dart';
import '../helpers/host_scaffold.dart';
import '../helpers/test_app.dart';
import '../plugins/code_forge/support.dart' show initEditorNative, settle;

/// The edit page disposes the profile by scheduling an auto-apply; keep that a
/// no-op so the setup machinery never runs in a widget test.
class _NoopSetupAction extends SetupAction {
  @override
  void autoApplyProfile() {}
}

class _ProfileFilePicker extends FilePickerPlatform {
  _ProfileFilePicker({this.file});

  final PlatformFile? file;

  @override
  Future<PlatformFile?> pickFile({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    AndroidOptions androidOptions = const AndroidOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async => file ?? _UnreadableProfileFile();
}

final class _UnreadableProfileFile extends PlatformFile {
  @override
  String get name => 'config.yaml';

  @override
  Future<Uint8List> readAsBytes() async {
    throw const FileSystemException('Could not read selected profile');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final class _PickedProfileFile extends PlatformFile {
  _PickedProfileFile(this.bytes);

  final Uint8List bytes;

  @override
  String get name => 'config.yaml';

  @override
  Future<Uint8List> readAsBytes() async => bytes;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late Directory tempDir;

  setUpAll(() async {
    tempDir = Directory.systemTemp.createTempSync('edit_profile_view_test');
    await useAppPaths(tempDir);
  });

  tearDownAll(() {
    try {
      tempDir.deleteSync(recursive: true);
    } catch (_) {}
  });

  testWidgets('an unreadable upload shows an error and keeps the file', (
    tester,
  ) async {
    const size = Size(900, 800);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final previousPicker = FilePickerPlatform.instance;
    FilePickerPlatform.instance = _ProfileFilePicker();
    addTearDown(() => FilePickerPlatform.instance = previousPicker);

    final container = ProviderContainer(
      overrides: [setupActionProvider.overrideWith(() => _NoopSetupAction())],
    );
    addTearDown(container.dispose);
    // State.dispose reads a provider, so unmount before the container goes.
    addTearDown(() => tester.pumpWidget(const SizedBox()));
    globalState.container = container;
    container.read(viewSizeProvider.notifier).value = size;

    const content = 'proxies: []\n';
    final profile = Profile.normal(label: 'local');
    await tester.runAsync(() async {
      await (await profile.file).writeAsString(content);
    });

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: TestApp(
          child: HostScaffold(body: EditProfileView(profile: profile)),
        ),
      ),
    );
    final fileSize = find.text(content.length.traffic.show);
    for (var i = 0; i < 40 && fileSize.evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
    }
    expect(fileSize, findsOne);

    await rightClick(tester, fileSize);
    await tester.pumpAndSettle();
    await tester.tap(find.text(currentAppLocalizations.upload));
    await tester.pumpAndSettle();

    expect(find.textContaining('Could not read selected profile'), findsOne);
    expect(fileSize, findsOne);
    expect(tester.takeException(), null);
  }, timeout: const Timeout(Duration(seconds: 15)));

  testWidgets('dismissing the save prompt keeps the uploaded draft', (
    tester,
  ) async {
    const size = Size(900, 800);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const content = 'proxies: []\n';
    final replacement = Uint8List.fromList(
      'proxies: []\nrules: []\n'.codeUnits,
    );
    final previousPicker = FilePickerPlatform.instance;
    FilePickerPlatform.instance = _ProfileFilePicker(
      file: _PickedProfileFile(replacement),
    );
    addTearDown(() => FilePickerPlatform.instance = previousPicker);

    final container = ProviderContainer(
      overrides: [setupActionProvider.overrideWith(() => _NoopSetupAction())],
    );
    addTearDown(container.dispose);
    addTearDown(() => tester.pumpWidget(const SizedBox()));
    globalState.container = container;
    container.read(viewSizeProvider.notifier).value = size;

    final profile = Profile.normal(label: 'local');
    await tester.runAsync(() async {
      await (await profile.file).writeAsString(content);
    });
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const TestApp(child: HostScaffold()),
      ),
    );
    final navigator = globalState.navigatorKey.currentState!;
    unawaited(
      navigator.push<void>(
        PageRouteBuilder<void>(
          pageBuilder: (_, _, _) => EditProfileView(profile: profile),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final fileSize = find.text(content.length.traffic.show);
    for (var i = 0; i < 40 && fileSize.evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
    }
    expect(fileSize, findsOne);

    await rightClick(tester, fileSize);
    await tester.pumpAndSettle();
    await tester.tap(find.text(currentAppLocalizations.upload));
    await tester.pumpAndSettle();
    final stagedFileSize = find.text(replacement.length.traffic.show);
    expect(stagedFileSize, findsOne);

    await navigator.maybePop();
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOne);
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsNothing);
    expect(find.byType(EditProfileView), findsOne);
    expect(stagedFileSize, findsOne);

    await navigator.maybePop();
    await tester.pumpAndSettle();
    await tester.tap(find.text(currentAppLocalizations.cancel));
    await tester.pumpAndSettle();
    expect(find.byType(EditProfileView), findsNothing);
  }, timeout: const Timeout(Duration(seconds: 15)));

  testWidgets('opening the editor shows the uploaded profile draft', (
    tester,
  ) async {
    await tester.runAsync(initEditorNative);

    const size = Size(900, 800);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const saved = 'mixed-port: 7890\n';
    const uploaded = 'mixed-port: 9090\nrules: []\n';
    final previousPicker = FilePickerPlatform.instance;
    FilePickerPlatform.instance = _ProfileFilePicker(
      file: _PickedProfileFile(Uint8List.fromList(uploaded.codeUnits)),
    );
    addTearDown(() => FilePickerPlatform.instance = previousPicker);

    final container = ProviderContainer(
      overrides: [setupActionProvider.overrideWith(() => _NoopSetupAction())],
    );
    addTearDown(container.dispose);
    addTearDown(() => tester.pumpWidget(const SizedBox()));
    globalState.container = container;
    container.read(viewSizeProvider.notifier).value = size;

    final profile = Profile.normal(label: 'local');
    final file = (await tester.runAsync(() async {
      final file = await profile.file;
      return file.writeAsString(saved);
    }))!;
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: TestApp(
          child: HostScaffold(body: EditProfileView(profile: profile)),
        ),
      ),
    );

    final fileSize = find.text(saved.length.traffic.show);
    for (var i = 0; i < 40 && fileSize.evaluate().isEmpty; i++) {
      await settle(tester, 1);
    }
    expect(fileSize, findsOne);
    await rightClick(tester, fileSize);
    await tester.pumpAndSettle();
    await tester.tap(find.text(currentAppLocalizations.upload));
    await tester.pumpAndSettle();

    final draftSize = find.text(uploaded.length.traffic.show);
    expect(draftSize, findsOne);
    await tester.tap(draftSize);
    final editor = find.byType(EditorView);
    String? editorText() => editor.evaluate().isEmpty
        ? null
        : tester.state<EditorViewState>(editor).controller?.text;
    for (var i = 0; i < 40 && editorText() == null; i++) {
      await settle(tester, 1);
    }
    expect(await tester.runAsync(file.readAsString), saved);
    expect(editorText(), uploaded);
  }, timeout: const Timeout(Duration(seconds: 15)));
}
