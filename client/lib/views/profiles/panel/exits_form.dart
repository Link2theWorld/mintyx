import 'dart:async';
import 'dart:convert';

import 'package:collection/collection.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/panel_client.dart';
import 'package:fl_clash/features/form/form.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/panel.dart';
import 'package:fl_clash/providers/panel_admin.dart';
import 'package:fl_clash/views/profiles/panel/common.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum _ExitKind { link, wireguard, freedom }

_ExitKind _kindOf(PanelExitSummary summary) => switch (summary.protocol) {
  'wireguard' => _ExitKind.wireguard,
  'freedom' => _ExitKind.freedom,
  _ => _ExitKind.link,
};

String _kindLabel(AppLocalizations l, _ExitKind kind) => switch (kind) {
  _ExitKind.link => l.panelExitShareLink,
  _ExitKind.wireguard => 'WireGuard',
  _ExitKind.freedom => l.panelExitKindFreedom,
};

String panelExitRegionLabel(AppLocalizations l, String region) =>
    region.isEmpty ? l.panelExitRegionNone : panelRegionLabel(l, region);

String _hostPort(String host, int port) =>
    '${host.contains(':') ? '[$host]' : host}:$port';

/// What an exit is and where it leads, such as `VLESS · REALITY ·
/// 198.51.100.8:443`.
String panelExitDescription(AppLocalizations l, PanelExitSummary summary) {
  final kind = switch (summary.protocol) {
    'freedom' => l.panelExitKindFreedom,
    'wireguard' => 'WireGuard',
    _ => [
      summary.protocol.toUpperCase(),
      if (summary.security.isNotEmpty && summary.security != 'none')
        summary.security.toUpperCase(),
      if (summary.network.isNotEmpty && summary.network != 'raw')
        summary.network,
    ].join(' · '),
  };
  return '$kind · ${panelExitAddress(l, summary)}';
}

String panelExitAddress(AppLocalizations l, PanelExitSummary summary) {
  final PanelExitSummary(:freedom, :wireguard) = summary;
  return summary.protocol == 'freedom'
      ? [
              freedom?.interface ?? '',
              freedom?.sendThrough ?? '',
            ].firstWhereOrNull((value) => value.isNotEmpty) ??
            l.panelExitAnyInterface
      : _hostPort(
          wireguard?.endpointName.isNotEmpty == true
              ? wireguard!.endpointName
              : summary.host,
          summary.port,
        );
}

/// The three bytes WARP takes: `1,2,3`, `[1, 2, 3]` or its base64
/// client_id; empty for none and null for anything else.
List<int>? parsePanelReserved(String text) {
  final value = text.trim();
  if (value.isEmpty) {
    return const [];
  }
  if (RegExp(r'^[A-Za-z0-9+/]{4}$').hasMatch(value)) {
    try {
      final bytes = base64.decode(value);
      if (bytes.length == 3) {
        return bytes;
      }
    } on FormatException {
      // Four letters that are not base64 are read as numbers below.
    }
  }
  final parts = value
      .replaceAll(RegExp(r'^\[|\]$'), '')
      .split(RegExp(r'[\s,]+'))
      .where((part) => part.isNotEmpty)
      .toList();
  if (parts.length != 3) {
    return null;
  }
  final numbers = [
    for (final part in parts)
      RegExp(r'^\d{1,3}$').hasMatch(part) ? int.parse(part) : -1,
  ];
  return numbers.every((number) => number >= 0 && number <= 255)
      ? numbers
      : null;
}

List<String> _splitList(String text) =>
    text.split(RegExp(r'[\s,]+')).where((item) => item.isNotEmpty).toList();

String? _latencyDetail(
  AppLocalizations l,
  PanelExitLatency? latency, {
  required bool refreshing,
}) {
  if (latency == null) {
    return null;
  }
  final rttMs = latency.rttMs;
  return switch (latency.unmeasured) {
    'udp' => l.panelExitLatencyUdp,
    'local' => l.panelExitLatencyLocalHelp,
    'inner' => l.panelExitLatencyInnerHelp,
    _ when latency.error.isNotEmpty => l.panelExitLatencyError(latency.error),
    _ when rttMs != null => l.panelExitLatencyRtt(rttMs.round()),
    _ => refreshing ? l.panelExitLatencyMeasuring : null,
  };
}

/// Each line a summary row; the notes under it go in the section footer.
List<Widget> _summaryRows(AppLocalizations l, PanelExitSummary summary) {
  Widget row(String title, String value) =>
      FormRow(title: title, trailing: Text(value));
  if (summary.freedom case final freedom? when summary.protocol == 'freedom') {
    return [
      row(l.protocol, l.panelExitKindFreedom),
      row(
        l.panelExitFreedomInterface,
        freedom.interface.isEmpty ? l.panelExitAnyInterface : freedom.interface,
      ),
      if (freedom.sendThrough.isNotEmpty)
        row(l.panelExitFreedomSendThrough, freedom.sendThrough),
      if (freedom.domainStrategy.isNotEmpty)
        row(l.panelExitFreedomDomainStrategy, freedom.domainStrategy),
    ];
  }
  if (summary.wireguard case final wireguard?
      when summary.protocol == 'wireguard') {
    return [
      row(
        l.protocol,
        [
          'WireGuard',
          if (wireguard.preSharedKey) l.panelExitWithPsk,
        ].join(' · '),
      ),
      row(
        l.panelExitWgEndpoint,
        wireguard.endpointName.isEmpty
            ? _hostPort(summary.host, summary.port)
            : '${_hostPort(wireguard.endpointName, summary.port)} → '
                  '${summary.host}',
      ),
      row(l.panelExitWgAddresses, wireguard.addresses.join(', ')),
      if (wireguard.reserved.isNotEmpty)
        row(l.panelExitWgReserved, wireguard.reserved.join(',')),
    ];
  }
  return [
    row(
      l.protocol,
      [
        summary.protocol.toUpperCase(),
        if (summary.method.isNotEmpty) summary.method,
        if (summary.flow.isNotEmpty) summary.flow,
      ].join(' · '),
    ),
    row(l.address, _hostPort(summary.host, summary.port)),
    row(
      l.panelExitSecurity,
      [
        if (summary.security == 'none' || summary.security.isEmpty)
          l.panelExitSecurityNone
        else
          summary.security.toUpperCase(),
        if (summary.serverName.isNotEmpty) summary.serverName,
        if (summary.pinned) l.panelExitPinned,
      ].join(' · '),
    ),
    if (summary.network.isNotEmpty) row(l.transport, summary.network),
  ];
}

List<String> _summaryNotes(AppLocalizations l, PanelExitSummary summary) => [
  if (summary.plaintext) l.panelExitPlaintext,
  if (summary.udp) l.panelExitUdp,
];

/// Runs [change] as [panelRun] does and shows its banner once Xray took it too.
Future<bool> _runWithBanner(Future<String> Function() change) async {
  String? done;
  final saved = await panelRun(() async {
    done = await change();
  });
  if (done case final done?) {
    dialogs.showBanner(done, level: BannerLevel.success);
  }
  return saved;
}

/// True once the panel made the copy, which nothing is wired to yet.
Future<bool> copyPanelExit(WidgetRef ref, String serverId, PanelExit exit) {
  final admin = ref.read(panelAdminProvider.notifier);
  final appLocalizations = currentAppLocalizations;
  return _runWithBanner(() async {
    final copy = await admin.copyExit(serverId, exit.id);
    return appLocalizations.panelExitDuplicated(copy.name);
  });
}

/// True once the exit is gone. One still in use is deleted only once the
/// user agrees to unlink whatever uses it. [onSending] tells whether a request
/// is out rather than a question.
Future<bool> deletePanelExit(
  WidgetRef ref,
  String serverId,
  PanelExit exit, {
  ValueChanged<bool>? onSending,
}) async {
  final admin = ref.read(panelAdminProvider.notifier);
  final appLocalizations = currentAppLocalizations;
  final confirmed = await dialogs.showMessage(
    title: appLocalizations.panelExitDelete,
    message: TextSpan(text: appLocalizations.panelExitDeleteTip(exit.name)),
    confirmText: appLocalizations.delete,
    destructive: true,
  );
  if (confirmed != true) {
    return false;
  }
  PanelException? inUse;
  var applied = false;
  onSending?.call(true);
  final saved = await panelRun(() async {
    try {
      await admin.deleteExit(serverId, exit.id);
      applied = true;
    } on PanelException catch (error) {
      if (error.code != 'conflict') {
        rethrow;
      }
      inUse = error;
    }
  });
  if (inUse case final error?) {
    onSending?.call(false);
    final unlink = await dialogs.showMessage(
      title: appLocalizations.panelExitInUse,
      message: TextSpan(
        text: [
          error.message,
          appLocalizations.panelExitUnlinkTip,
        ].where((text) => text.isNotEmpty).join('\n\n'),
      ),
      confirmText: appLocalizations.panelExitDeleteAnyway,
      destructive: true,
    );
    if (unlink != true) {
      return false;
    }
    onSending?.call(true);
    return _runWithBanner(() async {
      await admin.deleteExit(serverId, exit.id, unlink: true);
      return appLocalizations.panelExitDeleted;
    });
  }
  if (applied) {
    dialogs.showBanner(
      appLocalizations.panelExitDeleted,
      level: BannerLevel.success,
    );
  }
  return saved;
}

Future<void> openPanelExitEditor(
  BuildContext context,
  String serverId, {
  PanelExit? exit,
}) {
  return showFormSheet<void>(
    context: context,
    props: panelSheetProps(context),
    builder: (_) => PanelExitForm(serverId: serverId, exit: exit),
  );
}

enum _Field {
  link,
  name,
  region,
  wgEndpoint,
  wgPeerPublicKey,
  wgPrivateKey,
  wgPreSharedKey,
  wgAddresses,
  wgReserved,
  wgMtu,
  wgKeepAlive,
  frInterface,
  frSendThrough,
  frDomainStrategy,
  soKeepAliveIdle,
  soKeepAliveInterval,
  soCongestion,
  soSendRtt,
}

/// The row a refused save names, by the request field the panel blames.
_Field? _fieldOf(String field) {
  if (field.startsWith('link')) {
    return _Field.link;
  }
  return switch (field) {
    'name' => _Field.name,
    'region' => _Field.region,
    'wireguard' || 'wireguard.privateKey' => _Field.wgPrivateKey,
    'wireguard.preSharedKey' => _Field.wgPreSharedKey,
    'wireguard.addresses' => _Field.wgAddresses,
    'wireguard.peerPublicKey' => _Field.wgPeerPublicKey,
    'wireguard.endpoint' => _Field.wgEndpoint,
    'wireguard.reserved' => _Field.wgReserved,
    'wireguard.mtu' => _Field.wgMtu,
    'wireguard.keepAlive' => _Field.wgKeepAlive,
    'freedom' || 'freedom.interface' => _Field.frInterface,
    'freedom.sendThrough' => _Field.frSendThrough,
    'freedom.domainStrategy' => _Field.frDomainStrategy,
    'sockopt.keepAliveIdle' => _Field.soKeepAliveIdle,
    'sockopt.keepAliveInterval' => _Field.soKeepAliveInterval,
    'sockopt.congestion' => _Field.soCongestion,
    'sockopt.sendRtt' => _Field.soSendRtt,
    _ => null,
  };
}

/// The blocks a save sends only once the user changed them, since an
/// unchanged one rebuilds the exit and restarts Xray for nothing.
enum _Block { wireguard, freedom, sockopt }

typedef _Issue = ({_Field field, String message});

enum _Action { copy, delete }

class PanelExitForm extends ConsumerStatefulWidget {
  const PanelExitForm({super.key, required this.serverId, this.exit});

  final String serverId;
  final PanelExit? exit;

  @override
  ConsumerState<PanelExitForm> createState() => _PanelExitFormState();
}

class _PanelExitFormState extends ConsumerState<PanelExitForm> {
  static const _parseDelay = Duration(milliseconds: 350);
  static const _interfaceMaxLength = 15;
  static const _maxTcpKeepAlive = 32767;
  static const _maxWgKeepAlive = 65535;
  static const _wgMtuRange = (min: 576, max: 9000);

  late _ExitKind _kind;
  late final TextEditingController _name;
  late final TextEditingController _link;
  late final TextEditingController _wgEndpoint;
  late final TextEditingController _wgPeerPublicKey;
  late final TextEditingController _wgPrivateKey;
  late final TextEditingController _wgPreSharedKey;
  late final TextEditingController _wgAddresses;
  late final TextEditingController _wgReserved;
  late final TextEditingController _wgMtu;
  late final TextEditingController _wgKeepAlive;
  late final TextEditingController _frInterface;
  late final TextEditingController _frSendThrough;
  late final TextEditingController _soKeepAliveIdle;
  late final TextEditingController _soKeepAliveInterval;
  late String _region;
  late String _frDomainStrategy;
  late String _soCongestion;
  late bool _soFastOpen;
  late bool _soSendRtt;
  bool _wgRemovePsk = false;
  final _touched = <_Block>{};
  ({String link, PanelExitPreview preview})? _preview;
  ({String link, Object error})? _parseError;
  Timer? _parseTimer;
  bool _attempted = false;
  bool _saving = false;
  _Action? _running;
  bool _sending = false;
  Object? _serverError;

  @override
  void initState() {
    super.initState();
    final exit = widget.exit;
    final summary = exit?.summary ?? const PanelExitSummary();
    final wireguard = summary.wireguard;
    final freedom = summary.freedom;
    final sockopt = exit?.sockopt ?? const PanelSockopt();
    String number(int? value) => value == null || value == 0 ? '' : '$value';
    _kind = exit == null ? _ExitKind.link : _kindOf(summary);
    _name = TextEditingController(text: exit?.name);
    _link = TextEditingController();
    _wgEndpoint = TextEditingController(
      text: wireguard == null
          ? ''
          : _hostPort(
              wireguard.endpointName.isEmpty
                  ? summary.host
                  : wireguard.endpointName,
              summary.port,
            ),
    );
    _wgPeerPublicKey = TextEditingController(text: wireguard?.peerPublicKey);
    _wgPrivateKey = TextEditingController();
    _wgPreSharedKey = TextEditingController();
    _wgAddresses = TextEditingController(text: wireguard?.addresses.join(', '));
    _wgReserved = TextEditingController(text: wireguard?.reserved.join(','));
    _wgMtu = TextEditingController(text: number(wireguard?.mtu));
    _wgKeepAlive = TextEditingController(text: number(wireguard?.keepAlive));
    _frInterface = TextEditingController(text: freedom?.interface);
    _frSendThrough = TextEditingController(text: freedom?.sendThrough);
    _soKeepAliveIdle = TextEditingController(
      text: number(sockopt.keepAliveIdle),
    );
    _soKeepAliveInterval = TextEditingController(
      text: number(sockopt.keepAliveInterval),
    );
    _region = exit?.region ?? '';
    _frDomainStrategy = freedom?.domainStrategy ?? '';
    _soCongestion = sockopt.congestion;
    _soFastOpen = sockopt.tcpFastOpen;
    _soSendRtt = _hadSendRtt;
  }

  @override
  void dispose() {
    _parseTimer?.cancel();
    _name.dispose();
    _link.dispose();
    _wgEndpoint.dispose();
    _wgPeerPublicKey.dispose();
    _wgPrivateKey.dispose();
    _wgPreSharedKey.dispose();
    _wgAddresses.dispose();
    _wgReserved.dispose();
    _wgMtu.dispose();
    _wgKeepAlive.dispose();
    _frInterface.dispose();
    _frSendThrough.dispose();
    _soKeepAliveIdle.dispose();
    _soKeepAliveInterval.dispose();
    super.dispose();
  }

  _ExitKind? get _savedKind => switch (widget.exit) {
    final exit? => _kindOf(exit.summary),
    null => null,
  };

  bool get _editingWireGuard => _savedKind == _ExitKind.wireguard;

  bool get _hasPresharedKey =>
      _editingWireGuard &&
      (widget.exit?.summary.wireguard?.preSharedKey ?? false);

  bool get _linkNeeded => _savedKind != _ExitKind.link;

  PanelExitPreview? get _currentPreview => switch (_preview) {
    (:final link, :final preview) when link == _link.text.trim() => preview,
    _ => null,
  };

  Object? get _currentParseError => switch (_parseError) {
    (:final link, :final error) when link == _link.text.trim() => error,
    _ => null,
  };

  PanelExitSummary? get _linkSummary =>
      _currentPreview?.summary ??
      (_savedKind == _ExitKind.link ? widget.exit?.summary : null);

  bool get _tcpTunable => switch (_kind) {
    _ExitKind.wireguard => false,
    _ExitKind.freedom => true,
    _ExitKind.link => _linkSummary?.udp != true,
  };

  bool get _takesRtt =>
      _kind == _ExitKind.link && (_linkSummary?.takesRtt ?? false);

  bool get _hadSendRtt => widget.exit?.sockopt.sendRtt ?? false;

  void _edited([_Block? block]) {
    if (block != null) {
      _touched.add(block);
    }
    if (_attempted || _serverError != null) {
      setState(() {
        _serverError = null;
      });
    }
  }

  void _linkChanged(String text) {
    _parseTimer?.cancel();
    final link = text.trim();
    if (link.isNotEmpty) {
      _parseTimer = Timer(_parseDelay, () => _parse(link));
    }
    setState(() {
      _serverError = null;
    });
  }

  Future<void> _parse(String link) async {
    if (!mounted) {
      return;
    }
    final admin = ref.read(panelAdminProvider.notifier);
    try {
      final preview = await admin.parseExit(widget.serverId, link);
      if (mounted && _link.text.trim() == link) {
        setState(() {
          _preview = (link: link, preview: preview);
          _parseError = null;
        });
      }
    } catch (error) {
      if (mounted && _link.text.trim() == link) {
        setState(() {
          _parseError = (link: link, error: error);
        });
      }
    }
  }

  void _setKind(_ExitKind kind) {
    setState(() {
      _kind = kind;
      _serverError = null;
    });
  }

  _Issue? _numberIssue(
    TextEditingController controller,
    _Field field, {
    required int min,
    required int max,
    required String message,
  }) {
    final text = controller.text.trim();
    if (text.isEmpty) {
      return null;
    }
    final value = int.tryParse(text);
    return value == null || value < min || value > max
        ? (field: field, message: message)
        : null;
  }

  _Issue? _issue(AppLocalizations l) {
    switch (_kind) {
      case _ExitKind.link:
        if (_linkNeeded && _link.text.trim().isEmpty) {
          return (field: _Field.link, message: l.panelExitLinkRequired);
        }
      case _ExitKind.wireguard:
        if (_wgEndpoint.text.trim().isEmpty) {
          return (
            field: _Field.wgEndpoint,
            message: l.panelExitWgEndpointRequired,
          );
        }
        if (_wgPeerPublicKey.text.trim().isEmpty) {
          return (
            field: _Field.wgPeerPublicKey,
            message: l.panelExitWgKeyRequired,
          );
        }
        if (!_editingWireGuard && _wgPrivateKey.text.trim().isEmpty) {
          return (
            field: _Field.wgPrivateKey,
            message: l.panelExitWgKeyRequired,
          );
        }
        if (_splitList(_wgAddresses.text).isEmpty) {
          return (
            field: _Field.wgAddresses,
            message: l.panelExitWgAddressesRequired,
          );
        }
        if (parsePanelReserved(_wgReserved.text) == null) {
          return (field: _Field.wgReserved, message: l.panelExitWgReservedBad);
        }
        final wireGuardIssue =
            _numberIssue(
              _wgMtu,
              _Field.wgMtu,
              min: _wgMtuRange.min,
              max: _wgMtuRange.max,
              message: l.panelExitWgMtuRange,
            ) ??
            _numberIssue(
              _wgKeepAlive,
              _Field.wgKeepAlive,
              min: 0,
              max: _maxWgKeepAlive,
              message: l.panelExitWgKeepAliveRange,
            );
        if (wireGuardIssue != null) {
          return wireGuardIssue;
        }
      case _ExitKind.freedom:
        break;
    }
    if (!_tcpTunable) {
      return null;
    }
    return _numberIssue(
          _soKeepAliveIdle,
          _Field.soKeepAliveIdle,
          min: 0,
          max: _maxTcpKeepAlive,
          message: l.panelExitTcpKeepAliveRange,
        ) ??
        _numberIssue(
          _soKeepAliveInterval,
          _Field.soKeepAliveInterval,
          min: 0,
          max: _maxTcpKeepAlive,
          message: l.panelExitTcpKeepAliveRange,
        );
  }

  PanelExitInput _input() {
    final sameKind = _savedKind == _kind;
    int number(TextEditingController controller) =>
        int.tryParse(controller.text.trim()) ?? 0;
    final input = PanelExitInput(
      name: _name.text.trim(),
      region: _region,
      sockopt: _tcpTunable && _touched.contains(_Block.sockopt)
          ? PanelSockopt(
              tcpFastOpen: _soFastOpen,
              keepAliveIdle: number(_soKeepAliveIdle),
              keepAliveInterval: number(_soKeepAliveInterval),
              congestion: _soCongestion,
              sendRtt: _takesRtt && _soSendRtt != _hadSendRtt
                  ? _soSendRtt
                  : null,
            )
          : null,
    );
    switch (_kind) {
      case _ExitKind.link:
        final link = _link.text.trim();
        return link.isEmpty ? input : input.copyWith(link: link);
      case _ExitKind.wireguard:
        if (sameKind && !_touched.contains(_Block.wireguard)) {
          return input;
        }
        final presharedKey = _wgPreSharedKey.text.trim();
        return input.copyWith(
          wireguard: PanelWireGuardInput(
            privateKey: _wgPrivateKey.text.trim(),
            preSharedKey: presharedKey.isNotEmpty
                ? presharedKey
                : _wgRemovePsk || !sameKind
                ? ''
                : null,
            addresses: _splitList(_wgAddresses.text),
            peerPublicKey: _wgPeerPublicKey.text.trim(),
            endpoint: _wgEndpoint.text.trim(),
            reserved: parsePanelReserved(_wgReserved.text) ?? const [],
            mtu: number(_wgMtu),
            keepAlive: number(_wgKeepAlive),
          ),
        );
      case _ExitKind.freedom:
        if (sameKind && !_touched.contains(_Block.freedom)) {
          return input;
        }
        return input.copyWith(
          freedom: PanelExitFreedom(
            interface: _frInterface.text.trim(),
            sendThrough: _frSendThrough.text.trim(),
            domainStrategy: _frDomainStrategy,
          ),
        );
    }
  }

  bool get _idle => !_saving && _running == null;

  void _close() {
    if (mounted && (ModalRoute.of(context)?.isCurrent ?? false)) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _submit() async {
    if (!_idle) {
      return;
    }
    if (_issue(context.appLocalizations) != null) {
      setState(() {
        _attempted = true;
        _serverError = null;
      });
      return;
    }
    final appLocalizations = context.appLocalizations;
    final admin = ref.read(panelAdminProvider.notifier);
    final exit = widget.exit;
    setState(() {
      _saving = true;
      _serverError = null;
    });
    final link = _link.text.trim();
    if (_kind == _ExitKind.link && link.isNotEmpty && _currentPreview == null) {
      _parseTimer?.cancel();
      await _parse(link);
      if (!mounted) {
        return;
      }
    }
    final input = _input();
    var applied = false;
    final error = await panelFormChange(() async {
      if (exit == null) {
        await admin.createExit(widget.serverId, input);
      } else {
        await admin.updateExit(widget.serverId, exit.id, input);
      }
      applied = true;
    });
    if (applied) {
      dialogs.showBanner(
        exit == null
            ? appLocalizations.panelExitCreated
            : appLocalizations.panelExitSaved,
        level: BannerLevel.success,
      );
    }
    if (!mounted) {
      return;
    }
    if (error == null) {
      _close();
      return;
    }
    setState(() {
      _saving = false;
      _attempted = true;
      _serverError = error;
    });
  }

  void _setSending(bool sending) {
    if (mounted) {
      setState(() {
        _sending = sending;
      });
    }
  }

  Future<void> _run(
    _Action action,
    Future<bool> Function(ValueChanged<bool> onSending) run,
  ) async {
    if (!_idle) {
      return;
    }
    setState(() {
      _running = action;
    });
    final done = await run(_setSending);
    if (!mounted) {
      return;
    }
    setState(() {
      _running = null;
      _sending = false;
    });
    if (done) {
      _close();
    }
  }

  Widget _actionRow(
    String title, {
    required _Action action,
    required Future<bool> Function(ValueChanged<bool> onSending) run,
    Color? color,
  }) {
    return FormRow(
      title: title,
      titleStyle: color == null ? null : TextStyle(color: color),
      trailing: _running == action && _sending
          ? const ActivityIndicator(size: 16)
          : null,
      onPressed: _idle ? () => _run(action, run) : null,
    );
  }

  Widget _textRow({
    required _Field field,
    required _Field? invalid,
    required String title,
    required TextEditingController controller,
    _Block? block,
    String? hint,
    bool secret = false,
    bool digits = false,
    int maxLength = TextInputLimits.hostValue,
  }) {
    final formatters = digits
        ? TextInputLimits.digitsOnly(TextInputLimits.port)
        : TextInputLimits.limit(maxLength);
    return FormRow(
      title: title,
      invalid: invalid == field,
      trailing: secret
          ? FormRowSecretTextField(
              controller: controller,
              hintText: hint,
              textInputAction: TextInputAction.next,
              inputFormatters: formatters,
              onChanged: (_) => _edited(block),
            )
          : FormRowTextField(
              controller: controller,
              hintText: hint,
              keyboardType: digits ? TextInputType.number : null,
              textInputAction: TextInputAction.next,
              autocorrect: false,
              inputFormatters: formatters,
              onChanged: (_) => _edited(block),
            ),
    );
  }

  Widget _switchRow({
    required String title,
    required bool value,
    required ValueChanged<bool> onChanged,
    bool invalid = false,
  }) {
    return FormRow(
      title: title,
      invalid: invalid,
      onPressed: () => onChanged(!value),
      trailing: Switch(
        value: value,
        semanticLabel: title,
        onChanged: onChanged,
      ),
    );
  }

  Widget _optionsRow({
    required String title,
    required List<String> options,
    required String value,
    required String Function(String value) label,
    required ValueChanged<String> onChanged,
  }) {
    return ListItem<String>.options(
      title: Text(title),
      options: options,
      value: value,
      textBuilder: label,
      sectionStarts: {?options.elementAtOrNull(1)},
      onChanged: onChanged,
    );
  }

  Widget _summarySection(AppLocalizations l, PanelExit exit) {
    final (refreshing, latency) = ref.watch(
      panelExitLatenciesProvider(widget.serverId).select(
        (value) => (
          value.value?.refreshing ?? false,
          value.value?.exits.firstWhereOrNull((item) => item.id == exit.id),
        ),
      ),
    );
    final notes = [
      ?_latencyDetail(l, latency, refreshing: refreshing),
      ..._summaryNotes(l, exit.summary),
    ];
    return generateSection(
      footer: notes.isEmpty ? null : notes.join('\n'),
      items: _summaryRows(l, exit.summary),
    );
  }

  List<Widget> _linkSections(AppLocalizations l, _Field? invalid) {
    final preview = _currentPreview;
    final parseError = _currentParseError;
    return [
      generateSection(
        title: l.panelExitShareLink,
        footer: _linkNeeded ? l.panelExitLinkHelp : l.panelExitLinkKeep,
        items: [
          DecorationListItem(
            invalid: invalid == _Field.link || parseError != null,
            title: TextField(
              controller: _link,
              minLines: 3,
              maxLines: null,
              keyboardType: TextInputType.multiline,
              autocorrect: false,
              inputFormatters: TextInputLimits.limit(_maxLinkLength),
              onChanged: _linkChanged,
              decoration: const InputDecoration.collapsed(
                border: NoInputBorder(),
                hintText: 'vless://… / hysteria2://… / wireguard://…',
              ),
            ),
          ),
        ],
      ),
      if (preview != null)
        generateSection(
          title: l.panelExitPreview,
          footer: _summaryNotes(l, preview.summary).join('\n').nullIfEmpty,
          items: _summaryRows(l, preview.summary),
        )
      else if (parseError != null)
        generateSection(
          title: l.panelExitPreview,
          items: [
            DecorationListItem(
              title: Text(
                panelErrorMessage(parseError),
                style: TextStyle(color: context.colorScheme.error),
              ),
            ),
          ],
        ),
    ];
  }

  List<Widget> _wireGuardSections(AppLocalizations l, _Field? invalid) {
    return [
      generateSection(
        footer: l.panelExitWgEndpointHelp,
        items: [
          _textRow(
            field: _Field.wgEndpoint,
            invalid: invalid,
            title: l.panelExitWgEndpoint,
            controller: _wgEndpoint,
            block: _Block.wireguard,
            hint: '162.159.192.1:2408',
          ),
          _textRow(
            field: _Field.wgPeerPublicKey,
            invalid: invalid,
            title: l.panelExitWgPeerPublicKey,
            controller: _wgPeerPublicKey,
            block: _Block.wireguard,
            hint: l.required,
          ),
        ],
      ),
      generateSection(
        footer: _editingWireGuard
            ? l.panelExitWgPrivateKeyKeep
            : l.panelExitWgPrivateKeyHelp,
        items: [
          _textRow(
            field: _Field.wgPrivateKey,
            invalid: invalid,
            title: l.panelExitWgPrivateKey,
            controller: _wgPrivateKey,
            block: _Block.wireguard,
            hint: _editingWireGuard ? l.panelKeepCurrent : l.required,
            secret: true,
          ),
          _textRow(
            field: _Field.wgPreSharedKey,
            invalid: invalid,
            title: l.panelExitWgPreSharedKey,
            controller: _wgPreSharedKey,
            block: _Block.wireguard,
            hint: _hasPresharedKey ? l.panelExitWgPskKeep : l.optional,
            secret: true,
          ),
          if (_hasPresharedKey)
            _switchRow(
              title: l.panelExitWgRemovePsk,
              value: _wgRemovePsk,
              onChanged: (value) {
                setState(() {
                  _wgRemovePsk = value;
                });
                _edited(_Block.wireguard);
              },
            ),
        ],
      ),
      generateSection(
        footer: '${l.panelExitWgAddressesHelp}\n${l.panelExitWgReservedHelp}',
        items: [
          _textRow(
            field: _Field.wgAddresses,
            invalid: invalid,
            title: l.panelExitWgAddresses,
            controller: _wgAddresses,
            block: _Block.wireguard,
            hint: '172.16.0.2/32',
          ),
          _textRow(
            field: _Field.wgReserved,
            invalid: invalid,
            title: l.panelExitWgReserved,
            controller: _wgReserved,
            block: _Block.wireguard,
            hint: '12,34,56',
          ),
          _textRow(
            field: _Field.wgMtu,
            invalid: invalid,
            title: 'MTU',
            controller: _wgMtu,
            block: _Block.wireguard,
            hint: '1420',
            digits: true,
          ),
          _textRow(
            field: _Field.wgKeepAlive,
            invalid: invalid,
            title: l.panelExitWgKeepAlive,
            controller: _wgKeepAlive,
            block: _Block.wireguard,
            hint: '0',
            digits: true,
          ),
        ],
      ),
    ];
  }

  List<Widget> _freedomSections(AppLocalizations l, _Field? invalid) {
    return [
      generateSection(
        footer: l.panelExitFreedomInterfaceHelp,
        items: [
          _textRow(
            field: _Field.frInterface,
            invalid: invalid,
            title: l.panelExitFreedomInterface,
            controller: _frInterface,
            block: _Block.freedom,
            hint: 'warp0',
            maxLength: _interfaceMaxLength,
          ),
          _textRow(
            field: _Field.frSendThrough,
            invalid: invalid,
            title: l.panelExitFreedomSendThrough,
            controller: _frSendThrough,
            block: _Block.freedom,
            hint: l.optional,
            maxLength: TextInputLimits.cidr,
          ),
        ],
      ),
      generateSection(
        footer: l.panelExitFreedomDomainStrategyHelp,
        items: [
          _optionsRow(
            title: l.panelExitFreedomDomainStrategy,
            options: ['', ...panelFreedomDomainStrategies],
            value: _frDomainStrategy,
            label: (value) =>
                value.isEmpty ? l.panelExitFreedomStrategyDefault : value,
            onChanged: (value) {
              setState(() {
                _frDomainStrategy = value;
              });
              _edited(_Block.freedom);
            },
          ),
        ],
      ),
    ];
  }

  List<Widget> _rttSections(AppLocalizations l, _Field? invalid) {
    final overview = ref.watch(panelOverviewProvider(widget.serverId)).value;
    final engine = overview?.engine;
    final known = switch (widget.exit) {
      final exit? => exit.sockopt.sendRtt != null,
      null => engine?.rtt != null,
    };
    if (!known) {
      return const [];
    }
    final trouble = _soSendRtt ? panelExitRttTrouble(l, engine) : null;
    return [
      generateSection(
        footer: l.panelExitSendRttHelp,
        items: [
          _switchRow(
            title: l.panelExitSendRtt,
            invalid: invalid == _Field.soSendRtt,
            value: _soSendRtt,
            onChanged: (value) {
              setState(() {
                _soSendRtt = value;
              });
              _edited(_Block.sockopt);
            },
          ),
          if (trouble != null) panelSectionWarning(context, trouble),
        ],
      ),
    ];
  }

  Widget _tcpSection(AppLocalizations l, _Field? invalid) {
    return generateSection(
      title: l.panelExitTcpTitle,
      footer: [
        l.panelExitTcpHelp,
        l.panelExitTcpFastOpenHelp,
        l.panelExitTcpKeepAliveHelp,
        l.panelExitTcpCongestionHelp,
      ].join('\n'),
      items: [
        _switchRow(
          title: l.panelExitTcpFastOpen,
          value: _soFastOpen,
          onChanged: (value) {
            setState(() {
              _soFastOpen = value;
            });
            _edited(_Block.sockopt);
          },
        ),
        _textRow(
          field: _Field.soKeepAliveIdle,
          invalid: invalid,
          title: l.panelExitTcpKeepAliveIdle,
          controller: _soKeepAliveIdle,
          block: _Block.sockopt,
          hint: l.panelExitTcpSystem,
          digits: true,
        ),
        _textRow(
          field: _Field.soKeepAliveInterval,
          invalid: invalid,
          title: l.panelExitTcpKeepAliveInterval,
          controller: _soKeepAliveInterval,
          block: _Block.sockopt,
          hint: l.panelExitTcpSystem,
          digits: true,
        ),
        _optionsRow(
          title: l.panelExitTcpCongestion,
          options: ['', ...panelCongestions],
          value: _soCongestion,
          label: (value) => value.isEmpty ? l.panelExitTcpSystem : value,
          onChanged: (value) {
            setState(() {
              _soCongestion = value;
            });
            _edited(_Block.sockopt);
          },
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    final exit = widget.exit;
    final issue = _attempted ? _issue(appLocalizations) : null;
    final serverError = issue == null ? _serverError : null;
    final invalid =
        issue?.field ??
        (serverError == null ? null : _fieldOf(panelErrorField(serverError)));
    final previewName = _currentPreview?.name ?? '';
    return FormPage(
      title: exit == null
          ? appLocalizations.panelExitAdd
          : appLocalizations.panelExitEditTitle(exit.name),
      onSave: _submit,
      saving: _saving,
      error:
          issue?.message ??
          (serverError == null ? null : panelErrorMessage(serverError)),
      children: [
        if (exit != null) _summarySection(appLocalizations, exit),
        generateSection(
          footer: switch (_kind) {
            _ExitKind.link => null,
            _ExitKind.wireguard => appLocalizations.panelExitWgPasteHint,
            _ExitKind.freedom => appLocalizations.panelExitFreedomHelp,
          },
          items: [
            ListItem<_ExitKind>.options(
              title: Text(appLocalizations.panelExitKind),
              options: _ExitKind.values,
              value: _kind,
              textBuilder: (kind) => _kindLabel(appLocalizations, kind),
              onChanged: _setKind,
            ),
          ],
        ),
        ...switch (_kind) {
          _ExitKind.link => _linkSections(appLocalizations, invalid),
          _ExitKind.wireguard => _wireGuardSections(appLocalizations, invalid),
          _ExitKind.freedom => _freedomSections(appLocalizations, invalid),
        },
        if (_takesRtt) ..._rttSections(appLocalizations, invalid),
        if (_tcpTunable) _tcpSection(appLocalizations, invalid),
        generateSection(
          footer: appLocalizations.panelExitNameHelp,
          items: [
            _textRow(
              field: _Field.name,
              invalid: invalid,
              title: appLocalizations.name,
              controller: _name,
              hint: previewName.isEmpty
                  ? appLocalizations.optional
                  : previewName,
              maxLength: TextInputLimits.name,
            ),
            _optionsRow(
              title: appLocalizations.panelExitRegion,
              options: ['', ...panelRegions],
              value: _region,
              label: (region) => panelExitRegionLabel(appLocalizations, region),
              onChanged: (region) {
                setState(() {
                  _region = region;
                });
                _edited();
              },
            ),
          ],
        ),
        if (exit != null)
          generateSection(
            footer: appLocalizations.panelExitDuplicateHelp,
            items: [
              _actionRow(
                appLocalizations.panelExitDuplicate,
                action: _Action.copy,
                run: (onSending) {
                  onSending(true);
                  return copyPanelExit(ref, widget.serverId, exit);
                },
              ),
              _actionRow(
                appLocalizations.panelExitDelete,
                action: _Action.delete,
                run: (onSending) => deletePanelExit(
                  ref,
                  widget.serverId,
                  exit,
                  onSending: onSending,
                ),
                color: context.colorScheme.error,
              ),
            ],
          ),
      ],
    );
  }
}

const _maxLinkLength = 8192;

extension on String {
  String? get nullIfEmpty => isEmpty ? null : this;
}
