part of 'lines.dart';

typedef _Issue = ({String field, String message});

const _commonFields = {'name', 'port', 'enabled', 'host', 'listen'};

const _blockFields = {
  'reality': {
    'serverNames',
    'target',
    'targetLineId',
    'shortIds',
    'publicKey',
    'privateKey',
  },
  'xhttp': {'domain', 'path', 'security', 'certFile', 'keyFile'},
  'hysteria2': {'domain', 'autoCert', 'certFile', 'keyFile', 'obfsPassword'},
  'naive': {'domain', 'autoCert', 'certFile', 'keyFile', 'cover'},
  'forward': {'host', 'port', 'network', 'sources'},
  'shadowsocks': {'matchRtt'},
};

String _blockOf(String protocol) => switch (protocol) {
  PanelProtocols.reality => 'reality',
  PanelProtocols.xhttp => 'xhttp',
  _ => protocol,
};

/// The form row a refused save names in [field], as the web panel places it:
/// a common field, or one of [protocol]'s block, bare or under the block.
@visibleForTesting
String? panelLineFormField(String field, String protocol) {
  final block = _blockOf(protocol);
  final fields = _blockFields[block] ?? const <String>{};
  final parts = field.split('.');
  if (parts.length > 2) {
    return null;
  }
  final leaf = switch (parts.last) {
    'serverName' when block == 'reality' => 'serverNames',
    'shortId' when block == 'reality' => 'shortIds',
    final leaf => leaf,
  };
  if (parts.length == 1 && _commonFields.contains(leaf)) {
    return leaf;
  }
  if (parts.length == 2 && parts.first != block) {
    return null;
  }
  return fields.contains(leaf) ? '$block.$leaf' : null;
}

final _listSeparator = RegExp(r'[\s,，、]+');

final _shortIdPattern = RegExp(r'^([0-9a-fA-F]{2}){0,8}$');

const _revealDuration = Duration(milliseconds: 250);

List<String> _serverNamesOf(PanelReality reality) =>
    reality.serverNames.isNotEmpty
    ? reality.serverNames
    : [if (reality.serverName.isNotEmpty) reality.serverName];

List<String> _cleanList(String text, {bool lower = false}) {
  final values = <String>{};
  for (final part in text.split(_listSeparator)) {
    if (part.isNotEmpty) {
      values.add(lower ? part.toLowerCase() : part);
    }
  }
  return values.toList();
}

class _LineEditor extends ConsumerStatefulWidget {
  const _LineEditor({
    required this.server,
    required this.initial,
    this.line,
    this.region,
  });

  final PanelServer server;
  final PanelLineInput initial;
  final PanelLine? line;

  /// The region a new REALITY line's draft was made for, "" for automatic.
  final String? region;

  @override
  ConsumerState<_LineEditor> createState() => _LineEditorState();
}

class _LineEditorState extends ConsumerState<_LineEditor> {
  late final TextEditingController _name;
  late final TextEditingController _port;
  late final TextEditingController _host;
  late final TextEditingController _listen;
  late final TextEditingController _serverNames;
  late final TextEditingController _target;
  late final TextEditingController _shortIds;
  final _privateKey = TextEditingController();
  late final TextEditingController _domain;
  late final TextEditingController _certFile;
  late final TextEditingController _keyFile;
  late final TextEditingController _path;
  late final TextEditingController _obfsPassword;
  late final TextEditingController _cover;
  late final TextEditingController _forwardHost;
  late final TextEditingController _forwardPort;
  late final TextEditingController _sources;
  late String _security;
  late bool? _autoCert;
  late bool? _matchRtt;
  late String _network;
  late bool _enabled;
  late bool _allowNoShortId;
  late int _targetLineId;
  late bool _advancedOpen;
  late String? _region;
  var _redrafting = false;
  var _attempted = false;
  var _saving = false;
  Object? _saveError;
  final _rows = <String, GlobalKey>{};

  String get _protocol => widget.initial.protocol;

  bool get _isReality => _protocol == PanelProtocols.reality;

  bool get _isEditing => widget.line != null;

  bool get _hasHost =>
      _protocol != PanelProtocols.naive && _protocol != PanelProtocols.forward;

  PanelReality get _initialReality =>
      widget.initial.reality ?? const PanelReality();

  List<String> get _initialShortIds => _initialReality.shortIds.isNotEmpty
      ? _initialReality.shortIds
      : [_initialReality.shortId];

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    final reality = _initialReality;
    final forward = initial.forward ?? const PanelForward();
    final (domain, certFile, keyFile) = switch (_protocol) {
      PanelProtocols.xhttp => (
        initial.xhttp?.domain,
        initial.xhttp?.certFile,
        initial.xhttp?.keyFile,
      ),
      PanelProtocols.hysteria2 => (
        initial.hysteria2?.domain,
        initial.hysteria2?.certFile,
        initial.hysteria2?.keyFile,
      ),
      PanelProtocols.naive => (
        initial.naive?.domain,
        initial.naive?.certFile,
        initial.naive?.keyFile,
      ),
      _ => (null, null, null),
    };
    final shortIds = _initialShortIds.where((id) => id.isNotEmpty).toList();
    final serverNames = _serverNamesOf(reality);
    final targetLineId = reality.targetLineId ?? 0;
    _name = TextEditingController(text: initial.name);
    _port = TextEditingController(
      text: initial.port > 0 ? '${initial.port}' : '',
    );
    _host = TextEditingController(text: initial.host);
    _listen = TextEditingController(text: initial.listen);
    _serverNames = TextEditingController(text: serverNames.join(', '));
    _target = TextEditingController(
      text: targetLineId == 0 ? reality.target : '',
    );
    _shortIds = TextEditingController(text: shortIds.join(', '));
    _domain = TextEditingController(text: domain);
    _certFile = TextEditingController(text: certFile);
    _keyFile = TextEditingController(text: keyFile);
    _path = TextEditingController(text: initial.xhttp?.path);
    _obfsPassword = TextEditingController(
      text: initial.hysteria2?.obfsPassword,
    );
    _cover = TextEditingController(text: initial.naive?.cover);
    _forwardHost = TextEditingController(text: forward.host);
    _forwardPort = TextEditingController(
      text: forward.port > 0 ? '${forward.port}' : '',
    );
    _sources = TextEditingController(text: forward.sources.join('\n'));
    _security = initial.xhttp?.security ?? 'tls';
    _autoCert = switch (_protocol) {
      PanelProtocols.hysteria2 => initial.hysteria2?.autoCert,
      PanelProtocols.naive => initial.naive?.autoCert,
      _ => null,
    };
    _matchRtt = initial.shadowsocks?.matchRtt;
    _network = forward.network;
    _enabled = initial.enabled;
    _allowNoShortId = shortIds.isNotEmpty && _initialShortIds.contains('');
    _targetLineId = targetLineId;
    _advancedOpen =
        (_isReality && initial.port != 443) || initial.listen.isNotEmpty;
    _region = widget.region;
  }

  @override
  void dispose() {
    _name.dispose();
    _port.dispose();
    _host.dispose();
    _listen.dispose();
    _serverNames.dispose();
    _target.dispose();
    _shortIds.dispose();
    _privateKey.dispose();
    _domain.dispose();
    _certFile.dispose();
    _keyFile.dispose();
    _path.dispose();
    _obfsPassword.dispose();
    _cover.dispose();
    _forwardHost.dispose();
    _forwardPort.dispose();
    _sources.dispose();
    super.dispose();
  }

  List<PanelLine> _naiveLines(AsyncValue<List<PanelLine>> lines) => [
    for (final line in lines.value ?? const <PanelLine>[])
      if (line.protocol == PanelProtocols.naive) line,
  ];

  /// The enabled REALITY line that keeps this Naive line from switching off.
  PanelLine? _enabledFront(List<PanelLine>? lines) {
    final frontId = _frontIdOf(widget.line);
    final front = lines?.firstWhereOrNull((line) => line.id == frontId);
    return front != null && front.enabled ? front : null;
  }

  _Issue? _issue(List<PanelLine>? lines) {
    final appLocalizations = context.appLocalizations;
    final front = _enabledFront(lines);
    final block = _blockOf(_protocol);
    _Issue? filled(
      String field,
      TextEditingController controller,
      String label,
    ) => controller.text.trim().isEmpty
        ? (field: field, message: appLocalizations.emptyTip(label))
        : null;
    _Issue? validPort(
      String field,
      TextEditingController controller,
      String label,
    ) {
      if (controller.text.isEmpty) {
        return (field: field, message: appLocalizations.emptyTip(label));
      }
      final value = int.tryParse(controller.text);
      if (value == null || value < 1 || value > 65535) {
        return (field: field, message: appLocalizations.panelLinePortInvalid);
      }
      return null;
    }

    _Issue? certificate() =>
        filled(
          '$block.certFile',
          _certFile,
          appLocalizations.panelLineCertFile,
        ) ??
        filled('$block.keyFile', _keyFile, appLocalizations.panelLineKeyFile);

    return filled('name', _name, appLocalizations.name) ??
        (_isReality ? null : validPort('port', _port, appLocalizations.port)) ??
        switch (_protocol) {
          PanelProtocols.reality =>
            _realityIssue(appLocalizations) ??
                validPort('port', _port, appLocalizations.port),
          PanelProtocols.xhttp =>
            filled('xhttp.domain', _domain, appLocalizations.domain) ??
                (_security == 'none' ? null : certificate()) ??
                filled('xhttp.path', _path, appLocalizations.panelLinePath),
          PanelProtocols.hysteria2 || PanelProtocols.naive =>
            filled('$block.domain', _domain, appLocalizations.domain) ??
                (_autoCert == true ? null : certificate()),
          PanelProtocols.forward =>
            filled(
                  'forward.host',
                  _forwardHost,
                  appLocalizations.panelLineForwardHost,
                ) ??
                validPort(
                  'forward.port',
                  _forwardPort,
                  appLocalizations.panelLineForwardPort,
                ),
          _ => null,
        } ??
        (front != null && !_enabled
            ? (
                field: 'enabled',
                message: appLocalizations.panelLineFrontedDisable(front.name),
              )
            : null);
  }

  /// The row a refused save points at: the domain when the panel could not get
  /// a certificate because of where it points.
  String? _errorRow(Object error) => switch (error) {
    PanelException(
      code: 'certificate',
      field: 'no_address' || 'elsewhere' || 'wrong_answer',
    ) =>
      '${_blockOf(_protocol)}.domain',
    _ => panelLineFormField(panelErrorField(error), _protocol),
  };

  String _errorMessage(Object error, List<PanelLine>? lines) {
    final appLocalizations = context.appLocalizations;
    final frontId = _frontIdOf(widget.line);
    if (frontId == null) {
      return panelErrorMessage(error);
    }
    final front = _lineName(frontId, lines);
    return switch (error) {
      PanelException(code: 'conflict', field: 'enabled') =>
        appLocalizations.panelLineFrontedDisable(front),
      PanelException(code: 'conflict', field: 'naive.domain') =>
        appLocalizations.panelLineFrontedDomain(front, _domain.text.trim()),
      _ => panelErrorMessage(error),
    };
  }

  _Issue? _realityIssue(AppLocalizations appLocalizations) {
    if (_cleanList(_serverNames.text).isEmpty) {
      return (
        field: 'reality.serverNames',
        message: appLocalizations.emptyTip(appLocalizations.panelLineCoverSite),
      );
    }
    if (_targetLineId == 0 && _target.text.trim().isEmpty) {
      return (
        field: 'reality.target',
        message: appLocalizations.emptyTip(appLocalizations.panelLineTarget),
      );
    }
    if (!_cleanList(_shortIds.text).every(_shortIdPattern.hasMatch)) {
      return (
        field: 'reality.shortIds',
        message: appLocalizations.panelLineShortIdInvalid,
      );
    }
    return null;
  }

  bool _inAdvanced(String? field) =>
      field == 'listen' || (field == 'port' && _isReality);

  PanelReality _realityInput() {
    final serverNames = _cleanList(_serverNames.text);
    final ids = _cleanList(_shortIds.text, lower: true);
    final shortIds = switch ((ids.isEmpty, _allowNoShortId)) {
      (true, _) => [''],
      (false, false) => ids,
      _ when _initialShortIds.first.isEmpty => ['', ...ids],
      _ => [...ids, ''],
    };
    final privateKey = _privateKey.text.trim();
    return _initialReality.copyWith(
      serverName: serverNames.firstOrNull ?? '',
      serverNames: serverNames,
      shortId: shortIds.first,
      shortIds: shortIds,
      target: _targetLineId == 0 ? _target.text.trim() : '',
      targetLineId: _targetLineId == 0 ? null : _targetLineId,
      privateKey: privateKey.isEmpty ? null : privateKey,
    );
  }

  /// Merged over the draft or line, so fields the form leaves out survive.
  PanelLineInput _input() {
    final initial = widget.initial;
    final domain = _domain.text.trim();
    final certFile = _certFile.text.trim();
    final keyFile = _keyFile.text.trim();
    return PanelLineInput(
      name: _name.text.trim(),
      protocol: _protocol,
      port: int.parse(_port.text),
      enabled: _enabled,
      host: _hasHost ? _host.text.trim() : '',
      listen: _listen.text.trim(),
      reality: _isReality ? _realityInput() : null,
      xhttp: (initial.xhttp ?? const PanelXhttp()).copyWith(
        domain: domain,
        security: _security,
        certFile: certFile,
        keyFile: keyFile,
        path: _path.text.trim(),
      ),
      hysteria2: (initial.hysteria2 ?? const PanelHysteria2()).copyWith(
        domain: domain,
        certFile: certFile,
        keyFile: keyFile,
        obfsPassword: _obfsPassword.text.trim(),
        autoCert: _autoCert,
      ),
      naive: (initial.naive ?? const PanelNaive()).copyWith(
        domain: domain,
        certFile: certFile,
        keyFile: keyFile,
        cover: _cover.text.trim(),
        autoCert: _autoCert,
      ),
      forward: PanelForward(
        host: _forwardHost.text.trim(),
        port: int.tryParse(_forwardPort.text) ?? 0,
        network: _network,
        sources: _cleanList(_sources.text),
      ),
      shadowsocks: initial.shadowsocks?.copyWith(matchRtt: _matchRtt),
    ).onlyOwnBlock;
  }

  void _changed() {
    setState(() {
      _saveError = null;
    });
  }

  Future<void> _save() async {
    if (_saving) {
      return;
    }
    final issue = _issue(ref.read(panelLinesProvider(widget.server.id)).value);
    if (issue != null) {
      setState(() {
        _attempted = true;
        _saveError = null;
        _advancedOpen |= _inAdvanced(issue.field);
      });
      _reveal(issue.field);
      return;
    }
    final input = _input();
    final admin = ref.read(panelAdminProvider.notifier);
    final serverId = widget.server.id;
    final line = widget.line;
    setState(() {
      _saving = true;
      _saveError = null;
    });
    final actions = ref.read(panelActionsProvider.notifier);
    final server = widget.server;
    PanelLineSaved? saved;
    final error = await panelFormChange(() async {
      saved = line == null
          ? await admin.createLine(serverId, input)
          : await admin.updateLine(serverId, line.id, input);
    });
    if (saved case final saved?) {
      _announce(saved, created: line == null, actions: actions, server: server);
    }
    if (!mounted) {
      return;
    }
    if (error == null) {
      context.safeNestedPop();
      return;
    }
    final field = _errorRow(error);
    setState(() {
      _saving = false;
      _saveError = error;
      _advancedOpen |= _inAdvanced(field);
    });
    _reveal(field);
  }

  /// A cover site behind a CDN is told in place of the plain confirmation,
  /// long enough to read and again on a tap.
  void _announce(
    PanelLineSaved saved, {
    required bool created,
    required PanelActions actions,
    required PanelServer server,
  }) {
    final appLocalizations = currentAppLocalizations;
    final cdn = saved.coverCdn;
    if (cdn != null) {
      final text = cdn.isEmpty
          ? appLocalizations.panelLineCoverCdn
          : appLocalizations.panelLineCoverCdnNamed(cdn);
      dialogs.showBanner(
        text,
        onTap: () =>
            unawaited(dialogs.showAlert(message: TextSpan(text: text))),
      );
    }
    if (created && _usableHere(saved.line)) {
      dialogs.showBanner(
        appLocalizations.panelLineCreatedUseHere,
        level: BannerLevel.success,
        onTap: () => unawaited(_useLineHere(actions, server, saved.line)),
      );
    } else if (cdn == null) {
      dialogs.showBanner(
        created
            ? appLocalizations.panelLineCreated
            : appLocalizations.panelLineSaved,
        level: BannerLevel.success,
      );
    }
  }

  GlobalKey _rowKey(String field) => _rows.putIfAbsent(field, GlobalKey.new);

  /// Scrolls the refused row into view, under the banner saying why when both
  /// fit; with no such row built, scrolls up to the banner.
  void _reveal(String? field) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      final row = _rows[field]?.currentContext;
      final anyRow = _rows.values
          .map((key) => key.currentContext)
          .nonNulls
          .firstOrNull;
      final scrollable = anyRow == null ? null : Scrollable.maybeOf(anyRow);
      if (scrollable == null) {
        return;
      }
      final box = row?.findRenderObject();
      final viewport = scrollable.context.findRenderObject();
      if (row == null || box is! RenderBox || viewport is! RenderBox) {
        unawaited(
          scrollable.position.animateTo(
            scrollable.position.minScrollExtent,
            duration: _revealDuration,
            curve: Curves.easeOut,
          ),
        );
        return;
      }
      final position = scrollable.position;
      final bottom =
          position.pixels +
          box.localToGlobal(Offset.zero, ancestor: viewport).dy +
          box.size.height;
      unawaited(
        Scrollable.ensureVisible(
          row,
          alignment: bottom <= position.viewportDimension ? 1 : 0.5,
          duration: _revealDuration,
          curve: Curves.easeOut,
        ),
      );
    });
  }

  Future<void> _changeRegion(String region) async {
    if (region == _region || _redrafting) {
      return;
    }
    final admin = ref.read(panelAdminProvider.notifier);
    setState(() {
      _redrafting = true;
    });
    PanelReality? reality;
    try {
      reality = (await _draftReality(admin, widget.server.id, region)).reality;
    } catch (error) {
      dialogs.showBanner(panelErrorMessage(error), level: BannerLevel.error);
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _redrafting = false;
      if (reality == null) {
        return;
      }
      _region = region;
      _saveError = null;
      _target.text = reality.target;
      if (_targetLineId == 0) {
        _serverNames.text = _serverNamesOf(reality).join(', ');
      }
    });
  }

  Future<void> _delete(PanelLine line) async {
    final deleted = await _deleteLine(ref, widget.server, line);
    if (deleted && mounted) {
      context.safeNestedPop();
    }
  }

  void _pickTarget(int id) {
    final domain = _naiveLines(
      ref.read(panelLinesProvider(widget.server.id)),
    ).firstWhereOrNull((line) => line.id == id)?.naive?.domain;
    setState(() {
      _saveError = null;
      _targetLineId = id;
      if (domain != null && domain.isNotEmpty) {
        final others = _isEditing
            ? _cleanList(
                _serverNames.text,
              ).where((name) => name.toLowerCase() != domain.toLowerCase())
            : const <String>[];
        _serverNames.text = [domain, ...others].join(', ');
      }
    });
  }

  Widget _field({
    required String field,
    required bool Function(String field) invalid,
    required String title,
    required TextEditingController controller,
    String? hintText,
    TextInputType? keyboardType,
    int maxLength = TextInputLimits.hostValue,
  }) {
    return FormRow(
      key: _rowKey(field),
      title: title,
      invalid: invalid(field),
      trailing: FormRowTextField(
        controller: controller,
        hintText: hintText,
        keyboardType: keyboardType,
        autocorrect: false,
        inputFormatters: TextInputLimits.limit(maxLength),
        onChanged: (_) => _changed(),
        onFieldSubmitted: (_) => unawaited(_save()),
      ),
    );
  }

  Widget _portField({
    required String field,
    required bool Function(String field) invalid,
    required String title,
    required TextEditingController controller,
    String? hintText,
  }) {
    return FormRow(
      key: _rowKey(field),
      title: title,
      invalid: invalid(field),
      trailing: FormRowTextField(
        controller: controller,
        hintText: hintText,
        keyboardType: TextInputType.number,
        inputFormatters: TextInputLimits.digitsOnly(TextInputLimits.port),
        onChanged: (_) => _changed(),
        onFieldSubmitted: (_) => unawaited(_save()),
      ),
    );
  }

  Widget _secretField({
    required String field,
    required bool Function(String field) invalid,
    required String title,
    required TextEditingController controller,
    String? hintText,
  }) {
    return FormRow(
      key: _rowKey(field),
      title: title,
      invalid: invalid(field),
      trailing: FormRowSecretTextField(
        controller: controller,
        hintText: hintText,
        inputFormatters: TextInputLimits.limit(TextInputLimits.password),
        onChanged: (_) => _changed(),
        onFieldSubmitted: (_) => unawaited(_save()),
      ),
    );
  }

  Widget _switch({
    required String field,
    required bool Function(String field) invalid,
    required String title,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return FormRow(
      key: _rowKey(field),
      title: title,
      invalid: invalid(field),
      onPressed: () => onChanged(!value),
      trailing: Switch(value: value, onChanged: onChanged),
    );
  }

  Widget _optionsRow<T>({
    required String field,
    required bool Function(String field) invalid,
    required String title,
    required List<T> options,
    required T value,
    required String Function(T value) label,
    required ValueChanged<T> onChanged,
    bool busy = false,
  }) {
    PopupOpen? open;
    return FormRow(
      key: _rowKey(field),
      title: title,
      invalid: invalid(field),
      onPressed: busy ? null : () => open?.call(),
      trailing: busy
          ? const ActivityIndicator(size: 20)
          : PopupAnchor(
              targetBuilder: (openMenu) {
                open = openMenu;
                return Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 4,
                  children: [
                    Flexible(
                      child: PopupValueText(
                        label(value),
                        alignment: AlignmentDirectional.centerEnd,
                      ),
                    ),
                    const GlyphIcon(AppGlyphs.picker),
                  ],
                );
              },
              popupBuilder: (_) => PopupMenu(
                items: [
                  for (final option in options)
                    PopupMenuItem(
                      label: label(option),
                      checked: option == value,
                      onPressed: () => onChanged(option),
                    ),
                ],
              ),
            ),
    );
  }

  List<Widget> _certificateSection(
    AppLocalizations appLocalizations,
    bool Function(String field) invalid,
  ) {
    final block = _blockOf(_protocol);
    final auto = _autoCert;
    return [
      generateSection(
        footer: auto == true
            ? appLocalizations.panelLineCertAutoHelp
            : appLocalizations.panelLineCertHelp,
        items: [
          if (auto != null)
            _optionsRow<bool>(
              field: '$block.autoCert',
              invalid: invalid,
              title: appLocalizations.panelLineCertSource,
              options: const [true, false],
              value: auto,
              label: (on) => on
                  ? appLocalizations.panelLineCertAuto
                  : appLocalizations.panelLineCertFiles,
              onChanged: (on) => setState(() {
                _saveError = null;
                _autoCert = on;
              }),
            ),
          if (auto != true) ...[
            _field(
              title: appLocalizations.panelLineCertFile,
              controller: _certFile,
              field: '$block.certFile',
              invalid: invalid,
              hintText: appLocalizations.required,
            ),
            _field(
              title: appLocalizations.panelLineKeyFile,
              controller: _keyFile,
              field: '$block.keyFile',
              invalid: invalid,
              hintText: appLocalizations.required,
            ),
          ],
        ],
      ),
    ];
  }

  Widget _domainSection(
    AppLocalizations appLocalizations,
    bool Function(String field) invalid, {
    required String footer,
    List<Widget> more = const [],
  }) {
    return generateSection(
      footer: footer,
      items: [
        _field(
          title: appLocalizations.domain,
          controller: _domain,
          field: '${_blockOf(_protocol)}.domain',
          invalid: invalid,
          hintText: 'example.com',
          keyboardType: TextInputType.url,
          maxLength: TextInputLimits.domain,
        ),
        ...more,
      ],
    );
  }

  List<Widget> _realitySections(
    AppLocalizations appLocalizations,
    bool Function(String field) invalid,
  ) {
    final naiveLines = _naiveLines(
      ref.watch(panelLinesProvider(widget.server.id)),
    );
    final showTargetKind = naiveLines.isNotEmpty || _targetLineId != 0;
    final targets = {0, for (final line in naiveLines) line.id, _targetLineId};
    String targetLabel(int id) {
      if (id == 0) {
        return appLocalizations.panelLineTargetSite;
      }
      final naive = naiveLines.firstWhereOrNull((line) => line.id == id);
      return naive == null
          ? '#$id'
          : appLocalizations.panelLineTargetNaive(
              naive.name,
              naive.naive?.domain ?? '',
            );
    }

    final hasShortIds = _cleanList(_shortIds.text).isNotEmpty;
    final publicKey = _initialReality.publicKey;
    final region = _region;
    return [
      if (region != null && _targetLineId == 0)
        generateSection(
          footer:
              '${appLocalizations.panelLineRegionHelp}\n'
              '${appLocalizations.panelLineRegionReplaces}',
          items: [
            _optionsRow<String>(
              field: 'region',
              invalid: invalid,
              title: appLocalizations.panelLineRegion,
              options: ['', ...panelRegions],
              value: region,
              label: (region) => panelRegionLabel(appLocalizations, region),
              busy: _redrafting,
              onChanged: (region) => unawaited(_changeRegion(region)),
            ),
          ],
        ),
      generateSection(
        footer: [
          appLocalizations.panelLineServerNamesHelp,
          _targetLineId == 0
              ? appLocalizations.panelLineTargetHelp
              : appLocalizations.panelLineTargetNaiveHelp,
        ].join('\n'),
        items: [
          _field(
            title: appLocalizations.panelLineCoverSite,
            controller: _serverNames,
            field: 'reality.serverNames',
            invalid: invalid,
            hintText: 'www.example.com',
            keyboardType: TextInputType.url,
          ),
          if (showTargetKind)
            _optionsRow<int>(
              field: 'reality.targetLineId',
              invalid: invalid,
              title: appLocalizations.panelLineTargetKind,
              options: targets.toList(),
              value: _targetLineId,
              label: targetLabel,
              onChanged: _pickTarget,
            ),
          if (_targetLineId == 0)
            _field(
              title: appLocalizations.panelLineTarget,
              controller: _target,
              field: 'reality.target',
              invalid: invalid,
              hintText: 'www.example.com:443',
              keyboardType: TextInputType.url,
            ),
        ],
      ),
      generateSection(
        footer: appLocalizations.panelLineShortIdHelp,
        items: [
          _field(
            title: appLocalizations.panelLineShortIds,
            controller: _shortIds,
            field: 'reality.shortIds',
            invalid: invalid,
            hintText: appLocalizations.optional,
          ),
          if (hasShortIds)
            _switch(
              field: 'reality.allowNoShortId',
              invalid: invalid,
              title: appLocalizations.panelLineAllowNoShortId,
              value: _allowNoShortId,
              onChanged: (value) => setState(() {
                _allowNoShortId = value;
              }),
            ),
        ],
      ),
      generateSection(
        footer: _isEditing
            ? appLocalizations.panelLinePrivateKeyHelpEdit
            : appLocalizations.panelLinePrivateKeyHelp,
        items: [
          _secretField(
            title: appLocalizations.privateKey,
            controller: _privateKey,
            field: 'reality.privateKey',
            invalid: invalid,
            hintText: _isEditing
                ? appLocalizations.panelKeepCurrent
                : appLocalizations.panelLineGenerate,
          ),
          DecorationListItem(
            key: _rowKey('reality.publicKey'),
            invalid: invalid('reality.publicKey'),
            title: Text(appLocalizations.publicKey),
            subtitle: Text(
              publicKey.isEmpty
                  ? appLocalizations.panelLinePublicKeyPending
                  : publicKey,
            ),
            trailing: publicKey.isEmpty
                ? null
                : const GlyphIcon(AppGlyphs.copy),
            onPressed: publicKey.isEmpty
                ? null
                : () => unawaited(dialogs.copy(publicKey)),
          ),
        ],
      ),
    ];
  }

  List<Widget> _xhttpSections(
    AppLocalizations appLocalizations,
    bool Function(String field) invalid,
  ) {
    return [
      _domainSection(
        appLocalizations,
        invalid,
        footer:
            '${appLocalizations.panelLineXhttpDomainHelp}\n'
            '${appLocalizations.panelLineSecurityHelp}',
        more: [
          _optionsRow<String>(
            field: 'xhttp.security',
            invalid: invalid,
            title: appLocalizations.panelLineSecurity,
            options: {'tls', 'none', _security}.toList(),
            value: _security,
            label: (security) => security == 'none'
                ? appLocalizations.panelLineSecurityNone
                : appLocalizations.panelLineSecurityTls,
            onChanged: (security) => setState(() {
              _saveError = null;
              _security = security;
            }),
          ),
        ],
      ),
      if (_security != 'none')
        ..._certificateSection(appLocalizations, invalid),
      generateSection(
        footer: appLocalizations.panelLinePathHelp,
        items: [
          _field(
            title: appLocalizations.panelLinePath,
            controller: _path,
            field: 'xhttp.path',
            invalid: invalid,
            hintText: appLocalizations.required,
            keyboardType: TextInputType.url,
          ),
        ],
      ),
    ];
  }

  List<Widget> _forwardSections(
    AppLocalizations appLocalizations,
    bool Function(String field) invalid,
  ) {
    return [
      generateSection(
        footer: appLocalizations.panelLineForwardHostHelp,
        items: [
          _field(
            title: appLocalizations.panelLineForwardHost,
            controller: _forwardHost,
            field: 'forward.host',
            invalid: invalid,
            hintText: '192.0.2.20',
            keyboardType: TextInputType.url,
          ),
          _portField(
            title: appLocalizations.panelLineForwardPort,
            controller: _forwardPort,
            field: 'forward.port',
            invalid: invalid,
            hintText: '3389',
          ),
        ],
      ),
      generateSection(
        footer: appLocalizations.panelLineForwardNetworkHelp,
        items: [
          _optionsRow<String>(
            field: 'forward.network',
            invalid: invalid,
            title: appLocalizations.panelLineForwardNetwork,
            options: {'tcp', 'udp', _network}.toList(),
            value: _network,
            label: (network) => network.toUpperCase(),
            onChanged: (network) => setState(() {
              _saveError = null;
              _network = network;
            }),
          ),
        ],
      ),
      generateSection(
        title: appLocalizations.panelLineForwardSources,
        footer: appLocalizations.panelLineForwardSourcesHelp,
        items: [
          DecorationListItem(
            key: _rowKey('forward.sources'),
            invalid: invalid('forward.sources'),
            title: TextField(
              controller: _sources,
              minLines: 3,
              maxLines: null,
              keyboardType: TextInputType.multiline,
              autocorrect: false,
              onChanged: (_) => _changed(),
              decoration: const InputDecoration.collapsed(
                border: NoInputBorder(),
                hintText: '203.0.113.0/24',
              ),
            ),
          ),
        ],
      ),
    ];
  }

  List<Widget> _shadowsocksSections(
    AppLocalizations appLocalizations,
    bool Function(String field) invalid,
  ) {
    final matchRtt = _matchRtt;
    if (matchRtt == null) {
      return const [];
    }
    final overview = ref.watch(panelOverviewProvider(widget.server.id)).value;
    final trouble = matchRtt
        ? panelLineRttTrouble(appLocalizations, overview?.engine)
        : null;
    return [
      generateSection(
        footer: appLocalizations.panelLineMatchRttHelp,
        items: [
          _switch(
            field: 'shadowsocks.matchRtt',
            invalid: invalid,
            title: appLocalizations.panelLineMatchRtt,
            value: matchRtt,
            onChanged: (value) => setState(() {
              _saveError = null;
              _matchRtt = value;
            }),
          ),
          if (trouble != null) panelSectionWarning(context, trouble),
        ],
      ),
    ];
  }

  List<Widget> _blockSections(
    AppLocalizations appLocalizations,
    bool Function(String field) invalid,
  ) {
    return switch (_protocol) {
      PanelProtocols.reality => _realitySections(appLocalizations, invalid),
      PanelProtocols.xhttp => _xhttpSections(appLocalizations, invalid),
      PanelProtocols.hysteria2 => [
        _domainSection(
          appLocalizations,
          invalid,
          footer: appLocalizations.panelLineHysteria2DomainHelp,
        ),
        ..._certificateSection(appLocalizations, invalid),
        generateSection(
          footer: appLocalizations.panelLineObfsHelp,
          items: [
            _secretField(
              title: appLocalizations.panelLineObfsPassword,
              controller: _obfsPassword,
              field: 'hysteria2.obfsPassword',
              invalid: invalid,
              hintText: appLocalizations.optional,
            ),
          ],
        ),
      ],
      PanelProtocols.naive => [
        _domainSection(
          appLocalizations,
          invalid,
          footer: appLocalizations.panelLineNaiveDomainHelp,
        ),
        ..._certificateSection(appLocalizations, invalid),
        generateSection(
          footer: appLocalizations.panelLineCoverHelp,
          items: [
            _field(
              title: appLocalizations.panelLineCoverSite,
              controller: _cover,
              field: 'naive.cover',
              invalid: invalid,
              hintText: 'https://www.example.com',
              keyboardType: TextInputType.url,
            ),
          ],
        ),
      ],
      PanelProtocols.forward => _forwardSections(appLocalizations, invalid),
      PanelProtocols.shadowsocks => _shadowsocksSections(
        appLocalizations,
        invalid,
      ),
      _ => const [],
    };
  }

  Widget _advancedSection(
    AppLocalizations appLocalizations,
    bool Function(String field) invalid,
  ) {
    final port = int.tryParse(_port.text);
    final risky = _isReality && port != null && port != 443;
    return generateSection(
      footer: _advancedOpen
          ? [
              if (_isReality) appLocalizations.panelLineRealityPortHelp,
              appLocalizations.panelLineListenHelp,
            ].join('\n')
          : null,
      items: [
        FormRow(
          title: appLocalizations.panelLineAdvanced,
          onPressed: () => setState(() {
            _advancedOpen = !_advancedOpen;
          }),
          trailing: GlyphIcon(
            _advancedOpen ? AppGlyphs.chevronUp : AppGlyphs.chevronDown,
          ),
        ),
        if (_advancedOpen) ...[
          if (_isReality)
            _portField(
              title: appLocalizations.port,
              controller: _port,
              field: 'port',
              invalid: invalid,
              hintText: appLocalizations.required,
            ),
          if (risky)
            panelSectionWarning(
              context,
              appLocalizations.panelLineRealityPortRisk,
            ),
          _field(
            title: appLocalizations.panelLineListen,
            controller: _listen,
            field: 'listen',
            invalid: invalid,
            hintText: appLocalizations.panelLineListenAll,
            keyboardType: TextInputType.url,
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    final lines = _frontIdOf(widget.line) == null
        ? null
        : ref.watch(panelLinesProvider(widget.server.id)).value;
    final issue = _attempted ? _issue(lines) : null;
    final saveError = _saveError;
    final invalidField =
        issue?.field ?? (saveError == null ? null : _errorRow(saveError));
    bool invalid(String field) => field == invalidField;
    final line = widget.line;
    final portHelp = switch (_protocol) {
      PanelProtocols.naive => appLocalizations.panelLinePortHelpNaive,
      PanelProtocols.forward => appLocalizations.panelLinePortHelpForward,
      _ => appLocalizations.panelLinePortHelp,
    };
    return FormPage(
      title: line == null
          ? appLocalizations.panelLineNew
          : appLocalizations.panelLineEdit,
      saveLabel: line == null ? appLocalizations.create : null,
      onSave: () => unawaited(_save()),
      error:
          issue?.message ??
          (saveError == null ? null : _errorMessage(saveError, lines)),
      saving: _saving,
      children: [
        generateSection(
          footer: [
            appLocalizations.panelLineNameHelp,
            if (line != null) appLocalizations.panelLineTypeLocked,
          ].join('\n'),
          items: [
            FormRow(
              title: appLocalizations.panelLineType,
              trailing: Text(panelProtocolLabel(_protocol, appLocalizations)),
            ),
            _field(
              title: appLocalizations.name,
              controller: _name,
              field: 'name',
              invalid: invalid,
              hintText: appLocalizations.required,
              maxLength: TextInputLimits.name,
            ),
          ],
        ),
        generateSection(
          footer: [
            if (!_isReality) portHelp,
            if (_hasHost) appLocalizations.panelLineHostHelp,
          ].join('\n'),
          items: [
            if (!_isReality)
              _portField(
                title: appLocalizations.port,
                controller: _port,
                field: 'port',
                invalid: invalid,
                hintText: appLocalizations.required,
              ),
            if (_hasHost)
              _field(
                title: appLocalizations.panelLineHost,
                controller: _host,
                field: 'host',
                invalid: invalid,
                hintText: appLocalizations.optional,
                keyboardType: TextInputType.url,
              ),
          ],
        ),
        ..._blockSections(appLocalizations, invalid),
        _advancedSection(appLocalizations, invalid),
        generateSection(
          items: [
            _switch(
              field: 'enabled',
              invalid: invalid,
              title: appLocalizations.panelLineEnabled,
              value: _enabled,
              onChanged: (value) => setState(() {
                _saveError = null;
                _enabled = value;
              }),
            ),
          ],
        ),
        if (line != null)
          generateSection(
            items: [
              FormRow(
                title: appLocalizations.delete,
                titleStyle: TextStyle(color: context.colorScheme.error),
                onPressed: () => unawaited(_delete(line)),
              ),
            ],
          ),
      ],
    );
  }
}
