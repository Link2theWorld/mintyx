import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/features/features.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/action.dart';
import 'package:fl_clash/providers/app.dart';
import 'package:fl_clash/providers/database.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' hide context;

typedef _RemoteResources = ({
  List<IconSet> iconSets,
  List<ClashProvider> ruleProviders,
  List<Script> scripts,
  List<MitmModule> modules,
});

const _RemoteResources _noResources = (
  iconSets: <IconSet>[],
  ruleProviders: <ClashProvider>[],
  scripts: <Script>[],
  modules: <MitmModule>[],
);

class ResourcesView extends ConsumerStatefulWidget {
  const ResourcesView({super.key});

  @override
  ConsumerState<ResourcesView> createState() => _ResourcesViewState();
}

class _ResourcesViewState extends ConsumerState<ResourcesView> {
  _RemoteResources? _resources;
  final _fileInfos = <String, FileInfo?>{};
  final _updatesDuringLoad = <String>{};

  @override
  void initState() {
    super.initState();
    ref.listenManual(iconSetsProvider, (_, _) => _refreshResources());
    ref.listenManual(clashProvidersProvider, (_, _) => _refreshResources());
    ref.listenManual(scriptsProvider, (_, _) => _refreshResources());
    ref.listenManual(mitmModulesProvider, (_, _) => _refreshResources());
    ref.listenManual(updatingKeysProvider, (previous, next) {
      if (previous == null) {
        return;
      }
      final finished = previous.difference(next);
      if (_resources == null) {
        _updatesDuringLoad.addAll(finished);
      }
      for (final key in finished) {
        _fileInfos.remove(key);
      }
    });
    unawaited(_load());
  }

  Future<void> _load() async {
    await Future.wait<Object>([
      ref.read(iconSetsProvider.future),
      ref.read(clashProvidersProvider.future),
      ref.read(scriptsProvider.future),
      ref.read(mitmModulesProvider.future),
    ]).catchError((Object _) => const <Object>[]);
    if (!mounted) {
      return;
    }
    final resources = _readResources();
    final fileInfos = await _loadFileInfos(
      resources,
    ).catchError((Object _) => const <String, FileInfo?>{});
    if (!mounted) {
      return;
    }
    setState(() {
      _resources = _readResources();
      _fileInfos.addEntries(
        fileInfos.entries.where(
          (entry) => !_updatesDuringLoad.contains(entry.key),
        ),
      );
      _updatesDuringLoad.clear();
    });
  }

  _RemoteResources _readResources() => (
    iconSets: [
      for (final iconSet in ref.read(iconSetsProvider).value ?? <IconSet>[])
        if (iconSet.isRemote) iconSet,
    ],
    ruleProviders: [
      for (final provider
          in ref.read(clashProvidersProvider).value ?? <ClashProvider>[])
        if (provider.isRemote) provider,
    ],
    scripts: [
      for (final script in ref.read(scriptsProvider).value ?? <Script>[])
        if (script.url != null) script,
    ],
    modules: [
      for (final module
          in ref.read(mitmModulesProvider).value ?? <MitmModule>[])
        if (rsFeature && module.isRemote) module,
    ],
  );

  void _refreshResources() {
    if (_resources == null) {
      return;
    }
    setState(() => _resources = _readResources());
  }

  Future<void> _updateAll() async {
    final failures = await ref
        .read(resourcesActionProvider.notifier)
        .updateAll();
    dialogs.showFailures(failures);
  }

  @override
  Widget build(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    final resources = _resources;
    final (:iconSets, :ruleProviders, :scripts, :modules) =
        resources ?? _noResources;
    final resourceKeys = [
      for (final iconSet in iconSets) iconSet.updatingKey,
      for (final provider in ruleProviders) provider.updatingKey,
      for (final script in scripts) script.updatingKey,
      for (final module in modules) module.updatingKey,
    ];
    final hasResources = resourceKeys.isNotEmpty;
    final isUpdating = ref.watch(
      updatingKeysProvider.select((keys) => resourceKeys.any(keys.contains)),
    );

    return Scaffold(
      title: appLocalizations.resources,
      iconActions: [
        if (hasResources)
          IconButtonData(
            glyph: AppGlyphs.sync,
            tooltip: appLocalizations.update,
            isLoading: isUpdating,
            onPressed: _updateAll,
          ),
      ],
      body: NullStatusSwitcher(
        isLoading: resources == null,
        isEmpty: !hasResources,
        nullStatus: NullStatus(
          illustration: NullStatusIllustration.data,
          label: appLocalizations.nullTip(appLocalizations.resources),
        ),
        child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: context.listInsets.page().copyWith(
                top: context.sectionsTopPadding,
                bottom: 16 + context.bottomInset,
              ),
              sliver: SliverMainAxisGroup(
                slivers: [
                  generateSliverSection(
                    title: appLocalizations.iconSets,
                    items: iconSets,
                    itemBuilder: (iconSet) =>
                        _IconSetItem(iconSet, key: ValueKey(iconSet.id)),
                  ),
                  generateSliverSection(
                    title: appLocalizations.ruleProviders,
                    items: ruleProviders,
                    itemBuilder: (provider) => _RuleProviderItem(
                      provider,
                      preloaded: _fileInfos,
                      key: ValueKey(provider.id),
                    ),
                  ),
                  generateSliverSection(
                    title: appLocalizations.script,
                    items: scripts,
                    itemBuilder: (script) => _ScriptItem(
                      script,
                      preloaded: _fileInfos,
                      key: ValueKey(script.id),
                    ),
                  ),
                  if (rsFeature)
                    generateSliverSection(
                      title: appLocalizations.mitmModules,
                      items: modules,
                      itemBuilder: (module) =>
                          _ModuleItem(module, key: ValueKey(module.id)),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ResourceItem extends StatelessWidget {
  final String title;
  final String? url;
  final String? chip;
  final DateTime? lastUpdateTime;
  final bool pending;
  final bool isUpdating;
  final Future<void> Function() onSync;

  const _ResourceItem({
    required this.title,
    required this.url,
    required this.chip,
    required this.lastUpdateTime,
    this.pending = false,
    required this.isUpdating,
    required this.onSync,
  });

  Future<void> _copyLink(BuildContext context, String url) async {
    await Clipboard.setData(ClipboardData(text: url));
    if (context.mounted) {
      dialogs.showBanner(
        context.appLocalizations.copySuccess,
        level: BannerLevel.success,
      );
    }
  }

  List<PopupMenuItem> _menuItems(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    final url = this.url;
    return [
      if (!isUpdating)
        PopupMenuItem(
          glyph: AppGlyphs.sync,
          label: appLocalizations.sync,
          onPressed: () {
            globalState.safeRun<void>(onSync, title: title, silence: false);
          },
        ),
      if (url != null)
        PopupMenuItem(
          glyph: AppGlyphs.copy,
          label: appLocalizations.copyLink,
          onPressed: () {
            _copyLink(context, url);
          },
        ),
    ];
  }

  Widget _buildTrailing(BuildContext context) {
    final chip = this.chip;
    final colorScheme = context.colorScheme;
    return AnimatedSwitcher(
      duration: context.motionDuration(commonDuration),
      layoutBuilder: (currentChild, previousChildren) => Stack(
        alignment: AlignmentDirectional.centerEnd,
        children: [...previousChildren, ?currentChild],
      ),
      child: isUpdating
          ? const ActivityIndicator(key: ValueKey('updating'), size: 24)
          : chip == null
          ? const SizedBox.shrink()
          : TonalChip(
              key: const ValueKey('chip'),
              label: chip,
              color: context.raisedSurfaceLevel.colorOf(colorScheme),
              foregroundColor: colorScheme.onSurfaceVariant,
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final subtitleStyle = context.listCaptionStyle;
    return ContextMenuRegion(
      menuItems: _menuItems(context),
      child: DecorationListItem(
        title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: lastUpdateTime != null || pending
            ? LastUpdateTimeText(
                lastUpdateDate: lastUpdateTime,
                style: subtitleStyle,
              )
            : Text(context.appLocalizations.unknown, style: subtitleStyle),
        trailing: _buildTrailing(context),
      ),
    );
  }
}

/// An update can rewrite the file without changing [source], so the file is
/// read again once [updatingKey] settles. What a row reads goes back into
/// [preloaded], so the row shows it at once when it scrolls back into view.
class _FileInfoBuilder extends ConsumerStatefulWidget {
  final Object source;
  final String updatingKey;
  final Map<String, FileInfo?> preloaded;
  final Future<FileInfo?> Function() load;
  final Widget Function(BuildContext context, FileInfo? fileInfo, bool pending)
  builder;

  const _FileInfoBuilder({
    required this.source,
    required this.updatingKey,
    required this.preloaded,
    required this.load,
    required this.builder,
  });

  @override
  ConsumerState<_FileInfoBuilder> createState() => _FileInfoBuilderState();
}

class _FileInfoBuilderState extends ConsumerState<_FileInfoBuilder> {
  Future<FileInfo?>? _fileInfoFuture;

  @override
  void initState() {
    super.initState();
    if (!widget.preloaded.containsKey(widget.updatingKey)) {
      _fileInfoFuture = _load();
    }
  }

  @override
  void didUpdateWidget(covariant _FileInfoBuilder oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.source != widget.source) {
      _fileInfoFuture = _load();
    }
  }

  Future<FileInfo?> _load() {
    late final Future<FileInfo?> future;
    future = widget.load().then((fileInfo) {
      if (mounted && identical(_fileInfoFuture, future)) {
        widget.preloaded[widget.updatingKey] = fileInfo;
      }
      return fileInfo;
    });
    return future;
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(isUpdatingProvider(widget.updatingKey), (previous, next) {
      if (previous == true && !next) {
        setState(() {
          _fileInfoFuture = _load();
        });
      }
    });
    return FutureBuilder<FileInfo?>(
      future: _fileInfoFuture,
      initialData: widget.preloaded[widget.updatingKey],
      builder: (context, snapshot) => widget.builder(
        context,
        snapshot.data,
        _fileInfoFuture != null &&
            snapshot.connectionState != ConnectionState.done &&
            !snapshot.hasData,
      ),
    );
  }
}

typedef _FileInfoQuery = ({
  String providersDir,
  String scriptsDir,
  List<ClashProvider> providers,
  List<int> scriptIds,
});

/// Rule set file names are md5 hashes, so paths are built off the UI isolate
/// along with one stat per file.
Future<Map<String, FileInfo?>> _loadFileInfos(
  _RemoteResources resources,
) async {
  if (resources.ruleProviders.isEmpty && resources.scripts.isEmpty) {
    return const {};
  }
  final query = (
    providersDir: await appPath.ruleProviderCacheDirPath,
    scriptsDir: await appPath.scriptsDirPath,
    providers: resources.ruleProviders,
    scriptIds: [for (final script in resources.scripts) script.id],
  );
  final fileInfos = await _readFileInfosInIsolate(query);
  return Map.fromIterables([
    for (final provider in resources.ruleProviders) provider.updatingKey,
    for (final script in resources.scripts) script.updatingKey,
  ], fileInfos);
}

Future<List<FileInfo?>> _readFileInfosInIsolate(_FileInfoQuery query) {
  return Isolate.run(() => _readFileInfos(query));
}

List<FileInfo?> _readFileInfos(_FileInfoQuery query) {
  FileInfo? read(String path) {
    try {
      return File(path).getFileInfoSync();
    } on FileSystemException {
      return null;
    }
  }

  return [
    for (final provider in query.providers)
      read(join(query.providersDir, provider.fileName)),
    for (final id in query.scriptIds)
      read(AppPath.scriptPathIn(query.scriptsDir, id.toString())),
  ];
}

class _IconSetItem extends ConsumerWidget {
  final IconSet iconSet;

  const _IconSetItem(this.iconSet, {super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return _ResourceItem(
      title: iconSet.name,
      url: iconSet.url,
      chip: iconSet.icons.length.compact,
      lastUpdateTime: iconSet.lastUpdateTime,
      isUpdating: ref.watch(isUpdatingProvider(iconSet.updatingKey)),
      onSync: () =>
          ref.read(resourcesActionProvider.notifier).updateIconSet(iconSet),
    );
  }
}

class _RuleProviderItem extends ConsumerWidget {
  final ClashProvider provider;
  final Map<String, FileInfo?> preloaded;

  const _RuleProviderItem(this.provider, {required this.preloaded, super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isUpdating = ref.watch(isUpdatingProvider(provider.updatingKey));
    return _FileInfoBuilder(
      source: provider,
      updatingKey: provider.updatingKey,
      preloaded: preloaded,
      load: () => provider.fileInfo,
      builder: (context, fileInfo, pending) => _ResourceItem(
        title: provider.label,
        url: provider.url,
        chip: fileInfo?.size.traffic.show,
        lastUpdateTime: fileInfo?.lastModified,
        pending: pending,
        isUpdating: isUpdating,
        onSync: () => ref
            .read(resourcesActionProvider.notifier)
            .updateRuleProvider(provider),
      ),
    );
  }
}

class _ScriptItem extends ConsumerWidget {
  final Script script;
  final Map<String, FileInfo?> preloaded;

  const _ScriptItem(this.script, {required this.preloaded, super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isUpdating = ref.watch(isUpdatingProvider(script.updatingKey));
    return _FileInfoBuilder(
      source: script,
      updatingKey: script.updatingKey,
      preloaded: preloaded,
      load: () => script.fileInfo,
      builder: (context, fileInfo, _) => _ResourceItem(
        title: script.label,
        url: script.url,
        chip: fileInfo?.size.traffic.show,
        lastUpdateTime: script.lastUpdateTime,
        isUpdating: isUpdating,
        onSync: () =>
            ref.read(resourcesActionProvider.notifier).updateScript(script),
      ),
    );
  }
}

class _ModuleItem extends ConsumerWidget {
  final MitmModule module;

  const _ModuleItem(this.module, {super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return _ResourceItem(
      title: module.name,
      url: module.url,
      chip: null,
      lastUpdateTime: module.lastUpdateTime,
      isUpdating: ref.watch(isUpdatingProvider(module.updatingKey)),
      onSync: () async {
        final updated = await ref
            .read(mitmModulesActionProvider.notifier)
            .updateModule(module);
        await offerMitmModule(ref, updated);
      },
    );
  }
}
