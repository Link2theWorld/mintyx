// GENERATED CODE - DO NOT MODIFY BY HAND

part of '../usage.dart';

// ignore_for_file: type=lint
class $UsageRecordsTable extends UsageRecords
    with TableInfo<$UsageRecordsTable, UsageRecord> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $UsageRecordsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _dayMeta = const VerificationMeta('day');
  @override
  late final GeneratedColumn<int> day = GeneratedColumn<int>(
    'day',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _hourMeta = const VerificationMeta('hour');
  @override
  late final GeneratedColumn<int> hour = GeneratedColumn<int>(
    'hour',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _appMeta = const VerificationMeta('app');
  @override
  late final GeneratedColumn<String> app = GeneratedColumn<String>(
    'app',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _siteMeta = const VerificationMeta('site');
  @override
  late final GeneratedColumn<String> site = GeneratedColumn<String>(
    'site',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nodeMeta = const VerificationMeta('node');
  @override
  late final GeneratedColumn<String> node = GeneratedColumn<String>(
    'node',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _upMeta = const VerificationMeta('up');
  @override
  late final GeneratedColumn<int> up = GeneratedColumn<int>(
    'up',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _downMeta = const VerificationMeta('down');
  @override
  late final GeneratedColumn<int> down = GeneratedColumn<int>(
    'down',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [day, hour, app, site, node, up, down];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'usage_records';
  @override
  VerificationContext validateIntegrity(
    Insertable<UsageRecord> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('day')) {
      context.handle(
        _dayMeta,
        day.isAcceptableOrUnknown(data['day']!, _dayMeta),
      );
    } else if (isInserting) {
      context.missing(_dayMeta);
    }
    if (data.containsKey('hour')) {
      context.handle(
        _hourMeta,
        hour.isAcceptableOrUnknown(data['hour']!, _hourMeta),
      );
    } else if (isInserting) {
      context.missing(_hourMeta);
    }
    if (data.containsKey('app')) {
      context.handle(
        _appMeta,
        app.isAcceptableOrUnknown(data['app']!, _appMeta),
      );
    } else if (isInserting) {
      context.missing(_appMeta);
    }
    if (data.containsKey('site')) {
      context.handle(
        _siteMeta,
        site.isAcceptableOrUnknown(data['site']!, _siteMeta),
      );
    } else if (isInserting) {
      context.missing(_siteMeta);
    }
    if (data.containsKey('node')) {
      context.handle(
        _nodeMeta,
        node.isAcceptableOrUnknown(data['node']!, _nodeMeta),
      );
    } else if (isInserting) {
      context.missing(_nodeMeta);
    }
    if (data.containsKey('up')) {
      context.handle(_upMeta, up.isAcceptableOrUnknown(data['up']!, _upMeta));
    } else if (isInserting) {
      context.missing(_upMeta);
    }
    if (data.containsKey('down')) {
      context.handle(
        _downMeta,
        down.isAcceptableOrUnknown(data['down']!, _downMeta),
      );
    } else if (isInserting) {
      context.missing(_downMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {day, hour, app, site, node};
  @override
  UsageRecord map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return UsageRecord(
      day: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}day'],
      )!,
      hour: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}hour'],
      )!,
      app: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}app'],
      )!,
      site: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}site'],
      )!,
      node: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}node'],
      )!,
      up: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}up'],
      )!,
      down: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}down'],
      )!,
    );
  }

  @override
  $UsageRecordsTable createAlias(String alias) {
    return $UsageRecordsTable(attachedDatabase, alias);
  }

  @override
  bool get withoutRowId => true;
}

class UsageRecord extends DataClass implements Insertable<UsageRecord> {
  final int day;
  final int hour;
  final String app;
  final String site;
  final String node;
  final int up;
  final int down;
  const UsageRecord({
    required this.day,
    required this.hour,
    required this.app,
    required this.site,
    required this.node,
    required this.up,
    required this.down,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['day'] = Variable<int>(day);
    map['hour'] = Variable<int>(hour);
    map['app'] = Variable<String>(app);
    map['site'] = Variable<String>(site);
    map['node'] = Variable<String>(node);
    map['up'] = Variable<int>(up);
    map['down'] = Variable<int>(down);
    return map;
  }

  UsageRecordsCompanion toCompanion(bool nullToAbsent) {
    return UsageRecordsCompanion(
      day: Value(day),
      hour: Value(hour),
      app: Value(app),
      site: Value(site),
      node: Value(node),
      up: Value(up),
      down: Value(down),
    );
  }

  factory UsageRecord.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return UsageRecord(
      day: serializer.fromJson<int>(json['day']),
      hour: serializer.fromJson<int>(json['hour']),
      app: serializer.fromJson<String>(json['app']),
      site: serializer.fromJson<String>(json['site']),
      node: serializer.fromJson<String>(json['node']),
      up: serializer.fromJson<int>(json['up']),
      down: serializer.fromJson<int>(json['down']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'day': serializer.toJson<int>(day),
      'hour': serializer.toJson<int>(hour),
      'app': serializer.toJson<String>(app),
      'site': serializer.toJson<String>(site),
      'node': serializer.toJson<String>(node),
      'up': serializer.toJson<int>(up),
      'down': serializer.toJson<int>(down),
    };
  }

  UsageRecord copyWith({
    int? day,
    int? hour,
    String? app,
    String? site,
    String? node,
    int? up,
    int? down,
  }) => UsageRecord(
    day: day ?? this.day,
    hour: hour ?? this.hour,
    app: app ?? this.app,
    site: site ?? this.site,
    node: node ?? this.node,
    up: up ?? this.up,
    down: down ?? this.down,
  );
  UsageRecord copyWithCompanion(UsageRecordsCompanion data) {
    return UsageRecord(
      day: data.day.present ? data.day.value : this.day,
      hour: data.hour.present ? data.hour.value : this.hour,
      app: data.app.present ? data.app.value : this.app,
      site: data.site.present ? data.site.value : this.site,
      node: data.node.present ? data.node.value : this.node,
      up: data.up.present ? data.up.value : this.up,
      down: data.down.present ? data.down.value : this.down,
    );
  }

  @override
  String toString() {
    return (StringBuffer('UsageRecord(')
          ..write('day: $day, ')
          ..write('hour: $hour, ')
          ..write('app: $app, ')
          ..write('site: $site, ')
          ..write('node: $node, ')
          ..write('up: $up, ')
          ..write('down: $down')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(day, hour, app, site, node, up, down);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is UsageRecord &&
          other.day == this.day &&
          other.hour == this.hour &&
          other.app == this.app &&
          other.site == this.site &&
          other.node == this.node &&
          other.up == this.up &&
          other.down == this.down);
}

class UsageRecordsCompanion extends UpdateCompanion<UsageRecord> {
  final Value<int> day;
  final Value<int> hour;
  final Value<String> app;
  final Value<String> site;
  final Value<String> node;
  final Value<int> up;
  final Value<int> down;
  const UsageRecordsCompanion({
    this.day = const Value.absent(),
    this.hour = const Value.absent(),
    this.app = const Value.absent(),
    this.site = const Value.absent(),
    this.node = const Value.absent(),
    this.up = const Value.absent(),
    this.down = const Value.absent(),
  });
  UsageRecordsCompanion.insert({
    required int day,
    required int hour,
    required String app,
    required String site,
    required String node,
    required int up,
    required int down,
  }) : day = Value(day),
       hour = Value(hour),
       app = Value(app),
       site = Value(site),
       node = Value(node),
       up = Value(up),
       down = Value(down);
  static Insertable<UsageRecord> custom({
    Expression<int>? day,
    Expression<int>? hour,
    Expression<String>? app,
    Expression<String>? site,
    Expression<String>? node,
    Expression<int>? up,
    Expression<int>? down,
  }) {
    return RawValuesInsertable({
      if (day != null) 'day': day,
      if (hour != null) 'hour': hour,
      if (app != null) 'app': app,
      if (site != null) 'site': site,
      if (node != null) 'node': node,
      if (up != null) 'up': up,
      if (down != null) 'down': down,
    });
  }

  UsageRecordsCompanion copyWith({
    Value<int>? day,
    Value<int>? hour,
    Value<String>? app,
    Value<String>? site,
    Value<String>? node,
    Value<int>? up,
    Value<int>? down,
  }) {
    return UsageRecordsCompanion(
      day: day ?? this.day,
      hour: hour ?? this.hour,
      app: app ?? this.app,
      site: site ?? this.site,
      node: node ?? this.node,
      up: up ?? this.up,
      down: down ?? this.down,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (day.present) {
      map['day'] = Variable<int>(day.value);
    }
    if (hour.present) {
      map['hour'] = Variable<int>(hour.value);
    }
    if (app.present) {
      map['app'] = Variable<String>(app.value);
    }
    if (site.present) {
      map['site'] = Variable<String>(site.value);
    }
    if (node.present) {
      map['node'] = Variable<String>(node.value);
    }
    if (up.present) {
      map['up'] = Variable<int>(up.value);
    }
    if (down.present) {
      map['down'] = Variable<int>(down.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('UsageRecordsCompanion(')
          ..write('day: $day, ')
          ..write('hour: $hour, ')
          ..write('app: $app, ')
          ..write('site: $site, ')
          ..write('node: $node, ')
          ..write('up: $up, ')
          ..write('down: $down')
          ..write(')'))
        .toString();
  }
}

class $UsageProcessesTable extends UsageProcesses
    with TableInfo<$UsageProcessesTable, UsageProcessesData> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $UsageProcessesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _pathMeta = const VerificationMeta('path');
  @override
  late final GeneratedColumn<String> path = GeneratedColumn<String>(
    'path',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [name, path];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'usage_processes';
  @override
  VerificationContext validateIntegrity(
    Insertable<UsageProcessesData> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('path')) {
      context.handle(
        _pathMeta,
        path.isAcceptableOrUnknown(data['path']!, _pathMeta),
      );
    } else if (isInserting) {
      context.missing(_pathMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {name};
  @override
  UsageProcessesData map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return UsageProcessesData(
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      path: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}path'],
      )!,
    );
  }

  @override
  $UsageProcessesTable createAlias(String alias) {
    return $UsageProcessesTable(attachedDatabase, alias);
  }
}

class UsageProcessesData extends DataClass
    implements Insertable<UsageProcessesData> {
  final String name;
  final String path;
  const UsageProcessesData({required this.name, required this.path});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['name'] = Variable<String>(name);
    map['path'] = Variable<String>(path);
    return map;
  }

  UsageProcessesCompanion toCompanion(bool nullToAbsent) {
    return UsageProcessesCompanion(name: Value(name), path: Value(path));
  }

  factory UsageProcessesData.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return UsageProcessesData(
      name: serializer.fromJson<String>(json['name']),
      path: serializer.fromJson<String>(json['path']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'name': serializer.toJson<String>(name),
      'path': serializer.toJson<String>(path),
    };
  }

  UsageProcessesData copyWith({String? name, String? path}) =>
      UsageProcessesData(name: name ?? this.name, path: path ?? this.path);
  UsageProcessesData copyWithCompanion(UsageProcessesCompanion data) {
    return UsageProcessesData(
      name: data.name.present ? data.name.value : this.name,
      path: data.path.present ? data.path.value : this.path,
    );
  }

  @override
  String toString() {
    return (StringBuffer('UsageProcessesData(')
          ..write('name: $name, ')
          ..write('path: $path')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(name, path);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is UsageProcessesData &&
          other.name == this.name &&
          other.path == this.path);
}

class UsageProcessesCompanion extends UpdateCompanion<UsageProcessesData> {
  final Value<String> name;
  final Value<String> path;
  final Value<int> rowid;
  const UsageProcessesCompanion({
    this.name = const Value.absent(),
    this.path = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  UsageProcessesCompanion.insert({
    required String name,
    required String path,
    this.rowid = const Value.absent(),
  }) : name = Value(name),
       path = Value(path);
  static Insertable<UsageProcessesData> custom({
    Expression<String>? name,
    Expression<String>? path,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (name != null) 'name': name,
      if (path != null) 'path': path,
      if (rowid != null) 'rowid': rowid,
    });
  }

  UsageProcessesCompanion copyWith({
    Value<String>? name,
    Value<String>? path,
    Value<int>? rowid,
  }) {
    return UsageProcessesCompanion(
      name: name ?? this.name,
      path: path ?? this.path,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (path.present) {
      map['path'] = Variable<String>(path.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('UsageProcessesCompanion(')
          ..write('name: $name, ')
          ..write('path: $path, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $UsageNodesTable extends UsageNodes
    with TableInfo<$UsageNodesTable, UsageNode> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $UsageNodesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [name];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'usage_nodes';
  @override
  VerificationContext validateIntegrity(
    Insertable<UsageNode> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {name};
  @override
  UsageNode map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return UsageNode(
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
    );
  }

  @override
  $UsageNodesTable createAlias(String alias) {
    return $UsageNodesTable(attachedDatabase, alias);
  }
}

class UsageNode extends DataClass implements Insertable<UsageNode> {
  final String name;
  const UsageNode({required this.name});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['name'] = Variable<String>(name);
    return map;
  }

  UsageNodesCompanion toCompanion(bool nullToAbsent) {
    return UsageNodesCompanion(name: Value(name));
  }

  factory UsageNode.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return UsageNode(name: serializer.fromJson<String>(json['name']));
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{'name': serializer.toJson<String>(name)};
  }

  UsageNode copyWith({String? name}) => UsageNode(name: name ?? this.name);
  UsageNode copyWithCompanion(UsageNodesCompanion data) {
    return UsageNode(name: data.name.present ? data.name.value : this.name);
  }

  @override
  String toString() {
    return (StringBuffer('UsageNode(')
          ..write('name: $name')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => name.hashCode;
  @override
  bool operator ==(Object other) =>
      identical(this, other) || (other is UsageNode && other.name == this.name);
}

class UsageNodesCompanion extends UpdateCompanion<UsageNode> {
  final Value<String> name;
  final Value<int> rowid;
  const UsageNodesCompanion({
    this.name = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  UsageNodesCompanion.insert({
    required String name,
    this.rowid = const Value.absent(),
  }) : name = Value(name);
  static Insertable<UsageNode> custom({
    Expression<String>? name,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (name != null) 'name': name,
      if (rowid != null) 'rowid': rowid,
    });
  }

  UsageNodesCompanion copyWith({Value<String>? name, Value<int>? rowid}) {
    return UsageNodesCompanion(
      name: name ?? this.name,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('UsageNodesCompanion(')
          ..write('name: $name, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$UsageDatabase extends GeneratedDatabase {
  _$UsageDatabase(QueryExecutor e) : super(e);
  $UsageDatabaseManager get managers => $UsageDatabaseManager(this);
  late final $UsageRecordsTable usageRecords = $UsageRecordsTable(this);
  late final $UsageProcessesTable usageProcesses = $UsageProcessesTable(this);
  late final $UsageNodesTable usageNodes = $UsageNodesTable(this);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    usageRecords,
    usageProcesses,
    usageNodes,
  ];
}

typedef $$UsageRecordsTableCreateCompanionBuilder =
    UsageRecordsCompanion Function({
      required int day,
      required int hour,
      required String app,
      required String site,
      required String node,
      required int up,
      required int down,
    });
typedef $$UsageRecordsTableUpdateCompanionBuilder =
    UsageRecordsCompanion Function({
      Value<int> day,
      Value<int> hour,
      Value<String> app,
      Value<String> site,
      Value<String> node,
      Value<int> up,
      Value<int> down,
    });

class $$UsageRecordsTableFilterComposer
    extends Composer<_$UsageDatabase, $UsageRecordsTable> {
  $$UsageRecordsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get day => $composableBuilder(
    column: $table.day,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get hour => $composableBuilder(
    column: $table.hour,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get app => $composableBuilder(
    column: $table.app,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get site => $composableBuilder(
    column: $table.site,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get node => $composableBuilder(
    column: $table.node,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get up => $composableBuilder(
    column: $table.up,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get down => $composableBuilder(
    column: $table.down,
    builder: (column) => ColumnFilters(column),
  );
}

class $$UsageRecordsTableOrderingComposer
    extends Composer<_$UsageDatabase, $UsageRecordsTable> {
  $$UsageRecordsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get day => $composableBuilder(
    column: $table.day,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get hour => $composableBuilder(
    column: $table.hour,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get app => $composableBuilder(
    column: $table.app,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get site => $composableBuilder(
    column: $table.site,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get node => $composableBuilder(
    column: $table.node,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get up => $composableBuilder(
    column: $table.up,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get down => $composableBuilder(
    column: $table.down,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$UsageRecordsTableAnnotationComposer
    extends Composer<_$UsageDatabase, $UsageRecordsTable> {
  $$UsageRecordsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get day =>
      $composableBuilder(column: $table.day, builder: (column) => column);

  GeneratedColumn<int> get hour =>
      $composableBuilder(column: $table.hour, builder: (column) => column);

  GeneratedColumn<String> get app =>
      $composableBuilder(column: $table.app, builder: (column) => column);

  GeneratedColumn<String> get site =>
      $composableBuilder(column: $table.site, builder: (column) => column);

  GeneratedColumn<String> get node =>
      $composableBuilder(column: $table.node, builder: (column) => column);

  GeneratedColumn<int> get up =>
      $composableBuilder(column: $table.up, builder: (column) => column);

  GeneratedColumn<int> get down =>
      $composableBuilder(column: $table.down, builder: (column) => column);
}

class $$UsageRecordsTableTableManager
    extends
        RootTableManager<
          _$UsageDatabase,
          $UsageRecordsTable,
          UsageRecord,
          $$UsageRecordsTableFilterComposer,
          $$UsageRecordsTableOrderingComposer,
          $$UsageRecordsTableAnnotationComposer,
          $$UsageRecordsTableCreateCompanionBuilder,
          $$UsageRecordsTableUpdateCompanionBuilder,
          (
            UsageRecord,
            BaseReferences<_$UsageDatabase, $UsageRecordsTable, UsageRecord>,
          ),
          UsageRecord,
          PrefetchHooks Function()
        > {
  $$UsageRecordsTableTableManager(_$UsageDatabase db, $UsageRecordsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$UsageRecordsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$UsageRecordsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$UsageRecordsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> day = const Value.absent(),
                Value<int> hour = const Value.absent(),
                Value<String> app = const Value.absent(),
                Value<String> site = const Value.absent(),
                Value<String> node = const Value.absent(),
                Value<int> up = const Value.absent(),
                Value<int> down = const Value.absent(),
              }) => UsageRecordsCompanion(
                day: day,
                hour: hour,
                app: app,
                site: site,
                node: node,
                up: up,
                down: down,
              ),
          createCompanionCallback:
              ({
                required int day,
                required int hour,
                required String app,
                required String site,
                required String node,
                required int up,
                required int down,
              }) => UsageRecordsCompanion.insert(
                day: day,
                hour: hour,
                app: app,
                site: site,
                node: node,
                up: up,
                down: down,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$UsageRecordsTable, UsageRecord>(table),
                  BaseReferences<
                    _$UsageDatabase,
                    $UsageRecordsTable,
                    UsageRecord
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$UsageRecordsTableProcessedTableManager =
    ProcessedTableManager<
      _$UsageDatabase,
      $UsageRecordsTable,
      UsageRecord,
      $$UsageRecordsTableFilterComposer,
      $$UsageRecordsTableOrderingComposer,
      $$UsageRecordsTableAnnotationComposer,
      $$UsageRecordsTableCreateCompanionBuilder,
      $$UsageRecordsTableUpdateCompanionBuilder,
      (
        UsageRecord,
        BaseReferences<_$UsageDatabase, $UsageRecordsTable, UsageRecord>,
      ),
      UsageRecord,
      PrefetchHooks Function()
    >;
typedef $$UsageProcessesTableCreateCompanionBuilder =
    UsageProcessesCompanion Function({
      required String name,
      required String path,
      Value<int> rowid,
    });
typedef $$UsageProcessesTableUpdateCompanionBuilder =
    UsageProcessesCompanion Function({
      Value<String> name,
      Value<String> path,
      Value<int> rowid,
    });

class $$UsageProcessesTableFilterComposer
    extends Composer<_$UsageDatabase, $UsageProcessesTable> {
  $$UsageProcessesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get path => $composableBuilder(
    column: $table.path,
    builder: (column) => ColumnFilters(column),
  );
}

class $$UsageProcessesTableOrderingComposer
    extends Composer<_$UsageDatabase, $UsageProcessesTable> {
  $$UsageProcessesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get path => $composableBuilder(
    column: $table.path,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$UsageProcessesTableAnnotationComposer
    extends Composer<_$UsageDatabase, $UsageProcessesTable> {
  $$UsageProcessesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get path =>
      $composableBuilder(column: $table.path, builder: (column) => column);
}

class $$UsageProcessesTableTableManager
    extends
        RootTableManager<
          _$UsageDatabase,
          $UsageProcessesTable,
          UsageProcessesData,
          $$UsageProcessesTableFilterComposer,
          $$UsageProcessesTableOrderingComposer,
          $$UsageProcessesTableAnnotationComposer,
          $$UsageProcessesTableCreateCompanionBuilder,
          $$UsageProcessesTableUpdateCompanionBuilder,
          (
            UsageProcessesData,
            BaseReferences<
              _$UsageDatabase,
              $UsageProcessesTable,
              UsageProcessesData
            >,
          ),
          UsageProcessesData,
          PrefetchHooks Function()
        > {
  $$UsageProcessesTableTableManager(
    _$UsageDatabase db,
    $UsageProcessesTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$UsageProcessesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$UsageProcessesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$UsageProcessesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> name = const Value.absent(),
                Value<String> path = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) =>
                  UsageProcessesCompanion(name: name, path: path, rowid: rowid),
          createCompanionCallback:
              ({
                required String name,
                required String path,
                Value<int> rowid = const Value.absent(),
              }) => UsageProcessesCompanion.insert(
                name: name,
                path: path,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$UsageProcessesTable, UsageProcessesData>(table),
                  BaseReferences<
                    _$UsageDatabase,
                    $UsageProcessesTable,
                    UsageProcessesData
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$UsageProcessesTableProcessedTableManager =
    ProcessedTableManager<
      _$UsageDatabase,
      $UsageProcessesTable,
      UsageProcessesData,
      $$UsageProcessesTableFilterComposer,
      $$UsageProcessesTableOrderingComposer,
      $$UsageProcessesTableAnnotationComposer,
      $$UsageProcessesTableCreateCompanionBuilder,
      $$UsageProcessesTableUpdateCompanionBuilder,
      (
        UsageProcessesData,
        BaseReferences<
          _$UsageDatabase,
          $UsageProcessesTable,
          UsageProcessesData
        >,
      ),
      UsageProcessesData,
      PrefetchHooks Function()
    >;
typedef $$UsageNodesTableCreateCompanionBuilder =
    UsageNodesCompanion Function({required String name, Value<int> rowid});
typedef $$UsageNodesTableUpdateCompanionBuilder =
    UsageNodesCompanion Function({Value<String> name, Value<int> rowid});

class $$UsageNodesTableFilterComposer
    extends Composer<_$UsageDatabase, $UsageNodesTable> {
  $$UsageNodesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );
}

class $$UsageNodesTableOrderingComposer
    extends Composer<_$UsageDatabase, $UsageNodesTable> {
  $$UsageNodesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$UsageNodesTableAnnotationComposer
    extends Composer<_$UsageDatabase, $UsageNodesTable> {
  $$UsageNodesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);
}

class $$UsageNodesTableTableManager
    extends
        RootTableManager<
          _$UsageDatabase,
          $UsageNodesTable,
          UsageNode,
          $$UsageNodesTableFilterComposer,
          $$UsageNodesTableOrderingComposer,
          $$UsageNodesTableAnnotationComposer,
          $$UsageNodesTableCreateCompanionBuilder,
          $$UsageNodesTableUpdateCompanionBuilder,
          (
            UsageNode,
            BaseReferences<_$UsageDatabase, $UsageNodesTable, UsageNode>,
          ),
          UsageNode,
          PrefetchHooks Function()
        > {
  $$UsageNodesTableTableManager(_$UsageDatabase db, $UsageNodesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$UsageNodesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$UsageNodesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$UsageNodesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> name = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => UsageNodesCompanion(name: name, rowid: rowid),
          createCompanionCallback:
              ({
                required String name,
                Value<int> rowid = const Value.absent(),
              }) => UsageNodesCompanion.insert(name: name, rowid: rowid),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$UsageNodesTable, UsageNode>(table),
                  BaseReferences<_$UsageDatabase, $UsageNodesTable, UsageNode>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$UsageNodesTableProcessedTableManager =
    ProcessedTableManager<
      _$UsageDatabase,
      $UsageNodesTable,
      UsageNode,
      $$UsageNodesTableFilterComposer,
      $$UsageNodesTableOrderingComposer,
      $$UsageNodesTableAnnotationComposer,
      $$UsageNodesTableCreateCompanionBuilder,
      $$UsageNodesTableUpdateCompanionBuilder,
      (UsageNode, BaseReferences<_$UsageDatabase, $UsageNodesTable, UsageNode>),
      UsageNode,
      PrefetchHooks Function()
    >;

class $UsageDatabaseManager {
  final _$UsageDatabase _db;
  $UsageDatabaseManager(this._db);
  $$UsageRecordsTableTableManager get usageRecords =>
      $$UsageRecordsTableTableManager(_db, _db.usageRecords);
  $$UsageProcessesTableTableManager get usageProcesses =>
      $$UsageProcessesTableTableManager(_db, _db.usageProcesses);
  $$UsageNodesTableTableManager get usageNodes =>
      $$UsageNodesTableTableManager(_db, _db.usageNodes);
}
