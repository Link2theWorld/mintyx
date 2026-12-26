import 'dart:convert';

import 'package:collection/collection.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:flutter/widgets.dart' show Color;
import 'package:path/path.dart' show posix;

/// What the panel reads and writes as text, `hostfiles.MaxText` in Mintyx.
const panelMaxTextBytes = 1 << 20;

const _maxNameBytes = 255;

/// The places a server keeps what people come looking for.
enum PanelFilePlace {
  home('/root', AppGlyphs.home),
  websites('/var/www', AppGlyphs.proxies),
  config('/etc', AppGlyphs.settings),
  logs('/var/log', AppGlyphs.profiles),
  disk('/', AppGlyphs.dns);

  const PanelFilePlace(this.path, this.glyph);

  final String path;
  final Glyph glyph;

  String label(AppLocalizations l) => switch (this) {
    home => l.panelFilesHome,
    websites => l.panelAppCategoryWeb,
    config => l.panelFilesConfig,
    logs => l.logs,
    disk => l.panelFilesDisk,
  };

  static PanelFilePlace? at(String path) =>
      values.firstWhereOrNull((place) => place.path == path);
}

enum PanelFileType {
  folder(null, Color(0xFF2F9DF4)),
  text(AppGlyphs.sort, Color(0xFF8995A8)),
  config(AppGlyphs.settings, Color(0xFF6F7C91)),
  code(AppGlyphs.code, Color(0xFF17A583)),
  image(AppGlyphs.iconTile, Color(0xFF2FA4E7)),
  video(AppGlyphs.play, Color(0xFF7C5CF0)),
  audio(AppGlyphs.music, Color(0xFFEF4F8B)),
  archive(AppGlyphs.archive, Color(0xFFE59A1C)),
  document(AppGlyphs.textShort, Color(0xFFE5564A)),
  sheet(AppGlyphs.dashboard, Color(0xFF27A35B)),
  key(AppGlyphs.key, Color(0xFFC79A12)),
  data(AppGlyphs.dns, Color(0xFF55708F)),
  program(AppGlyphs.terminal, Color(0xFF3E4756)),
  other(null, Color(0xFFA3ACBA));

  const PanelFileType(this.glyph, this.color);

  final Glyph? glyph;
  final Color color;

  /// Whether the editor is worth trying: the rest the panel would only refuse.
  bool get mayBeText => switch (this) {
    text || config || code || key || data || program || other => true,
    _ => false,
  };

  String label(AppLocalizations l) => switch (this) {
    folder => l.panelFilesKindFolder,
    text => l.httpBodyText,
    config => l.panelFilesKindConfig,
    code => l.panelFilesKindCode,
    image => l.httpBodyImage,
    video => l.panelFilesKindVideo,
    audio => l.panelFilesKindAudio,
    archive => l.panelFilesKindArchive,
    document => l.panelFilesKindDocument,
    sheet => l.panelFilesKindSheet,
    key => l.panelFilesKindKey,
    data => l.panelFilesKindData,
    program => l.panelFilesKindProgram,
    other => l.panelFiles,
  };

  static PanelFileType of(PanelFileEntry entry) {
    final kind = entry.kind == 'link' ? entry.targetKind : entry.kind;
    if (kind == 'dir') {
      return folder;
    }
    final name = entry.kind == 'link' && entry.target.isNotEmpty
        ? entry.target
        : entry.name;
    final dot = name.lastIndexOf('.');
    final known = dot < 1
        ? null
        : _typesByExtension[name.substring(dot + 1).toLowerCase()];
    if (known != null) {
      return known;
    }
    return entry.kind != 'link' && dot < 1 && entry.canRun ? program : other;
  }
}

const _extensions = {
  PanelFileType.text: 'txt md log out text readme rst nfo srt',
  PanelFileType.config:
      'conf cfg cnf ini yaml yml toml json env service timer socket xml plist '
      'properties list rules repo htaccess',
  PanelFileType.code:
      'sh bash zsh py js mjs ts tsx jsx html htm css scss vue php go rs c h '
      'cc cpp java kt swift rb pl lua sql dart',
  PanelFileType.image:
      'png jpg jpeg gif webp bmp svg heic ico tif tiff avif psd',
  PanelFileType.video: 'mp4 mkv mov avi webm flv wmv m4v mpg mpeg ts2',
  PanelFileType.audio: 'mp3 flac wav m4a aac ogg opus wma ape',
  PanelFileType.archive: 'zip tar gz tgz bz2 xz zst 7z rar lz4 tbz txz',
  PanelFileType.document: 'pdf doc docx ppt pptx epub odt odp pages mobi rtf',
  PanelFileType.sheet: 'xls xlsx csv tsv ods numbers',
  PanelFileType.key: 'pem key crt cer csr pub p12 pfx asc gpg',
  PanelFileType.data: 'db sqlite sqlite3 iso img dat bak rdb mdb qcow2 vmdk',
  PanelFileType.program: 'bin deb rpm run exe apk appimage so jar wasm msi dmg',
};

final _typesByExtension = {
  for (final MapEntry(key: type, value: names) in _extensions.entries)
    for (final name in names.split(' ')) name: type,
};

extension PanelFileEntryLook on PanelFileEntry {
  bool get isLink => kind == 'link';

  bool get isHidden => name.startsWith('.');

  int get _bits => int.tryParse(mode, radix: 8) ?? 0;

  bool get canRun => _bits & 0x49 != 0;

  PanelFileAccess get readers => PanelFileAccess._of(_bits, 4);

  PanelFileAccess get writers => PanelFileAccess._of(_bits, 2);

  String get shownName => panelShownFileName(name);
}

enum PanelFileAccess {
  nobody,
  owner,
  group,
  everyone;

  static PanelFileAccess _of(int bits, int right) =>
      switch ((bits >> 6 & right, bits >> 3 & right, bits & right)) {
        (_, _, > 0) => everyone,
        (_, > 0, _) => group,
        (> 0, _, _) => owner,
        _ => nobody,
      };

  String label(AppLocalizations l) => switch (this) {
    nobody => l.panelFilesNobody,
    owner => l.panelFilesOwnerOnly,
    group => l.panelFilesOwnerGroup,
    everyone => l.panelFilesEveryone,
  };
}

/// The panel writes a byte that is not UTF-8 as one of U+EF80 to U+EFFF; the
/// rest here would draw nothing, or turn the text around them.
final _unshownCharacters = RegExp(
  '[\uEF80-\uEFFF\u0000-\u001F\u007F-\u009F'
  '\u061C\u200E\u200F\u202A-\u202E\u2066-\u2069]',
);

String panelShownFileName(String name) =>
    name.replaceAll(_unshownCharacters, '\uFFFD');

/// Windows takes these for devices, whatever comes after the dot.
final _deviceNames = RegExp(
  r'^(con|prn|aux|nul|conin\$|conout\$|(com|lpt)[0-9\u00B9\u00B2\u00B3]) *(\.|$)',
  caseSensitive: false,
);

/// Everything a file name may not hold on this device's own disk.
String panelLocalFileName(String name) {
  final safe = name
      .replaceAll(_unshownCharacters, '_')
      .replaceAll(RegExp(r'[<>:"/\\|?*]'), '_')
      .replaceAll(RegExp(r'[. ]+$'), '');
  return safe.isEmpty || _deviceNames.hasMatch(safe) ? '_$safe' : safe;
}

/// "旅行.mp4" the second time round: "旅行 2.mp4", and so on until [taken]
/// has none of it.
String panelFreeFileName(String name, bool Function(String name) taken) {
  if (!taken(name)) {
    return name;
  }
  final dot = name.lastIndexOf('.');
  final stem = dot < 1 ? name : name.substring(0, dot);
  final extension = dot < 1 ? '' : name.substring(dot);
  for (var i = 2; ; i++) {
    final candidate = '$stem $i$extension';
    if (!taken(candidate)) {
      return candidate;
    }
  }
}

String? panelFileNameIssue(
  AppLocalizations l,
  String name, {
  required bool Function(String name) taken,
}) {
  if (name.isEmpty || name == '.' || name == '..') {
    return l.panelFilesNameInvalid;
  }
  if (name.contains('/') || name.contains('\u0000')) {
    return l.panelFilesNameSlash;
  }
  if (utf8.encode(name).length > _maxNameBytes) {
    return l.panelFilesNameLong;
  }
  return taken(name) ? l.panelFileExists : null;
}

/// The same lists the panel goes by, `hostfiles.kernelDirs` and `systemDirs`.
const _kernelFolders = ['/proc', '/sys', '/dev', '/run'];
const _systemFolders = {
  '/', '/bin', '/boot', '/etc', '/home', '/lost+found', '/media', '/mnt', //
  '/opt', '/root', '/sbin', '/snap', '/srv', '/tmp', '/usr', '/var',
  '/var/cache', '/var/lib', '/var/log', '/var/spool',
};

/// Made by the running system itself: nothing in there can be changed.
bool isPanelKernelPath(String path) => _kernelFolders.any(
  (folder) => path == folder || posix.isWithin(folder, path),
);

/// Whether the server needs [path] where it is, under the name it has.
bool isPanelSystemPath(String path) =>
    isPanelKernelPath(path) ||
    _systemFolders.contains(path) ||
    posix.dirname(path) == '/usr' ||
    posix.dirname(path) == '/' && path.startsWith('/lib');

enum PanelFileOrder {
  name,
  time,
  size;

  /// The newest and the largest come first, as those are what one looks for.
  bool get descendsFirst => this != name;

  String label(AppLocalizations l) => switch (this) {
    name => l.name,
    time => l.panelFilesChanged,
    size => l.panelFilesSize,
  };
}

typedef PanelFileSort = ({PanelFileOrder order, bool descending});

/// Folders first in either direction, as Finder and Explorer keep them.
List<PanelFileEntry> arrangePanelFiles(
  List<PanelFileEntry> entries, {
  required PanelFileSort sort,
  bool hidden = false,
  String query = '',
}) {
  final wanted = query.trim().toLowerCase();
  final rows = [
    for (final entry in entries)
      if ((hidden || !entry.isHidden) &&
          (wanted.isEmpty || entry.shownName.toLowerCase().contains(wanted)))
        (entry: entry, name: entry.name.toLowerCase(), folder: entry.isFolder),
  ];
  final direction = sort.descending ? -1 : 1;
  final epoch = DateTime.fromMillisecondsSinceEpoch(0);
  rows.sort((a, b) {
    if (a.folder != b.folder) {
      return a.folder ? -1 : 1;
    }
    final compared = switch (sort.order) {
      PanelFileOrder.name => 0,
      PanelFileOrder.time => (a.entry.modifiedAt ?? epoch).compareTo(
        b.entry.modifiedAt ?? epoch,
      ),
      PanelFileOrder.size =>
        a.folder ? 0 : a.entry.size.compareTo(b.entry.size),
    };
    if (compared != 0) {
      return compared * direction;
    }
    final byName = compareNatural(a.name, b.name);
    return sort.order == PanelFileOrder.name ? byName * direction : byName;
  });
  return [for (final row in rows) row.entry];
}

Language panelFileLanguage(String name) =>
    switch (posix.extension(name).toLowerCase()) {
      '.yaml' || '.yml' => Language.yaml,
      '.json' => Language.json,
      '.xml' || '.html' || '.htm' || '.svg' || '.plist' => Language.xml,
      '.conf' ||
      '.cfg' ||
      '.cnf' ||
      '.ini' ||
      '.toml' ||
      '.env' ||
      '.service' ||
      '.timer' => Language.ini,
      _ => Language.text,
    };
