import 'dart:io';

import 'package:collection/collection.dart';
import 'package:fl_clash/common/app_ports.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:path/path.dart' as p;

/// Where a drop would land: in the folder called [into], or without one in the
/// folder that shows.
typedef PanelDropSpot = ({String? into});

/// Marks a folder among the entries for [PanelFileDropArea] to find.
class PanelDropFolder extends StatelessWidget {
  const PanelDropFolder({super.key, required this.name, required this.child});

  final String name;
  final Widget child;

  @override
  Widget build(BuildContext context) => MetaData(metaData: this, child: child);
}

/// Takes files dragged here from the system. A drop is for whatever a press at
/// the same place would reach, so nothing under a dialog, another window or
/// the editor gets one.
class PanelFileDropArea extends StatefulWidget {
  const PanelFileDropArea({
    super.key,
    required this.takes,
    required this.onDrop,
    required this.builder,
  });

  final bool Function(String? into) takes;
  final void Function(String? into, List<String> paths) onDrop;
  final Widget Function(BuildContext context, PanelDropSpot? spot) builder;

  @override
  State<PanelFileDropArea> createState() => _PanelFileDropAreaState();
}

class _PanelFileDropAreaState extends State<PanelFileDropArea>
    implements FileDropTarget {
  PanelDropSpot? _spot;

  @override
  void initState() {
    super.initState();
    fileDropPort?.add(this);
  }

  @override
  void dispose() {
    fileDropPort?.remove(this);
    super.dispose();
  }

  PanelDropSpot? _spotAt(Offset position) {
    final result = HitTestResult();
    WidgetsBinding.instance.hitTestInView(
      result,
      position,
      View.of(context).viewId,
    );
    String? into;
    for (final entry in result.path) {
      final target = entry.target;
      if (target is! RenderMetaData) {
        continue;
      }
      if (target.metaData case PanelDropFolder(:final name)) {
        into = name;
      } else if (identical(target.metaData, this)) {
        return widget.takes(into) ? (into: into) : null;
      }
    }
    return null;
  }

  void _show(PanelDropSpot? spot) {
    if (spot != _spot) {
      setState(() => _spot = spot);
    }
  }

  @override
  bool dragOver(Offset position) {
    final spot = _spotAt(position);
    _show(spot);
    return spot != null;
  }

  @override
  void dragLeft() => _show(null);

  @override
  bool drop(Offset position, List<String> paths) {
    final spot = _spotAt(position);
    if (spot == null || paths.isEmpty) {
      return false;
    }
    widget.onDrop(spot.into, paths);
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final spot = _spot;
    final primary = context.colorScheme.primary;
    final here = spot != null && spot.into == null;
    return MetaData(
      metaData: this,
      behavior: HitTestBehavior.translucent,
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: ShapeDecoration(
          color: here ? primary.withValues(alpha: 0.12) : null,
          shape: AppShape.md.copyWith(
            side: here ? BorderSide(color: primary, width: 2) : BorderSide.none,
          ),
        ),
        child: widget.builder(context, spot),
      ),
    );
  }
}

/// Why something dropped here is not sent.
enum PanelDropIssue {
  folder,
  shortcut,
  missing,
  other;

  static String note(AppLocalizations l, List<PanelDropIssue> issues) =>
      switch (issues.toSet().singleOrNull) {
        folder => l.panelFilesDropFolder,
        shortcut => l.panelFilesDropShortcut,
        missing => l.panelFilesDropMissing,
        _ => l.panelFilesDropSkipped(issues.length),
      };
}

/// What a macOS alias, a small file, starts with.
final _aliasMark = 'book\x00\x00\x00\x00mark'.codeUnits;
const _aliasMaxSize = 1 << 20;

/// Dart calls a file that OneDrive holds a link too, but one with no target.
Future<bool> _isLink(String path) async {
  try {
    await Link(path).target();
    return true;
  } on FileSystemException {
    return false;
  }
}

Future<bool> _isAlias(File file) async {
  try {
    if (Platform.isWindows || await file.length() > _aliasMaxSize) {
      return false;
    }
    final start = await file.openRead(0, _aliasMark.length).toList();
    return listEquals(start.flattenedToList, _aliasMark);
  } on FileSystemException {
    return false; // Sending it says what is wrong with it.
  }
}

Future<PanelDropIssue?> _issueOf(String path) async {
  if (await _isLink(path)) {
    return PanelDropIssue.shortcut;
  }
  return switch (await FileSystemEntity.type(path)) {
    FileSystemEntityType.directory => PanelDropIssue.folder,
    FileSystemEntityType.notFound => PanelDropIssue.missing,
    FileSystemEntityType.file =>
      p.extension(path).toLowerCase() == '.lnk' || await _isAlias(File(path))
          ? PanelDropIssue.shortcut
          : null,
    _ => PanelDropIssue.other,
  };
}

Future<({List<File> files, List<PanelDropIssue> issues})> sortPanelDrop(
  List<String> paths,
) async {
  final found = await Future.wait(paths.map(_issueOf));
  return (
    files: [
      for (final (i, issue) in found.indexed)
        if (issue == null) File(paths[i]),
    ],
    issues: found.nonNulls.toList(),
  );
}
