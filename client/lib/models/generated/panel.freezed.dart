// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of '../panel.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$PanelServer {

 String get id; String get name; PanelTransport get transport; String get url; String get fingerprint; String get sshHost; int get sshPort; String get sshUser; String get sshHostKey; String get panelAddress; Map<int, int> get visitorProfiles; String get group;
/// Create a copy of PanelServer
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PanelServerCopyWith<PanelServer> get copyWith => _$PanelServerCopyWithImpl<PanelServer>(this as PanelServer, _$identity);

  /// Serializes this PanelServer to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as PanelServer;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is PanelServer&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.name, _this.name) || other.name == _this.name)&&(identical(other.transport, _this.transport) || other.transport == _this.transport)&&(identical(other.url, _this.url) || other.url == _this.url)&&(identical(other.fingerprint, _this.fingerprint) || other.fingerprint == _this.fingerprint)&&(identical(other.sshHost, _this.sshHost) || other.sshHost == _this.sshHost)&&(identical(other.sshPort, _this.sshPort) || other.sshPort == _this.sshPort)&&(identical(other.sshUser, _this.sshUser) || other.sshUser == _this.sshUser)&&(identical(other.sshHostKey, _this.sshHostKey) || other.sshHostKey == _this.sshHostKey)&&(identical(other.panelAddress, _this.panelAddress) || other.panelAddress == _this.panelAddress)&&const DeepCollectionEquality().equals(other.visitorProfiles, _this.visitorProfiles)&&(identical(other.group, _this.group) || other.group == _this.group));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as PanelServer;
  return Object.hash(runtimeType,_this.id,_this.name,_this.transport,_this.url,_this.fingerprint,_this.sshHost,_this.sshPort,_this.sshUser,_this.sshHostKey,_this.panelAddress,const DeepCollectionEquality().hash(_this.visitorProfiles),_this.group);
}

@override
String toString() {
  final _this = this as PanelServer;
  return 'PanelServer(id: ${_this.id}, name: ${_this.name}, transport: ${_this.transport}, url: ${_this.url}, fingerprint: ${_this.fingerprint}, sshHost: ${_this.sshHost}, sshPort: ${_this.sshPort}, sshUser: ${_this.sshUser}, sshHostKey: ${_this.sshHostKey}, panelAddress: ${_this.panelAddress}, visitorProfiles: ${_this.visitorProfiles}, group: ${_this.group})';
}


}

/// @nodoc
abstract mixin class $PanelServerCopyWith<$Res>  {
  factory $PanelServerCopyWith(PanelServer value, $Res Function(PanelServer) _then) = _$PanelServerCopyWithImpl;
@useResult
$Res call({
 String id, String name, PanelTransport transport, String url, String fingerprint, String sshHost, int sshPort, String sshUser, String sshHostKey, String panelAddress, Map<int, int> visitorProfiles, String group
});




}
/// @nodoc
class _$PanelServerCopyWithImpl<$Res>
    implements $PanelServerCopyWith<$Res> {
  _$PanelServerCopyWithImpl(this._self, this._then);

  final PanelServer _self;
  final $Res Function(PanelServer) _then;

/// Create a copy of PanelServer
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? name = null,Object? transport = null,Object? url = null,Object? fingerprint = null,Object? sshHost = null,Object? sshPort = null,Object? sshUser = null,Object? sshHostKey = null,Object? panelAddress = null,Object? visitorProfiles = null,Object? group = null,}) {
  return _then(PanelServer(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,transport: null == transport ? _self.transport : transport // ignore: cast_nullable_to_non_nullable
as PanelTransport,url: null == url ? _self.url : url // ignore: cast_nullable_to_non_nullable
as String,fingerprint: null == fingerprint ? _self.fingerprint : fingerprint // ignore: cast_nullable_to_non_nullable
as String,sshHost: null == sshHost ? _self.sshHost : sshHost // ignore: cast_nullable_to_non_nullable
as String,sshPort: null == sshPort ? _self.sshPort : sshPort // ignore: cast_nullable_to_non_nullable
as int,sshUser: null == sshUser ? _self.sshUser : sshUser // ignore: cast_nullable_to_non_nullable
as String,sshHostKey: null == sshHostKey ? _self.sshHostKey : sshHostKey // ignore: cast_nullable_to_non_nullable
as String,panelAddress: null == panelAddress ? _self.panelAddress : panelAddress // ignore: cast_nullable_to_non_nullable
as String,visitorProfiles: null == visitorProfiles ? _self.visitorProfiles : visitorProfiles // ignore: cast_nullable_to_non_nullable
as Map<int, int>,group: null == group ? _self.group : group // ignore: cast_nullable_to_non_nullable
as String,
  ));
}

}


/// Adds pattern-matching-related methods to [PanelServer].
extension PanelServerPatterns on PanelServer {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _PanelServer value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _PanelServer() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _PanelServer value)  $default,){
final _that = this;
switch (_that) {
case _PanelServer():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _PanelServer value)?  $default,){
final _that = this;
switch (_that) {
case _PanelServer() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String id,  String name,  PanelTransport transport,  String url,  String fingerprint,  String sshHost,  int sshPort,  String sshUser,  String sshHostKey,  String panelAddress,  Map<int, int> visitorProfiles,  String group)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _PanelServer() when $default != null:
return $default(_that.id,_that.name,_that.transport,_that.url,_that.fingerprint,_that.sshHost,_that.sshPort,_that.sshUser,_that.sshHostKey,_that.panelAddress,_that.visitorProfiles,_that.group);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String id,  String name,  PanelTransport transport,  String url,  String fingerprint,  String sshHost,  int sshPort,  String sshUser,  String sshHostKey,  String panelAddress,  Map<int, int> visitorProfiles,  String group)  $default,) {final _that = this;
switch (_that) {
case _PanelServer():
return $default(_that.id,_that.name,_that.transport,_that.url,_that.fingerprint,_that.sshHost,_that.sshPort,_that.sshUser,_that.sshHostKey,_that.panelAddress,_that.visitorProfiles,_that.group);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String id,  String name,  PanelTransport transport,  String url,  String fingerprint,  String sshHost,  int sshPort,  String sshUser,  String sshHostKey,  String panelAddress,  Map<int, int> visitorProfiles,  String group)?  $default,) {final _that = this;
switch (_that) {
case _PanelServer() when $default != null:
return $default(_that.id,_that.name,_that.transport,_that.url,_that.fingerprint,_that.sshHost,_that.sshPort,_that.sshUser,_that.sshHostKey,_that.panelAddress,_that.visitorProfiles,_that.group);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _PanelServer implements PanelServer {
  const _PanelServer({required this.id, required this.name, this.transport = PanelTransport.direct, this.url = '', this.fingerprint = '', this.sshHost = '', this.sshPort = 22, this.sshUser = '', this.sshHostKey = '', this.panelAddress = '',  Map<int, int> visitorProfiles = const {}, this.group = ''}): _visitorProfiles = visitorProfiles;
  factory _PanelServer.fromJson(Map<String, dynamic> json) => _$PanelServerFromJson(json);

@override final  String id;
@override final  String name;
@override@JsonKey() final  PanelTransport transport;
@override@JsonKey() final  String url;
@override@JsonKey() final  String fingerprint;
@override@JsonKey() final  String sshHost;
@override@JsonKey() final  int sshPort;
@override@JsonKey() final  String sshUser;
@override@JsonKey() final  String sshHostKey;
@override@JsonKey() final  String panelAddress;
 final  Map<int, int> _visitorProfiles;
@override@JsonKey() Map<int, int> get visitorProfiles {
  if (_visitorProfiles is EqualUnmodifiableMapView) return _visitorProfiles;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableMapView(_visitorProfiles);
}

@override@JsonKey() final  String group;

/// Create a copy of PanelServer
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PanelServerCopyWith<_PanelServer> get copyWith => __$PanelServerCopyWithImpl<_PanelServer>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$PanelServerToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _PanelServer&&(identical(other.id, id) || other.id == id)&&(identical(other.name, name) || other.name == name)&&(identical(other.transport, transport) || other.transport == transport)&&(identical(other.url, url) || other.url == url)&&(identical(other.fingerprint, fingerprint) || other.fingerprint == fingerprint)&&(identical(other.sshHost, sshHost) || other.sshHost == sshHost)&&(identical(other.sshPort, sshPort) || other.sshPort == sshPort)&&(identical(other.sshUser, sshUser) || other.sshUser == sshUser)&&(identical(other.sshHostKey, sshHostKey) || other.sshHostKey == sshHostKey)&&(identical(other.panelAddress, panelAddress) || other.panelAddress == panelAddress)&&const DeepCollectionEquality().equals(other.visitorProfiles, _visitorProfiles)&&(identical(other.group, group) || other.group == group));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,name,transport,url,fingerprint,sshHost,sshPort,sshUser,sshHostKey,panelAddress,const DeepCollectionEquality().hash(_visitorProfiles),group);
}

@override
String toString() {
    return 'PanelServer(id: $id, name: $name, transport: $transport, url: $url, fingerprint: $fingerprint, sshHost: $sshHost, sshPort: $sshPort, sshUser: $sshUser, sshHostKey: $sshHostKey, panelAddress: $panelAddress, visitorProfiles: $visitorProfiles, group: $group)';
}


}

/// @nodoc
abstract mixin class _$PanelServerCopyWith<$Res> implements $PanelServerCopyWith<$Res> {
  factory _$PanelServerCopyWith(_PanelServer value, $Res Function(_PanelServer) _then) = __$PanelServerCopyWithImpl;
@override @useResult
$Res call({
 String id, String name, PanelTransport transport, String url, String fingerprint, String sshHost, int sshPort, String sshUser, String sshHostKey, String panelAddress, Map<int, int> visitorProfiles, String group
});




}
/// @nodoc
class __$PanelServerCopyWithImpl<$Res>
    implements _$PanelServerCopyWith<$Res> {
  __$PanelServerCopyWithImpl(this._self, this._then);

  final _PanelServer _self;
  final $Res Function(_PanelServer) _then;

/// Create a copy of PanelServer
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? name = null,Object? transport = null,Object? url = null,Object? fingerprint = null,Object? sshHost = null,Object? sshPort = null,Object? sshUser = null,Object? sshHostKey = null,Object? panelAddress = null,Object? visitorProfiles = null,Object? group = null,}) {
  return _then(_PanelServer(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,transport: null == transport ? _self.transport : transport // ignore: cast_nullable_to_non_nullable
as PanelTransport,url: null == url ? _self.url : url // ignore: cast_nullable_to_non_nullable
as String,fingerprint: null == fingerprint ? _self.fingerprint : fingerprint // ignore: cast_nullable_to_non_nullable
as String,sshHost: null == sshHost ? _self.sshHost : sshHost // ignore: cast_nullable_to_non_nullable
as String,sshPort: null == sshPort ? _self.sshPort : sshPort // ignore: cast_nullable_to_non_nullable
as int,sshUser: null == sshUser ? _self.sshUser : sshUser // ignore: cast_nullable_to_non_nullable
as String,sshHostKey: null == sshHostKey ? _self.sshHostKey : sshHostKey // ignore: cast_nullable_to_non_nullable
as String,panelAddress: null == panelAddress ? _self.panelAddress : panelAddress // ignore: cast_nullable_to_non_nullable
as String,visitorProfiles: null == visitorProfiles ? _self._visitorProfiles : visitorProfiles // ignore: cast_nullable_to_non_nullable
as Map<int, int>,group: null == group ? _self.group : group // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}


/// @nodoc
mixin _$PanelSettings {

 String get publicHost; String get subscriptionBaseUrl; String get timeZone; String get serverRegion;
/// Create a copy of PanelSettings
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PanelSettingsCopyWith<PanelSettings> get copyWith => _$PanelSettingsCopyWithImpl<PanelSettings>(this as PanelSettings, _$identity);

  /// Serializes this PanelSettings to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as PanelSettings;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is PanelSettings&&(identical(other.publicHost, _this.publicHost) || other.publicHost == _this.publicHost)&&(identical(other.subscriptionBaseUrl, _this.subscriptionBaseUrl) || other.subscriptionBaseUrl == _this.subscriptionBaseUrl)&&(identical(other.timeZone, _this.timeZone) || other.timeZone == _this.timeZone)&&(identical(other.serverRegion, _this.serverRegion) || other.serverRegion == _this.serverRegion));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as PanelSettings;
  return Object.hash(runtimeType,_this.publicHost,_this.subscriptionBaseUrl,_this.timeZone,_this.serverRegion);
}

@override
String toString() {
  final _this = this as PanelSettings;
  return 'PanelSettings(publicHost: ${_this.publicHost}, subscriptionBaseUrl: ${_this.subscriptionBaseUrl}, timeZone: ${_this.timeZone}, serverRegion: ${_this.serverRegion})';
}


}

/// @nodoc
abstract mixin class $PanelSettingsCopyWith<$Res>  {
  factory $PanelSettingsCopyWith(PanelSettings value, $Res Function(PanelSettings) _then) = _$PanelSettingsCopyWithImpl;
@useResult
$Res call({
 String publicHost, String subscriptionBaseUrl, String timeZone, String serverRegion
});




}
/// @nodoc
class _$PanelSettingsCopyWithImpl<$Res>
    implements $PanelSettingsCopyWith<$Res> {
  _$PanelSettingsCopyWithImpl(this._self, this._then);

  final PanelSettings _self;
  final $Res Function(PanelSettings) _then;

/// Create a copy of PanelSettings
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? publicHost = null,Object? subscriptionBaseUrl = null,Object? timeZone = null,Object? serverRegion = null,}) {
  return _then(PanelSettings(
publicHost: null == publicHost ? _self.publicHost : publicHost // ignore: cast_nullable_to_non_nullable
as String,subscriptionBaseUrl: null == subscriptionBaseUrl ? _self.subscriptionBaseUrl : subscriptionBaseUrl // ignore: cast_nullable_to_non_nullable
as String,timeZone: null == timeZone ? _self.timeZone : timeZone // ignore: cast_nullable_to_non_nullable
as String,serverRegion: null == serverRegion ? _self.serverRegion : serverRegion // ignore: cast_nullable_to_non_nullable
as String,
  ));
}

}


/// Adds pattern-matching-related methods to [PanelSettings].
extension PanelSettingsPatterns on PanelSettings {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _PanelSettings value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _PanelSettings() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _PanelSettings value)  $default,){
final _that = this;
switch (_that) {
case _PanelSettings():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _PanelSettings value)?  $default,){
final _that = this;
switch (_that) {
case _PanelSettings() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String publicHost,  String subscriptionBaseUrl,  String timeZone,  String serverRegion)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _PanelSettings() when $default != null:
return $default(_that.publicHost,_that.subscriptionBaseUrl,_that.timeZone,_that.serverRegion);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String publicHost,  String subscriptionBaseUrl,  String timeZone,  String serverRegion)  $default,) {final _that = this;
switch (_that) {
case _PanelSettings():
return $default(_that.publicHost,_that.subscriptionBaseUrl,_that.timeZone,_that.serverRegion);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String publicHost,  String subscriptionBaseUrl,  String timeZone,  String serverRegion)?  $default,) {final _that = this;
switch (_that) {
case _PanelSettings() when $default != null:
return $default(_that.publicHost,_that.subscriptionBaseUrl,_that.timeZone,_that.serverRegion);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _PanelSettings implements PanelSettings {
  const _PanelSettings({this.publicHost = '', this.subscriptionBaseUrl = '', this.timeZone = '', this.serverRegion = ''});
  factory _PanelSettings.fromJson(Map<String, dynamic> json) => _$PanelSettingsFromJson(json);

@override@JsonKey() final  String publicHost;
@override@JsonKey() final  String subscriptionBaseUrl;
@override@JsonKey() final  String timeZone;
@override@JsonKey() final  String serverRegion;

/// Create a copy of PanelSettings
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PanelSettingsCopyWith<_PanelSettings> get copyWith => __$PanelSettingsCopyWithImpl<_PanelSettings>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$PanelSettingsToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _PanelSettings&&(identical(other.publicHost, publicHost) || other.publicHost == publicHost)&&(identical(other.subscriptionBaseUrl, subscriptionBaseUrl) || other.subscriptionBaseUrl == subscriptionBaseUrl)&&(identical(other.timeZone, timeZone) || other.timeZone == timeZone)&&(identical(other.serverRegion, serverRegion) || other.serverRegion == serverRegion));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,publicHost,subscriptionBaseUrl,timeZone,serverRegion);
}

@override
String toString() {
    return 'PanelSettings(publicHost: $publicHost, subscriptionBaseUrl: $subscriptionBaseUrl, timeZone: $timeZone, serverRegion: $serverRegion)';
}


}

/// @nodoc
abstract mixin class _$PanelSettingsCopyWith<$Res> implements $PanelSettingsCopyWith<$Res> {
  factory _$PanelSettingsCopyWith(_PanelSettings value, $Res Function(_PanelSettings) _then) = __$PanelSettingsCopyWithImpl;
@override @useResult
$Res call({
 String publicHost, String subscriptionBaseUrl, String timeZone, String serverRegion
});




}
/// @nodoc
class __$PanelSettingsCopyWithImpl<$Res>
    implements _$PanelSettingsCopyWith<$Res> {
  __$PanelSettingsCopyWithImpl(this._self, this._then);

  final _PanelSettings _self;
  final $Res Function(_PanelSettings) _then;

/// Create a copy of PanelSettings
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? publicHost = null,Object? subscriptionBaseUrl = null,Object? timeZone = null,Object? serverRegion = null,}) {
  return _then(_PanelSettings(
publicHost: null == publicHost ? _self.publicHost : publicHost // ignore: cast_nullable_to_non_nullable
as String,subscriptionBaseUrl: null == subscriptionBaseUrl ? _self.subscriptionBaseUrl : subscriptionBaseUrl // ignore: cast_nullable_to_non_nullable
as String,timeZone: null == timeZone ? _self.timeZone : timeZone // ignore: cast_nullable_to_non_nullable
as String,serverRegion: null == serverRegion ? _self.serverRegion : serverRegion // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}


/// @nodoc
mixin _$PanelStatus {

 int get lineCount; int get clientCount; int get activeClientCount; int get totalUp; int get totalDown; DateTime? get panelStartedAt;
/// Create a copy of PanelStatus
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PanelStatusCopyWith<PanelStatus> get copyWith => _$PanelStatusCopyWithImpl<PanelStatus>(this as PanelStatus, _$identity);

  /// Serializes this PanelStatus to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as PanelStatus;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is PanelStatus&&(identical(other.lineCount, _this.lineCount) || other.lineCount == _this.lineCount)&&(identical(other.clientCount, _this.clientCount) || other.clientCount == _this.clientCount)&&(identical(other.activeClientCount, _this.activeClientCount) || other.activeClientCount == _this.activeClientCount)&&(identical(other.totalUp, _this.totalUp) || other.totalUp == _this.totalUp)&&(identical(other.totalDown, _this.totalDown) || other.totalDown == _this.totalDown)&&(identical(other.panelStartedAt, _this.panelStartedAt) || other.panelStartedAt == _this.panelStartedAt));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as PanelStatus;
  return Object.hash(runtimeType,_this.lineCount,_this.clientCount,_this.activeClientCount,_this.totalUp,_this.totalDown,_this.panelStartedAt);
}

@override
String toString() {
  final _this = this as PanelStatus;
  return 'PanelStatus(lineCount: ${_this.lineCount}, clientCount: ${_this.clientCount}, activeClientCount: ${_this.activeClientCount}, totalUp: ${_this.totalUp}, totalDown: ${_this.totalDown}, panelStartedAt: ${_this.panelStartedAt})';
}


}

/// @nodoc
abstract mixin class $PanelStatusCopyWith<$Res>  {
  factory $PanelStatusCopyWith(PanelStatus value, $Res Function(PanelStatus) _then) = _$PanelStatusCopyWithImpl;
@useResult
$Res call({
 int lineCount, int clientCount, int activeClientCount, int totalUp, int totalDown, DateTime? panelStartedAt
});




}
/// @nodoc
class _$PanelStatusCopyWithImpl<$Res>
    implements $PanelStatusCopyWith<$Res> {
  _$PanelStatusCopyWithImpl(this._self, this._then);

  final PanelStatus _self;
  final $Res Function(PanelStatus) _then;

/// Create a copy of PanelStatus
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? lineCount = null,Object? clientCount = null,Object? activeClientCount = null,Object? totalUp = null,Object? totalDown = null,Object? panelStartedAt = freezed,}) {
  return _then(PanelStatus(
lineCount: null == lineCount ? _self.lineCount : lineCount // ignore: cast_nullable_to_non_nullable
as int,clientCount: null == clientCount ? _self.clientCount : clientCount // ignore: cast_nullable_to_non_nullable
as int,activeClientCount: null == activeClientCount ? _self.activeClientCount : activeClientCount // ignore: cast_nullable_to_non_nullable
as int,totalUp: null == totalUp ? _self.totalUp : totalUp // ignore: cast_nullable_to_non_nullable
as int,totalDown: null == totalDown ? _self.totalDown : totalDown // ignore: cast_nullable_to_non_nullable
as int,panelStartedAt: freezed == panelStartedAt ? _self.panelStartedAt : panelStartedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,
  ));
}

}


/// Adds pattern-matching-related methods to [PanelStatus].
extension PanelStatusPatterns on PanelStatus {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _PanelStatus value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _PanelStatus() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _PanelStatus value)  $default,){
final _that = this;
switch (_that) {
case _PanelStatus():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _PanelStatus value)?  $default,){
final _that = this;
switch (_that) {
case _PanelStatus() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( int lineCount,  int clientCount,  int activeClientCount,  int totalUp,  int totalDown,  DateTime? panelStartedAt)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _PanelStatus() when $default != null:
return $default(_that.lineCount,_that.clientCount,_that.activeClientCount,_that.totalUp,_that.totalDown,_that.panelStartedAt);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( int lineCount,  int clientCount,  int activeClientCount,  int totalUp,  int totalDown,  DateTime? panelStartedAt)  $default,) {final _that = this;
switch (_that) {
case _PanelStatus():
return $default(_that.lineCount,_that.clientCount,_that.activeClientCount,_that.totalUp,_that.totalDown,_that.panelStartedAt);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( int lineCount,  int clientCount,  int activeClientCount,  int totalUp,  int totalDown,  DateTime? panelStartedAt)?  $default,) {final _that = this;
switch (_that) {
case _PanelStatus() when $default != null:
return $default(_that.lineCount,_that.clientCount,_that.activeClientCount,_that.totalUp,_that.totalDown,_that.panelStartedAt);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _PanelStatus implements PanelStatus {
  const _PanelStatus({required this.lineCount, required this.clientCount, required this.activeClientCount, required this.totalUp, required this.totalDown, this.panelStartedAt});
  factory _PanelStatus.fromJson(Map<String, dynamic> json) => _$PanelStatusFromJson(json);

@override final  int lineCount;
@override final  int clientCount;
@override final  int activeClientCount;
@override final  int totalUp;
@override final  int totalDown;
@override final  DateTime? panelStartedAt;

/// Create a copy of PanelStatus
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PanelStatusCopyWith<_PanelStatus> get copyWith => __$PanelStatusCopyWithImpl<_PanelStatus>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$PanelStatusToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _PanelStatus&&(identical(other.lineCount, lineCount) || other.lineCount == lineCount)&&(identical(other.clientCount, clientCount) || other.clientCount == clientCount)&&(identical(other.activeClientCount, activeClientCount) || other.activeClientCount == activeClientCount)&&(identical(other.totalUp, totalUp) || other.totalUp == totalUp)&&(identical(other.totalDown, totalDown) || other.totalDown == totalDown)&&(identical(other.panelStartedAt, panelStartedAt) || other.panelStartedAt == panelStartedAt));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,lineCount,clientCount,activeClientCount,totalUp,totalDown,panelStartedAt);
}

@override
String toString() {
    return 'PanelStatus(lineCount: $lineCount, clientCount: $clientCount, activeClientCount: $activeClientCount, totalUp: $totalUp, totalDown: $totalDown, panelStartedAt: $panelStartedAt)';
}


}

/// @nodoc
abstract mixin class _$PanelStatusCopyWith<$Res> implements $PanelStatusCopyWith<$Res> {
  factory _$PanelStatusCopyWith(_PanelStatus value, $Res Function(_PanelStatus) _then) = __$PanelStatusCopyWithImpl;
@override @useResult
$Res call({
 int lineCount, int clientCount, int activeClientCount, int totalUp, int totalDown, DateTime? panelStartedAt
});




}
/// @nodoc
class __$PanelStatusCopyWithImpl<$Res>
    implements _$PanelStatusCopyWith<$Res> {
  __$PanelStatusCopyWithImpl(this._self, this._then);

  final _PanelStatus _self;
  final $Res Function(_PanelStatus) _then;

/// Create a copy of PanelStatus
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? lineCount = null,Object? clientCount = null,Object? activeClientCount = null,Object? totalUp = null,Object? totalDown = null,Object? panelStartedAt = freezed,}) {
  return _then(_PanelStatus(
lineCount: null == lineCount ? _self.lineCount : lineCount // ignore: cast_nullable_to_non_nullable
as int,clientCount: null == clientCount ? _self.clientCount : clientCount // ignore: cast_nullable_to_non_nullable
as int,activeClientCount: null == activeClientCount ? _self.activeClientCount : activeClientCount // ignore: cast_nullable_to_non_nullable
as int,totalUp: null == totalUp ? _self.totalUp : totalUp // ignore: cast_nullable_to_non_nullable
as int,totalDown: null == totalDown ? _self.totalDown : totalDown // ignore: cast_nullable_to_non_nullable
as int,panelStartedAt: freezed == panelStartedAt ? _self.panelStartedAt : panelStartedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,
  ));
}


}


/// @nodoc
mixin _$PanelProcess {

 bool get running; int get pid; DateTime? get startedAt; String get lastExit; int get restarts; String get version; bool get binaryFound;
/// Create a copy of PanelProcess
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PanelProcessCopyWith<PanelProcess> get copyWith => _$PanelProcessCopyWithImpl<PanelProcess>(this as PanelProcess, _$identity);

  /// Serializes this PanelProcess to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as PanelProcess;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is PanelProcess&&(identical(other.running, _this.running) || other.running == _this.running)&&(identical(other.pid, _this.pid) || other.pid == _this.pid)&&(identical(other.startedAt, _this.startedAt) || other.startedAt == _this.startedAt)&&(identical(other.lastExit, _this.lastExit) || other.lastExit == _this.lastExit)&&(identical(other.restarts, _this.restarts) || other.restarts == _this.restarts)&&(identical(other.version, _this.version) || other.version == _this.version)&&(identical(other.binaryFound, _this.binaryFound) || other.binaryFound == _this.binaryFound));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as PanelProcess;
  return Object.hash(runtimeType,_this.running,_this.pid,_this.startedAt,_this.lastExit,_this.restarts,_this.version,_this.binaryFound);
}

@override
String toString() {
  final _this = this as PanelProcess;
  return 'PanelProcess(running: ${_this.running}, pid: ${_this.pid}, startedAt: ${_this.startedAt}, lastExit: ${_this.lastExit}, restarts: ${_this.restarts}, version: ${_this.version}, binaryFound: ${_this.binaryFound})';
}


}

/// @nodoc
abstract mixin class $PanelProcessCopyWith<$Res>  {
  factory $PanelProcessCopyWith(PanelProcess value, $Res Function(PanelProcess) _then) = _$PanelProcessCopyWithImpl;
@useResult
$Res call({
 bool running, int pid, DateTime? startedAt, String lastExit, int restarts, String version, bool binaryFound
});




}
/// @nodoc
class _$PanelProcessCopyWithImpl<$Res>
    implements $PanelProcessCopyWith<$Res> {
  _$PanelProcessCopyWithImpl(this._self, this._then);

  final PanelProcess _self;
  final $Res Function(PanelProcess) _then;

/// Create a copy of PanelProcess
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? running = null,Object? pid = null,Object? startedAt = freezed,Object? lastExit = null,Object? restarts = null,Object? version = null,Object? binaryFound = null,}) {
  return _then(PanelProcess(
running: null == running ? _self.running : running // ignore: cast_nullable_to_non_nullable
as bool,pid: null == pid ? _self.pid : pid // ignore: cast_nullable_to_non_nullable
as int,startedAt: freezed == startedAt ? _self.startedAt : startedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,lastExit: null == lastExit ? _self.lastExit : lastExit // ignore: cast_nullable_to_non_nullable
as String,restarts: null == restarts ? _self.restarts : restarts // ignore: cast_nullable_to_non_nullable
as int,version: null == version ? _self.version : version // ignore: cast_nullable_to_non_nullable
as String,binaryFound: null == binaryFound ? _self.binaryFound : binaryFound // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}

}


/// Adds pattern-matching-related methods to [PanelProcess].
extension PanelProcessPatterns on PanelProcess {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _PanelProcess value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _PanelProcess() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _PanelProcess value)  $default,){
final _that = this;
switch (_that) {
case _PanelProcess():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _PanelProcess value)?  $default,){
final _that = this;
switch (_that) {
case _PanelProcess() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( bool running,  int pid,  DateTime? startedAt,  String lastExit,  int restarts,  String version,  bool binaryFound)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _PanelProcess() when $default != null:
return $default(_that.running,_that.pid,_that.startedAt,_that.lastExit,_that.restarts,_that.version,_that.binaryFound);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( bool running,  int pid,  DateTime? startedAt,  String lastExit,  int restarts,  String version,  bool binaryFound)  $default,) {final _that = this;
switch (_that) {
case _PanelProcess():
return $default(_that.running,_that.pid,_that.startedAt,_that.lastExit,_that.restarts,_that.version,_that.binaryFound);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( bool running,  int pid,  DateTime? startedAt,  String lastExit,  int restarts,  String version,  bool binaryFound)?  $default,) {final _that = this;
switch (_that) {
case _PanelProcess() when $default != null:
return $default(_that.running,_that.pid,_that.startedAt,_that.lastExit,_that.restarts,_that.version,_that.binaryFound);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _PanelProcess implements PanelProcess {
  const _PanelProcess({this.running = false, this.pid = 0, this.startedAt, this.lastExit = '', this.restarts = 0, this.version = '', this.binaryFound = false});
  factory _PanelProcess.fromJson(Map<String, dynamic> json) => _$PanelProcessFromJson(json);

@override@JsonKey() final  bool running;
@override@JsonKey() final  int pid;
@override final  DateTime? startedAt;
@override@JsonKey() final  String lastExit;
@override@JsonKey() final  int restarts;
@override@JsonKey() final  String version;
@override@JsonKey() final  bool binaryFound;

/// Create a copy of PanelProcess
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PanelProcessCopyWith<_PanelProcess> get copyWith => __$PanelProcessCopyWithImpl<_PanelProcess>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$PanelProcessToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _PanelProcess&&(identical(other.running, running) || other.running == running)&&(identical(other.pid, pid) || other.pid == pid)&&(identical(other.startedAt, startedAt) || other.startedAt == startedAt)&&(identical(other.lastExit, lastExit) || other.lastExit == lastExit)&&(identical(other.restarts, restarts) || other.restarts == restarts)&&(identical(other.version, version) || other.version == version)&&(identical(other.binaryFound, binaryFound) || other.binaryFound == binaryFound));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,running,pid,startedAt,lastExit,restarts,version,binaryFound);
}

@override
String toString() {
    return 'PanelProcess(running: $running, pid: $pid, startedAt: $startedAt, lastExit: $lastExit, restarts: $restarts, version: $version, binaryFound: $binaryFound)';
}


}

/// @nodoc
abstract mixin class _$PanelProcessCopyWith<$Res> implements $PanelProcessCopyWith<$Res> {
  factory _$PanelProcessCopyWith(_PanelProcess value, $Res Function(_PanelProcess) _then) = __$PanelProcessCopyWithImpl;
@override @useResult
$Res call({
 bool running, int pid, DateTime? startedAt, String lastExit, int restarts, String version, bool binaryFound
});




}
/// @nodoc
class __$PanelProcessCopyWithImpl<$Res>
    implements _$PanelProcessCopyWith<$Res> {
  __$PanelProcessCopyWithImpl(this._self, this._then);

  final _PanelProcess _self;
  final $Res Function(_PanelProcess) _then;

/// Create a copy of PanelProcess
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? running = null,Object? pid = null,Object? startedAt = freezed,Object? lastExit = null,Object? restarts = null,Object? version = null,Object? binaryFound = null,}) {
  return _then(_PanelProcess(
running: null == running ? _self.running : running // ignore: cast_nullable_to_non_nullable
as bool,pid: null == pid ? _self.pid : pid // ignore: cast_nullable_to_non_nullable
as int,startedAt: freezed == startedAt ? _self.startedAt : startedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,lastExit: null == lastExit ? _self.lastExit : lastExit // ignore: cast_nullable_to_non_nullable
as String,restarts: null == restarts ? _self.restarts : restarts // ignore: cast_nullable_to_non_nullable
as int,version: null == version ? _self.version : version // ignore: cast_nullable_to_non_nullable
as String,binaryFound: null == binaryFound ? _self.binaryFound : binaryFound // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}


}


/// @nodoc
mixin _$PanelRtt {

 bool get xray; bool get caddy; bool get wanted; List<String> get interfaces; String get problem; String get detail; int get connections;
/// Create a copy of PanelRtt
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PanelRttCopyWith<PanelRtt> get copyWith => _$PanelRttCopyWithImpl<PanelRtt>(this as PanelRtt, _$identity);

  /// Serializes this PanelRtt to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as PanelRtt;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is PanelRtt&&(identical(other.xray, _this.xray) || other.xray == _this.xray)&&(identical(other.caddy, _this.caddy) || other.caddy == _this.caddy)&&(identical(other.wanted, _this.wanted) || other.wanted == _this.wanted)&&const DeepCollectionEquality().equals(other.interfaces, _this.interfaces)&&(identical(other.problem, _this.problem) || other.problem == _this.problem)&&(identical(other.detail, _this.detail) || other.detail == _this.detail)&&(identical(other.connections, _this.connections) || other.connections == _this.connections));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as PanelRtt;
  return Object.hash(runtimeType,_this.xray,_this.caddy,_this.wanted,const DeepCollectionEquality().hash(_this.interfaces),_this.problem,_this.detail,_this.connections);
}

@override
String toString() {
  final _this = this as PanelRtt;
  return 'PanelRtt(xray: ${_this.xray}, caddy: ${_this.caddy}, wanted: ${_this.wanted}, interfaces: ${_this.interfaces}, problem: ${_this.problem}, detail: ${_this.detail}, connections: ${_this.connections})';
}


}

/// @nodoc
abstract mixin class $PanelRttCopyWith<$Res>  {
  factory $PanelRttCopyWith(PanelRtt value, $Res Function(PanelRtt) _then) = _$PanelRttCopyWithImpl;
@useResult
$Res call({
 bool xray, bool caddy, bool wanted, List<String> interfaces, String problem, String detail, int connections
});




}
/// @nodoc
class _$PanelRttCopyWithImpl<$Res>
    implements $PanelRttCopyWith<$Res> {
  _$PanelRttCopyWithImpl(this._self, this._then);

  final PanelRtt _self;
  final $Res Function(PanelRtt) _then;

/// Create a copy of PanelRtt
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? xray = null,Object? caddy = null,Object? wanted = null,Object? interfaces = null,Object? problem = null,Object? detail = null,Object? connections = null,}) {
  return _then(PanelRtt(
xray: null == xray ? _self.xray : xray // ignore: cast_nullable_to_non_nullable
as bool,caddy: null == caddy ? _self.caddy : caddy // ignore: cast_nullable_to_non_nullable
as bool,wanted: null == wanted ? _self.wanted : wanted // ignore: cast_nullable_to_non_nullable
as bool,interfaces: null == interfaces ? _self.interfaces : interfaces // ignore: cast_nullable_to_non_nullable
as List<String>,problem: null == problem ? _self.problem : problem // ignore: cast_nullable_to_non_nullable
as String,detail: null == detail ? _self.detail : detail // ignore: cast_nullable_to_non_nullable
as String,connections: null == connections ? _self.connections : connections // ignore: cast_nullable_to_non_nullable
as int,
  ));
}

}


/// Adds pattern-matching-related methods to [PanelRtt].
extension PanelRttPatterns on PanelRtt {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _PanelRtt value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _PanelRtt() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _PanelRtt value)  $default,){
final _that = this;
switch (_that) {
case _PanelRtt():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _PanelRtt value)?  $default,){
final _that = this;
switch (_that) {
case _PanelRtt() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( bool xray,  bool caddy,  bool wanted,  List<String> interfaces,  String problem,  String detail,  int connections)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _PanelRtt() when $default != null:
return $default(_that.xray,_that.caddy,_that.wanted,_that.interfaces,_that.problem,_that.detail,_that.connections);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( bool xray,  bool caddy,  bool wanted,  List<String> interfaces,  String problem,  String detail,  int connections)  $default,) {final _that = this;
switch (_that) {
case _PanelRtt():
return $default(_that.xray,_that.caddy,_that.wanted,_that.interfaces,_that.problem,_that.detail,_that.connections);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( bool xray,  bool caddy,  bool wanted,  List<String> interfaces,  String problem,  String detail,  int connections)?  $default,) {final _that = this;
switch (_that) {
case _PanelRtt() when $default != null:
return $default(_that.xray,_that.caddy,_that.wanted,_that.interfaces,_that.problem,_that.detail,_that.connections);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _PanelRtt implements PanelRtt {
  const _PanelRtt({this.xray = false, this.caddy = false, this.wanted = false,  List<String> interfaces = const [], this.problem = '', this.detail = '', this.connections = 0}): _interfaces = interfaces;
  factory _PanelRtt.fromJson(Map<String, dynamic> json) => _$PanelRttFromJson(json);

@override@JsonKey() final  bool xray;
@override@JsonKey() final  bool caddy;
@override@JsonKey() final  bool wanted;
 final  List<String> _interfaces;
@override@JsonKey() List<String> get interfaces {
  if (_interfaces is EqualUnmodifiableListView) return _interfaces;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_interfaces);
}

@override@JsonKey() final  String problem;
@override@JsonKey() final  String detail;
@override@JsonKey() final  int connections;

/// Create a copy of PanelRtt
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PanelRttCopyWith<_PanelRtt> get copyWith => __$PanelRttCopyWithImpl<_PanelRtt>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$PanelRttToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _PanelRtt&&(identical(other.xray, xray) || other.xray == xray)&&(identical(other.caddy, caddy) || other.caddy == caddy)&&(identical(other.wanted, wanted) || other.wanted == wanted)&&const DeepCollectionEquality().equals(other.interfaces, _interfaces)&&(identical(other.problem, problem) || other.problem == problem)&&(identical(other.detail, detail) || other.detail == detail)&&(identical(other.connections, connections) || other.connections == connections));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,xray,caddy,wanted,const DeepCollectionEquality().hash(_interfaces),problem,detail,connections);
}

@override
String toString() {
    return 'PanelRtt(xray: $xray, caddy: $caddy, wanted: $wanted, interfaces: $interfaces, problem: $problem, detail: $detail, connections: $connections)';
}


}

/// @nodoc
abstract mixin class _$PanelRttCopyWith<$Res> implements $PanelRttCopyWith<$Res> {
  factory _$PanelRttCopyWith(_PanelRtt value, $Res Function(_PanelRtt) _then) = __$PanelRttCopyWithImpl;
@override @useResult
$Res call({
 bool xray, bool caddy, bool wanted, List<String> interfaces, String problem, String detail, int connections
});




}
/// @nodoc
class __$PanelRttCopyWithImpl<$Res>
    implements _$PanelRttCopyWith<$Res> {
  __$PanelRttCopyWithImpl(this._self, this._then);

  final _PanelRtt _self;
  final $Res Function(_PanelRtt) _then;

/// Create a copy of PanelRtt
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? xray = null,Object? caddy = null,Object? wanted = null,Object? interfaces = null,Object? problem = null,Object? detail = null,Object? connections = null,}) {
  return _then(_PanelRtt(
xray: null == xray ? _self.xray : xray // ignore: cast_nullable_to_non_nullable
as bool,caddy: null == caddy ? _self.caddy : caddy // ignore: cast_nullable_to_non_nullable
as bool,wanted: null == wanted ? _self.wanted : wanted // ignore: cast_nullable_to_non_nullable
as bool,interfaces: null == interfaces ? _self._interfaces : interfaces // ignore: cast_nullable_to_non_nullable
as List<String>,problem: null == problem ? _self.problem : problem // ignore: cast_nullable_to_non_nullable
as String,detail: null == detail ? _self.detail : detail // ignore: cast_nullable_to_non_nullable
as String,connections: null == connections ? _self.connections : connections // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}


/// @nodoc
mixin _$PanelEngine {

 bool get running; bool get binaryFound; String get version; int get restarts; int get recentRestarts; DateTime? get startedAt; int get pid; String get lastExit; PanelProcess? get naive; PanelRtt? get rtt;
/// Create a copy of PanelEngine
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PanelEngineCopyWith<PanelEngine> get copyWith => _$PanelEngineCopyWithImpl<PanelEngine>(this as PanelEngine, _$identity);

  /// Serializes this PanelEngine to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as PanelEngine;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is PanelEngine&&(identical(other.running, _this.running) || other.running == _this.running)&&(identical(other.binaryFound, _this.binaryFound) || other.binaryFound == _this.binaryFound)&&(identical(other.version, _this.version) || other.version == _this.version)&&(identical(other.restarts, _this.restarts) || other.restarts == _this.restarts)&&(identical(other.recentRestarts, _this.recentRestarts) || other.recentRestarts == _this.recentRestarts)&&(identical(other.startedAt, _this.startedAt) || other.startedAt == _this.startedAt)&&(identical(other.pid, _this.pid) || other.pid == _this.pid)&&(identical(other.lastExit, _this.lastExit) || other.lastExit == _this.lastExit)&&(identical(other.naive, _this.naive) || other.naive == _this.naive)&&(identical(other.rtt, _this.rtt) || other.rtt == _this.rtt));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as PanelEngine;
  return Object.hash(runtimeType,_this.running,_this.binaryFound,_this.version,_this.restarts,_this.recentRestarts,_this.startedAt,_this.pid,_this.lastExit,_this.naive,_this.rtt);
}

@override
String toString() {
  final _this = this as PanelEngine;
  return 'PanelEngine(running: ${_this.running}, binaryFound: ${_this.binaryFound}, version: ${_this.version}, restarts: ${_this.restarts}, recentRestarts: ${_this.recentRestarts}, startedAt: ${_this.startedAt}, pid: ${_this.pid}, lastExit: ${_this.lastExit}, naive: ${_this.naive}, rtt: ${_this.rtt})';
}


}

/// @nodoc
abstract mixin class $PanelEngineCopyWith<$Res>  {
  factory $PanelEngineCopyWith(PanelEngine value, $Res Function(PanelEngine) _then) = _$PanelEngineCopyWithImpl;
@useResult
$Res call({
 bool running, bool binaryFound, String version, int restarts, int recentRestarts, DateTime? startedAt, int pid, String lastExit, PanelProcess? naive, PanelRtt? rtt
});


$PanelProcessCopyWith<$Res>? get naive;$PanelRttCopyWith<$Res>? get rtt;

}
/// @nodoc
class _$PanelEngineCopyWithImpl<$Res>
    implements $PanelEngineCopyWith<$Res> {
  _$PanelEngineCopyWithImpl(this._self, this._then);

  final PanelEngine _self;
  final $Res Function(PanelEngine) _then;

/// Create a copy of PanelEngine
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? running = null,Object? binaryFound = null,Object? version = null,Object? restarts = null,Object? recentRestarts = null,Object? startedAt = freezed,Object? pid = null,Object? lastExit = null,Object? naive = freezed,Object? rtt = freezed,}) {
  return _then(PanelEngine(
running: null == running ? _self.running : running // ignore: cast_nullable_to_non_nullable
as bool,binaryFound: null == binaryFound ? _self.binaryFound : binaryFound // ignore: cast_nullable_to_non_nullable
as bool,version: null == version ? _self.version : version // ignore: cast_nullable_to_non_nullable
as String,restarts: null == restarts ? _self.restarts : restarts // ignore: cast_nullable_to_non_nullable
as int,recentRestarts: null == recentRestarts ? _self.recentRestarts : recentRestarts // ignore: cast_nullable_to_non_nullable
as int,startedAt: freezed == startedAt ? _self.startedAt : startedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,pid: null == pid ? _self.pid : pid // ignore: cast_nullable_to_non_nullable
as int,lastExit: null == lastExit ? _self.lastExit : lastExit // ignore: cast_nullable_to_non_nullable
as String,naive: freezed == naive ? _self.naive : naive // ignore: cast_nullable_to_non_nullable
as PanelProcess?,rtt: freezed == rtt ? _self.rtt : rtt // ignore: cast_nullable_to_non_nullable
as PanelRtt?,
  ));
}
/// Create a copy of PanelEngine
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$PanelProcessCopyWith<$Res>? get naive {
    if (_self.naive == null) {
    return null;
  }

  return $PanelProcessCopyWith<$Res>(_self.naive!, (value) {
    return _then(_self.copyWith(naive: value));
  });
}/// Create a copy of PanelEngine
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$PanelRttCopyWith<$Res>? get rtt {
    if (_self.rtt == null) {
    return null;
  }

  return $PanelRttCopyWith<$Res>(_self.rtt!, (value) {
    return _then(_self.copyWith(rtt: value));
  });
}
}


/// Adds pattern-matching-related methods to [PanelEngine].
extension PanelEnginePatterns on PanelEngine {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _PanelEngine value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _PanelEngine() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _PanelEngine value)  $default,){
final _that = this;
switch (_that) {
case _PanelEngine():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _PanelEngine value)?  $default,){
final _that = this;
switch (_that) {
case _PanelEngine() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( bool running,  bool binaryFound,  String version,  int restarts,  int recentRestarts,  DateTime? startedAt,  int pid,  String lastExit,  PanelProcess? naive,  PanelRtt? rtt)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _PanelEngine() when $default != null:
return $default(_that.running,_that.binaryFound,_that.version,_that.restarts,_that.recentRestarts,_that.startedAt,_that.pid,_that.lastExit,_that.naive,_that.rtt);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( bool running,  bool binaryFound,  String version,  int restarts,  int recentRestarts,  DateTime? startedAt,  int pid,  String lastExit,  PanelProcess? naive,  PanelRtt? rtt)  $default,) {final _that = this;
switch (_that) {
case _PanelEngine():
return $default(_that.running,_that.binaryFound,_that.version,_that.restarts,_that.recentRestarts,_that.startedAt,_that.pid,_that.lastExit,_that.naive,_that.rtt);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( bool running,  bool binaryFound,  String version,  int restarts,  int recentRestarts,  DateTime? startedAt,  int pid,  String lastExit,  PanelProcess? naive,  PanelRtt? rtt)?  $default,) {final _that = this;
switch (_that) {
case _PanelEngine() when $default != null:
return $default(_that.running,_that.binaryFound,_that.version,_that.restarts,_that.recentRestarts,_that.startedAt,_that.pid,_that.lastExit,_that.naive,_that.rtt);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _PanelEngine implements PanelEngine {
  const _PanelEngine({this.running = false, this.binaryFound = false, this.version = '', this.restarts = 0, this.recentRestarts = 0, this.startedAt, this.pid = 0, this.lastExit = '', this.naive, this.rtt});
  factory _PanelEngine.fromJson(Map<String, dynamic> json) => _$PanelEngineFromJson(json);

@override@JsonKey() final  bool running;
@override@JsonKey() final  bool binaryFound;
@override@JsonKey() final  String version;
@override@JsonKey() final  int restarts;
@override@JsonKey() final  int recentRestarts;
@override final  DateTime? startedAt;
@override@JsonKey() final  int pid;
@override@JsonKey() final  String lastExit;
@override final  PanelProcess? naive;
@override final  PanelRtt? rtt;

/// Create a copy of PanelEngine
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PanelEngineCopyWith<_PanelEngine> get copyWith => __$PanelEngineCopyWithImpl<_PanelEngine>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$PanelEngineToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _PanelEngine&&(identical(other.running, running) || other.running == running)&&(identical(other.binaryFound, binaryFound) || other.binaryFound == binaryFound)&&(identical(other.version, version) || other.version == version)&&(identical(other.restarts, restarts) || other.restarts == restarts)&&(identical(other.recentRestarts, recentRestarts) || other.recentRestarts == recentRestarts)&&(identical(other.startedAt, startedAt) || other.startedAt == startedAt)&&(identical(other.pid, pid) || other.pid == pid)&&(identical(other.lastExit, lastExit) || other.lastExit == lastExit)&&(identical(other.naive, naive) || other.naive == naive)&&(identical(other.rtt, rtt) || other.rtt == rtt));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,running,binaryFound,version,restarts,recentRestarts,startedAt,pid,lastExit,naive,rtt);
}

@override
String toString() {
    return 'PanelEngine(running: $running, binaryFound: $binaryFound, version: $version, restarts: $restarts, recentRestarts: $recentRestarts, startedAt: $startedAt, pid: $pid, lastExit: $lastExit, naive: $naive, rtt: $rtt)';
}


}

/// @nodoc
abstract mixin class _$PanelEngineCopyWith<$Res> implements $PanelEngineCopyWith<$Res> {
  factory _$PanelEngineCopyWith(_PanelEngine value, $Res Function(_PanelEngine) _then) = __$PanelEngineCopyWithImpl;
@override @useResult
$Res call({
 bool running, bool binaryFound, String version, int restarts, int recentRestarts, DateTime? startedAt, int pid, String lastExit, PanelProcess? naive, PanelRtt? rtt
});


@override $PanelProcessCopyWith<$Res>? get naive;@override $PanelRttCopyWith<$Res>? get rtt;

}
/// @nodoc
class __$PanelEngineCopyWithImpl<$Res>
    implements _$PanelEngineCopyWith<$Res> {
  __$PanelEngineCopyWithImpl(this._self, this._then);

  final _PanelEngine _self;
  final $Res Function(_PanelEngine) _then;

/// Create a copy of PanelEngine
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? running = null,Object? binaryFound = null,Object? version = null,Object? restarts = null,Object? recentRestarts = null,Object? startedAt = freezed,Object? pid = null,Object? lastExit = null,Object? naive = freezed,Object? rtt = freezed,}) {
  return _then(_PanelEngine(
running: null == running ? _self.running : running // ignore: cast_nullable_to_non_nullable
as bool,binaryFound: null == binaryFound ? _self.binaryFound : binaryFound // ignore: cast_nullable_to_non_nullable
as bool,version: null == version ? _self.version : version // ignore: cast_nullable_to_non_nullable
as String,restarts: null == restarts ? _self.restarts : restarts // ignore: cast_nullable_to_non_nullable
as int,recentRestarts: null == recentRestarts ? _self.recentRestarts : recentRestarts // ignore: cast_nullable_to_non_nullable
as int,startedAt: freezed == startedAt ? _self.startedAt : startedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,pid: null == pid ? _self.pid : pid // ignore: cast_nullable_to_non_nullable
as int,lastExit: null == lastExit ? _self.lastExit : lastExit // ignore: cast_nullable_to_non_nullable
as String,naive: freezed == naive ? _self.naive : naive // ignore: cast_nullable_to_non_nullable
as PanelProcess?,rtt: freezed == rtt ? _self.rtt : rtt // ignore: cast_nullable_to_non_nullable
as PanelRtt?,
  ));
}

/// Create a copy of PanelEngine
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$PanelProcessCopyWith<$Res>? get naive {
    if (_self.naive == null) {
    return null;
  }

  return $PanelProcessCopyWith<$Res>(_self.naive!, (value) {
    return _then(_self.copyWith(naive: value));
  });
}/// Create a copy of PanelEngine
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$PanelRttCopyWith<$Res>? get rtt {
    if (_self.rtt == null) {
    return null;
  }

  return $PanelRttCopyWith<$Res>(_self.rtt!, (value) {
    return _then(_self.copyWith(rtt: value));
  });
}
}


/// @nodoc
mixin _$PanelReality {

 String get publicKey; String get shortId; String get serverName; List<String> get shortIds; List<String> get serverNames; String get target;@JsonKey(includeIfNull: false) int? get targetLineId;@JsonKey(includeIfNull: false) String? get privateKey;
/// Create a copy of PanelReality
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PanelRealityCopyWith<PanelReality> get copyWith => _$PanelRealityCopyWithImpl<PanelReality>(this as PanelReality, _$identity);

  /// Serializes this PanelReality to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as PanelReality;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is PanelReality&&(identical(other.publicKey, _this.publicKey) || other.publicKey == _this.publicKey)&&(identical(other.shortId, _this.shortId) || other.shortId == _this.shortId)&&(identical(other.serverName, _this.serverName) || other.serverName == _this.serverName)&&const DeepCollectionEquality().equals(other.shortIds, _this.shortIds)&&const DeepCollectionEquality().equals(other.serverNames, _this.serverNames)&&(identical(other.target, _this.target) || other.target == _this.target)&&(identical(other.targetLineId, _this.targetLineId) || other.targetLineId == _this.targetLineId)&&(identical(other.privateKey, _this.privateKey) || other.privateKey == _this.privateKey));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as PanelReality;
  return Object.hash(runtimeType,_this.publicKey,_this.shortId,_this.serverName,const DeepCollectionEquality().hash(_this.shortIds),const DeepCollectionEquality().hash(_this.serverNames),_this.target,_this.targetLineId,_this.privateKey);
}

@override
String toString() {
  final _this = this as PanelReality;
  return 'PanelReality(publicKey: ${_this.publicKey}, shortId: ${_this.shortId}, serverName: ${_this.serverName}, shortIds: ${_this.shortIds}, serverNames: ${_this.serverNames}, target: ${_this.target}, targetLineId: ${_this.targetLineId}, privateKey: ${_this.privateKey})';
}


}

/// @nodoc
abstract mixin class $PanelRealityCopyWith<$Res>  {
  factory $PanelRealityCopyWith(PanelReality value, $Res Function(PanelReality) _then) = _$PanelRealityCopyWithImpl;
@useResult
$Res call({
 String publicKey, String shortId, String serverName, List<String> shortIds, List<String> serverNames, String target,@JsonKey(includeIfNull: false) int? targetLineId,@JsonKey(includeIfNull: false) String? privateKey
});




}
/// @nodoc
class _$PanelRealityCopyWithImpl<$Res>
    implements $PanelRealityCopyWith<$Res> {
  _$PanelRealityCopyWithImpl(this._self, this._then);

  final PanelReality _self;
  final $Res Function(PanelReality) _then;

/// Create a copy of PanelReality
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? publicKey = null,Object? shortId = null,Object? serverName = null,Object? shortIds = null,Object? serverNames = null,Object? target = null,Object? targetLineId = freezed,Object? privateKey = freezed,}) {
  return _then(PanelReality(
publicKey: null == publicKey ? _self.publicKey : publicKey // ignore: cast_nullable_to_non_nullable
as String,shortId: null == shortId ? _self.shortId : shortId // ignore: cast_nullable_to_non_nullable
as String,serverName: null == serverName ? _self.serverName : serverName // ignore: cast_nullable_to_non_nullable
as String,shortIds: null == shortIds ? _self.shortIds : shortIds // ignore: cast_nullable_to_non_nullable
as List<String>,serverNames: null == serverNames ? _self.serverNames : serverNames // ignore: cast_nullable_to_non_nullable
as List<String>,target: null == target ? _self.target : target // ignore: cast_nullable_to_non_nullable
as String,targetLineId: freezed == targetLineId ? _self.targetLineId : targetLineId // ignore: cast_nullable_to_non_nullable
as int?,privateKey: freezed == privateKey ? _self.privateKey : privateKey // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}

}


/// Adds pattern-matching-related methods to [PanelReality].
extension PanelRealityPatterns on PanelReality {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _PanelReality value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _PanelReality() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _PanelReality value)  $default,){
final _that = this;
switch (_that) {
case _PanelReality():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _PanelReality value)?  $default,){
final _that = this;
switch (_that) {
case _PanelReality() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String publicKey,  String shortId,  String serverName,  List<String> shortIds,  List<String> serverNames,  String target, @JsonKey(includeIfNull: false)  int? targetLineId, @JsonKey(includeIfNull: false)  String? privateKey)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _PanelReality() when $default != null:
return $default(_that.publicKey,_that.shortId,_that.serverName,_that.shortIds,_that.serverNames,_that.target,_that.targetLineId,_that.privateKey);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String publicKey,  String shortId,  String serverName,  List<String> shortIds,  List<String> serverNames,  String target, @JsonKey(includeIfNull: false)  int? targetLineId, @JsonKey(includeIfNull: false)  String? privateKey)  $default,) {final _that = this;
switch (_that) {
case _PanelReality():
return $default(_that.publicKey,_that.shortId,_that.serverName,_that.shortIds,_that.serverNames,_that.target,_that.targetLineId,_that.privateKey);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String publicKey,  String shortId,  String serverName,  List<String> shortIds,  List<String> serverNames,  String target, @JsonKey(includeIfNull: false)  int? targetLineId, @JsonKey(includeIfNull: false)  String? privateKey)?  $default,) {final _that = this;
switch (_that) {
case _PanelReality() when $default != null:
return $default(_that.publicKey,_that.shortId,_that.serverName,_that.shortIds,_that.serverNames,_that.target,_that.targetLineId,_that.privateKey);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _PanelReality implements PanelReality {
  const _PanelReality({this.publicKey = '', this.shortId = '', this.serverName = '',  List<String> shortIds = const [],  List<String> serverNames = const [], this.target = '', @JsonKey(includeIfNull: false) this.targetLineId, @JsonKey(includeIfNull: false) this.privateKey}): _shortIds = shortIds,_serverNames = serverNames;
  factory _PanelReality.fromJson(Map<String, dynamic> json) => _$PanelRealityFromJson(json);

@override@JsonKey() final  String publicKey;
@override@JsonKey() final  String shortId;
@override@JsonKey() final  String serverName;
 final  List<String> _shortIds;
@override@JsonKey() List<String> get shortIds {
  if (_shortIds is EqualUnmodifiableListView) return _shortIds;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_shortIds);
}

 final  List<String> _serverNames;
@override@JsonKey() List<String> get serverNames {
  if (_serverNames is EqualUnmodifiableListView) return _serverNames;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_serverNames);
}

@override@JsonKey() final  String target;
@override@JsonKey(includeIfNull: false) final  int? targetLineId;
@override@JsonKey(includeIfNull: false) final  String? privateKey;

/// Create a copy of PanelReality
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PanelRealityCopyWith<_PanelReality> get copyWith => __$PanelRealityCopyWithImpl<_PanelReality>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$PanelRealityToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _PanelReality&&(identical(other.publicKey, publicKey) || other.publicKey == publicKey)&&(identical(other.shortId, shortId) || other.shortId == shortId)&&(identical(other.serverName, serverName) || other.serverName == serverName)&&const DeepCollectionEquality().equals(other.shortIds, _shortIds)&&const DeepCollectionEquality().equals(other.serverNames, _serverNames)&&(identical(other.target, target) || other.target == target)&&(identical(other.targetLineId, targetLineId) || other.targetLineId == targetLineId)&&(identical(other.privateKey, privateKey) || other.privateKey == privateKey));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,publicKey,shortId,serverName,const DeepCollectionEquality().hash(_shortIds),const DeepCollectionEquality().hash(_serverNames),target,targetLineId,privateKey);
}

@override
String toString() {
    return 'PanelReality(publicKey: $publicKey, shortId: $shortId, serverName: $serverName, shortIds: $shortIds, serverNames: $serverNames, target: $target, targetLineId: $targetLineId, privateKey: $privateKey)';
}


}

/// @nodoc
abstract mixin class _$PanelRealityCopyWith<$Res> implements $PanelRealityCopyWith<$Res> {
  factory _$PanelRealityCopyWith(_PanelReality value, $Res Function(_PanelReality) _then) = __$PanelRealityCopyWithImpl;
@override @useResult
$Res call({
 String publicKey, String shortId, String serverName, List<String> shortIds, List<String> serverNames, String target,@JsonKey(includeIfNull: false) int? targetLineId,@JsonKey(includeIfNull: false) String? privateKey
});




}
/// @nodoc
class __$PanelRealityCopyWithImpl<$Res>
    implements _$PanelRealityCopyWith<$Res> {
  __$PanelRealityCopyWithImpl(this._self, this._then);

  final _PanelReality _self;
  final $Res Function(_PanelReality) _then;

/// Create a copy of PanelReality
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? publicKey = null,Object? shortId = null,Object? serverName = null,Object? shortIds = null,Object? serverNames = null,Object? target = null,Object? targetLineId = freezed,Object? privateKey = freezed,}) {
  return _then(_PanelReality(
publicKey: null == publicKey ? _self.publicKey : publicKey // ignore: cast_nullable_to_non_nullable
as String,shortId: null == shortId ? _self.shortId : shortId // ignore: cast_nullable_to_non_nullable
as String,serverName: null == serverName ? _self.serverName : serverName // ignore: cast_nullable_to_non_nullable
as String,shortIds: null == shortIds ? _self._shortIds : shortIds // ignore: cast_nullable_to_non_nullable
as List<String>,serverNames: null == serverNames ? _self._serverNames : serverNames // ignore: cast_nullable_to_non_nullable
as List<String>,target: null == target ? _self.target : target // ignore: cast_nullable_to_non_nullable
as String,targetLineId: freezed == targetLineId ? _self.targetLineId : targetLineId // ignore: cast_nullable_to_non_nullable
as int?,privateKey: freezed == privateKey ? _self.privateKey : privateKey // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}


}


/// @nodoc
mixin _$PanelXhttp {

 String get path; String get domain; String get security; String get certFile; String get keyFile;
/// Create a copy of PanelXhttp
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PanelXhttpCopyWith<PanelXhttp> get copyWith => _$PanelXhttpCopyWithImpl<PanelXhttp>(this as PanelXhttp, _$identity);

  /// Serializes this PanelXhttp to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as PanelXhttp;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is PanelXhttp&&(identical(other.path, _this.path) || other.path == _this.path)&&(identical(other.domain, _this.domain) || other.domain == _this.domain)&&(identical(other.security, _this.security) || other.security == _this.security)&&(identical(other.certFile, _this.certFile) || other.certFile == _this.certFile)&&(identical(other.keyFile, _this.keyFile) || other.keyFile == _this.keyFile));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as PanelXhttp;
  return Object.hash(runtimeType,_this.path,_this.domain,_this.security,_this.certFile,_this.keyFile);
}

@override
String toString() {
  final _this = this as PanelXhttp;
  return 'PanelXhttp(path: ${_this.path}, domain: ${_this.domain}, security: ${_this.security}, certFile: ${_this.certFile}, keyFile: ${_this.keyFile})';
}


}

/// @nodoc
abstract mixin class $PanelXhttpCopyWith<$Res>  {
  factory $PanelXhttpCopyWith(PanelXhttp value, $Res Function(PanelXhttp) _then) = _$PanelXhttpCopyWithImpl;
@useResult
$Res call({
 String path, String domain, String security, String certFile, String keyFile
});




}
/// @nodoc
class _$PanelXhttpCopyWithImpl<$Res>
    implements $PanelXhttpCopyWith<$Res> {
  _$PanelXhttpCopyWithImpl(this._self, this._then);

  final PanelXhttp _self;
  final $Res Function(PanelXhttp) _then;

/// Create a copy of PanelXhttp
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? path = null,Object? domain = null,Object? security = null,Object? certFile = null,Object? keyFile = null,}) {
  return _then(PanelXhttp(
path: null == path ? _self.path : path // ignore: cast_nullable_to_non_nullable
as String,domain: null == domain ? _self.domain : domain // ignore: cast_nullable_to_non_nullable
as String,security: null == security ? _self.security : security // ignore: cast_nullable_to_non_nullable
as String,certFile: null == certFile ? _self.certFile : certFile // ignore: cast_nullable_to_non_nullable
as String,keyFile: null == keyFile ? _self.keyFile : keyFile // ignore: cast_nullable_to_non_nullable
as String,
  ));
}

}


/// Adds pattern-matching-related methods to [PanelXhttp].
extension PanelXhttpPatterns on PanelXhttp {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _PanelXhttp value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _PanelXhttp() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _PanelXhttp value)  $default,){
final _that = this;
switch (_that) {
case _PanelXhttp():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _PanelXhttp value)?  $default,){
final _that = this;
switch (_that) {
case _PanelXhttp() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String path,  String domain,  String security,  String certFile,  String keyFile)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _PanelXhttp() when $default != null:
return $default(_that.path,_that.domain,_that.security,_that.certFile,_that.keyFile);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String path,  String domain,  String security,  String certFile,  String keyFile)  $default,) {final _that = this;
switch (_that) {
case _PanelXhttp():
return $default(_that.path,_that.domain,_that.security,_that.certFile,_that.keyFile);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String path,  String domain,  String security,  String certFile,  String keyFile)?  $default,) {final _that = this;
switch (_that) {
case _PanelXhttp() when $default != null:
return $default(_that.path,_that.domain,_that.security,_that.certFile,_that.keyFile);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _PanelXhttp implements PanelXhttp {
  const _PanelXhttp({this.path = '', this.domain = '', this.security = 'tls', this.certFile = '', this.keyFile = ''});
  factory _PanelXhttp.fromJson(Map<String, dynamic> json) => _$PanelXhttpFromJson(json);

@override@JsonKey() final  String path;
@override@JsonKey() final  String domain;
@override@JsonKey() final  String security;
@override@JsonKey() final  String certFile;
@override@JsonKey() final  String keyFile;

/// Create a copy of PanelXhttp
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PanelXhttpCopyWith<_PanelXhttp> get copyWith => __$PanelXhttpCopyWithImpl<_PanelXhttp>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$PanelXhttpToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _PanelXhttp&&(identical(other.path, path) || other.path == path)&&(identical(other.domain, domain) || other.domain == domain)&&(identical(other.security, security) || other.security == security)&&(identical(other.certFile, certFile) || other.certFile == certFile)&&(identical(other.keyFile, keyFile) || other.keyFile == keyFile));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,path,domain,security,certFile,keyFile);
}

@override
String toString() {
    return 'PanelXhttp(path: $path, domain: $domain, security: $security, certFile: $certFile, keyFile: $keyFile)';
}


}

/// @nodoc
abstract mixin class _$PanelXhttpCopyWith<$Res> implements $PanelXhttpCopyWith<$Res> {
  factory _$PanelXhttpCopyWith(_PanelXhttp value, $Res Function(_PanelXhttp) _then) = __$PanelXhttpCopyWithImpl;
@override @useResult
$Res call({
 String path, String domain, String security, String certFile, String keyFile
});




}
/// @nodoc
class __$PanelXhttpCopyWithImpl<$Res>
    implements _$PanelXhttpCopyWith<$Res> {
  __$PanelXhttpCopyWithImpl(this._self, this._then);

  final _PanelXhttp _self;
  final $Res Function(_PanelXhttp) _then;

/// Create a copy of PanelXhttp
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? path = null,Object? domain = null,Object? security = null,Object? certFile = null,Object? keyFile = null,}) {
  return _then(_PanelXhttp(
path: null == path ? _self.path : path // ignore: cast_nullable_to_non_nullable
as String,domain: null == domain ? _self.domain : domain // ignore: cast_nullable_to_non_nullable
as String,security: null == security ? _self.security : security // ignore: cast_nullable_to_non_nullable
as String,certFile: null == certFile ? _self.certFile : certFile // ignore: cast_nullable_to_non_nullable
as String,keyFile: null == keyFile ? _self.keyFile : keyFile // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}


/// @nodoc
mixin _$PanelHysteria2 {

 String get domain; String get certFile; String get keyFile; String get obfsPassword;@JsonKey(includeIfNull: false) bool? get autoCert;
/// Create a copy of PanelHysteria2
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PanelHysteria2CopyWith<PanelHysteria2> get copyWith => _$PanelHysteria2CopyWithImpl<PanelHysteria2>(this as PanelHysteria2, _$identity);

  /// Serializes this PanelHysteria2 to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as PanelHysteria2;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is PanelHysteria2&&(identical(other.domain, _this.domain) || other.domain == _this.domain)&&(identical(other.certFile, _this.certFile) || other.certFile == _this.certFile)&&(identical(other.keyFile, _this.keyFile) || other.keyFile == _this.keyFile)&&(identical(other.obfsPassword, _this.obfsPassword) || other.obfsPassword == _this.obfsPassword)&&(identical(other.autoCert, _this.autoCert) || other.autoCert == _this.autoCert));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as PanelHysteria2;
  return Object.hash(runtimeType,_this.domain,_this.certFile,_this.keyFile,_this.obfsPassword,_this.autoCert);
}

@override
String toString() {
  final _this = this as PanelHysteria2;
  return 'PanelHysteria2(domain: ${_this.domain}, certFile: ${_this.certFile}, keyFile: ${_this.keyFile}, obfsPassword: ${_this.obfsPassword}, autoCert: ${_this.autoCert})';
}


}

/// @nodoc
abstract mixin class $PanelHysteria2CopyWith<$Res>  {
  factory $PanelHysteria2CopyWith(PanelHysteria2 value, $Res Function(PanelHysteria2) _then) = _$PanelHysteria2CopyWithImpl;
@useResult
$Res call({
 String domain, String certFile, String keyFile, String obfsPassword,@JsonKey(includeIfNull: false) bool? autoCert
});




}
/// @nodoc
class _$PanelHysteria2CopyWithImpl<$Res>
    implements $PanelHysteria2CopyWith<$Res> {
  _$PanelHysteria2CopyWithImpl(this._self, this._then);

  final PanelHysteria2 _self;
  final $Res Function(PanelHysteria2) _then;

/// Create a copy of PanelHysteria2
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? domain = null,Object? certFile = null,Object? keyFile = null,Object? obfsPassword = null,Object? autoCert = freezed,}) {
  return _then(PanelHysteria2(
domain: null == domain ? _self.domain : domain // ignore: cast_nullable_to_non_nullable
as String,certFile: null == certFile ? _self.certFile : certFile // ignore: cast_nullable_to_non_nullable
as String,keyFile: null == keyFile ? _self.keyFile : keyFile // ignore: cast_nullable_to_non_nullable
as String,obfsPassword: null == obfsPassword ? _self.obfsPassword : obfsPassword // ignore: cast_nullable_to_non_nullable
as String,autoCert: freezed == autoCert ? _self.autoCert : autoCert // ignore: cast_nullable_to_non_nullable
as bool?,
  ));
}

}


/// Adds pattern-matching-related methods to [PanelHysteria2].
extension PanelHysteria2Patterns on PanelHysteria2 {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _PanelHysteria2 value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _PanelHysteria2() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _PanelHysteria2 value)  $default,){
final _that = this;
switch (_that) {
case _PanelHysteria2():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _PanelHysteria2 value)?  $default,){
final _that = this;
switch (_that) {
case _PanelHysteria2() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String domain,  String certFile,  String keyFile,  String obfsPassword, @JsonKey(includeIfNull: false)  bool? autoCert)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _PanelHysteria2() when $default != null:
return $default(_that.domain,_that.certFile,_that.keyFile,_that.obfsPassword,_that.autoCert);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String domain,  String certFile,  String keyFile,  String obfsPassword, @JsonKey(includeIfNull: false)  bool? autoCert)  $default,) {final _that = this;
switch (_that) {
case _PanelHysteria2():
return $default(_that.domain,_that.certFile,_that.keyFile,_that.obfsPassword,_that.autoCert);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String domain,  String certFile,  String keyFile,  String obfsPassword, @JsonKey(includeIfNull: false)  bool? autoCert)?  $default,) {final _that = this;
switch (_that) {
case _PanelHysteria2() when $default != null:
return $default(_that.domain,_that.certFile,_that.keyFile,_that.obfsPassword,_that.autoCert);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _PanelHysteria2 implements PanelHysteria2 {
  const _PanelHysteria2({this.domain = '', this.certFile = '', this.keyFile = '', this.obfsPassword = '', @JsonKey(includeIfNull: false) this.autoCert});
  factory _PanelHysteria2.fromJson(Map<String, dynamic> json) => _$PanelHysteria2FromJson(json);

@override@JsonKey() final  String domain;
@override@JsonKey() final  String certFile;
@override@JsonKey() final  String keyFile;
@override@JsonKey() final  String obfsPassword;
@override@JsonKey(includeIfNull: false) final  bool? autoCert;

/// Create a copy of PanelHysteria2
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PanelHysteria2CopyWith<_PanelHysteria2> get copyWith => __$PanelHysteria2CopyWithImpl<_PanelHysteria2>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$PanelHysteria2ToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _PanelHysteria2&&(identical(other.domain, domain) || other.domain == domain)&&(identical(other.certFile, certFile) || other.certFile == certFile)&&(identical(other.keyFile, keyFile) || other.keyFile == keyFile)&&(identical(other.obfsPassword, obfsPassword) || other.obfsPassword == obfsPassword)&&(identical(other.autoCert, autoCert) || other.autoCert == autoCert));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,domain,certFile,keyFile,obfsPassword,autoCert);
}

@override
String toString() {
    return 'PanelHysteria2(domain: $domain, certFile: $certFile, keyFile: $keyFile, obfsPassword: $obfsPassword, autoCert: $autoCert)';
}


}

/// @nodoc
abstract mixin class _$PanelHysteria2CopyWith<$Res> implements $PanelHysteria2CopyWith<$Res> {
  factory _$PanelHysteria2CopyWith(_PanelHysteria2 value, $Res Function(_PanelHysteria2) _then) = __$PanelHysteria2CopyWithImpl;
@override @useResult
$Res call({
 String domain, String certFile, String keyFile, String obfsPassword,@JsonKey(includeIfNull: false) bool? autoCert
});




}
/// @nodoc
class __$PanelHysteria2CopyWithImpl<$Res>
    implements _$PanelHysteria2CopyWith<$Res> {
  __$PanelHysteria2CopyWithImpl(this._self, this._then);

  final _PanelHysteria2 _self;
  final $Res Function(_PanelHysteria2) _then;

/// Create a copy of PanelHysteria2
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? domain = null,Object? certFile = null,Object? keyFile = null,Object? obfsPassword = null,Object? autoCert = freezed,}) {
  return _then(_PanelHysteria2(
domain: null == domain ? _self.domain : domain // ignore: cast_nullable_to_non_nullable
as String,certFile: null == certFile ? _self.certFile : certFile // ignore: cast_nullable_to_non_nullable
as String,keyFile: null == keyFile ? _self.keyFile : keyFile // ignore: cast_nullable_to_non_nullable
as String,obfsPassword: null == obfsPassword ? _self.obfsPassword : obfsPassword // ignore: cast_nullable_to_non_nullable
as String,autoCert: freezed == autoCert ? _self.autoCert : autoCert // ignore: cast_nullable_to_non_nullable
as bool?,
  ));
}


}


/// @nodoc
mixin _$PanelNaive {

 String get domain; String get certFile; String get keyFile; String get cover;@JsonKey(includeIfNull: false) bool? get autoCert;@JsonKey(includeIfNull: false) int? get frontLineId;
/// Create a copy of PanelNaive
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PanelNaiveCopyWith<PanelNaive> get copyWith => _$PanelNaiveCopyWithImpl<PanelNaive>(this as PanelNaive, _$identity);

  /// Serializes this PanelNaive to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as PanelNaive;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is PanelNaive&&(identical(other.domain, _this.domain) || other.domain == _this.domain)&&(identical(other.certFile, _this.certFile) || other.certFile == _this.certFile)&&(identical(other.keyFile, _this.keyFile) || other.keyFile == _this.keyFile)&&(identical(other.cover, _this.cover) || other.cover == _this.cover)&&(identical(other.autoCert, _this.autoCert) || other.autoCert == _this.autoCert)&&(identical(other.frontLineId, _this.frontLineId) || other.frontLineId == _this.frontLineId));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as PanelNaive;
  return Object.hash(runtimeType,_this.domain,_this.certFile,_this.keyFile,_this.cover,_this.autoCert,_this.frontLineId);
}

@override
String toString() {
  final _this = this as PanelNaive;
  return 'PanelNaive(domain: ${_this.domain}, certFile: ${_this.certFile}, keyFile: ${_this.keyFile}, cover: ${_this.cover}, autoCert: ${_this.autoCert}, frontLineId: ${_this.frontLineId})';
}


}

/// @nodoc
abstract mixin class $PanelNaiveCopyWith<$Res>  {
  factory $PanelNaiveCopyWith(PanelNaive value, $Res Function(PanelNaive) _then) = _$PanelNaiveCopyWithImpl;
@useResult
$Res call({
 String domain, String certFile, String keyFile, String cover,@JsonKey(includeIfNull: false) bool? autoCert,@JsonKey(includeIfNull: false) int? frontLineId
});




}
/// @nodoc
class _$PanelNaiveCopyWithImpl<$Res>
    implements $PanelNaiveCopyWith<$Res> {
  _$PanelNaiveCopyWithImpl(this._self, this._then);

  final PanelNaive _self;
  final $Res Function(PanelNaive) _then;

/// Create a copy of PanelNaive
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? domain = null,Object? certFile = null,Object? keyFile = null,Object? cover = null,Object? autoCert = freezed,Object? frontLineId = freezed,}) {
  return _then(PanelNaive(
domain: null == domain ? _self.domain : domain // ignore: cast_nullable_to_non_nullable
as String,certFile: null == certFile ? _self.certFile : certFile // ignore: cast_nullable_to_non_nullable
as String,keyFile: null == keyFile ? _self.keyFile : keyFile // ignore: cast_nullable_to_non_nullable
as String,cover: null == cover ? _self.cover : cover // ignore: cast_nullable_to_non_nullable
as String,autoCert: freezed == autoCert ? _self.autoCert : autoCert // ignore: cast_nullable_to_non_nullable
as bool?,frontLineId: freezed == frontLineId ? _self.frontLineId : frontLineId // ignore: cast_nullable_to_non_nullable
as int?,
  ));
}

}


/// Adds pattern-matching-related methods to [PanelNaive].
extension PanelNaivePatterns on PanelNaive {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _PanelNaive value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _PanelNaive() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _PanelNaive value)  $default,){
final _that = this;
switch (_that) {
case _PanelNaive():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _PanelNaive value)?  $default,){
final _that = this;
switch (_that) {
case _PanelNaive() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String domain,  String certFile,  String keyFile,  String cover, @JsonKey(includeIfNull: false)  bool? autoCert, @JsonKey(includeIfNull: false)  int? frontLineId)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _PanelNaive() when $default != null:
return $default(_that.domain,_that.certFile,_that.keyFile,_that.cover,_that.autoCert,_that.frontLineId);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String domain,  String certFile,  String keyFile,  String cover, @JsonKey(includeIfNull: false)  bool? autoCert, @JsonKey(includeIfNull: false)  int? frontLineId)  $default,) {final _that = this;
switch (_that) {
case _PanelNaive():
return $default(_that.domain,_that.certFile,_that.keyFile,_that.cover,_that.autoCert,_that.frontLineId);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String domain,  String certFile,  String keyFile,  String cover, @JsonKey(includeIfNull: false)  bool? autoCert, @JsonKey(includeIfNull: false)  int? frontLineId)?  $default,) {final _that = this;
switch (_that) {
case _PanelNaive() when $default != null:
return $default(_that.domain,_that.certFile,_that.keyFile,_that.cover,_that.autoCert,_that.frontLineId);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _PanelNaive implements PanelNaive {
  const _PanelNaive({this.domain = '', this.certFile = '', this.keyFile = '', this.cover = '', @JsonKey(includeIfNull: false) this.autoCert, @JsonKey(includeIfNull: false) this.frontLineId});
  factory _PanelNaive.fromJson(Map<String, dynamic> json) => _$PanelNaiveFromJson(json);

@override@JsonKey() final  String domain;
@override@JsonKey() final  String certFile;
@override@JsonKey() final  String keyFile;
@override@JsonKey() final  String cover;
@override@JsonKey(includeIfNull: false) final  bool? autoCert;
@override@JsonKey(includeIfNull: false) final  int? frontLineId;

/// Create a copy of PanelNaive
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PanelNaiveCopyWith<_PanelNaive> get copyWith => __$PanelNaiveCopyWithImpl<_PanelNaive>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$PanelNaiveToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _PanelNaive&&(identical(other.domain, domain) || other.domain == domain)&&(identical(other.certFile, certFile) || other.certFile == certFile)&&(identical(other.keyFile, keyFile) || other.keyFile == keyFile)&&(identical(other.cover, cover) || other.cover == cover)&&(identical(other.autoCert, autoCert) || other.autoCert == autoCert)&&(identical(other.frontLineId, frontLineId) || other.frontLineId == frontLineId));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,domain,certFile,keyFile,cover,autoCert,frontLineId);
}

@override
String toString() {
    return 'PanelNaive(domain: $domain, certFile: $certFile, keyFile: $keyFile, cover: $cover, autoCert: $autoCert, frontLineId: $frontLineId)';
}


}

/// @nodoc
abstract mixin class _$PanelNaiveCopyWith<$Res> implements $PanelNaiveCopyWith<$Res> {
  factory _$PanelNaiveCopyWith(_PanelNaive value, $Res Function(_PanelNaive) _then) = __$PanelNaiveCopyWithImpl;
@override @useResult
$Res call({
 String domain, String certFile, String keyFile, String cover,@JsonKey(includeIfNull: false) bool? autoCert,@JsonKey(includeIfNull: false) int? frontLineId
});




}
/// @nodoc
class __$PanelNaiveCopyWithImpl<$Res>
    implements _$PanelNaiveCopyWith<$Res> {
  __$PanelNaiveCopyWithImpl(this._self, this._then);

  final _PanelNaive _self;
  final $Res Function(_PanelNaive) _then;

/// Create a copy of PanelNaive
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? domain = null,Object? certFile = null,Object? keyFile = null,Object? cover = null,Object? autoCert = freezed,Object? frontLineId = freezed,}) {
  return _then(_PanelNaive(
domain: null == domain ? _self.domain : domain // ignore: cast_nullable_to_non_nullable
as String,certFile: null == certFile ? _self.certFile : certFile // ignore: cast_nullable_to_non_nullable
as String,keyFile: null == keyFile ? _self.keyFile : keyFile // ignore: cast_nullable_to_non_nullable
as String,cover: null == cover ? _self.cover : cover // ignore: cast_nullable_to_non_nullable
as String,autoCert: freezed == autoCert ? _self.autoCert : autoCert // ignore: cast_nullable_to_non_nullable
as bool?,frontLineId: freezed == frontLineId ? _self.frontLineId : frontLineId // ignore: cast_nullable_to_non_nullable
as int?,
  ));
}


}


/// @nodoc
mixin _$PanelForward {

 String get host; int get port; String get network; List<String> get sources;
/// Create a copy of PanelForward
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PanelForwardCopyWith<PanelForward> get copyWith => _$PanelForwardCopyWithImpl<PanelForward>(this as PanelForward, _$identity);

  /// Serializes this PanelForward to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as PanelForward;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is PanelForward&&(identical(other.host, _this.host) || other.host == _this.host)&&(identical(other.port, _this.port) || other.port == _this.port)&&(identical(other.network, _this.network) || other.network == _this.network)&&const DeepCollectionEquality().equals(other.sources, _this.sources));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as PanelForward;
  return Object.hash(runtimeType,_this.host,_this.port,_this.network,const DeepCollectionEquality().hash(_this.sources));
}

@override
String toString() {
  final _this = this as PanelForward;
  return 'PanelForward(host: ${_this.host}, port: ${_this.port}, network: ${_this.network}, sources: ${_this.sources})';
}


}

/// @nodoc
abstract mixin class $PanelForwardCopyWith<$Res>  {
  factory $PanelForwardCopyWith(PanelForward value, $Res Function(PanelForward) _then) = _$PanelForwardCopyWithImpl;
@useResult
$Res call({
 String host, int port, String network, List<String> sources
});




}
/// @nodoc
class _$PanelForwardCopyWithImpl<$Res>
    implements $PanelForwardCopyWith<$Res> {
  _$PanelForwardCopyWithImpl(this._self, this._then);

  final PanelForward _self;
  final $Res Function(PanelForward) _then;

/// Create a copy of PanelForward
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? host = null,Object? port = null,Object? network = null,Object? sources = null,}) {
  return _then(PanelForward(
host: null == host ? _self.host : host // ignore: cast_nullable_to_non_nullable
as String,port: null == port ? _self.port : port // ignore: cast_nullable_to_non_nullable
as int,network: null == network ? _self.network : network // ignore: cast_nullable_to_non_nullable
as String,sources: null == sources ? _self.sources : sources // ignore: cast_nullable_to_non_nullable
as List<String>,
  ));
}

}


/// Adds pattern-matching-related methods to [PanelForward].
extension PanelForwardPatterns on PanelForward {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _PanelForward value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _PanelForward() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _PanelForward value)  $default,){
final _that = this;
switch (_that) {
case _PanelForward():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _PanelForward value)?  $default,){
final _that = this;
switch (_that) {
case _PanelForward() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String host,  int port,  String network,  List<String> sources)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _PanelForward() when $default != null:
return $default(_that.host,_that.port,_that.network,_that.sources);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String host,  int port,  String network,  List<String> sources)  $default,) {final _that = this;
switch (_that) {
case _PanelForward():
return $default(_that.host,_that.port,_that.network,_that.sources);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String host,  int port,  String network,  List<String> sources)?  $default,) {final _that = this;
switch (_that) {
case _PanelForward() when $default != null:
return $default(_that.host,_that.port,_that.network,_that.sources);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _PanelForward implements PanelForward {
  const _PanelForward({this.host = '', this.port = 0, this.network = 'tcp',  List<String> sources = const []}): _sources = sources;
  factory _PanelForward.fromJson(Map<String, dynamic> json) => _$PanelForwardFromJson(json);

@override@JsonKey() final  String host;
@override@JsonKey() final  int port;
@override@JsonKey() final  String network;
 final  List<String> _sources;
@override@JsonKey() List<String> get sources {
  if (_sources is EqualUnmodifiableListView) return _sources;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_sources);
}


/// Create a copy of PanelForward
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PanelForwardCopyWith<_PanelForward> get copyWith => __$PanelForwardCopyWithImpl<_PanelForward>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$PanelForwardToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _PanelForward&&(identical(other.host, host) || other.host == host)&&(identical(other.port, port) || other.port == port)&&(identical(other.network, network) || other.network == network)&&const DeepCollectionEquality().equals(other.sources, _sources));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,host,port,network,const DeepCollectionEquality().hash(_sources));
}

@override
String toString() {
    return 'PanelForward(host: $host, port: $port, network: $network, sources: $sources)';
}


}

/// @nodoc
abstract mixin class _$PanelForwardCopyWith<$Res> implements $PanelForwardCopyWith<$Res> {
  factory _$PanelForwardCopyWith(_PanelForward value, $Res Function(_PanelForward) _then) = __$PanelForwardCopyWithImpl;
@override @useResult
$Res call({
 String host, int port, String network, List<String> sources
});




}
/// @nodoc
class __$PanelForwardCopyWithImpl<$Res>
    implements _$PanelForwardCopyWith<$Res> {
  __$PanelForwardCopyWithImpl(this._self, this._then);

  final _PanelForward _self;
  final $Res Function(_PanelForward) _then;

/// Create a copy of PanelForward
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? host = null,Object? port = null,Object? network = null,Object? sources = null,}) {
  return _then(_PanelForward(
host: null == host ? _self.host : host // ignore: cast_nullable_to_non_nullable
as String,port: null == port ? _self.port : port // ignore: cast_nullable_to_non_nullable
as int,network: null == network ? _self.network : network // ignore: cast_nullable_to_non_nullable
as String,sources: null == sources ? _self._sources : sources // ignore: cast_nullable_to_non_nullable
as List<String>,
  ));
}


}


/// @nodoc
mixin _$PanelShadowsocks {

 String get method;@JsonKey(includeIfNull: false) bool? get matchRtt;
/// Create a copy of PanelShadowsocks
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PanelShadowsocksCopyWith<PanelShadowsocks> get copyWith => _$PanelShadowsocksCopyWithImpl<PanelShadowsocks>(this as PanelShadowsocks, _$identity);

  /// Serializes this PanelShadowsocks to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as PanelShadowsocks;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is PanelShadowsocks&&(identical(other.method, _this.method) || other.method == _this.method)&&(identical(other.matchRtt, _this.matchRtt) || other.matchRtt == _this.matchRtt));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as PanelShadowsocks;
  return Object.hash(runtimeType,_this.method,_this.matchRtt);
}

@override
String toString() {
  final _this = this as PanelShadowsocks;
  return 'PanelShadowsocks(method: ${_this.method}, matchRtt: ${_this.matchRtt})';
}


}

/// @nodoc
abstract mixin class $PanelShadowsocksCopyWith<$Res>  {
  factory $PanelShadowsocksCopyWith(PanelShadowsocks value, $Res Function(PanelShadowsocks) _then) = _$PanelShadowsocksCopyWithImpl;
@useResult
$Res call({
 String method,@JsonKey(includeIfNull: false) bool? matchRtt
});




}
/// @nodoc
class _$PanelShadowsocksCopyWithImpl<$Res>
    implements $PanelShadowsocksCopyWith<$Res> {
  _$PanelShadowsocksCopyWithImpl(this._self, this._then);

  final PanelShadowsocks _self;
  final $Res Function(PanelShadowsocks) _then;

/// Create a copy of PanelShadowsocks
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? method = null,Object? matchRtt = freezed,}) {
  return _then(PanelShadowsocks(
method: null == method ? _self.method : method // ignore: cast_nullable_to_non_nullable
as String,matchRtt: freezed == matchRtt ? _self.matchRtt : matchRtt // ignore: cast_nullable_to_non_nullable
as bool?,
  ));
}

}


/// Adds pattern-matching-related methods to [PanelShadowsocks].
extension PanelShadowsocksPatterns on PanelShadowsocks {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _PanelShadowsocks value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _PanelShadowsocks() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _PanelShadowsocks value)  $default,){
final _that = this;
switch (_that) {
case _PanelShadowsocks():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _PanelShadowsocks value)?  $default,){
final _that = this;
switch (_that) {
case _PanelShadowsocks() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String method, @JsonKey(includeIfNull: false)  bool? matchRtt)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _PanelShadowsocks() when $default != null:
return $default(_that.method,_that.matchRtt);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String method, @JsonKey(includeIfNull: false)  bool? matchRtt)  $default,) {final _that = this;
switch (_that) {
case _PanelShadowsocks():
return $default(_that.method,_that.matchRtt);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String method, @JsonKey(includeIfNull: false)  bool? matchRtt)?  $default,) {final _that = this;
switch (_that) {
case _PanelShadowsocks() when $default != null:
return $default(_that.method,_that.matchRtt);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _PanelShadowsocks implements PanelShadowsocks {
  const _PanelShadowsocks({this.method = '', @JsonKey(includeIfNull: false) this.matchRtt});
  factory _PanelShadowsocks.fromJson(Map<String, dynamic> json) => _$PanelShadowsocksFromJson(json);

@override@JsonKey() final  String method;
@override@JsonKey(includeIfNull: false) final  bool? matchRtt;

/// Create a copy of PanelShadowsocks
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PanelShadowsocksCopyWith<_PanelShadowsocks> get copyWith => __$PanelShadowsocksCopyWithImpl<_PanelShadowsocks>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$PanelShadowsocksToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _PanelShadowsocks&&(identical(other.method, method) || other.method == method)&&(identical(other.matchRtt, matchRtt) || other.matchRtt == matchRtt));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,method,matchRtt);
}

@override
String toString() {
    return 'PanelShadowsocks(method: $method, matchRtt: $matchRtt)';
}


}

/// @nodoc
abstract mixin class _$PanelShadowsocksCopyWith<$Res> implements $PanelShadowsocksCopyWith<$Res> {
  factory _$PanelShadowsocksCopyWith(_PanelShadowsocks value, $Res Function(_PanelShadowsocks) _then) = __$PanelShadowsocksCopyWithImpl;
@override @useResult
$Res call({
 String method,@JsonKey(includeIfNull: false) bool? matchRtt
});




}
/// @nodoc
class __$PanelShadowsocksCopyWithImpl<$Res>
    implements _$PanelShadowsocksCopyWith<$Res> {
  __$PanelShadowsocksCopyWithImpl(this._self, this._then);

  final _PanelShadowsocks _self;
  final $Res Function(_PanelShadowsocks) _then;

/// Create a copy of PanelShadowsocks
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? method = null,Object? matchRtt = freezed,}) {
  return _then(_PanelShadowsocks(
method: null == method ? _self.method : method // ignore: cast_nullable_to_non_nullable
as String,matchRtt: freezed == matchRtt ? _self.matchRtt : matchRtt // ignore: cast_nullable_to_non_nullable
as bool?,
  ));
}


}


/// @nodoc
mixin _$PanelLine {

 int get id; String get name; String get protocol; int get port; bool get enabled; String get host; String get listen; DateTime? get createdAt; int? get exitId; String get firewall; PanelReality? get reality; PanelXhttp? get xhttp; PanelHysteria2? get hysteria2; PanelNaive? get naive; PanelForward? get forward; PanelShadowsocks? get shadowsocks;
/// Create a copy of PanelLine
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PanelLineCopyWith<PanelLine> get copyWith => _$PanelLineCopyWithImpl<PanelLine>(this as PanelLine, _$identity);

  /// Serializes this PanelLine to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as PanelLine;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is PanelLine&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.name, _this.name) || other.name == _this.name)&&(identical(other.protocol, _this.protocol) || other.protocol == _this.protocol)&&(identical(other.port, _this.port) || other.port == _this.port)&&(identical(other.enabled, _this.enabled) || other.enabled == _this.enabled)&&(identical(other.host, _this.host) || other.host == _this.host)&&(identical(other.listen, _this.listen) || other.listen == _this.listen)&&(identical(other.createdAt, _this.createdAt) || other.createdAt == _this.createdAt)&&(identical(other.exitId, _this.exitId) || other.exitId == _this.exitId)&&(identical(other.firewall, _this.firewall) || other.firewall == _this.firewall)&&(identical(other.reality, _this.reality) || other.reality == _this.reality)&&(identical(other.xhttp, _this.xhttp) || other.xhttp == _this.xhttp)&&(identical(other.hysteria2, _this.hysteria2) || other.hysteria2 == _this.hysteria2)&&(identical(other.naive, _this.naive) || other.naive == _this.naive)&&(identical(other.forward, _this.forward) || other.forward == _this.forward)&&(identical(other.shadowsocks, _this.shadowsocks) || other.shadowsocks == _this.shadowsocks));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as PanelLine;
  return Object.hash(runtimeType,_this.id,_this.name,_this.protocol,_this.port,_this.enabled,_this.host,_this.listen,_this.createdAt,_this.exitId,_this.firewall,_this.reality,_this.xhttp,_this.hysteria2,_this.naive,_this.forward,_this.shadowsocks);
}

@override
String toString() {
  final _this = this as PanelLine;
  return 'PanelLine(id: ${_this.id}, name: ${_this.name}, protocol: ${_this.protocol}, port: ${_this.port}, enabled: ${_this.enabled}, host: ${_this.host}, listen: ${_this.listen}, createdAt: ${_this.createdAt}, exitId: ${_this.exitId}, firewall: ${_this.firewall}, reality: ${_this.reality}, xhttp: ${_this.xhttp}, hysteria2: ${_this.hysteria2}, naive: ${_this.naive}, forward: ${_this.forward}, shadowsocks: ${_this.shadowsocks})';
}


}

/// @nodoc
abstract mixin class $PanelLineCopyWith<$Res>  {
  factory $PanelLineCopyWith(PanelLine value, $Res Function(PanelLine) _then) = _$PanelLineCopyWithImpl;
@useResult
$Res call({
 int id, String name, String protocol, int port, bool enabled, String host, String listen, DateTime? createdAt, int? exitId, String firewall, PanelReality? reality, PanelXhttp? xhttp, PanelHysteria2? hysteria2, PanelNaive? naive, PanelForward? forward, PanelShadowsocks? shadowsocks
});


$PanelRealityCopyWith<$Res>? get reality;$PanelXhttpCopyWith<$Res>? get xhttp;$PanelHysteria2CopyWith<$Res>? get hysteria2;$PanelNaiveCopyWith<$Res>? get naive;$PanelForwardCopyWith<$Res>? get forward;$PanelShadowsocksCopyWith<$Res>? get shadowsocks;

}
/// @nodoc
class _$PanelLineCopyWithImpl<$Res>
    implements $PanelLineCopyWith<$Res> {
  _$PanelLineCopyWithImpl(this._self, this._then);

  final PanelLine _self;
  final $Res Function(PanelLine) _then;

/// Create a copy of PanelLine
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? name = null,Object? protocol = null,Object? port = null,Object? enabled = null,Object? host = null,Object? listen = null,Object? createdAt = freezed,Object? exitId = freezed,Object? firewall = null,Object? reality = freezed,Object? xhttp = freezed,Object? hysteria2 = freezed,Object? naive = freezed,Object? forward = freezed,Object? shadowsocks = freezed,}) {
  return _then(PanelLine(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as int,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,protocol: null == protocol ? _self.protocol : protocol // ignore: cast_nullable_to_non_nullable
as String,port: null == port ? _self.port : port // ignore: cast_nullable_to_non_nullable
as int,enabled: null == enabled ? _self.enabled : enabled // ignore: cast_nullable_to_non_nullable
as bool,host: null == host ? _self.host : host // ignore: cast_nullable_to_non_nullable
as String,listen: null == listen ? _self.listen : listen // ignore: cast_nullable_to_non_nullable
as String,createdAt: freezed == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as DateTime?,exitId: freezed == exitId ? _self.exitId : exitId // ignore: cast_nullable_to_non_nullable
as int?,firewall: null == firewall ? _self.firewall : firewall // ignore: cast_nullable_to_non_nullable
as String,reality: freezed == reality ? _self.reality : reality // ignore: cast_nullable_to_non_nullable
as PanelReality?,xhttp: freezed == xhttp ? _self.xhttp : xhttp // ignore: cast_nullable_to_non_nullable
as PanelXhttp?,hysteria2: freezed == hysteria2 ? _self.hysteria2 : hysteria2 // ignore: cast_nullable_to_non_nullable
as PanelHysteria2?,naive: freezed == naive ? _self.naive : naive // ignore: cast_nullable_to_non_nullable
as PanelNaive?,forward: freezed == forward ? _self.forward : forward // ignore: cast_nullable_to_non_nullable
as PanelForward?,shadowsocks: freezed == shadowsocks ? _self.shadowsocks : shadowsocks // ignore: cast_nullable_to_non_nullable
as PanelShadowsocks?,
  ));
}
/// Create a copy of PanelLine
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$PanelRealityCopyWith<$Res>? get reality {
    if (_self.reality == null) {
    return null;
  }

  return $PanelRealityCopyWith<$Res>(_self.reality!, (value) {
    return _then(_self.copyWith(reality: value));
  });
}/// Create a copy of PanelLine
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$PanelXhttpCopyWith<$Res>? get xhttp {
    if (_self.xhttp == null) {
    return null;
  }

  return $PanelXhttpCopyWith<$Res>(_self.xhttp!, (value) {
    return _then(_self.copyWith(xhttp: value));
  });
}/// Create a copy of PanelLine
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$PanelHysteria2CopyWith<$Res>? get hysteria2 {
    if (_self.hysteria2 == null) {
    return null;
  }

  return $PanelHysteria2CopyWith<$Res>(_self.hysteria2!, (value) {
    return _then(_self.copyWith(hysteria2: value));
  });
}/// Create a copy of PanelLine
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$PanelNaiveCopyWith<$Res>? get naive {
    if (_self.naive == null) {
    return null;
  }

  return $PanelNaiveCopyWith<$Res>(_self.naive!, (value) {
    return _then(_self.copyWith(naive: value));
  });
}/// Create a copy of PanelLine
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$PanelForwardCopyWith<$Res>? get forward {
    if (_self.forward == null) {
    return null;
  }

  return $PanelForwardCopyWith<$Res>(_self.forward!, (value) {
    return _then(_self.copyWith(forward: value));
  });
}/// Create a copy of PanelLine
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$PanelShadowsocksCopyWith<$Res>? get shadowsocks {
    if (_self.shadowsocks == null) {
    return null;
  }

  return $PanelShadowsocksCopyWith<$Res>(_self.shadowsocks!, (value) {
    return _then(_self.copyWith(shadowsocks: value));
  });
}
}


/// Adds pattern-matching-related methods to [PanelLine].
extension PanelLinePatterns on PanelLine {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _PanelLine value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _PanelLine() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _PanelLine value)  $default,){
final _that = this;
switch (_that) {
case _PanelLine():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _PanelLine value)?  $default,){
final _that = this;
switch (_that) {
case _PanelLine() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( int id,  String name,  String protocol,  int port,  bool enabled,  String host,  String listen,  DateTime? createdAt,  int? exitId,  String firewall,  PanelReality? reality,  PanelXhttp? xhttp,  PanelHysteria2? hysteria2,  PanelNaive? naive,  PanelForward? forward,  PanelShadowsocks? shadowsocks)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _PanelLine() when $default != null:
return $default(_that.id,_that.name,_that.protocol,_that.port,_that.enabled,_that.host,_that.listen,_that.createdAt,_that.exitId,_that.firewall,_that.reality,_that.xhttp,_that.hysteria2,_that.naive,_that.forward,_that.shadowsocks);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( int id,  String name,  String protocol,  int port,  bool enabled,  String host,  String listen,  DateTime? createdAt,  int? exitId,  String firewall,  PanelReality? reality,  PanelXhttp? xhttp,  PanelHysteria2? hysteria2,  PanelNaive? naive,  PanelForward? forward,  PanelShadowsocks? shadowsocks)  $default,) {final _that = this;
switch (_that) {
case _PanelLine():
return $default(_that.id,_that.name,_that.protocol,_that.port,_that.enabled,_that.host,_that.listen,_that.createdAt,_that.exitId,_that.firewall,_that.reality,_that.xhttp,_that.hysteria2,_that.naive,_that.forward,_that.shadowsocks);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( int id,  String name,  String protocol,  int port,  bool enabled,  String host,  String listen,  DateTime? createdAt,  int? exitId,  String firewall,  PanelReality? reality,  PanelXhttp? xhttp,  PanelHysteria2? hysteria2,  PanelNaive? naive,  PanelForward? forward,  PanelShadowsocks? shadowsocks)?  $default,) {final _that = this;
switch (_that) {
case _PanelLine() when $default != null:
return $default(_that.id,_that.name,_that.protocol,_that.port,_that.enabled,_that.host,_that.listen,_that.createdAt,_that.exitId,_that.firewall,_that.reality,_that.xhttp,_that.hysteria2,_that.naive,_that.forward,_that.shadowsocks);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _PanelLine implements PanelLine {
  const _PanelLine({required this.id, this.name = '', this.protocol = '', this.port = 0, this.enabled = true, this.host = '', this.listen = '', this.createdAt, this.exitId, this.firewall = '', this.reality, this.xhttp, this.hysteria2, this.naive, this.forward, this.shadowsocks});
  factory _PanelLine.fromJson(Map<String, dynamic> json) => _$PanelLineFromJson(json);

@override final  int id;
@override@JsonKey() final  String name;
@override@JsonKey() final  String protocol;
@override@JsonKey() final  int port;
@override@JsonKey() final  bool enabled;
@override@JsonKey() final  String host;
@override@JsonKey() final  String listen;
@override final  DateTime? createdAt;
@override final  int? exitId;
@override@JsonKey() final  String firewall;
@override final  PanelReality? reality;
@override final  PanelXhttp? xhttp;
@override final  PanelHysteria2? hysteria2;
@override final  PanelNaive? naive;
@override final  PanelForward? forward;
@override final  PanelShadowsocks? shadowsocks;

/// Create a copy of PanelLine
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PanelLineCopyWith<_PanelLine> get copyWith => __$PanelLineCopyWithImpl<_PanelLine>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$PanelLineToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _PanelLine&&(identical(other.id, id) || other.id == id)&&(identical(other.name, name) || other.name == name)&&(identical(other.protocol, protocol) || other.protocol == protocol)&&(identical(other.port, port) || other.port == port)&&(identical(other.enabled, enabled) || other.enabled == enabled)&&(identical(other.host, host) || other.host == host)&&(identical(other.listen, listen) || other.listen == listen)&&(identical(other.createdAt, createdAt) || other.createdAt == createdAt)&&(identical(other.exitId, exitId) || other.exitId == exitId)&&(identical(other.firewall, firewall) || other.firewall == firewall)&&(identical(other.reality, reality) || other.reality == reality)&&(identical(other.xhttp, xhttp) || other.xhttp == xhttp)&&(identical(other.hysteria2, hysteria2) || other.hysteria2 == hysteria2)&&(identical(other.naive, naive) || other.naive == naive)&&(identical(other.forward, forward) || other.forward == forward)&&(identical(other.shadowsocks, shadowsocks) || other.shadowsocks == shadowsocks));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,name,protocol,port,enabled,host,listen,createdAt,exitId,firewall,reality,xhttp,hysteria2,naive,forward,shadowsocks);
}

@override
String toString() {
    return 'PanelLine(id: $id, name: $name, protocol: $protocol, port: $port, enabled: $enabled, host: $host, listen: $listen, createdAt: $createdAt, exitId: $exitId, firewall: $firewall, reality: $reality, xhttp: $xhttp, hysteria2: $hysteria2, naive: $naive, forward: $forward, shadowsocks: $shadowsocks)';
}


}

/// @nodoc
abstract mixin class _$PanelLineCopyWith<$Res> implements $PanelLineCopyWith<$Res> {
  factory _$PanelLineCopyWith(_PanelLine value, $Res Function(_PanelLine) _then) = __$PanelLineCopyWithImpl;
@override @useResult
$Res call({
 int id, String name, String protocol, int port, bool enabled, String host, String listen, DateTime? createdAt, int? exitId, String firewall, PanelReality? reality, PanelXhttp? xhttp, PanelHysteria2? hysteria2, PanelNaive? naive, PanelForward? forward, PanelShadowsocks? shadowsocks
});


@override $PanelRealityCopyWith<$Res>? get reality;@override $PanelXhttpCopyWith<$Res>? get xhttp;@override $PanelHysteria2CopyWith<$Res>? get hysteria2;@override $PanelNaiveCopyWith<$Res>? get naive;@override $PanelForwardCopyWith<$Res>? get forward;@override $PanelShadowsocksCopyWith<$Res>? get shadowsocks;

}
/// @nodoc
class __$PanelLineCopyWithImpl<$Res>
    implements _$PanelLineCopyWith<$Res> {
  __$PanelLineCopyWithImpl(this._self, this._then);

  final _PanelLine _self;
  final $Res Function(_PanelLine) _then;

/// Create a copy of PanelLine
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? name = null,Object? protocol = null,Object? port = null,Object? enabled = null,Object? host = null,Object? listen = null,Object? createdAt = freezed,Object? exitId = freezed,Object? firewall = null,Object? reality = freezed,Object? xhttp = freezed,Object? hysteria2 = freezed,Object? naive = freezed,Object? forward = freezed,Object? shadowsocks = freezed,}) {
  return _then(_PanelLine(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as int,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,protocol: null == protocol ? _self.protocol : protocol // ignore: cast_nullable_to_non_nullable
as String,port: null == port ? _self.port : port // ignore: cast_nullable_to_non_nullable
as int,enabled: null == enabled ? _self.enabled : enabled // ignore: cast_nullable_to_non_nullable
as bool,host: null == host ? _self.host : host // ignore: cast_nullable_to_non_nullable
as String,listen: null == listen ? _self.listen : listen // ignore: cast_nullable_to_non_nullable
as String,createdAt: freezed == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as DateTime?,exitId: freezed == exitId ? _self.exitId : exitId // ignore: cast_nullable_to_non_nullable
as int?,firewall: null == firewall ? _self.firewall : firewall // ignore: cast_nullable_to_non_nullable
as String,reality: freezed == reality ? _self.reality : reality // ignore: cast_nullable_to_non_nullable
as PanelReality?,xhttp: freezed == xhttp ? _self.xhttp : xhttp // ignore: cast_nullable_to_non_nullable
as PanelXhttp?,hysteria2: freezed == hysteria2 ? _self.hysteria2 : hysteria2 // ignore: cast_nullable_to_non_nullable
as PanelHysteria2?,naive: freezed == naive ? _self.naive : naive // ignore: cast_nullable_to_non_nullable
as PanelNaive?,forward: freezed == forward ? _self.forward : forward // ignore: cast_nullable_to_non_nullable
as PanelForward?,shadowsocks: freezed == shadowsocks ? _self.shadowsocks : shadowsocks // ignore: cast_nullable_to_non_nullable
as PanelShadowsocks?,
  ));
}

/// Create a copy of PanelLine
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$PanelRealityCopyWith<$Res>? get reality {
    if (_self.reality == null) {
    return null;
  }

  return $PanelRealityCopyWith<$Res>(_self.reality!, (value) {
    return _then(_self.copyWith(reality: value));
  });
}/// Create a copy of PanelLine
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$PanelXhttpCopyWith<$Res>? get xhttp {
    if (_self.xhttp == null) {
    return null;
  }

  return $PanelXhttpCopyWith<$Res>(_self.xhttp!, (value) {
    return _then(_self.copyWith(xhttp: value));
  });
}/// Create a copy of PanelLine
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$PanelHysteria2CopyWith<$Res>? get hysteria2 {
    if (_self.hysteria2 == null) {
    return null;
  }

  return $PanelHysteria2CopyWith<$Res>(_self.hysteria2!, (value) {
    return _then(_self.copyWith(hysteria2: value));
  });
}/// Create a copy of PanelLine
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$PanelNaiveCopyWith<$Res>? get naive {
    if (_self.naive == null) {
    return null;
  }

  return $PanelNaiveCopyWith<$Res>(_self.naive!, (value) {
    return _then(_self.copyWith(naive: value));
  });
}/// Create a copy of PanelLine
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$PanelForwardCopyWith<$Res>? get forward {
    if (_self.forward == null) {
    return null;
  }

  return $PanelForwardCopyWith<$Res>(_self.forward!, (value) {
    return _then(_self.copyWith(forward: value));
  });
}/// Create a copy of PanelLine
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$PanelShadowsocksCopyWith<$Res>? get shadowsocks {
    if (_self.shadowsocks == null) {
    return null;
  }

  return $PanelShadowsocksCopyWith<$Res>(_self.shadowsocks!, (value) {
    return _then(_self.copyWith(shadowsocks: value));
  });
}
}


/// @nodoc
mixin _$PanelLineInput {

 String get name; String get protocol; int get port; bool get enabled; String get host; String get listen;@JsonKey(includeIfNull: false) PanelReality? get reality;@JsonKey(includeIfNull: false) PanelXhttp? get xhttp;@JsonKey(includeIfNull: false) PanelHysteria2? get hysteria2;@JsonKey(includeIfNull: false) PanelNaive? get naive;@JsonKey(includeIfNull: false) PanelForward? get forward;@JsonKey(includeIfNull: false) PanelShadowsocks? get shadowsocks;
/// Create a copy of PanelLineInput
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PanelLineInputCopyWith<PanelLineInput> get copyWith => _$PanelLineInputCopyWithImpl<PanelLineInput>(this as PanelLineInput, _$identity);

  /// Serializes this PanelLineInput to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as PanelLineInput;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is PanelLineInput&&(identical(other.name, _this.name) || other.name == _this.name)&&(identical(other.protocol, _this.protocol) || other.protocol == _this.protocol)&&(identical(other.port, _this.port) || other.port == _this.port)&&(identical(other.enabled, _this.enabled) || other.enabled == _this.enabled)&&(identical(other.host, _this.host) || other.host == _this.host)&&(identical(other.listen, _this.listen) || other.listen == _this.listen)&&(identical(other.reality, _this.reality) || other.reality == _this.reality)&&(identical(other.xhttp, _this.xhttp) || other.xhttp == _this.xhttp)&&(identical(other.hysteria2, _this.hysteria2) || other.hysteria2 == _this.hysteria2)&&(identical(other.naive, _this.naive) || other.naive == _this.naive)&&(identical(other.forward, _this.forward) || other.forward == _this.forward)&&(identical(other.shadowsocks, _this.shadowsocks) || other.shadowsocks == _this.shadowsocks));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as PanelLineInput;
  return Object.hash(runtimeType,_this.name,_this.protocol,_this.port,_this.enabled,_this.host,_this.listen,_this.reality,_this.xhttp,_this.hysteria2,_this.naive,_this.forward,_this.shadowsocks);
}

@override
String toString() {
  final _this = this as PanelLineInput;
  return 'PanelLineInput(name: ${_this.name}, protocol: ${_this.protocol}, port: ${_this.port}, enabled: ${_this.enabled}, host: ${_this.host}, listen: ${_this.listen}, reality: ${_this.reality}, xhttp: ${_this.xhttp}, hysteria2: ${_this.hysteria2}, naive: ${_this.naive}, forward: ${_this.forward}, shadowsocks: ${_this.shadowsocks})';
}


}

/// @nodoc
abstract mixin class $PanelLineInputCopyWith<$Res>  {
  factory $PanelLineInputCopyWith(PanelLineInput value, $Res Function(PanelLineInput) _then) = _$PanelLineInputCopyWithImpl;
@useResult
$Res call({
 String name, String protocol, int port, bool enabled, String host, String listen,@JsonKey(includeIfNull: false) PanelReality? reality,@JsonKey(includeIfNull: false) PanelXhttp? xhttp,@JsonKey(includeIfNull: false) PanelHysteria2? hysteria2,@JsonKey(includeIfNull: false) PanelNaive? naive,@JsonKey(includeIfNull: false) PanelForward? forward,@JsonKey(includeIfNull: false) PanelShadowsocks? shadowsocks
});


$PanelRealityCopyWith<$Res>? get reality;$PanelXhttpCopyWith<$Res>? get xhttp;$PanelHysteria2CopyWith<$Res>? get hysteria2;$PanelNaiveCopyWith<$Res>? get naive;$PanelForwardCopyWith<$Res>? get forward;$PanelShadowsocksCopyWith<$Res>? get shadowsocks;

}
/// @nodoc
class _$PanelLineInputCopyWithImpl<$Res>
    implements $PanelLineInputCopyWith<$Res> {
  _$PanelLineInputCopyWithImpl(this._self, this._then);

  final PanelLineInput _self;
  final $Res Function(PanelLineInput) _then;

/// Create a copy of PanelLineInput
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? name = null,Object? protocol = null,Object? port = null,Object? enabled = null,Object? host = null,Object? listen = null,Object? reality = freezed,Object? xhttp = freezed,Object? hysteria2 = freezed,Object? naive = freezed,Object? forward = freezed,Object? shadowsocks = freezed,}) {
  return _then(PanelLineInput(
name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,protocol: null == protocol ? _self.protocol : protocol // ignore: cast_nullable_to_non_nullable
as String,port: null == port ? _self.port : port // ignore: cast_nullable_to_non_nullable
as int,enabled: null == enabled ? _self.enabled : enabled // ignore: cast_nullable_to_non_nullable
as bool,host: null == host ? _self.host : host // ignore: cast_nullable_to_non_nullable
as String,listen: null == listen ? _self.listen : listen // ignore: cast_nullable_to_non_nullable
as String,reality: freezed == reality ? _self.reality : reality // ignore: cast_nullable_to_non_nullable
as PanelReality?,xhttp: freezed == xhttp ? _self.xhttp : xhttp // ignore: cast_nullable_to_non_nullable
as PanelXhttp?,hysteria2: freezed == hysteria2 ? _self.hysteria2 : hysteria2 // ignore: cast_nullable_to_non_nullable
as PanelHysteria2?,naive: freezed == naive ? _self.naive : naive // ignore: cast_nullable_to_non_nullable
as PanelNaive?,forward: freezed == forward ? _self.forward : forward // ignore: cast_nullable_to_non_nullable
as PanelForward?,shadowsocks: freezed == shadowsocks ? _self.shadowsocks : shadowsocks // ignore: cast_nullable_to_non_nullable
as PanelShadowsocks?,
  ));
}
/// Create a copy of PanelLineInput
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$PanelRealityCopyWith<$Res>? get reality {
    if (_self.reality == null) {
    return null;
  }

  return $PanelRealityCopyWith<$Res>(_self.reality!, (value) {
    return _then(_self.copyWith(reality: value));
  });
}/// Create a copy of PanelLineInput
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$PanelXhttpCopyWith<$Res>? get xhttp {
    if (_self.xhttp == null) {
    return null;
  }

  return $PanelXhttpCopyWith<$Res>(_self.xhttp!, (value) {
    return _then(_self.copyWith(xhttp: value));
  });
}/// Create a copy of PanelLineInput
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$PanelHysteria2CopyWith<$Res>? get hysteria2 {
    if (_self.hysteria2 == null) {
    return null;
  }

  return $PanelHysteria2CopyWith<$Res>(_self.hysteria2!, (value) {
    return _then(_self.copyWith(hysteria2: value));
  });
}/// Create a copy of PanelLineInput
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$PanelNaiveCopyWith<$Res>? get naive {
    if (_self.naive == null) {
    return null;
  }

  return $PanelNaiveCopyWith<$Res>(_self.naive!, (value) {
    return _then(_self.copyWith(naive: value));
  });
}/// Create a copy of PanelLineInput
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$PanelForwardCopyWith<$Res>? get forward {
    if (_self.forward == null) {
    return null;
  }

  return $PanelForwardCopyWith<$Res>(_self.forward!, (value) {
    return _then(_self.copyWith(forward: value));
  });
}/// Create a copy of PanelLineInput
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$PanelShadowsocksCopyWith<$Res>? get shadowsocks {
    if (_self.shadowsocks == null) {
    return null;
  }

  return $PanelShadowsocksCopyWith<$Res>(_self.shadowsocks!, (value) {
    return _then(_self.copyWith(shadowsocks: value));
  });
}
}


/// Adds pattern-matching-related methods to [PanelLineInput].
extension PanelLineInputPatterns on PanelLineInput {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _PanelLineInput value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _PanelLineInput() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _PanelLineInput value)  $default,){
final _that = this;
switch (_that) {
case _PanelLineInput():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _PanelLineInput value)?  $default,){
final _that = this;
switch (_that) {
case _PanelLineInput() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String name,  String protocol,  int port,  bool enabled,  String host,  String listen, @JsonKey(includeIfNull: false)  PanelReality? reality, @JsonKey(includeIfNull: false)  PanelXhttp? xhttp, @JsonKey(includeIfNull: false)  PanelHysteria2? hysteria2, @JsonKey(includeIfNull: false)  PanelNaive? naive, @JsonKey(includeIfNull: false)  PanelForward? forward, @JsonKey(includeIfNull: false)  PanelShadowsocks? shadowsocks)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _PanelLineInput() when $default != null:
return $default(_that.name,_that.protocol,_that.port,_that.enabled,_that.host,_that.listen,_that.reality,_that.xhttp,_that.hysteria2,_that.naive,_that.forward,_that.shadowsocks);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String name,  String protocol,  int port,  bool enabled,  String host,  String listen, @JsonKey(includeIfNull: false)  PanelReality? reality, @JsonKey(includeIfNull: false)  PanelXhttp? xhttp, @JsonKey(includeIfNull: false)  PanelHysteria2? hysteria2, @JsonKey(includeIfNull: false)  PanelNaive? naive, @JsonKey(includeIfNull: false)  PanelForward? forward, @JsonKey(includeIfNull: false)  PanelShadowsocks? shadowsocks)  $default,) {final _that = this;
switch (_that) {
case _PanelLineInput():
return $default(_that.name,_that.protocol,_that.port,_that.enabled,_that.host,_that.listen,_that.reality,_that.xhttp,_that.hysteria2,_that.naive,_that.forward,_that.shadowsocks);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String name,  String protocol,  int port,  bool enabled,  String host,  String listen, @JsonKey(includeIfNull: false)  PanelReality? reality, @JsonKey(includeIfNull: false)  PanelXhttp? xhttp, @JsonKey(includeIfNull: false)  PanelHysteria2? hysteria2, @JsonKey(includeIfNull: false)  PanelNaive? naive, @JsonKey(includeIfNull: false)  PanelForward? forward, @JsonKey(includeIfNull: false)  PanelShadowsocks? shadowsocks)?  $default,) {final _that = this;
switch (_that) {
case _PanelLineInput() when $default != null:
return $default(_that.name,_that.protocol,_that.port,_that.enabled,_that.host,_that.listen,_that.reality,_that.xhttp,_that.hysteria2,_that.naive,_that.forward,_that.shadowsocks);case _:
  return null;

}
}

}

/// @nodoc

@JsonSerializable(explicitToJson: true)
class _PanelLineInput implements PanelLineInput {
  const _PanelLineInput({this.name = '', required this.protocol, this.port = 0, this.enabled = true, this.host = '', this.listen = '', @JsonKey(includeIfNull: false) this.reality, @JsonKey(includeIfNull: false) this.xhttp, @JsonKey(includeIfNull: false) this.hysteria2, @JsonKey(includeIfNull: false) this.naive, @JsonKey(includeIfNull: false) this.forward, @JsonKey(includeIfNull: false) this.shadowsocks});
  factory _PanelLineInput.fromJson(Map<String, dynamic> json) => _$PanelLineInputFromJson(json);

@override@JsonKey() final  String name;
@override final  String protocol;
@override@JsonKey() final  int port;
@override@JsonKey() final  bool enabled;
@override@JsonKey() final  String host;
@override@JsonKey() final  String listen;
@override@JsonKey(includeIfNull: false) final  PanelReality? reality;
@override@JsonKey(includeIfNull: false) final  PanelXhttp? xhttp;
@override@JsonKey(includeIfNull: false) final  PanelHysteria2? hysteria2;
@override@JsonKey(includeIfNull: false) final  PanelNaive? naive;
@override@JsonKey(includeIfNull: false) final  PanelForward? forward;
@override@JsonKey(includeIfNull: false) final  PanelShadowsocks? shadowsocks;

/// Create a copy of PanelLineInput
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PanelLineInputCopyWith<_PanelLineInput> get copyWith => __$PanelLineInputCopyWithImpl<_PanelLineInput>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$PanelLineInputToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _PanelLineInput&&(identical(other.name, name) || other.name == name)&&(identical(other.protocol, protocol) || other.protocol == protocol)&&(identical(other.port, port) || other.port == port)&&(identical(other.enabled, enabled) || other.enabled == enabled)&&(identical(other.host, host) || other.host == host)&&(identical(other.listen, listen) || other.listen == listen)&&(identical(other.reality, reality) || other.reality == reality)&&(identical(other.xhttp, xhttp) || other.xhttp == xhttp)&&(identical(other.hysteria2, hysteria2) || other.hysteria2 == hysteria2)&&(identical(other.naive, naive) || other.naive == naive)&&(identical(other.forward, forward) || other.forward == forward)&&(identical(other.shadowsocks, shadowsocks) || other.shadowsocks == shadowsocks));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,name,protocol,port,enabled,host,listen,reality,xhttp,hysteria2,naive,forward,shadowsocks);
}

@override
String toString() {
    return 'PanelLineInput(name: $name, protocol: $protocol, port: $port, enabled: $enabled, host: $host, listen: $listen, reality: $reality, xhttp: $xhttp, hysteria2: $hysteria2, naive: $naive, forward: $forward, shadowsocks: $shadowsocks)';
}


}

/// @nodoc
abstract mixin class _$PanelLineInputCopyWith<$Res> implements $PanelLineInputCopyWith<$Res> {
  factory _$PanelLineInputCopyWith(_PanelLineInput value, $Res Function(_PanelLineInput) _then) = __$PanelLineInputCopyWithImpl;
@override @useResult
$Res call({
 String name, String protocol, int port, bool enabled, String host, String listen,@JsonKey(includeIfNull: false) PanelReality? reality,@JsonKey(includeIfNull: false) PanelXhttp? xhttp,@JsonKey(includeIfNull: false) PanelHysteria2? hysteria2,@JsonKey(includeIfNull: false) PanelNaive? naive,@JsonKey(includeIfNull: false) PanelForward? forward,@JsonKey(includeIfNull: false) PanelShadowsocks? shadowsocks
});


@override $PanelRealityCopyWith<$Res>? get reality;@override $PanelXhttpCopyWith<$Res>? get xhttp;@override $PanelHysteria2CopyWith<$Res>? get hysteria2;@override $PanelNaiveCopyWith<$Res>? get naive;@override $PanelForwardCopyWith<$Res>? get forward;@override $PanelShadowsocksCopyWith<$Res>? get shadowsocks;

}
/// @nodoc
class __$PanelLineInputCopyWithImpl<$Res>
    implements _$PanelLineInputCopyWith<$Res> {
  __$PanelLineInputCopyWithImpl(this._self, this._then);

  final _PanelLineInput _self;
  final $Res Function(_PanelLineInput) _then;

/// Create a copy of PanelLineInput
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? name = null,Object? protocol = null,Object? port = null,Object? enabled = null,Object? host = null,Object? listen = null,Object? reality = freezed,Object? xhttp = freezed,Object? hysteria2 = freezed,Object? naive = freezed,Object? forward = freezed,Object? shadowsocks = freezed,}) {
  return _then(_PanelLineInput(
name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,protocol: null == protocol ? _self.protocol : protocol // ignore: cast_nullable_to_non_nullable
as String,port: null == port ? _self.port : port // ignore: cast_nullable_to_non_nullable
as int,enabled: null == enabled ? _self.enabled : enabled // ignore: cast_nullable_to_non_nullable
as bool,host: null == host ? _self.host : host // ignore: cast_nullable_to_non_nullable
as String,listen: null == listen ? _self.listen : listen // ignore: cast_nullable_to_non_nullable
as String,reality: freezed == reality ? _self.reality : reality // ignore: cast_nullable_to_non_nullable
as PanelReality?,xhttp: freezed == xhttp ? _self.xhttp : xhttp // ignore: cast_nullable_to_non_nullable
as PanelXhttp?,hysteria2: freezed == hysteria2 ? _self.hysteria2 : hysteria2 // ignore: cast_nullable_to_non_nullable
as PanelHysteria2?,naive: freezed == naive ? _self.naive : naive // ignore: cast_nullable_to_non_nullable
as PanelNaive?,forward: freezed == forward ? _self.forward : forward // ignore: cast_nullable_to_non_nullable
as PanelForward?,shadowsocks: freezed == shadowsocks ? _self.shadowsocks : shadowsocks // ignore: cast_nullable_to_non_nullable
as PanelShadowsocks?,
  ));
}

/// Create a copy of PanelLineInput
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$PanelRealityCopyWith<$Res>? get reality {
    if (_self.reality == null) {
    return null;
  }

  return $PanelRealityCopyWith<$Res>(_self.reality!, (value) {
    return _then(_self.copyWith(reality: value));
  });
}/// Create a copy of PanelLineInput
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$PanelXhttpCopyWith<$Res>? get xhttp {
    if (_self.xhttp == null) {
    return null;
  }

  return $PanelXhttpCopyWith<$Res>(_self.xhttp!, (value) {
    return _then(_self.copyWith(xhttp: value));
  });
}/// Create a copy of PanelLineInput
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$PanelHysteria2CopyWith<$Res>? get hysteria2 {
    if (_self.hysteria2 == null) {
    return null;
  }

  return $PanelHysteria2CopyWith<$Res>(_self.hysteria2!, (value) {
    return _then(_self.copyWith(hysteria2: value));
  });
}/// Create a copy of PanelLineInput
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$PanelNaiveCopyWith<$Res>? get naive {
    if (_self.naive == null) {
    return null;
  }

  return $PanelNaiveCopyWith<$Res>(_self.naive!, (value) {
    return _then(_self.copyWith(naive: value));
  });
}/// Create a copy of PanelLineInput
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$PanelForwardCopyWith<$Res>? get forward {
    if (_self.forward == null) {
    return null;
  }

  return $PanelForwardCopyWith<$Res>(_self.forward!, (value) {
    return _then(_self.copyWith(forward: value));
  });
}/// Create a copy of PanelLineInput
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$PanelShadowsocksCopyWith<$Res>? get shadowsocks {
    if (_self.shadowsocks == null) {
    return null;
  }

  return $PanelShadowsocksCopyWith<$Res>(_self.shadowsocks!, (value) {
    return _then(_self.copyWith(shadowsocks: value));
  });
}
}

/// @nodoc
mixin _$PanelLineSaved {

 PanelLine get line; String? get coverCdn;
/// Create a copy of PanelLineSaved
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PanelLineSavedCopyWith<PanelLineSaved> get copyWith => _$PanelLineSavedCopyWithImpl<PanelLineSaved>(this as PanelLineSaved, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as PanelLineSaved;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is PanelLineSaved&&(identical(other.line, _this.line) || other.line == _this.line)&&(identical(other.coverCdn, _this.coverCdn) || other.coverCdn == _this.coverCdn));
}


@override
int get hashCode {
  final _this = this as PanelLineSaved;
  return Object.hash(runtimeType,_this.line,_this.coverCdn);
}

@override
String toString() {
  final _this = this as PanelLineSaved;
  return 'PanelLineSaved(line: ${_this.line}, coverCdn: ${_this.coverCdn})';
}


}

/// @nodoc
abstract mixin class $PanelLineSavedCopyWith<$Res>  {
  factory $PanelLineSavedCopyWith(PanelLineSaved value, $Res Function(PanelLineSaved) _then) = _$PanelLineSavedCopyWithImpl;
@useResult
$Res call({
 PanelLine line, String? coverCdn
});


$PanelLineCopyWith<$Res> get line;

}
/// @nodoc
class _$PanelLineSavedCopyWithImpl<$Res>
    implements $PanelLineSavedCopyWith<$Res> {
  _$PanelLineSavedCopyWithImpl(this._self, this._then);

  final PanelLineSaved _self;
  final $Res Function(PanelLineSaved) _then;

/// Create a copy of PanelLineSaved
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? line = null,Object? coverCdn = freezed,}) {
  return _then(PanelLineSaved(
line: null == line ? _self.line : line // ignore: cast_nullable_to_non_nullable
as PanelLine,coverCdn: freezed == coverCdn ? _self.coverCdn : coverCdn // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}
/// Create a copy of PanelLineSaved
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$PanelLineCopyWith<$Res> get line {
  
  return $PanelLineCopyWith<$Res>(_self.line, (value) {
    return _then(_self.copyWith(line: value));
  });
}
}


/// Adds pattern-matching-related methods to [PanelLineSaved].
extension PanelLineSavedPatterns on PanelLineSaved {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _PanelLineSaved value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _PanelLineSaved() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _PanelLineSaved value)  $default,){
final _that = this;
switch (_that) {
case _PanelLineSaved():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _PanelLineSaved value)?  $default,){
final _that = this;
switch (_that) {
case _PanelLineSaved() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( PanelLine line,  String? coverCdn)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _PanelLineSaved() when $default != null:
return $default(_that.line,_that.coverCdn);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( PanelLine line,  String? coverCdn)  $default,) {final _that = this;
switch (_that) {
case _PanelLineSaved():
return $default(_that.line,_that.coverCdn);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( PanelLine line,  String? coverCdn)?  $default,) {final _that = this;
switch (_that) {
case _PanelLineSaved() when $default != null:
return $default(_that.line,_that.coverCdn);case _:
  return null;

}
}

}

/// @nodoc


class _PanelLineSaved implements PanelLineSaved {
  const _PanelLineSaved({required this.line, this.coverCdn});
  

@override final  PanelLine line;
@override final  String? coverCdn;

/// Create a copy of PanelLineSaved
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PanelLineSavedCopyWith<_PanelLineSaved> get copyWith => __$PanelLineSavedCopyWithImpl<_PanelLineSaved>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _PanelLineSaved&&(identical(other.line, line) || other.line == line)&&(identical(other.coverCdn, coverCdn) || other.coverCdn == coverCdn));
}


@override
int get hashCode {
    return Object.hash(runtimeType,line,coverCdn);
}

@override
String toString() {
    return 'PanelLineSaved(line: $line, coverCdn: $coverCdn)';
}


}

/// @nodoc
abstract mixin class _$PanelLineSavedCopyWith<$Res> implements $PanelLineSavedCopyWith<$Res> {
  factory _$PanelLineSavedCopyWith(_PanelLineSaved value, $Res Function(_PanelLineSaved) _then) = __$PanelLineSavedCopyWithImpl;
@override @useResult
$Res call({
 PanelLine line, String? coverCdn
});


@override $PanelLineCopyWith<$Res> get line;

}
/// @nodoc
class __$PanelLineSavedCopyWithImpl<$Res>
    implements _$PanelLineSavedCopyWith<$Res> {
  __$PanelLineSavedCopyWithImpl(this._self, this._then);

  final _PanelLineSaved _self;
  final $Res Function(_PanelLineSaved) _then;

/// Create a copy of PanelLineSaved
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? line = null,Object? coverCdn = freezed,}) {
  return _then(_PanelLineSaved(
line: null == line ? _self.line : line // ignore: cast_nullable_to_non_nullable
as PanelLine,coverCdn: freezed == coverCdn ? _self.coverCdn : coverCdn // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}

/// Create a copy of PanelLineSaved
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$PanelLineCopyWith<$Res> get line {
  
  return $PanelLineCopyWith<$Res>(_self.line, (value) {
    return _then(_self.copyWith(line: value));
  });
}
}


/// @nodoc
mixin _$PanelVisitor {

 int get id; String get name; String get disabled; int get quotaBytes; DateTime? get expiresAt; int get usedUp; int get usedDown; DateTime? get createdAt; int get quotaResetDay; DateTime? get nextResetAt; int? get exitId; bool get hasHy2Secret; List<int>? get lineIds; DateTime? get lastActiveAt;@JsonKey(readValue: _readReportsLastActive, includeToJson: false) bool get reportsLastActive;
/// Create a copy of PanelVisitor
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PanelVisitorCopyWith<PanelVisitor> get copyWith => _$PanelVisitorCopyWithImpl<PanelVisitor>(this as PanelVisitor, _$identity);

  /// Serializes this PanelVisitor to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as PanelVisitor;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is PanelVisitor&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.name, _this.name) || other.name == _this.name)&&(identical(other.disabled, _this.disabled) || other.disabled == _this.disabled)&&(identical(other.quotaBytes, _this.quotaBytes) || other.quotaBytes == _this.quotaBytes)&&(identical(other.expiresAt, _this.expiresAt) || other.expiresAt == _this.expiresAt)&&(identical(other.usedUp, _this.usedUp) || other.usedUp == _this.usedUp)&&(identical(other.usedDown, _this.usedDown) || other.usedDown == _this.usedDown)&&(identical(other.createdAt, _this.createdAt) || other.createdAt == _this.createdAt)&&(identical(other.quotaResetDay, _this.quotaResetDay) || other.quotaResetDay == _this.quotaResetDay)&&(identical(other.nextResetAt, _this.nextResetAt) || other.nextResetAt == _this.nextResetAt)&&(identical(other.exitId, _this.exitId) || other.exitId == _this.exitId)&&(identical(other.hasHy2Secret, _this.hasHy2Secret) || other.hasHy2Secret == _this.hasHy2Secret)&&const DeepCollectionEquality().equals(other.lineIds, _this.lineIds)&&(identical(other.lastActiveAt, _this.lastActiveAt) || other.lastActiveAt == _this.lastActiveAt)&&(identical(other.reportsLastActive, _this.reportsLastActive) || other.reportsLastActive == _this.reportsLastActive));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as PanelVisitor;
  return Object.hash(runtimeType,_this.id,_this.name,_this.disabled,_this.quotaBytes,_this.expiresAt,_this.usedUp,_this.usedDown,_this.createdAt,_this.quotaResetDay,_this.nextResetAt,_this.exitId,_this.hasHy2Secret,const DeepCollectionEquality().hash(_this.lineIds),_this.lastActiveAt,_this.reportsLastActive);
}

@override
String toString() {
  final _this = this as PanelVisitor;
  return 'PanelVisitor(id: ${_this.id}, name: ${_this.name}, disabled: ${_this.disabled}, quotaBytes: ${_this.quotaBytes}, expiresAt: ${_this.expiresAt}, usedUp: ${_this.usedUp}, usedDown: ${_this.usedDown}, createdAt: ${_this.createdAt}, quotaResetDay: ${_this.quotaResetDay}, nextResetAt: ${_this.nextResetAt}, exitId: ${_this.exitId}, hasHy2Secret: ${_this.hasHy2Secret}, lineIds: ${_this.lineIds}, lastActiveAt: ${_this.lastActiveAt}, reportsLastActive: ${_this.reportsLastActive})';
}


}

/// @nodoc
abstract mixin class $PanelVisitorCopyWith<$Res>  {
  factory $PanelVisitorCopyWith(PanelVisitor value, $Res Function(PanelVisitor) _then) = _$PanelVisitorCopyWithImpl;
@useResult
$Res call({
 int id, String name, String disabled, int quotaBytes, DateTime? expiresAt, int usedUp, int usedDown, DateTime? createdAt, int quotaResetDay, DateTime? nextResetAt, int? exitId, bool hasHy2Secret, List<int>? lineIds, DateTime? lastActiveAt,@JsonKey(readValue: _readReportsLastActive, includeToJson: false) bool reportsLastActive
});




}
/// @nodoc
class _$PanelVisitorCopyWithImpl<$Res>
    implements $PanelVisitorCopyWith<$Res> {
  _$PanelVisitorCopyWithImpl(this._self, this._then);

  final PanelVisitor _self;
  final $Res Function(PanelVisitor) _then;

/// Create a copy of PanelVisitor
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? name = null,Object? disabled = null,Object? quotaBytes = null,Object? expiresAt = freezed,Object? usedUp = null,Object? usedDown = null,Object? createdAt = freezed,Object? quotaResetDay = null,Object? nextResetAt = freezed,Object? exitId = freezed,Object? hasHy2Secret = null,Object? lineIds = freezed,Object? lastActiveAt = freezed,Object? reportsLastActive = null,}) {
  return _then(PanelVisitor(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as int,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,disabled: null == disabled ? _self.disabled : disabled // ignore: cast_nullable_to_non_nullable
as String,quotaBytes: null == quotaBytes ? _self.quotaBytes : quotaBytes // ignore: cast_nullable_to_non_nullable
as int,expiresAt: freezed == expiresAt ? _self.expiresAt : expiresAt // ignore: cast_nullable_to_non_nullable
as DateTime?,usedUp: null == usedUp ? _self.usedUp : usedUp // ignore: cast_nullable_to_non_nullable
as int,usedDown: null == usedDown ? _self.usedDown : usedDown // ignore: cast_nullable_to_non_nullable
as int,createdAt: freezed == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as DateTime?,quotaResetDay: null == quotaResetDay ? _self.quotaResetDay : quotaResetDay // ignore: cast_nullable_to_non_nullable
as int,nextResetAt: freezed == nextResetAt ? _self.nextResetAt : nextResetAt // ignore: cast_nullable_to_non_nullable
as DateTime?,exitId: freezed == exitId ? _self.exitId : exitId // ignore: cast_nullable_to_non_nullable
as int?,hasHy2Secret: null == hasHy2Secret ? _self.hasHy2Secret : hasHy2Secret // ignore: cast_nullable_to_non_nullable
as bool,lineIds: freezed == lineIds ? _self.lineIds : lineIds // ignore: cast_nullable_to_non_nullable
as List<int>?,lastActiveAt: freezed == lastActiveAt ? _self.lastActiveAt : lastActiveAt // ignore: cast_nullable_to_non_nullable
as DateTime?,reportsLastActive: null == reportsLastActive ? _self.reportsLastActive : reportsLastActive // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}

}


/// Adds pattern-matching-related methods to [PanelVisitor].
extension PanelVisitorPatterns on PanelVisitor {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _PanelVisitor value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _PanelVisitor() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _PanelVisitor value)  $default,){
final _that = this;
switch (_that) {
case _PanelVisitor():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _PanelVisitor value)?  $default,){
final _that = this;
switch (_that) {
case _PanelVisitor() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( int id,  String name,  String disabled,  int quotaBytes,  DateTime? expiresAt,  int usedUp,  int usedDown,  DateTime? createdAt,  int quotaResetDay,  DateTime? nextResetAt,  int? exitId,  bool hasHy2Secret,  List<int>? lineIds,  DateTime? lastActiveAt, @JsonKey(readValue: _readReportsLastActive, includeToJson: false)  bool reportsLastActive)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _PanelVisitor() when $default != null:
return $default(_that.id,_that.name,_that.disabled,_that.quotaBytes,_that.expiresAt,_that.usedUp,_that.usedDown,_that.createdAt,_that.quotaResetDay,_that.nextResetAt,_that.exitId,_that.hasHy2Secret,_that.lineIds,_that.lastActiveAt,_that.reportsLastActive);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( int id,  String name,  String disabled,  int quotaBytes,  DateTime? expiresAt,  int usedUp,  int usedDown,  DateTime? createdAt,  int quotaResetDay,  DateTime? nextResetAt,  int? exitId,  bool hasHy2Secret,  List<int>? lineIds,  DateTime? lastActiveAt, @JsonKey(readValue: _readReportsLastActive, includeToJson: false)  bool reportsLastActive)  $default,) {final _that = this;
switch (_that) {
case _PanelVisitor():
return $default(_that.id,_that.name,_that.disabled,_that.quotaBytes,_that.expiresAt,_that.usedUp,_that.usedDown,_that.createdAt,_that.quotaResetDay,_that.nextResetAt,_that.exitId,_that.hasHy2Secret,_that.lineIds,_that.lastActiveAt,_that.reportsLastActive);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( int id,  String name,  String disabled,  int quotaBytes,  DateTime? expiresAt,  int usedUp,  int usedDown,  DateTime? createdAt,  int quotaResetDay,  DateTime? nextResetAt,  int? exitId,  bool hasHy2Secret,  List<int>? lineIds,  DateTime? lastActiveAt, @JsonKey(readValue: _readReportsLastActive, includeToJson: false)  bool reportsLastActive)?  $default,) {final _that = this;
switch (_that) {
case _PanelVisitor() when $default != null:
return $default(_that.id,_that.name,_that.disabled,_that.quotaBytes,_that.expiresAt,_that.usedUp,_that.usedDown,_that.createdAt,_that.quotaResetDay,_that.nextResetAt,_that.exitId,_that.hasHy2Secret,_that.lineIds,_that.lastActiveAt,_that.reportsLastActive);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _PanelVisitor implements PanelVisitor {
  const _PanelVisitor({required this.id, this.name = '', this.disabled = '', this.quotaBytes = 0, this.expiresAt, this.usedUp = 0, this.usedDown = 0, this.createdAt, this.quotaResetDay = 0, this.nextResetAt, this.exitId, this.hasHy2Secret = false,  List<int>? lineIds, this.lastActiveAt, @JsonKey(readValue: _readReportsLastActive, includeToJson: false) this.reportsLastActive = false}): _lineIds = lineIds;
  factory _PanelVisitor.fromJson(Map<String, dynamic> json) => _$PanelVisitorFromJson(json);

@override final  int id;
@override@JsonKey() final  String name;
@override@JsonKey() final  String disabled;
@override@JsonKey() final  int quotaBytes;
@override final  DateTime? expiresAt;
@override@JsonKey() final  int usedUp;
@override@JsonKey() final  int usedDown;
@override final  DateTime? createdAt;
@override@JsonKey() final  int quotaResetDay;
@override final  DateTime? nextResetAt;
@override final  int? exitId;
@override@JsonKey() final  bool hasHy2Secret;
 final  List<int>? _lineIds;
@override List<int>? get lineIds {
  final value = _lineIds;
  if (value == null) return null;
  if (_lineIds is EqualUnmodifiableListView) return _lineIds;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(value);
}

@override final  DateTime? lastActiveAt;
@override@JsonKey(readValue: _readReportsLastActive, includeToJson: false) final  bool reportsLastActive;

/// Create a copy of PanelVisitor
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PanelVisitorCopyWith<_PanelVisitor> get copyWith => __$PanelVisitorCopyWithImpl<_PanelVisitor>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$PanelVisitorToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _PanelVisitor&&(identical(other.id, id) || other.id == id)&&(identical(other.name, name) || other.name == name)&&(identical(other.disabled, disabled) || other.disabled == disabled)&&(identical(other.quotaBytes, quotaBytes) || other.quotaBytes == quotaBytes)&&(identical(other.expiresAt, expiresAt) || other.expiresAt == expiresAt)&&(identical(other.usedUp, usedUp) || other.usedUp == usedUp)&&(identical(other.usedDown, usedDown) || other.usedDown == usedDown)&&(identical(other.createdAt, createdAt) || other.createdAt == createdAt)&&(identical(other.quotaResetDay, quotaResetDay) || other.quotaResetDay == quotaResetDay)&&(identical(other.nextResetAt, nextResetAt) || other.nextResetAt == nextResetAt)&&(identical(other.exitId, exitId) || other.exitId == exitId)&&(identical(other.hasHy2Secret, hasHy2Secret) || other.hasHy2Secret == hasHy2Secret)&&const DeepCollectionEquality().equals(other.lineIds, _lineIds)&&(identical(other.lastActiveAt, lastActiveAt) || other.lastActiveAt == lastActiveAt)&&(identical(other.reportsLastActive, reportsLastActive) || other.reportsLastActive == reportsLastActive));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,name,disabled,quotaBytes,expiresAt,usedUp,usedDown,createdAt,quotaResetDay,nextResetAt,exitId,hasHy2Secret,const DeepCollectionEquality().hash(_lineIds),lastActiveAt,reportsLastActive);
}

@override
String toString() {
    return 'PanelVisitor(id: $id, name: $name, disabled: $disabled, quotaBytes: $quotaBytes, expiresAt: $expiresAt, usedUp: $usedUp, usedDown: $usedDown, createdAt: $createdAt, quotaResetDay: $quotaResetDay, nextResetAt: $nextResetAt, exitId: $exitId, hasHy2Secret: $hasHy2Secret, lineIds: $lineIds, lastActiveAt: $lastActiveAt, reportsLastActive: $reportsLastActive)';
}


}

/// @nodoc
abstract mixin class _$PanelVisitorCopyWith<$Res> implements $PanelVisitorCopyWith<$Res> {
  factory _$PanelVisitorCopyWith(_PanelVisitor value, $Res Function(_PanelVisitor) _then) = __$PanelVisitorCopyWithImpl;
@override @useResult
$Res call({
 int id, String name, String disabled, int quotaBytes, DateTime? expiresAt, int usedUp, int usedDown, DateTime? createdAt, int quotaResetDay, DateTime? nextResetAt, int? exitId, bool hasHy2Secret, List<int>? lineIds, DateTime? lastActiveAt,@JsonKey(readValue: _readReportsLastActive, includeToJson: false) bool reportsLastActive
});




}
/// @nodoc
class __$PanelVisitorCopyWithImpl<$Res>
    implements _$PanelVisitorCopyWith<$Res> {
  __$PanelVisitorCopyWithImpl(this._self, this._then);

  final _PanelVisitor _self;
  final $Res Function(_PanelVisitor) _then;

/// Create a copy of PanelVisitor
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? name = null,Object? disabled = null,Object? quotaBytes = null,Object? expiresAt = freezed,Object? usedUp = null,Object? usedDown = null,Object? createdAt = freezed,Object? quotaResetDay = null,Object? nextResetAt = freezed,Object? exitId = freezed,Object? hasHy2Secret = null,Object? lineIds = freezed,Object? lastActiveAt = freezed,Object? reportsLastActive = null,}) {
  return _then(_PanelVisitor(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as int,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,disabled: null == disabled ? _self.disabled : disabled // ignore: cast_nullable_to_non_nullable
as String,quotaBytes: null == quotaBytes ? _self.quotaBytes : quotaBytes // ignore: cast_nullable_to_non_nullable
as int,expiresAt: freezed == expiresAt ? _self.expiresAt : expiresAt // ignore: cast_nullable_to_non_nullable
as DateTime?,usedUp: null == usedUp ? _self.usedUp : usedUp // ignore: cast_nullable_to_non_nullable
as int,usedDown: null == usedDown ? _self.usedDown : usedDown // ignore: cast_nullable_to_non_nullable
as int,createdAt: freezed == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as DateTime?,quotaResetDay: null == quotaResetDay ? _self.quotaResetDay : quotaResetDay // ignore: cast_nullable_to_non_nullable
as int,nextResetAt: freezed == nextResetAt ? _self.nextResetAt : nextResetAt // ignore: cast_nullable_to_non_nullable
as DateTime?,exitId: freezed == exitId ? _self.exitId : exitId // ignore: cast_nullable_to_non_nullable
as int?,hasHy2Secret: null == hasHy2Secret ? _self.hasHy2Secret : hasHy2Secret // ignore: cast_nullable_to_non_nullable
as bool,lineIds: freezed == lineIds ? _self._lineIds : lineIds // ignore: cast_nullable_to_non_nullable
as List<int>?,lastActiveAt: freezed == lastActiveAt ? _self.lastActiveAt : lastActiveAt // ignore: cast_nullable_to_non_nullable
as DateTime?,reportsLastActive: null == reportsLastActive ? _self.reportsLastActive : reportsLastActive // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}


}


/// @nodoc
mixin _$PanelVisitorInput {

 String get name; int get quotaBytes;@JsonKey(toJson: panelTimeToJson) DateTime? get expiresAt; int get quotaResetDay; int? get exitId; List<int>? get lineIds;@JsonKey(includeIfNull: false) String? get secret;@JsonKey(includeIfNull: false) String? get hy2Secret;
/// Create a copy of PanelVisitorInput
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PanelVisitorInputCopyWith<PanelVisitorInput> get copyWith => _$PanelVisitorInputCopyWithImpl<PanelVisitorInput>(this as PanelVisitorInput, _$identity);

  /// Serializes this PanelVisitorInput to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as PanelVisitorInput;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is PanelVisitorInput&&(identical(other.name, _this.name) || other.name == _this.name)&&(identical(other.quotaBytes, _this.quotaBytes) || other.quotaBytes == _this.quotaBytes)&&(identical(other.expiresAt, _this.expiresAt) || other.expiresAt == _this.expiresAt)&&(identical(other.quotaResetDay, _this.quotaResetDay) || other.quotaResetDay == _this.quotaResetDay)&&(identical(other.exitId, _this.exitId) || other.exitId == _this.exitId)&&const DeepCollectionEquality().equals(other.lineIds, _this.lineIds)&&(identical(other.secret, _this.secret) || other.secret == _this.secret)&&(identical(other.hy2Secret, _this.hy2Secret) || other.hy2Secret == _this.hy2Secret));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as PanelVisitorInput;
  return Object.hash(runtimeType,_this.name,_this.quotaBytes,_this.expiresAt,_this.quotaResetDay,_this.exitId,const DeepCollectionEquality().hash(_this.lineIds),_this.secret,_this.hy2Secret);
}

@override
String toString() {
  final _this = this as PanelVisitorInput;
  return 'PanelVisitorInput(name: ${_this.name}, quotaBytes: ${_this.quotaBytes}, expiresAt: ${_this.expiresAt}, quotaResetDay: ${_this.quotaResetDay}, exitId: ${_this.exitId}, lineIds: ${_this.lineIds}, secret: ${_this.secret}, hy2Secret: ${_this.hy2Secret})';
}


}

/// @nodoc
abstract mixin class $PanelVisitorInputCopyWith<$Res>  {
  factory $PanelVisitorInputCopyWith(PanelVisitorInput value, $Res Function(PanelVisitorInput) _then) = _$PanelVisitorInputCopyWithImpl;
@useResult
$Res call({
 String name, int quotaBytes,@JsonKey(toJson: panelTimeToJson) DateTime? expiresAt, int quotaResetDay, int? exitId, List<int>? lineIds,@JsonKey(includeIfNull: false) String? secret,@JsonKey(includeIfNull: false) String? hy2Secret
});




}
/// @nodoc
class _$PanelVisitorInputCopyWithImpl<$Res>
    implements $PanelVisitorInputCopyWith<$Res> {
  _$PanelVisitorInputCopyWithImpl(this._self, this._then);

  final PanelVisitorInput _self;
  final $Res Function(PanelVisitorInput) _then;

/// Create a copy of PanelVisitorInput
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? name = null,Object? quotaBytes = null,Object? expiresAt = freezed,Object? quotaResetDay = null,Object? exitId = freezed,Object? lineIds = freezed,Object? secret = freezed,Object? hy2Secret = freezed,}) {
  return _then(PanelVisitorInput(
name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,quotaBytes: null == quotaBytes ? _self.quotaBytes : quotaBytes // ignore: cast_nullable_to_non_nullable
as int,expiresAt: freezed == expiresAt ? _self.expiresAt : expiresAt // ignore: cast_nullable_to_non_nullable
as DateTime?,quotaResetDay: null == quotaResetDay ? _self.quotaResetDay : quotaResetDay // ignore: cast_nullable_to_non_nullable
as int,exitId: freezed == exitId ? _self.exitId : exitId // ignore: cast_nullable_to_non_nullable
as int?,lineIds: freezed == lineIds ? _self.lineIds : lineIds // ignore: cast_nullable_to_non_nullable
as List<int>?,secret: freezed == secret ? _self.secret : secret // ignore: cast_nullable_to_non_nullable
as String?,hy2Secret: freezed == hy2Secret ? _self.hy2Secret : hy2Secret // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}

}


/// Adds pattern-matching-related methods to [PanelVisitorInput].
extension PanelVisitorInputPatterns on PanelVisitorInput {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _PanelVisitorInput value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _PanelVisitorInput() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _PanelVisitorInput value)  $default,){
final _that = this;
switch (_that) {
case _PanelVisitorInput():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _PanelVisitorInput value)?  $default,){
final _that = this;
switch (_that) {
case _PanelVisitorInput() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String name,  int quotaBytes, @JsonKey(toJson: panelTimeToJson)  DateTime? expiresAt,  int quotaResetDay,  int? exitId,  List<int>? lineIds, @JsonKey(includeIfNull: false)  String? secret, @JsonKey(includeIfNull: false)  String? hy2Secret)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _PanelVisitorInput() when $default != null:
return $default(_that.name,_that.quotaBytes,_that.expiresAt,_that.quotaResetDay,_that.exitId,_that.lineIds,_that.secret,_that.hy2Secret);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String name,  int quotaBytes, @JsonKey(toJson: panelTimeToJson)  DateTime? expiresAt,  int quotaResetDay,  int? exitId,  List<int>? lineIds, @JsonKey(includeIfNull: false)  String? secret, @JsonKey(includeIfNull: false)  String? hy2Secret)  $default,) {final _that = this;
switch (_that) {
case _PanelVisitorInput():
return $default(_that.name,_that.quotaBytes,_that.expiresAt,_that.quotaResetDay,_that.exitId,_that.lineIds,_that.secret,_that.hy2Secret);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String name,  int quotaBytes, @JsonKey(toJson: panelTimeToJson)  DateTime? expiresAt,  int quotaResetDay,  int? exitId,  List<int>? lineIds, @JsonKey(includeIfNull: false)  String? secret, @JsonKey(includeIfNull: false)  String? hy2Secret)?  $default,) {final _that = this;
switch (_that) {
case _PanelVisitorInput() when $default != null:
return $default(_that.name,_that.quotaBytes,_that.expiresAt,_that.quotaResetDay,_that.exitId,_that.lineIds,_that.secret,_that.hy2Secret);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _PanelVisitorInput implements PanelVisitorInput {
  const _PanelVisitorInput({this.name = '', this.quotaBytes = 0, @JsonKey(toJson: panelTimeToJson) this.expiresAt, this.quotaResetDay = 0, this.exitId,  List<int>? lineIds, @JsonKey(includeIfNull: false) this.secret, @JsonKey(includeIfNull: false) this.hy2Secret}): _lineIds = lineIds;
  factory _PanelVisitorInput.fromJson(Map<String, dynamic> json) => _$PanelVisitorInputFromJson(json);

@override@JsonKey() final  String name;
@override@JsonKey() final  int quotaBytes;
@override@JsonKey(toJson: panelTimeToJson) final  DateTime? expiresAt;
@override@JsonKey() final  int quotaResetDay;
@override final  int? exitId;
 final  List<int>? _lineIds;
@override List<int>? get lineIds {
  final value = _lineIds;
  if (value == null) return null;
  if (_lineIds is EqualUnmodifiableListView) return _lineIds;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(value);
}

@override@JsonKey(includeIfNull: false) final  String? secret;
@override@JsonKey(includeIfNull: false) final  String? hy2Secret;

/// Create a copy of PanelVisitorInput
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PanelVisitorInputCopyWith<_PanelVisitorInput> get copyWith => __$PanelVisitorInputCopyWithImpl<_PanelVisitorInput>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$PanelVisitorInputToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _PanelVisitorInput&&(identical(other.name, name) || other.name == name)&&(identical(other.quotaBytes, quotaBytes) || other.quotaBytes == quotaBytes)&&(identical(other.expiresAt, expiresAt) || other.expiresAt == expiresAt)&&(identical(other.quotaResetDay, quotaResetDay) || other.quotaResetDay == quotaResetDay)&&(identical(other.exitId, exitId) || other.exitId == exitId)&&const DeepCollectionEquality().equals(other.lineIds, _lineIds)&&(identical(other.secret, secret) || other.secret == secret)&&(identical(other.hy2Secret, hy2Secret) || other.hy2Secret == hy2Secret));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,name,quotaBytes,expiresAt,quotaResetDay,exitId,const DeepCollectionEquality().hash(_lineIds),secret,hy2Secret);
}

@override
String toString() {
    return 'PanelVisitorInput(name: $name, quotaBytes: $quotaBytes, expiresAt: $expiresAt, quotaResetDay: $quotaResetDay, exitId: $exitId, lineIds: $lineIds, secret: $secret, hy2Secret: $hy2Secret)';
}


}

/// @nodoc
abstract mixin class _$PanelVisitorInputCopyWith<$Res> implements $PanelVisitorInputCopyWith<$Res> {
  factory _$PanelVisitorInputCopyWith(_PanelVisitorInput value, $Res Function(_PanelVisitorInput) _then) = __$PanelVisitorInputCopyWithImpl;
@override @useResult
$Res call({
 String name, int quotaBytes,@JsonKey(toJson: panelTimeToJson) DateTime? expiresAt, int quotaResetDay, int? exitId, List<int>? lineIds,@JsonKey(includeIfNull: false) String? secret,@JsonKey(includeIfNull: false) String? hy2Secret
});




}
/// @nodoc
class __$PanelVisitorInputCopyWithImpl<$Res>
    implements _$PanelVisitorInputCopyWith<$Res> {
  __$PanelVisitorInputCopyWithImpl(this._self, this._then);

  final _PanelVisitorInput _self;
  final $Res Function(_PanelVisitorInput) _then;

/// Create a copy of PanelVisitorInput
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? name = null,Object? quotaBytes = null,Object? expiresAt = freezed,Object? quotaResetDay = null,Object? exitId = freezed,Object? lineIds = freezed,Object? secret = freezed,Object? hy2Secret = freezed,}) {
  return _then(_PanelVisitorInput(
name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,quotaBytes: null == quotaBytes ? _self.quotaBytes : quotaBytes // ignore: cast_nullable_to_non_nullable
as int,expiresAt: freezed == expiresAt ? _self.expiresAt : expiresAt // ignore: cast_nullable_to_non_nullable
as DateTime?,quotaResetDay: null == quotaResetDay ? _self.quotaResetDay : quotaResetDay // ignore: cast_nullable_to_non_nullable
as int,exitId: freezed == exitId ? _self.exitId : exitId // ignore: cast_nullable_to_non_nullable
as int?,lineIds: freezed == lineIds ? _self._lineIds : lineIds // ignore: cast_nullable_to_non_nullable
as List<int>?,secret: freezed == secret ? _self.secret : secret // ignore: cast_nullable_to_non_nullable
as String?,hy2Secret: freezed == hy2Secret ? _self.hy2Secret : hy2Secret // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}


}


/// @nodoc
mixin _$PanelOmittedLine {

 int get lineId; String get lineName; String get reason;
/// Create a copy of PanelOmittedLine
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PanelOmittedLineCopyWith<PanelOmittedLine> get copyWith => _$PanelOmittedLineCopyWithImpl<PanelOmittedLine>(this as PanelOmittedLine, _$identity);

  /// Serializes this PanelOmittedLine to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as PanelOmittedLine;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is PanelOmittedLine&&(identical(other.lineId, _this.lineId) || other.lineId == _this.lineId)&&(identical(other.lineName, _this.lineName) || other.lineName == _this.lineName)&&(identical(other.reason, _this.reason) || other.reason == _this.reason));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as PanelOmittedLine;
  return Object.hash(runtimeType,_this.lineId,_this.lineName,_this.reason);
}

@override
String toString() {
  final _this = this as PanelOmittedLine;
  return 'PanelOmittedLine(lineId: ${_this.lineId}, lineName: ${_this.lineName}, reason: ${_this.reason})';
}


}

/// @nodoc
abstract mixin class $PanelOmittedLineCopyWith<$Res>  {
  factory $PanelOmittedLineCopyWith(PanelOmittedLine value, $Res Function(PanelOmittedLine) _then) = _$PanelOmittedLineCopyWithImpl;
@useResult
$Res call({
 int lineId, String lineName, String reason
});




}
/// @nodoc
class _$PanelOmittedLineCopyWithImpl<$Res>
    implements $PanelOmittedLineCopyWith<$Res> {
  _$PanelOmittedLineCopyWithImpl(this._self, this._then);

  final PanelOmittedLine _self;
  final $Res Function(PanelOmittedLine) _then;

/// Create a copy of PanelOmittedLine
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? lineId = null,Object? lineName = null,Object? reason = null,}) {
  return _then(PanelOmittedLine(
lineId: null == lineId ? _self.lineId : lineId // ignore: cast_nullable_to_non_nullable
as int,lineName: null == lineName ? _self.lineName : lineName // ignore: cast_nullable_to_non_nullable
as String,reason: null == reason ? _self.reason : reason // ignore: cast_nullable_to_non_nullable
as String,
  ));
}

}


/// Adds pattern-matching-related methods to [PanelOmittedLine].
extension PanelOmittedLinePatterns on PanelOmittedLine {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _PanelOmittedLine value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _PanelOmittedLine() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _PanelOmittedLine value)  $default,){
final _that = this;
switch (_that) {
case _PanelOmittedLine():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _PanelOmittedLine value)?  $default,){
final _that = this;
switch (_that) {
case _PanelOmittedLine() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( int lineId,  String lineName,  String reason)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _PanelOmittedLine() when $default != null:
return $default(_that.lineId,_that.lineName,_that.reason);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( int lineId,  String lineName,  String reason)  $default,) {final _that = this;
switch (_that) {
case _PanelOmittedLine():
return $default(_that.lineId,_that.lineName,_that.reason);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( int lineId,  String lineName,  String reason)?  $default,) {final _that = this;
switch (_that) {
case _PanelOmittedLine() when $default != null:
return $default(_that.lineId,_that.lineName,_that.reason);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _PanelOmittedLine implements PanelOmittedLine {
  const _PanelOmittedLine({this.lineId = 0, this.lineName = '', this.reason = ''});
  factory _PanelOmittedLine.fromJson(Map<String, dynamic> json) => _$PanelOmittedLineFromJson(json);

@override@JsonKey() final  int lineId;
@override@JsonKey() final  String lineName;
@override@JsonKey() final  String reason;

/// Create a copy of PanelOmittedLine
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PanelOmittedLineCopyWith<_PanelOmittedLine> get copyWith => __$PanelOmittedLineCopyWithImpl<_PanelOmittedLine>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$PanelOmittedLineToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _PanelOmittedLine&&(identical(other.lineId, lineId) || other.lineId == lineId)&&(identical(other.lineName, lineName) || other.lineName == lineName)&&(identical(other.reason, reason) || other.reason == reason));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,lineId,lineName,reason);
}

@override
String toString() {
    return 'PanelOmittedLine(lineId: $lineId, lineName: $lineName, reason: $reason)';
}


}

/// @nodoc
abstract mixin class _$PanelOmittedLineCopyWith<$Res> implements $PanelOmittedLineCopyWith<$Res> {
  factory _$PanelOmittedLineCopyWith(_PanelOmittedLine value, $Res Function(_PanelOmittedLine) _then) = __$PanelOmittedLineCopyWithImpl;
@override @useResult
$Res call({
 int lineId, String lineName, String reason
});




}
/// @nodoc
class __$PanelOmittedLineCopyWithImpl<$Res>
    implements _$PanelOmittedLineCopyWith<$Res> {
  __$PanelOmittedLineCopyWithImpl(this._self, this._then);

  final _PanelOmittedLine _self;
  final $Res Function(_PanelOmittedLine) _then;

/// Create a copy of PanelOmittedLine
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? lineId = null,Object? lineName = null,Object? reason = null,}) {
  return _then(_PanelOmittedLine(
lineId: null == lineId ? _self.lineId : lineId // ignore: cast_nullable_to_non_nullable
as int,lineName: null == lineName ? _self.lineName : lineName // ignore: cast_nullable_to_non_nullable
as String,reason: null == reason ? _self.reason : reason // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}


/// @nodoc
mixin _$PanelShareSubscription {

 String get format; String get url; List<PanelOmittedLine> get omitted;
/// Create a copy of PanelShareSubscription
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PanelShareSubscriptionCopyWith<PanelShareSubscription> get copyWith => _$PanelShareSubscriptionCopyWithImpl<PanelShareSubscription>(this as PanelShareSubscription, _$identity);

  /// Serializes this PanelShareSubscription to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as PanelShareSubscription;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is PanelShareSubscription&&(identical(other.format, _this.format) || other.format == _this.format)&&(identical(other.url, _this.url) || other.url == _this.url)&&const DeepCollectionEquality().equals(other.omitted, _this.omitted));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as PanelShareSubscription;
  return Object.hash(runtimeType,_this.format,_this.url,const DeepCollectionEquality().hash(_this.omitted));
}

@override
String toString() {
  final _this = this as PanelShareSubscription;
  return 'PanelShareSubscription(format: ${_this.format}, url: ${_this.url}, omitted: ${_this.omitted})';
}


}

/// @nodoc
abstract mixin class $PanelShareSubscriptionCopyWith<$Res>  {
  factory $PanelShareSubscriptionCopyWith(PanelShareSubscription value, $Res Function(PanelShareSubscription) _then) = _$PanelShareSubscriptionCopyWithImpl;
@useResult
$Res call({
 String format, String url, List<PanelOmittedLine> omitted
});




}
/// @nodoc
class _$PanelShareSubscriptionCopyWithImpl<$Res>
    implements $PanelShareSubscriptionCopyWith<$Res> {
  _$PanelShareSubscriptionCopyWithImpl(this._self, this._then);

  final PanelShareSubscription _self;
  final $Res Function(PanelShareSubscription) _then;

/// Create a copy of PanelShareSubscription
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? format = null,Object? url = null,Object? omitted = null,}) {
  return _then(PanelShareSubscription(
format: null == format ? _self.format : format // ignore: cast_nullable_to_non_nullable
as String,url: null == url ? _self.url : url // ignore: cast_nullable_to_non_nullable
as String,omitted: null == omitted ? _self.omitted : omitted // ignore: cast_nullable_to_non_nullable
as List<PanelOmittedLine>,
  ));
}

}


/// Adds pattern-matching-related methods to [PanelShareSubscription].
extension PanelShareSubscriptionPatterns on PanelShareSubscription {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _PanelShareSubscription value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _PanelShareSubscription() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _PanelShareSubscription value)  $default,){
final _that = this;
switch (_that) {
case _PanelShareSubscription():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _PanelShareSubscription value)?  $default,){
final _that = this;
switch (_that) {
case _PanelShareSubscription() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String format,  String url,  List<PanelOmittedLine> omitted)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _PanelShareSubscription() when $default != null:
return $default(_that.format,_that.url,_that.omitted);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String format,  String url,  List<PanelOmittedLine> omitted)  $default,) {final _that = this;
switch (_that) {
case _PanelShareSubscription():
return $default(_that.format,_that.url,_that.omitted);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String format,  String url,  List<PanelOmittedLine> omitted)?  $default,) {final _that = this;
switch (_that) {
case _PanelShareSubscription() when $default != null:
return $default(_that.format,_that.url,_that.omitted);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _PanelShareSubscription implements PanelShareSubscription {
  const _PanelShareSubscription({this.format = '', this.url = '',  List<PanelOmittedLine> omitted = const []}): _omitted = omitted;
  factory _PanelShareSubscription.fromJson(Map<String, dynamic> json) => _$PanelShareSubscriptionFromJson(json);

@override@JsonKey() final  String format;
@override@JsonKey() final  String url;
 final  List<PanelOmittedLine> _omitted;
@override@JsonKey() List<PanelOmittedLine> get omitted {
  if (_omitted is EqualUnmodifiableListView) return _omitted;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_omitted);
}


/// Create a copy of PanelShareSubscription
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PanelShareSubscriptionCopyWith<_PanelShareSubscription> get copyWith => __$PanelShareSubscriptionCopyWithImpl<_PanelShareSubscription>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$PanelShareSubscriptionToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _PanelShareSubscription&&(identical(other.format, format) || other.format == format)&&(identical(other.url, url) || other.url == url)&&const DeepCollectionEquality().equals(other.omitted, _omitted));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,format,url,const DeepCollectionEquality().hash(_omitted));
}

@override
String toString() {
    return 'PanelShareSubscription(format: $format, url: $url, omitted: $omitted)';
}


}

/// @nodoc
abstract mixin class _$PanelShareSubscriptionCopyWith<$Res> implements $PanelShareSubscriptionCopyWith<$Res> {
  factory _$PanelShareSubscriptionCopyWith(_PanelShareSubscription value, $Res Function(_PanelShareSubscription) _then) = __$PanelShareSubscriptionCopyWithImpl;
@override @useResult
$Res call({
 String format, String url, List<PanelOmittedLine> omitted
});




}
/// @nodoc
class __$PanelShareSubscriptionCopyWithImpl<$Res>
    implements _$PanelShareSubscriptionCopyWith<$Res> {
  __$PanelShareSubscriptionCopyWithImpl(this._self, this._then);

  final _PanelShareSubscription _self;
  final $Res Function(_PanelShareSubscription) _then;

/// Create a copy of PanelShareSubscription
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? format = null,Object? url = null,Object? omitted = null,}) {
  return _then(_PanelShareSubscription(
format: null == format ? _self.format : format // ignore: cast_nullable_to_non_nullable
as String,url: null == url ? _self.url : url // ignore: cast_nullable_to_non_nullable
as String,omitted: null == omitted ? _self._omitted : omitted // ignore: cast_nullable_to_non_nullable
as List<PanelOmittedLine>,
  ));
}


}


/// @nodoc
mixin _$PanelShareLink {

 int get lineId; String get lineName; String get uri;
/// Create a copy of PanelShareLink
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PanelShareLinkCopyWith<PanelShareLink> get copyWith => _$PanelShareLinkCopyWithImpl<PanelShareLink>(this as PanelShareLink, _$identity);

  /// Serializes this PanelShareLink to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as PanelShareLink;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is PanelShareLink&&(identical(other.lineId, _this.lineId) || other.lineId == _this.lineId)&&(identical(other.lineName, _this.lineName) || other.lineName == _this.lineName)&&(identical(other.uri, _this.uri) || other.uri == _this.uri));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as PanelShareLink;
  return Object.hash(runtimeType,_this.lineId,_this.lineName,_this.uri);
}

@override
String toString() {
  final _this = this as PanelShareLink;
  return 'PanelShareLink(lineId: ${_this.lineId}, lineName: ${_this.lineName}, uri: ${_this.uri})';
}


}

/// @nodoc
abstract mixin class $PanelShareLinkCopyWith<$Res>  {
  factory $PanelShareLinkCopyWith(PanelShareLink value, $Res Function(PanelShareLink) _then) = _$PanelShareLinkCopyWithImpl;
@useResult
$Res call({
 int lineId, String lineName, String uri
});




}
/// @nodoc
class _$PanelShareLinkCopyWithImpl<$Res>
    implements $PanelShareLinkCopyWith<$Res> {
  _$PanelShareLinkCopyWithImpl(this._self, this._then);

  final PanelShareLink _self;
  final $Res Function(PanelShareLink) _then;

/// Create a copy of PanelShareLink
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? lineId = null,Object? lineName = null,Object? uri = null,}) {
  return _then(PanelShareLink(
lineId: null == lineId ? _self.lineId : lineId // ignore: cast_nullable_to_non_nullable
as int,lineName: null == lineName ? _self.lineName : lineName // ignore: cast_nullable_to_non_nullable
as String,uri: null == uri ? _self.uri : uri // ignore: cast_nullable_to_non_nullable
as String,
  ));
}

}


/// Adds pattern-matching-related methods to [PanelShareLink].
extension PanelShareLinkPatterns on PanelShareLink {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _PanelShareLink value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _PanelShareLink() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _PanelShareLink value)  $default,){
final _that = this;
switch (_that) {
case _PanelShareLink():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _PanelShareLink value)?  $default,){
final _that = this;
switch (_that) {
case _PanelShareLink() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( int lineId,  String lineName,  String uri)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _PanelShareLink() when $default != null:
return $default(_that.lineId,_that.lineName,_that.uri);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( int lineId,  String lineName,  String uri)  $default,) {final _that = this;
switch (_that) {
case _PanelShareLink():
return $default(_that.lineId,_that.lineName,_that.uri);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( int lineId,  String lineName,  String uri)?  $default,) {final _that = this;
switch (_that) {
case _PanelShareLink() when $default != null:
return $default(_that.lineId,_that.lineName,_that.uri);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _PanelShareLink implements PanelShareLink {
  const _PanelShareLink({this.lineId = 0, this.lineName = '', this.uri = ''});
  factory _PanelShareLink.fromJson(Map<String, dynamic> json) => _$PanelShareLinkFromJson(json);

@override@JsonKey() final  int lineId;
@override@JsonKey() final  String lineName;
@override@JsonKey() final  String uri;

/// Create a copy of PanelShareLink
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PanelShareLinkCopyWith<_PanelShareLink> get copyWith => __$PanelShareLinkCopyWithImpl<_PanelShareLink>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$PanelShareLinkToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _PanelShareLink&&(identical(other.lineId, lineId) || other.lineId == lineId)&&(identical(other.lineName, lineName) || other.lineName == lineName)&&(identical(other.uri, uri) || other.uri == uri));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,lineId,lineName,uri);
}

@override
String toString() {
    return 'PanelShareLink(lineId: $lineId, lineName: $lineName, uri: $uri)';
}


}

/// @nodoc
abstract mixin class _$PanelShareLinkCopyWith<$Res> implements $PanelShareLinkCopyWith<$Res> {
  factory _$PanelShareLinkCopyWith(_PanelShareLink value, $Res Function(_PanelShareLink) _then) = __$PanelShareLinkCopyWithImpl;
@override @useResult
$Res call({
 int lineId, String lineName, String uri
});




}
/// @nodoc
class __$PanelShareLinkCopyWithImpl<$Res>
    implements _$PanelShareLinkCopyWith<$Res> {
  __$PanelShareLinkCopyWithImpl(this._self, this._then);

  final _PanelShareLink _self;
  final $Res Function(_PanelShareLink) _then;

/// Create a copy of PanelShareLink
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? lineId = null,Object? lineName = null,Object? uri = null,}) {
  return _then(_PanelShareLink(
lineId: null == lineId ? _self.lineId : lineId // ignore: cast_nullable_to_non_nullable
as int,lineName: null == lineName ? _self.lineName : lineName // ignore: cast_nullable_to_non_nullable
as String,uri: null == uri ? _self.uri : uri // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}


/// @nodoc
mixin _$PanelShare {

 List<PanelShareSubscription> get subscriptions; List<PanelShareLink> get links;
/// Create a copy of PanelShare
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PanelShareCopyWith<PanelShare> get copyWith => _$PanelShareCopyWithImpl<PanelShare>(this as PanelShare, _$identity);

  /// Serializes this PanelShare to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as PanelShare;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is PanelShare&&const DeepCollectionEquality().equals(other.subscriptions, _this.subscriptions)&&const DeepCollectionEquality().equals(other.links, _this.links));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as PanelShare;
  return Object.hash(runtimeType,const DeepCollectionEquality().hash(_this.subscriptions),const DeepCollectionEquality().hash(_this.links));
}

@override
String toString() {
  final _this = this as PanelShare;
  return 'PanelShare(subscriptions: ${_this.subscriptions}, links: ${_this.links})';
}


}

/// @nodoc
abstract mixin class $PanelShareCopyWith<$Res>  {
  factory $PanelShareCopyWith(PanelShare value, $Res Function(PanelShare) _then) = _$PanelShareCopyWithImpl;
@useResult
$Res call({
 List<PanelShareSubscription> subscriptions, List<PanelShareLink> links
});




}
/// @nodoc
class _$PanelShareCopyWithImpl<$Res>
    implements $PanelShareCopyWith<$Res> {
  _$PanelShareCopyWithImpl(this._self, this._then);

  final PanelShare _self;
  final $Res Function(PanelShare) _then;

/// Create a copy of PanelShare
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? subscriptions = null,Object? links = null,}) {
  return _then(PanelShare(
subscriptions: null == subscriptions ? _self.subscriptions : subscriptions // ignore: cast_nullable_to_non_nullable
as List<PanelShareSubscription>,links: null == links ? _self.links : links // ignore: cast_nullable_to_non_nullable
as List<PanelShareLink>,
  ));
}

}


/// Adds pattern-matching-related methods to [PanelShare].
extension PanelSharePatterns on PanelShare {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _PanelShare value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _PanelShare() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _PanelShare value)  $default,){
final _that = this;
switch (_that) {
case _PanelShare():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _PanelShare value)?  $default,){
final _that = this;
switch (_that) {
case _PanelShare() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( List<PanelShareSubscription> subscriptions,  List<PanelShareLink> links)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _PanelShare() when $default != null:
return $default(_that.subscriptions,_that.links);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( List<PanelShareSubscription> subscriptions,  List<PanelShareLink> links)  $default,) {final _that = this;
switch (_that) {
case _PanelShare():
return $default(_that.subscriptions,_that.links);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( List<PanelShareSubscription> subscriptions,  List<PanelShareLink> links)?  $default,) {final _that = this;
switch (_that) {
case _PanelShare() when $default != null:
return $default(_that.subscriptions,_that.links);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _PanelShare implements PanelShare {
  const _PanelShare({ List<PanelShareSubscription> subscriptions = const [],  List<PanelShareLink> links = const []}): _subscriptions = subscriptions,_links = links;
  factory _PanelShare.fromJson(Map<String, dynamic> json) => _$PanelShareFromJson(json);

 final  List<PanelShareSubscription> _subscriptions;
@override@JsonKey() List<PanelShareSubscription> get subscriptions {
  if (_subscriptions is EqualUnmodifiableListView) return _subscriptions;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_subscriptions);
}

 final  List<PanelShareLink> _links;
@override@JsonKey() List<PanelShareLink> get links {
  if (_links is EqualUnmodifiableListView) return _links;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_links);
}


/// Create a copy of PanelShare
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PanelShareCopyWith<_PanelShare> get copyWith => __$PanelShareCopyWithImpl<_PanelShare>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$PanelShareToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _PanelShare&&const DeepCollectionEquality().equals(other.subscriptions, _subscriptions)&&const DeepCollectionEquality().equals(other.links, _links));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,const DeepCollectionEquality().hash(_subscriptions),const DeepCollectionEquality().hash(_links));
}

@override
String toString() {
    return 'PanelShare(subscriptions: $subscriptions, links: $links)';
}


}

/// @nodoc
abstract mixin class _$PanelShareCopyWith<$Res> implements $PanelShareCopyWith<$Res> {
  factory _$PanelShareCopyWith(_PanelShare value, $Res Function(_PanelShare) _then) = __$PanelShareCopyWithImpl;
@override @useResult
$Res call({
 List<PanelShareSubscription> subscriptions, List<PanelShareLink> links
});




}
/// @nodoc
class __$PanelShareCopyWithImpl<$Res>
    implements _$PanelShareCopyWith<$Res> {
  __$PanelShareCopyWithImpl(this._self, this._then);

  final _PanelShare _self;
  final $Res Function(_PanelShare) _then;

/// Create a copy of PanelShare
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? subscriptions = null,Object? links = null,}) {
  return _then(_PanelShare(
subscriptions: null == subscriptions ? _self._subscriptions : subscriptions // ignore: cast_nullable_to_non_nullable
as List<PanelShareSubscription>,links: null == links ? _self._links : links // ignore: cast_nullable_to_non_nullable
as List<PanelShareLink>,
  ));
}


}


/// @nodoc
mixin _$PanelHostDisk {

 String get mount; int get total; int get free;
/// Create a copy of PanelHostDisk
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PanelHostDiskCopyWith<PanelHostDisk> get copyWith => _$PanelHostDiskCopyWithImpl<PanelHostDisk>(this as PanelHostDisk, _$identity);

  /// Serializes this PanelHostDisk to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as PanelHostDisk;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is PanelHostDisk&&(identical(other.mount, _this.mount) || other.mount == _this.mount)&&(identical(other.total, _this.total) || other.total == _this.total)&&(identical(other.free, _this.free) || other.free == _this.free));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as PanelHostDisk;
  return Object.hash(runtimeType,_this.mount,_this.total,_this.free);
}

@override
String toString() {
  final _this = this as PanelHostDisk;
  return 'PanelHostDisk(mount: ${_this.mount}, total: ${_this.total}, free: ${_this.free})';
}


}

/// @nodoc
abstract mixin class $PanelHostDiskCopyWith<$Res>  {
  factory $PanelHostDiskCopyWith(PanelHostDisk value, $Res Function(PanelHostDisk) _then) = _$PanelHostDiskCopyWithImpl;
@useResult
$Res call({
 String mount, int total, int free
});




}
/// @nodoc
class _$PanelHostDiskCopyWithImpl<$Res>
    implements $PanelHostDiskCopyWith<$Res> {
  _$PanelHostDiskCopyWithImpl(this._self, this._then);

  final PanelHostDisk _self;
  final $Res Function(PanelHostDisk) _then;

/// Create a copy of PanelHostDisk
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? mount = null,Object? total = null,Object? free = null,}) {
  return _then(PanelHostDisk(
mount: null == mount ? _self.mount : mount // ignore: cast_nullable_to_non_nullable
as String,total: null == total ? _self.total : total // ignore: cast_nullable_to_non_nullable
as int,free: null == free ? _self.free : free // ignore: cast_nullable_to_non_nullable
as int,
  ));
}

}


/// Adds pattern-matching-related methods to [PanelHostDisk].
extension PanelHostDiskPatterns on PanelHostDisk {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _PanelHostDisk value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _PanelHostDisk() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _PanelHostDisk value)  $default,){
final _that = this;
switch (_that) {
case _PanelHostDisk():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _PanelHostDisk value)?  $default,){
final _that = this;
switch (_that) {
case _PanelHostDisk() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String mount,  int total,  int free)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _PanelHostDisk() when $default != null:
return $default(_that.mount,_that.total,_that.free);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String mount,  int total,  int free)  $default,) {final _that = this;
switch (_that) {
case _PanelHostDisk():
return $default(_that.mount,_that.total,_that.free);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String mount,  int total,  int free)?  $default,) {final _that = this;
switch (_that) {
case _PanelHostDisk() when $default != null:
return $default(_that.mount,_that.total,_that.free);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _PanelHostDisk implements PanelHostDisk {
  const _PanelHostDisk({this.mount = '', this.total = 0, this.free = 0});
  factory _PanelHostDisk.fromJson(Map<String, dynamic> json) => _$PanelHostDiskFromJson(json);

@override@JsonKey() final  String mount;
@override@JsonKey() final  int total;
@override@JsonKey() final  int free;

/// Create a copy of PanelHostDisk
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PanelHostDiskCopyWith<_PanelHostDisk> get copyWith => __$PanelHostDiskCopyWithImpl<_PanelHostDisk>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$PanelHostDiskToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _PanelHostDisk&&(identical(other.mount, mount) || other.mount == mount)&&(identical(other.total, total) || other.total == total)&&(identical(other.free, free) || other.free == free));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,mount,total,free);
}

@override
String toString() {
    return 'PanelHostDisk(mount: $mount, total: $total, free: $free)';
}


}

/// @nodoc
abstract mixin class _$PanelHostDiskCopyWith<$Res> implements $PanelHostDiskCopyWith<$Res> {
  factory _$PanelHostDiskCopyWith(_PanelHostDisk value, $Res Function(_PanelHostDisk) _then) = __$PanelHostDiskCopyWithImpl;
@override @useResult
$Res call({
 String mount, int total, int free
});




}
/// @nodoc
class __$PanelHostDiskCopyWithImpl<$Res>
    implements _$PanelHostDiskCopyWith<$Res> {
  __$PanelHostDiskCopyWithImpl(this._self, this._then);

  final _PanelHostDisk _self;
  final $Res Function(_PanelHostDisk) _then;

/// Create a copy of PanelHostDisk
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? mount = null,Object? total = null,Object? free = null,}) {
  return _then(_PanelHostDisk(
mount: null == mount ? _self.mount : mount // ignore: cast_nullable_to_non_nullable
as String,total: null == total ? _self.total : total // ignore: cast_nullable_to_non_nullable
as int,free: null == free ? _self.free : free // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}


/// @nodoc
mixin _$PanelHostIssue {

 String get kind; String get level; String get target;
/// Create a copy of PanelHostIssue
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PanelHostIssueCopyWith<PanelHostIssue> get copyWith => _$PanelHostIssueCopyWithImpl<PanelHostIssue>(this as PanelHostIssue, _$identity);

  /// Serializes this PanelHostIssue to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as PanelHostIssue;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is PanelHostIssue&&(identical(other.kind, _this.kind) || other.kind == _this.kind)&&(identical(other.level, _this.level) || other.level == _this.level)&&(identical(other.target, _this.target) || other.target == _this.target));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as PanelHostIssue;
  return Object.hash(runtimeType,_this.kind,_this.level,_this.target);
}

@override
String toString() {
  final _this = this as PanelHostIssue;
  return 'PanelHostIssue(kind: ${_this.kind}, level: ${_this.level}, target: ${_this.target})';
}


}

/// @nodoc
abstract mixin class $PanelHostIssueCopyWith<$Res>  {
  factory $PanelHostIssueCopyWith(PanelHostIssue value, $Res Function(PanelHostIssue) _then) = _$PanelHostIssueCopyWithImpl;
@useResult
$Res call({
 String kind, String level, String target
});




}
/// @nodoc
class _$PanelHostIssueCopyWithImpl<$Res>
    implements $PanelHostIssueCopyWith<$Res> {
  _$PanelHostIssueCopyWithImpl(this._self, this._then);

  final PanelHostIssue _self;
  final $Res Function(PanelHostIssue) _then;

/// Create a copy of PanelHostIssue
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? kind = null,Object? level = null,Object? target = null,}) {
  return _then(PanelHostIssue(
kind: null == kind ? _self.kind : kind // ignore: cast_nullable_to_non_nullable
as String,level: null == level ? _self.level : level // ignore: cast_nullable_to_non_nullable
as String,target: null == target ? _self.target : target // ignore: cast_nullable_to_non_nullable
as String,
  ));
}

}


/// Adds pattern-matching-related methods to [PanelHostIssue].
extension PanelHostIssuePatterns on PanelHostIssue {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _PanelHostIssue value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _PanelHostIssue() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _PanelHostIssue value)  $default,){
final _that = this;
switch (_that) {
case _PanelHostIssue():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _PanelHostIssue value)?  $default,){
final _that = this;
switch (_that) {
case _PanelHostIssue() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String kind,  String level,  String target)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _PanelHostIssue() when $default != null:
return $default(_that.kind,_that.level,_that.target);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String kind,  String level,  String target)  $default,) {final _that = this;
switch (_that) {
case _PanelHostIssue():
return $default(_that.kind,_that.level,_that.target);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String kind,  String level,  String target)?  $default,) {final _that = this;
switch (_that) {
case _PanelHostIssue() when $default != null:
return $default(_that.kind,_that.level,_that.target);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _PanelHostIssue implements PanelHostIssue {
  const _PanelHostIssue({this.kind = '', this.level = 'ok', this.target = ''});
  factory _PanelHostIssue.fromJson(Map<String, dynamic> json) => _$PanelHostIssueFromJson(json);

@override@JsonKey() final  String kind;
@override@JsonKey() final  String level;
@override@JsonKey() final  String target;

/// Create a copy of PanelHostIssue
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PanelHostIssueCopyWith<_PanelHostIssue> get copyWith => __$PanelHostIssueCopyWithImpl<_PanelHostIssue>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$PanelHostIssueToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _PanelHostIssue&&(identical(other.kind, kind) || other.kind == kind)&&(identical(other.level, level) || other.level == level)&&(identical(other.target, target) || other.target == target));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,kind,level,target);
}

@override
String toString() {
    return 'PanelHostIssue(kind: $kind, level: $level, target: $target)';
}


}

/// @nodoc
abstract mixin class _$PanelHostIssueCopyWith<$Res> implements $PanelHostIssueCopyWith<$Res> {
  factory _$PanelHostIssueCopyWith(_PanelHostIssue value, $Res Function(_PanelHostIssue) _then) = __$PanelHostIssueCopyWithImpl;
@override @useResult
$Res call({
 String kind, String level, String target
});




}
/// @nodoc
class __$PanelHostIssueCopyWithImpl<$Res>
    implements _$PanelHostIssueCopyWith<$Res> {
  __$PanelHostIssueCopyWithImpl(this._self, this._then);

  final _PanelHostIssue _self;
  final $Res Function(_PanelHostIssue) _then;

/// Create a copy of PanelHostIssue
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? kind = null,Object? level = null,Object? target = null,}) {
  return _then(_PanelHostIssue(
kind: null == kind ? _self.kind : kind // ignore: cast_nullable_to_non_nullable
as String,level: null == level ? _self.level : level // ignore: cast_nullable_to_non_nullable
as String,target: null == target ? _self.target : target // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}


/// @nodoc
mixin _$PanelHostHealth {

 int? get uptimeSec; List<double>? get load; int? get cpus; int? get memTotal; int? get memAvailable; int? get swapTotal; int? get swapFree; List<PanelHostDisk> get disks; String get level; List<PanelHostIssue> get issues;
/// Create a copy of PanelHostHealth
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PanelHostHealthCopyWith<PanelHostHealth> get copyWith => _$PanelHostHealthCopyWithImpl<PanelHostHealth>(this as PanelHostHealth, _$identity);

  /// Serializes this PanelHostHealth to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as PanelHostHealth;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is PanelHostHealth&&(identical(other.uptimeSec, _this.uptimeSec) || other.uptimeSec == _this.uptimeSec)&&const DeepCollectionEquality().equals(other.load, _this.load)&&(identical(other.cpus, _this.cpus) || other.cpus == _this.cpus)&&(identical(other.memTotal, _this.memTotal) || other.memTotal == _this.memTotal)&&(identical(other.memAvailable, _this.memAvailable) || other.memAvailable == _this.memAvailable)&&(identical(other.swapTotal, _this.swapTotal) || other.swapTotal == _this.swapTotal)&&(identical(other.swapFree, _this.swapFree) || other.swapFree == _this.swapFree)&&const DeepCollectionEquality().equals(other.disks, _this.disks)&&(identical(other.level, _this.level) || other.level == _this.level)&&const DeepCollectionEquality().equals(other.issues, _this.issues));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as PanelHostHealth;
  return Object.hash(runtimeType,_this.uptimeSec,const DeepCollectionEquality().hash(_this.load),_this.cpus,_this.memTotal,_this.memAvailable,_this.swapTotal,_this.swapFree,const DeepCollectionEquality().hash(_this.disks),_this.level,const DeepCollectionEquality().hash(_this.issues));
}

@override
String toString() {
  final _this = this as PanelHostHealth;
  return 'PanelHostHealth(uptimeSec: ${_this.uptimeSec}, load: ${_this.load}, cpus: ${_this.cpus}, memTotal: ${_this.memTotal}, memAvailable: ${_this.memAvailable}, swapTotal: ${_this.swapTotal}, swapFree: ${_this.swapFree}, disks: ${_this.disks}, level: ${_this.level}, issues: ${_this.issues})';
}


}

/// @nodoc
abstract mixin class $PanelHostHealthCopyWith<$Res>  {
  factory $PanelHostHealthCopyWith(PanelHostHealth value, $Res Function(PanelHostHealth) _then) = _$PanelHostHealthCopyWithImpl;
@useResult
$Res call({
 int? uptimeSec, List<double>? load, int? cpus, int? memTotal, int? memAvailable, int? swapTotal, int? swapFree, List<PanelHostDisk> disks, String level, List<PanelHostIssue> issues
});




}
/// @nodoc
class _$PanelHostHealthCopyWithImpl<$Res>
    implements $PanelHostHealthCopyWith<$Res> {
  _$PanelHostHealthCopyWithImpl(this._self, this._then);

  final PanelHostHealth _self;
  final $Res Function(PanelHostHealth) _then;

/// Create a copy of PanelHostHealth
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? uptimeSec = freezed,Object? load = freezed,Object? cpus = freezed,Object? memTotal = freezed,Object? memAvailable = freezed,Object? swapTotal = freezed,Object? swapFree = freezed,Object? disks = null,Object? level = null,Object? issues = null,}) {
  return _then(PanelHostHealth(
uptimeSec: freezed == uptimeSec ? _self.uptimeSec : uptimeSec // ignore: cast_nullable_to_non_nullable
as int?,load: freezed == load ? _self.load : load // ignore: cast_nullable_to_non_nullable
as List<double>?,cpus: freezed == cpus ? _self.cpus : cpus // ignore: cast_nullable_to_non_nullable
as int?,memTotal: freezed == memTotal ? _self.memTotal : memTotal // ignore: cast_nullable_to_non_nullable
as int?,memAvailable: freezed == memAvailable ? _self.memAvailable : memAvailable // ignore: cast_nullable_to_non_nullable
as int?,swapTotal: freezed == swapTotal ? _self.swapTotal : swapTotal // ignore: cast_nullable_to_non_nullable
as int?,swapFree: freezed == swapFree ? _self.swapFree : swapFree // ignore: cast_nullable_to_non_nullable
as int?,disks: null == disks ? _self.disks : disks // ignore: cast_nullable_to_non_nullable
as List<PanelHostDisk>,level: null == level ? _self.level : level // ignore: cast_nullable_to_non_nullable
as String,issues: null == issues ? _self.issues : issues // ignore: cast_nullable_to_non_nullable
as List<PanelHostIssue>,
  ));
}

}


/// Adds pattern-matching-related methods to [PanelHostHealth].
extension PanelHostHealthPatterns on PanelHostHealth {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _PanelHostHealth value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _PanelHostHealth() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _PanelHostHealth value)  $default,){
final _that = this;
switch (_that) {
case _PanelHostHealth():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _PanelHostHealth value)?  $default,){
final _that = this;
switch (_that) {
case _PanelHostHealth() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( int? uptimeSec,  List<double>? load,  int? cpus,  int? memTotal,  int? memAvailable,  int? swapTotal,  int? swapFree,  List<PanelHostDisk> disks,  String level,  List<PanelHostIssue> issues)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _PanelHostHealth() when $default != null:
return $default(_that.uptimeSec,_that.load,_that.cpus,_that.memTotal,_that.memAvailable,_that.swapTotal,_that.swapFree,_that.disks,_that.level,_that.issues);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( int? uptimeSec,  List<double>? load,  int? cpus,  int? memTotal,  int? memAvailable,  int? swapTotal,  int? swapFree,  List<PanelHostDisk> disks,  String level,  List<PanelHostIssue> issues)  $default,) {final _that = this;
switch (_that) {
case _PanelHostHealth():
return $default(_that.uptimeSec,_that.load,_that.cpus,_that.memTotal,_that.memAvailable,_that.swapTotal,_that.swapFree,_that.disks,_that.level,_that.issues);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( int? uptimeSec,  List<double>? load,  int? cpus,  int? memTotal,  int? memAvailable,  int? swapTotal,  int? swapFree,  List<PanelHostDisk> disks,  String level,  List<PanelHostIssue> issues)?  $default,) {final _that = this;
switch (_that) {
case _PanelHostHealth() when $default != null:
return $default(_that.uptimeSec,_that.load,_that.cpus,_that.memTotal,_that.memAvailable,_that.swapTotal,_that.swapFree,_that.disks,_that.level,_that.issues);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _PanelHostHealth implements PanelHostHealth {
  const _PanelHostHealth({this.uptimeSec,  List<double>? load, this.cpus, this.memTotal, this.memAvailable, this.swapTotal, this.swapFree,  List<PanelHostDisk> disks = const [], this.level = 'ok',  List<PanelHostIssue> issues = const []}): _load = load,_disks = disks,_issues = issues;
  factory _PanelHostHealth.fromJson(Map<String, dynamic> json) => _$PanelHostHealthFromJson(json);

@override final  int? uptimeSec;
 final  List<double>? _load;
@override List<double>? get load {
  final value = _load;
  if (value == null) return null;
  if (_load is EqualUnmodifiableListView) return _load;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(value);
}

@override final  int? cpus;
@override final  int? memTotal;
@override final  int? memAvailable;
@override final  int? swapTotal;
@override final  int? swapFree;
 final  List<PanelHostDisk> _disks;
@override@JsonKey() List<PanelHostDisk> get disks {
  if (_disks is EqualUnmodifiableListView) return _disks;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_disks);
}

@override@JsonKey() final  String level;
 final  List<PanelHostIssue> _issues;
@override@JsonKey() List<PanelHostIssue> get issues {
  if (_issues is EqualUnmodifiableListView) return _issues;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_issues);
}


/// Create a copy of PanelHostHealth
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PanelHostHealthCopyWith<_PanelHostHealth> get copyWith => __$PanelHostHealthCopyWithImpl<_PanelHostHealth>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$PanelHostHealthToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _PanelHostHealth&&(identical(other.uptimeSec, uptimeSec) || other.uptimeSec == uptimeSec)&&const DeepCollectionEquality().equals(other.load, _load)&&(identical(other.cpus, cpus) || other.cpus == cpus)&&(identical(other.memTotal, memTotal) || other.memTotal == memTotal)&&(identical(other.memAvailable, memAvailable) || other.memAvailable == memAvailable)&&(identical(other.swapTotal, swapTotal) || other.swapTotal == swapTotal)&&(identical(other.swapFree, swapFree) || other.swapFree == swapFree)&&const DeepCollectionEquality().equals(other.disks, _disks)&&(identical(other.level, level) || other.level == level)&&const DeepCollectionEquality().equals(other.issues, _issues));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,uptimeSec,const DeepCollectionEquality().hash(_load),cpus,memTotal,memAvailable,swapTotal,swapFree,const DeepCollectionEquality().hash(_disks),level,const DeepCollectionEquality().hash(_issues));
}

@override
String toString() {
    return 'PanelHostHealth(uptimeSec: $uptimeSec, load: $load, cpus: $cpus, memTotal: $memTotal, memAvailable: $memAvailable, swapTotal: $swapTotal, swapFree: $swapFree, disks: $disks, level: $level, issues: $issues)';
}


}

/// @nodoc
abstract mixin class _$PanelHostHealthCopyWith<$Res> implements $PanelHostHealthCopyWith<$Res> {
  factory _$PanelHostHealthCopyWith(_PanelHostHealth value, $Res Function(_PanelHostHealth) _then) = __$PanelHostHealthCopyWithImpl;
@override @useResult
$Res call({
 int? uptimeSec, List<double>? load, int? cpus, int? memTotal, int? memAvailable, int? swapTotal, int? swapFree, List<PanelHostDisk> disks, String level, List<PanelHostIssue> issues
});




}
/// @nodoc
class __$PanelHostHealthCopyWithImpl<$Res>
    implements _$PanelHostHealthCopyWith<$Res> {
  __$PanelHostHealthCopyWithImpl(this._self, this._then);

  final _PanelHostHealth _self;
  final $Res Function(_PanelHostHealth) _then;

/// Create a copy of PanelHostHealth
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? uptimeSec = freezed,Object? load = freezed,Object? cpus = freezed,Object? memTotal = freezed,Object? memAvailable = freezed,Object? swapTotal = freezed,Object? swapFree = freezed,Object? disks = null,Object? level = null,Object? issues = null,}) {
  return _then(_PanelHostHealth(
uptimeSec: freezed == uptimeSec ? _self.uptimeSec : uptimeSec // ignore: cast_nullable_to_non_nullable
as int?,load: freezed == load ? _self._load : load // ignore: cast_nullable_to_non_nullable
as List<double>?,cpus: freezed == cpus ? _self.cpus : cpus // ignore: cast_nullable_to_non_nullable
as int?,memTotal: freezed == memTotal ? _self.memTotal : memTotal // ignore: cast_nullable_to_non_nullable
as int?,memAvailable: freezed == memAvailable ? _self.memAvailable : memAvailable // ignore: cast_nullable_to_non_nullable
as int?,swapTotal: freezed == swapTotal ? _self.swapTotal : swapTotal // ignore: cast_nullable_to_non_nullable
as int?,swapFree: freezed == swapFree ? _self.swapFree : swapFree // ignore: cast_nullable_to_non_nullable
as int?,disks: null == disks ? _self._disks : disks // ignore: cast_nullable_to_non_nullable
as List<PanelHostDisk>,level: null == level ? _self.level : level // ignore: cast_nullable_to_non_nullable
as String,issues: null == issues ? _self._issues : issues // ignore: cast_nullable_to_non_nullable
as List<PanelHostIssue>,
  ));
}


}

// dart format on
