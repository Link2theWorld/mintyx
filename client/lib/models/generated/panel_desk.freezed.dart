// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of '../panel_desk.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$PanelDockerPort {

 String get address; int get host; int get container; String get proto;
/// Create a copy of PanelDockerPort
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PanelDockerPortCopyWith<PanelDockerPort> get copyWith => _$PanelDockerPortCopyWithImpl<PanelDockerPort>(this as PanelDockerPort, _$identity);

  /// Serializes this PanelDockerPort to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as PanelDockerPort;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is PanelDockerPort&&(identical(other.address, _this.address) || other.address == _this.address)&&(identical(other.host, _this.host) || other.host == _this.host)&&(identical(other.container, _this.container) || other.container == _this.container)&&(identical(other.proto, _this.proto) || other.proto == _this.proto));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as PanelDockerPort;
  return Object.hash(runtimeType,_this.address,_this.host,_this.container,_this.proto);
}

@override
String toString() {
  final _this = this as PanelDockerPort;
  return 'PanelDockerPort(address: ${_this.address}, host: ${_this.host}, container: ${_this.container}, proto: ${_this.proto})';
}


}

/// @nodoc
abstract mixin class $PanelDockerPortCopyWith<$Res>  {
  factory $PanelDockerPortCopyWith(PanelDockerPort value, $Res Function(PanelDockerPort) _then) = _$PanelDockerPortCopyWithImpl;
@useResult
$Res call({
 String address, int host, int container, String proto
});




}
/// @nodoc
class _$PanelDockerPortCopyWithImpl<$Res>
    implements $PanelDockerPortCopyWith<$Res> {
  _$PanelDockerPortCopyWithImpl(this._self, this._then);

  final PanelDockerPort _self;
  final $Res Function(PanelDockerPort) _then;

/// Create a copy of PanelDockerPort
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? address = null,Object? host = null,Object? container = null,Object? proto = null,}) {
  return _then(PanelDockerPort(
address: null == address ? _self.address : address // ignore: cast_nullable_to_non_nullable
as String,host: null == host ? _self.host : host // ignore: cast_nullable_to_non_nullable
as int,container: null == container ? _self.container : container // ignore: cast_nullable_to_non_nullable
as int,proto: null == proto ? _self.proto : proto // ignore: cast_nullable_to_non_nullable
as String,
  ));
}

}


/// Adds pattern-matching-related methods to [PanelDockerPort].
extension PanelDockerPortPatterns on PanelDockerPort {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _PanelDockerPort value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _PanelDockerPort() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _PanelDockerPort value)  $default,){
final _that = this;
switch (_that) {
case _PanelDockerPort():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _PanelDockerPort value)?  $default,){
final _that = this;
switch (_that) {
case _PanelDockerPort() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String address,  int host,  int container,  String proto)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _PanelDockerPort() when $default != null:
return $default(_that.address,_that.host,_that.container,_that.proto);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String address,  int host,  int container,  String proto)  $default,) {final _that = this;
switch (_that) {
case _PanelDockerPort():
return $default(_that.address,_that.host,_that.container,_that.proto);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String address,  int host,  int container,  String proto)?  $default,) {final _that = this;
switch (_that) {
case _PanelDockerPort() when $default != null:
return $default(_that.address,_that.host,_that.container,_that.proto);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _PanelDockerPort implements PanelDockerPort {
  const _PanelDockerPort({this.address = '', this.host = 0, this.container = 0, this.proto = 'tcp'});
  factory _PanelDockerPort.fromJson(Map<String, dynamic> json) => _$PanelDockerPortFromJson(json);

@override@JsonKey() final  String address;
@override@JsonKey() final  int host;
@override@JsonKey() final  int container;
@override@JsonKey() final  String proto;

/// Create a copy of PanelDockerPort
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PanelDockerPortCopyWith<_PanelDockerPort> get copyWith => __$PanelDockerPortCopyWithImpl<_PanelDockerPort>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$PanelDockerPortToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _PanelDockerPort&&(identical(other.address, address) || other.address == address)&&(identical(other.host, host) || other.host == host)&&(identical(other.container, container) || other.container == container)&&(identical(other.proto, proto) || other.proto == proto));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,address,host,container,proto);
}

@override
String toString() {
    return 'PanelDockerPort(address: $address, host: $host, container: $container, proto: $proto)';
}


}

/// @nodoc
abstract mixin class _$PanelDockerPortCopyWith<$Res> implements $PanelDockerPortCopyWith<$Res> {
  factory _$PanelDockerPortCopyWith(_PanelDockerPort value, $Res Function(_PanelDockerPort) _then) = __$PanelDockerPortCopyWithImpl;
@override @useResult
$Res call({
 String address, int host, int container, String proto
});




}
/// @nodoc
class __$PanelDockerPortCopyWithImpl<$Res>
    implements _$PanelDockerPortCopyWith<$Res> {
  __$PanelDockerPortCopyWithImpl(this._self, this._then);

  final _PanelDockerPort _self;
  final $Res Function(_PanelDockerPort) _then;

/// Create a copy of PanelDockerPort
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? address = null,Object? host = null,Object? container = null,Object? proto = null,}) {
  return _then(_PanelDockerPort(
address: null == address ? _self.address : address // ignore: cast_nullable_to_non_nullable
as String,host: null == host ? _self.host : host // ignore: cast_nullable_to_non_nullable
as int,container: null == container ? _self.container : container // ignore: cast_nullable_to_non_nullable
as int,proto: null == proto ? _self.proto : proto // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}


/// @nodoc
mixin _$PanelDockerContainer {

 String get id; String get name; String get image; String get state; String get status; String get health; List<PanelDockerPort> get ports; String get project; DateTime? get createdAt;
/// Create a copy of PanelDockerContainer
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PanelDockerContainerCopyWith<PanelDockerContainer> get copyWith => _$PanelDockerContainerCopyWithImpl<PanelDockerContainer>(this as PanelDockerContainer, _$identity);

  /// Serializes this PanelDockerContainer to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as PanelDockerContainer;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is PanelDockerContainer&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.name, _this.name) || other.name == _this.name)&&(identical(other.image, _this.image) || other.image == _this.image)&&(identical(other.state, _this.state) || other.state == _this.state)&&(identical(other.status, _this.status) || other.status == _this.status)&&(identical(other.health, _this.health) || other.health == _this.health)&&const DeepCollectionEquality().equals(other.ports, _this.ports)&&(identical(other.project, _this.project) || other.project == _this.project)&&(identical(other.createdAt, _this.createdAt) || other.createdAt == _this.createdAt));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as PanelDockerContainer;
  return Object.hash(runtimeType,_this.id,_this.name,_this.image,_this.state,_this.status,_this.health,const DeepCollectionEquality().hash(_this.ports),_this.project,_this.createdAt);
}

@override
String toString() {
  final _this = this as PanelDockerContainer;
  return 'PanelDockerContainer(id: ${_this.id}, name: ${_this.name}, image: ${_this.image}, state: ${_this.state}, status: ${_this.status}, health: ${_this.health}, ports: ${_this.ports}, project: ${_this.project}, createdAt: ${_this.createdAt})';
}


}

/// @nodoc
abstract mixin class $PanelDockerContainerCopyWith<$Res>  {
  factory $PanelDockerContainerCopyWith(PanelDockerContainer value, $Res Function(PanelDockerContainer) _then) = _$PanelDockerContainerCopyWithImpl;
@useResult
$Res call({
 String id, String name, String image, String state, String status, String health, List<PanelDockerPort> ports, String project, DateTime? createdAt
});




}
/// @nodoc
class _$PanelDockerContainerCopyWithImpl<$Res>
    implements $PanelDockerContainerCopyWith<$Res> {
  _$PanelDockerContainerCopyWithImpl(this._self, this._then);

  final PanelDockerContainer _self;
  final $Res Function(PanelDockerContainer) _then;

/// Create a copy of PanelDockerContainer
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? name = null,Object? image = null,Object? state = null,Object? status = null,Object? health = null,Object? ports = null,Object? project = null,Object? createdAt = freezed,}) {
  return _then(PanelDockerContainer(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,image: null == image ? _self.image : image // ignore: cast_nullable_to_non_nullable
as String,state: null == state ? _self.state : state // ignore: cast_nullable_to_non_nullable
as String,status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as String,health: null == health ? _self.health : health // ignore: cast_nullable_to_non_nullable
as String,ports: null == ports ? _self.ports : ports // ignore: cast_nullable_to_non_nullable
as List<PanelDockerPort>,project: null == project ? _self.project : project // ignore: cast_nullable_to_non_nullable
as String,createdAt: freezed == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as DateTime?,
  ));
}

}


/// Adds pattern-matching-related methods to [PanelDockerContainer].
extension PanelDockerContainerPatterns on PanelDockerContainer {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _PanelDockerContainer value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _PanelDockerContainer() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _PanelDockerContainer value)  $default,){
final _that = this;
switch (_that) {
case _PanelDockerContainer():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _PanelDockerContainer value)?  $default,){
final _that = this;
switch (_that) {
case _PanelDockerContainer() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String id,  String name,  String image,  String state,  String status,  String health,  List<PanelDockerPort> ports,  String project,  DateTime? createdAt)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _PanelDockerContainer() when $default != null:
return $default(_that.id,_that.name,_that.image,_that.state,_that.status,_that.health,_that.ports,_that.project,_that.createdAt);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String id,  String name,  String image,  String state,  String status,  String health,  List<PanelDockerPort> ports,  String project,  DateTime? createdAt)  $default,) {final _that = this;
switch (_that) {
case _PanelDockerContainer():
return $default(_that.id,_that.name,_that.image,_that.state,_that.status,_that.health,_that.ports,_that.project,_that.createdAt);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String id,  String name,  String image,  String state,  String status,  String health,  List<PanelDockerPort> ports,  String project,  DateTime? createdAt)?  $default,) {final _that = this;
switch (_that) {
case _PanelDockerContainer() when $default != null:
return $default(_that.id,_that.name,_that.image,_that.state,_that.status,_that.health,_that.ports,_that.project,_that.createdAt);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _PanelDockerContainer implements PanelDockerContainer {
  const _PanelDockerContainer({required this.id, this.name = '', this.image = '', this.state = '', this.status = '', this.health = '',  List<PanelDockerPort> ports = const [], this.project = '', this.createdAt}): _ports = ports;
  factory _PanelDockerContainer.fromJson(Map<String, dynamic> json) => _$PanelDockerContainerFromJson(json);

@override final  String id;
@override@JsonKey() final  String name;
@override@JsonKey() final  String image;
@override@JsonKey() final  String state;
@override@JsonKey() final  String status;
@override@JsonKey() final  String health;
 final  List<PanelDockerPort> _ports;
@override@JsonKey() List<PanelDockerPort> get ports {
  if (_ports is EqualUnmodifiableListView) return _ports;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_ports);
}

@override@JsonKey() final  String project;
@override final  DateTime? createdAt;

/// Create a copy of PanelDockerContainer
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PanelDockerContainerCopyWith<_PanelDockerContainer> get copyWith => __$PanelDockerContainerCopyWithImpl<_PanelDockerContainer>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$PanelDockerContainerToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _PanelDockerContainer&&(identical(other.id, id) || other.id == id)&&(identical(other.name, name) || other.name == name)&&(identical(other.image, image) || other.image == image)&&(identical(other.state, state) || other.state == state)&&(identical(other.status, status) || other.status == status)&&(identical(other.health, health) || other.health == health)&&const DeepCollectionEquality().equals(other.ports, _ports)&&(identical(other.project, project) || other.project == project)&&(identical(other.createdAt, createdAt) || other.createdAt == createdAt));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,name,image,state,status,health,const DeepCollectionEquality().hash(_ports),project,createdAt);
}

@override
String toString() {
    return 'PanelDockerContainer(id: $id, name: $name, image: $image, state: $state, status: $status, health: $health, ports: $ports, project: $project, createdAt: $createdAt)';
}


}

/// @nodoc
abstract mixin class _$PanelDockerContainerCopyWith<$Res> implements $PanelDockerContainerCopyWith<$Res> {
  factory _$PanelDockerContainerCopyWith(_PanelDockerContainer value, $Res Function(_PanelDockerContainer) _then) = __$PanelDockerContainerCopyWithImpl;
@override @useResult
$Res call({
 String id, String name, String image, String state, String status, String health, List<PanelDockerPort> ports, String project, DateTime? createdAt
});




}
/// @nodoc
class __$PanelDockerContainerCopyWithImpl<$Res>
    implements _$PanelDockerContainerCopyWith<$Res> {
  __$PanelDockerContainerCopyWithImpl(this._self, this._then);

  final _PanelDockerContainer _self;
  final $Res Function(_PanelDockerContainer) _then;

/// Create a copy of PanelDockerContainer
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? name = null,Object? image = null,Object? state = null,Object? status = null,Object? health = null,Object? ports = null,Object? project = null,Object? createdAt = freezed,}) {
  return _then(_PanelDockerContainer(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,image: null == image ? _self.image : image // ignore: cast_nullable_to_non_nullable
as String,state: null == state ? _self.state : state // ignore: cast_nullable_to_non_nullable
as String,status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as String,health: null == health ? _self.health : health // ignore: cast_nullable_to_non_nullable
as String,ports: null == ports ? _self._ports : ports // ignore: cast_nullable_to_non_nullable
as List<PanelDockerPort>,project: null == project ? _self.project : project // ignore: cast_nullable_to_non_nullable
as String,createdAt: freezed == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as DateTime?,
  ));
}


}


/// @nodoc
mixin _$PanelDockerImage {

 String get id; String get name; int get size; DateTime? get createdAt; int get containers;
/// Create a copy of PanelDockerImage
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PanelDockerImageCopyWith<PanelDockerImage> get copyWith => _$PanelDockerImageCopyWithImpl<PanelDockerImage>(this as PanelDockerImage, _$identity);

  /// Serializes this PanelDockerImage to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as PanelDockerImage;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is PanelDockerImage&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.name, _this.name) || other.name == _this.name)&&(identical(other.size, _this.size) || other.size == _this.size)&&(identical(other.createdAt, _this.createdAt) || other.createdAt == _this.createdAt)&&(identical(other.containers, _this.containers) || other.containers == _this.containers));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as PanelDockerImage;
  return Object.hash(runtimeType,_this.id,_this.name,_this.size,_this.createdAt,_this.containers);
}

@override
String toString() {
  final _this = this as PanelDockerImage;
  return 'PanelDockerImage(id: ${_this.id}, name: ${_this.name}, size: ${_this.size}, createdAt: ${_this.createdAt}, containers: ${_this.containers})';
}


}

/// @nodoc
abstract mixin class $PanelDockerImageCopyWith<$Res>  {
  factory $PanelDockerImageCopyWith(PanelDockerImage value, $Res Function(PanelDockerImage) _then) = _$PanelDockerImageCopyWithImpl;
@useResult
$Res call({
 String id, String name, int size, DateTime? createdAt, int containers
});




}
/// @nodoc
class _$PanelDockerImageCopyWithImpl<$Res>
    implements $PanelDockerImageCopyWith<$Res> {
  _$PanelDockerImageCopyWithImpl(this._self, this._then);

  final PanelDockerImage _self;
  final $Res Function(PanelDockerImage) _then;

/// Create a copy of PanelDockerImage
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? name = null,Object? size = null,Object? createdAt = freezed,Object? containers = null,}) {
  return _then(PanelDockerImage(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,size: null == size ? _self.size : size // ignore: cast_nullable_to_non_nullable
as int,createdAt: freezed == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as DateTime?,containers: null == containers ? _self.containers : containers // ignore: cast_nullable_to_non_nullable
as int,
  ));
}

}


/// Adds pattern-matching-related methods to [PanelDockerImage].
extension PanelDockerImagePatterns on PanelDockerImage {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _PanelDockerImage value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _PanelDockerImage() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _PanelDockerImage value)  $default,){
final _that = this;
switch (_that) {
case _PanelDockerImage():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _PanelDockerImage value)?  $default,){
final _that = this;
switch (_that) {
case _PanelDockerImage() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String id,  String name,  int size,  DateTime? createdAt,  int containers)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _PanelDockerImage() when $default != null:
return $default(_that.id,_that.name,_that.size,_that.createdAt,_that.containers);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String id,  String name,  int size,  DateTime? createdAt,  int containers)  $default,) {final _that = this;
switch (_that) {
case _PanelDockerImage():
return $default(_that.id,_that.name,_that.size,_that.createdAt,_that.containers);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String id,  String name,  int size,  DateTime? createdAt,  int containers)?  $default,) {final _that = this;
switch (_that) {
case _PanelDockerImage() when $default != null:
return $default(_that.id,_that.name,_that.size,_that.createdAt,_that.containers);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _PanelDockerImage implements PanelDockerImage {
  const _PanelDockerImage({required this.id, this.name = '', this.size = 0, this.createdAt, this.containers = 0});
  factory _PanelDockerImage.fromJson(Map<String, dynamic> json) => _$PanelDockerImageFromJson(json);

@override final  String id;
@override@JsonKey() final  String name;
@override@JsonKey() final  int size;
@override final  DateTime? createdAt;
@override@JsonKey() final  int containers;

/// Create a copy of PanelDockerImage
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PanelDockerImageCopyWith<_PanelDockerImage> get copyWith => __$PanelDockerImageCopyWithImpl<_PanelDockerImage>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$PanelDockerImageToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _PanelDockerImage&&(identical(other.id, id) || other.id == id)&&(identical(other.name, name) || other.name == name)&&(identical(other.size, size) || other.size == size)&&(identical(other.createdAt, createdAt) || other.createdAt == createdAt)&&(identical(other.containers, containers) || other.containers == containers));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,name,size,createdAt,containers);
}

@override
String toString() {
    return 'PanelDockerImage(id: $id, name: $name, size: $size, createdAt: $createdAt, containers: $containers)';
}


}

/// @nodoc
abstract mixin class _$PanelDockerImageCopyWith<$Res> implements $PanelDockerImageCopyWith<$Res> {
  factory _$PanelDockerImageCopyWith(_PanelDockerImage value, $Res Function(_PanelDockerImage) _then) = __$PanelDockerImageCopyWithImpl;
@override @useResult
$Res call({
 String id, String name, int size, DateTime? createdAt, int containers
});




}
/// @nodoc
class __$PanelDockerImageCopyWithImpl<$Res>
    implements _$PanelDockerImageCopyWith<$Res> {
  __$PanelDockerImageCopyWithImpl(this._self, this._then);

  final _PanelDockerImage _self;
  final $Res Function(_PanelDockerImage) _then;

/// Create a copy of PanelDockerImage
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? name = null,Object? size = null,Object? createdAt = freezed,Object? containers = null,}) {
  return _then(_PanelDockerImage(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,size: null == size ? _self.size : size // ignore: cast_nullable_to_non_nullable
as int,createdAt: freezed == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as DateTime?,containers: null == containers ? _self.containers : containers // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}


/// @nodoc
mixin _$PanelDockerUsage {

 String get kind; int get size; int get reclaimable;
/// Create a copy of PanelDockerUsage
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PanelDockerUsageCopyWith<PanelDockerUsage> get copyWith => _$PanelDockerUsageCopyWithImpl<PanelDockerUsage>(this as PanelDockerUsage, _$identity);

  /// Serializes this PanelDockerUsage to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as PanelDockerUsage;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is PanelDockerUsage&&(identical(other.kind, _this.kind) || other.kind == _this.kind)&&(identical(other.size, _this.size) || other.size == _this.size)&&(identical(other.reclaimable, _this.reclaimable) || other.reclaimable == _this.reclaimable));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as PanelDockerUsage;
  return Object.hash(runtimeType,_this.kind,_this.size,_this.reclaimable);
}

@override
String toString() {
  final _this = this as PanelDockerUsage;
  return 'PanelDockerUsage(kind: ${_this.kind}, size: ${_this.size}, reclaimable: ${_this.reclaimable})';
}


}

/// @nodoc
abstract mixin class $PanelDockerUsageCopyWith<$Res>  {
  factory $PanelDockerUsageCopyWith(PanelDockerUsage value, $Res Function(PanelDockerUsage) _then) = _$PanelDockerUsageCopyWithImpl;
@useResult
$Res call({
 String kind, int size, int reclaimable
});




}
/// @nodoc
class _$PanelDockerUsageCopyWithImpl<$Res>
    implements $PanelDockerUsageCopyWith<$Res> {
  _$PanelDockerUsageCopyWithImpl(this._self, this._then);

  final PanelDockerUsage _self;
  final $Res Function(PanelDockerUsage) _then;

/// Create a copy of PanelDockerUsage
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? kind = null,Object? size = null,Object? reclaimable = null,}) {
  return _then(PanelDockerUsage(
kind: null == kind ? _self.kind : kind // ignore: cast_nullable_to_non_nullable
as String,size: null == size ? _self.size : size // ignore: cast_nullable_to_non_nullable
as int,reclaimable: null == reclaimable ? _self.reclaimable : reclaimable // ignore: cast_nullable_to_non_nullable
as int,
  ));
}

}


/// Adds pattern-matching-related methods to [PanelDockerUsage].
extension PanelDockerUsagePatterns on PanelDockerUsage {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _PanelDockerUsage value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _PanelDockerUsage() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _PanelDockerUsage value)  $default,){
final _that = this;
switch (_that) {
case _PanelDockerUsage():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _PanelDockerUsage value)?  $default,){
final _that = this;
switch (_that) {
case _PanelDockerUsage() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String kind,  int size,  int reclaimable)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _PanelDockerUsage() when $default != null:
return $default(_that.kind,_that.size,_that.reclaimable);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String kind,  int size,  int reclaimable)  $default,) {final _that = this;
switch (_that) {
case _PanelDockerUsage():
return $default(_that.kind,_that.size,_that.reclaimable);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String kind,  int size,  int reclaimable)?  $default,) {final _that = this;
switch (_that) {
case _PanelDockerUsage() when $default != null:
return $default(_that.kind,_that.size,_that.reclaimable);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _PanelDockerUsage implements PanelDockerUsage {
  const _PanelDockerUsage({this.kind = '', this.size = 0, this.reclaimable = 0});
  factory _PanelDockerUsage.fromJson(Map<String, dynamic> json) => _$PanelDockerUsageFromJson(json);

@override@JsonKey() final  String kind;
@override@JsonKey() final  int size;
@override@JsonKey() final  int reclaimable;

/// Create a copy of PanelDockerUsage
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PanelDockerUsageCopyWith<_PanelDockerUsage> get copyWith => __$PanelDockerUsageCopyWithImpl<_PanelDockerUsage>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$PanelDockerUsageToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _PanelDockerUsage&&(identical(other.kind, kind) || other.kind == kind)&&(identical(other.size, size) || other.size == size)&&(identical(other.reclaimable, reclaimable) || other.reclaimable == reclaimable));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,kind,size,reclaimable);
}

@override
String toString() {
    return 'PanelDockerUsage(kind: $kind, size: $size, reclaimable: $reclaimable)';
}


}

/// @nodoc
abstract mixin class _$PanelDockerUsageCopyWith<$Res> implements $PanelDockerUsageCopyWith<$Res> {
  factory _$PanelDockerUsageCopyWith(_PanelDockerUsage value, $Res Function(_PanelDockerUsage) _then) = __$PanelDockerUsageCopyWithImpl;
@override @useResult
$Res call({
 String kind, int size, int reclaimable
});




}
/// @nodoc
class __$PanelDockerUsageCopyWithImpl<$Res>
    implements _$PanelDockerUsageCopyWith<$Res> {
  __$PanelDockerUsageCopyWithImpl(this._self, this._then);

  final _PanelDockerUsage _self;
  final $Res Function(_PanelDockerUsage) _then;

/// Create a copy of PanelDockerUsage
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? kind = null,Object? size = null,Object? reclaimable = null,}) {
  return _then(_PanelDockerUsage(
kind: null == kind ? _self.kind : kind // ignore: cast_nullable_to_non_nullable
as String,size: null == size ? _self.size : size // ignore: cast_nullable_to_non_nullable
as int,reclaimable: null == reclaimable ? _self.reclaimable : reclaimable // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}


/// @nodoc
mixin _$PanelDocker {

 bool get supported; String get reason; bool get installed; bool get running; String get version; List<PanelDockerContainer> get containers; List<PanelDockerImage> get images; List<PanelDockerUsage> get usage;
/// Create a copy of PanelDocker
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PanelDockerCopyWith<PanelDocker> get copyWith => _$PanelDockerCopyWithImpl<PanelDocker>(this as PanelDocker, _$identity);

  /// Serializes this PanelDocker to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as PanelDocker;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is PanelDocker&&(identical(other.supported, _this.supported) || other.supported == _this.supported)&&(identical(other.reason, _this.reason) || other.reason == _this.reason)&&(identical(other.installed, _this.installed) || other.installed == _this.installed)&&(identical(other.running, _this.running) || other.running == _this.running)&&(identical(other.version, _this.version) || other.version == _this.version)&&const DeepCollectionEquality().equals(other.containers, _this.containers)&&const DeepCollectionEquality().equals(other.images, _this.images)&&const DeepCollectionEquality().equals(other.usage, _this.usage));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as PanelDocker;
  return Object.hash(runtimeType,_this.supported,_this.reason,_this.installed,_this.running,_this.version,const DeepCollectionEquality().hash(_this.containers),const DeepCollectionEquality().hash(_this.images),const DeepCollectionEquality().hash(_this.usage));
}

@override
String toString() {
  final _this = this as PanelDocker;
  return 'PanelDocker(supported: ${_this.supported}, reason: ${_this.reason}, installed: ${_this.installed}, running: ${_this.running}, version: ${_this.version}, containers: ${_this.containers}, images: ${_this.images}, usage: ${_this.usage})';
}


}

/// @nodoc
abstract mixin class $PanelDockerCopyWith<$Res>  {
  factory $PanelDockerCopyWith(PanelDocker value, $Res Function(PanelDocker) _then) = _$PanelDockerCopyWithImpl;
@useResult
$Res call({
 bool supported, String reason, bool installed, bool running, String version, List<PanelDockerContainer> containers, List<PanelDockerImage> images, List<PanelDockerUsage> usage
});




}
/// @nodoc
class _$PanelDockerCopyWithImpl<$Res>
    implements $PanelDockerCopyWith<$Res> {
  _$PanelDockerCopyWithImpl(this._self, this._then);

  final PanelDocker _self;
  final $Res Function(PanelDocker) _then;

/// Create a copy of PanelDocker
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? supported = null,Object? reason = null,Object? installed = null,Object? running = null,Object? version = null,Object? containers = null,Object? images = null,Object? usage = null,}) {
  return _then(PanelDocker(
supported: null == supported ? _self.supported : supported // ignore: cast_nullable_to_non_nullable
as bool,reason: null == reason ? _self.reason : reason // ignore: cast_nullable_to_non_nullable
as String,installed: null == installed ? _self.installed : installed // ignore: cast_nullable_to_non_nullable
as bool,running: null == running ? _self.running : running // ignore: cast_nullable_to_non_nullable
as bool,version: null == version ? _self.version : version // ignore: cast_nullable_to_non_nullable
as String,containers: null == containers ? _self.containers : containers // ignore: cast_nullable_to_non_nullable
as List<PanelDockerContainer>,images: null == images ? _self.images : images // ignore: cast_nullable_to_non_nullable
as List<PanelDockerImage>,usage: null == usage ? _self.usage : usage // ignore: cast_nullable_to_non_nullable
as List<PanelDockerUsage>,
  ));
}

}


/// Adds pattern-matching-related methods to [PanelDocker].
extension PanelDockerPatterns on PanelDocker {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _PanelDocker value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _PanelDocker() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _PanelDocker value)  $default,){
final _that = this;
switch (_that) {
case _PanelDocker():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _PanelDocker value)?  $default,){
final _that = this;
switch (_that) {
case _PanelDocker() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( bool supported,  String reason,  bool installed,  bool running,  String version,  List<PanelDockerContainer> containers,  List<PanelDockerImage> images,  List<PanelDockerUsage> usage)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _PanelDocker() when $default != null:
return $default(_that.supported,_that.reason,_that.installed,_that.running,_that.version,_that.containers,_that.images,_that.usage);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( bool supported,  String reason,  bool installed,  bool running,  String version,  List<PanelDockerContainer> containers,  List<PanelDockerImage> images,  List<PanelDockerUsage> usage)  $default,) {final _that = this;
switch (_that) {
case _PanelDocker():
return $default(_that.supported,_that.reason,_that.installed,_that.running,_that.version,_that.containers,_that.images,_that.usage);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( bool supported,  String reason,  bool installed,  bool running,  String version,  List<PanelDockerContainer> containers,  List<PanelDockerImage> images,  List<PanelDockerUsage> usage)?  $default,) {final _that = this;
switch (_that) {
case _PanelDocker() when $default != null:
return $default(_that.supported,_that.reason,_that.installed,_that.running,_that.version,_that.containers,_that.images,_that.usage);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _PanelDocker implements PanelDocker {
  const _PanelDocker({this.supported = false, this.reason = '', this.installed = false, this.running = false, this.version = '',  List<PanelDockerContainer> containers = const [],  List<PanelDockerImage> images = const [],  List<PanelDockerUsage> usage = const []}): _containers = containers,_images = images,_usage = usage;
  factory _PanelDocker.fromJson(Map<String, dynamic> json) => _$PanelDockerFromJson(json);

@override@JsonKey() final  bool supported;
@override@JsonKey() final  String reason;
@override@JsonKey() final  bool installed;
@override@JsonKey() final  bool running;
@override@JsonKey() final  String version;
 final  List<PanelDockerContainer> _containers;
@override@JsonKey() List<PanelDockerContainer> get containers {
  if (_containers is EqualUnmodifiableListView) return _containers;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_containers);
}

 final  List<PanelDockerImage> _images;
@override@JsonKey() List<PanelDockerImage> get images {
  if (_images is EqualUnmodifiableListView) return _images;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_images);
}

 final  List<PanelDockerUsage> _usage;
@override@JsonKey() List<PanelDockerUsage> get usage {
  if (_usage is EqualUnmodifiableListView) return _usage;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_usage);
}


/// Create a copy of PanelDocker
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PanelDockerCopyWith<_PanelDocker> get copyWith => __$PanelDockerCopyWithImpl<_PanelDocker>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$PanelDockerToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _PanelDocker&&(identical(other.supported, supported) || other.supported == supported)&&(identical(other.reason, reason) || other.reason == reason)&&(identical(other.installed, installed) || other.installed == installed)&&(identical(other.running, running) || other.running == running)&&(identical(other.version, version) || other.version == version)&&const DeepCollectionEquality().equals(other.containers, _containers)&&const DeepCollectionEquality().equals(other.images, _images)&&const DeepCollectionEquality().equals(other.usage, _usage));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,supported,reason,installed,running,version,const DeepCollectionEquality().hash(_containers),const DeepCollectionEquality().hash(_images),const DeepCollectionEquality().hash(_usage));
}

@override
String toString() {
    return 'PanelDocker(supported: $supported, reason: $reason, installed: $installed, running: $running, version: $version, containers: $containers, images: $images, usage: $usage)';
}


}

/// @nodoc
abstract mixin class _$PanelDockerCopyWith<$Res> implements $PanelDockerCopyWith<$Res> {
  factory _$PanelDockerCopyWith(_PanelDocker value, $Res Function(_PanelDocker) _then) = __$PanelDockerCopyWithImpl;
@override @useResult
$Res call({
 bool supported, String reason, bool installed, bool running, String version, List<PanelDockerContainer> containers, List<PanelDockerImage> images, List<PanelDockerUsage> usage
});




}
/// @nodoc
class __$PanelDockerCopyWithImpl<$Res>
    implements _$PanelDockerCopyWith<$Res> {
  __$PanelDockerCopyWithImpl(this._self, this._then);

  final _PanelDocker _self;
  final $Res Function(_PanelDocker) _then;

/// Create a copy of PanelDocker
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? supported = null,Object? reason = null,Object? installed = null,Object? running = null,Object? version = null,Object? containers = null,Object? images = null,Object? usage = null,}) {
  return _then(_PanelDocker(
supported: null == supported ? _self.supported : supported // ignore: cast_nullable_to_non_nullable
as bool,reason: null == reason ? _self.reason : reason // ignore: cast_nullable_to_non_nullable
as String,installed: null == installed ? _self.installed : installed // ignore: cast_nullable_to_non_nullable
as bool,running: null == running ? _self.running : running // ignore: cast_nullable_to_non_nullable
as bool,version: null == version ? _self.version : version // ignore: cast_nullable_to_non_nullable
as String,containers: null == containers ? _self._containers : containers // ignore: cast_nullable_to_non_nullable
as List<PanelDockerContainer>,images: null == images ? _self._images : images // ignore: cast_nullable_to_non_nullable
as List<PanelDockerImage>,usage: null == usage ? _self._usage : usage // ignore: cast_nullable_to_non_nullable
as List<PanelDockerUsage>,
  ));
}


}


/// @nodoc
mixin _$PanelDockerStats {

 String get id; double get cpuPercent; int get memUsed; int get memLimit; int get netRx; int get netTx;
/// Create a copy of PanelDockerStats
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PanelDockerStatsCopyWith<PanelDockerStats> get copyWith => _$PanelDockerStatsCopyWithImpl<PanelDockerStats>(this as PanelDockerStats, _$identity);

  /// Serializes this PanelDockerStats to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as PanelDockerStats;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is PanelDockerStats&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.cpuPercent, _this.cpuPercent) || other.cpuPercent == _this.cpuPercent)&&(identical(other.memUsed, _this.memUsed) || other.memUsed == _this.memUsed)&&(identical(other.memLimit, _this.memLimit) || other.memLimit == _this.memLimit)&&(identical(other.netRx, _this.netRx) || other.netRx == _this.netRx)&&(identical(other.netTx, _this.netTx) || other.netTx == _this.netTx));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as PanelDockerStats;
  return Object.hash(runtimeType,_this.id,_this.cpuPercent,_this.memUsed,_this.memLimit,_this.netRx,_this.netTx);
}

@override
String toString() {
  final _this = this as PanelDockerStats;
  return 'PanelDockerStats(id: ${_this.id}, cpuPercent: ${_this.cpuPercent}, memUsed: ${_this.memUsed}, memLimit: ${_this.memLimit}, netRx: ${_this.netRx}, netTx: ${_this.netTx})';
}


}

/// @nodoc
abstract mixin class $PanelDockerStatsCopyWith<$Res>  {
  factory $PanelDockerStatsCopyWith(PanelDockerStats value, $Res Function(PanelDockerStats) _then) = _$PanelDockerStatsCopyWithImpl;
@useResult
$Res call({
 String id, double cpuPercent, int memUsed, int memLimit, int netRx, int netTx
});




}
/// @nodoc
class _$PanelDockerStatsCopyWithImpl<$Res>
    implements $PanelDockerStatsCopyWith<$Res> {
  _$PanelDockerStatsCopyWithImpl(this._self, this._then);

  final PanelDockerStats _self;
  final $Res Function(PanelDockerStats) _then;

/// Create a copy of PanelDockerStats
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? cpuPercent = null,Object? memUsed = null,Object? memLimit = null,Object? netRx = null,Object? netTx = null,}) {
  return _then(PanelDockerStats(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,cpuPercent: null == cpuPercent ? _self.cpuPercent : cpuPercent // ignore: cast_nullable_to_non_nullable
as double,memUsed: null == memUsed ? _self.memUsed : memUsed // ignore: cast_nullable_to_non_nullable
as int,memLimit: null == memLimit ? _self.memLimit : memLimit // ignore: cast_nullable_to_non_nullable
as int,netRx: null == netRx ? _self.netRx : netRx // ignore: cast_nullable_to_non_nullable
as int,netTx: null == netTx ? _self.netTx : netTx // ignore: cast_nullable_to_non_nullable
as int,
  ));
}

}


/// Adds pattern-matching-related methods to [PanelDockerStats].
extension PanelDockerStatsPatterns on PanelDockerStats {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _PanelDockerStats value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _PanelDockerStats() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _PanelDockerStats value)  $default,){
final _that = this;
switch (_that) {
case _PanelDockerStats():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _PanelDockerStats value)?  $default,){
final _that = this;
switch (_that) {
case _PanelDockerStats() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String id,  double cpuPercent,  int memUsed,  int memLimit,  int netRx,  int netTx)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _PanelDockerStats() when $default != null:
return $default(_that.id,_that.cpuPercent,_that.memUsed,_that.memLimit,_that.netRx,_that.netTx);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String id,  double cpuPercent,  int memUsed,  int memLimit,  int netRx,  int netTx)  $default,) {final _that = this;
switch (_that) {
case _PanelDockerStats():
return $default(_that.id,_that.cpuPercent,_that.memUsed,_that.memLimit,_that.netRx,_that.netTx);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String id,  double cpuPercent,  int memUsed,  int memLimit,  int netRx,  int netTx)?  $default,) {final _that = this;
switch (_that) {
case _PanelDockerStats() when $default != null:
return $default(_that.id,_that.cpuPercent,_that.memUsed,_that.memLimit,_that.netRx,_that.netTx);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _PanelDockerStats implements PanelDockerStats {
  const _PanelDockerStats({required this.id, this.cpuPercent = 0, this.memUsed = 0, this.memLimit = 0, this.netRx = 0, this.netTx = 0});
  factory _PanelDockerStats.fromJson(Map<String, dynamic> json) => _$PanelDockerStatsFromJson(json);

@override final  String id;
@override@JsonKey() final  double cpuPercent;
@override@JsonKey() final  int memUsed;
@override@JsonKey() final  int memLimit;
@override@JsonKey() final  int netRx;
@override@JsonKey() final  int netTx;

/// Create a copy of PanelDockerStats
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PanelDockerStatsCopyWith<_PanelDockerStats> get copyWith => __$PanelDockerStatsCopyWithImpl<_PanelDockerStats>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$PanelDockerStatsToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _PanelDockerStats&&(identical(other.id, id) || other.id == id)&&(identical(other.cpuPercent, cpuPercent) || other.cpuPercent == cpuPercent)&&(identical(other.memUsed, memUsed) || other.memUsed == memUsed)&&(identical(other.memLimit, memLimit) || other.memLimit == memLimit)&&(identical(other.netRx, netRx) || other.netRx == netRx)&&(identical(other.netTx, netTx) || other.netTx == netTx));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,cpuPercent,memUsed,memLimit,netRx,netTx);
}

@override
String toString() {
    return 'PanelDockerStats(id: $id, cpuPercent: $cpuPercent, memUsed: $memUsed, memLimit: $memLimit, netRx: $netRx, netTx: $netTx)';
}


}

/// @nodoc
abstract mixin class _$PanelDockerStatsCopyWith<$Res> implements $PanelDockerStatsCopyWith<$Res> {
  factory _$PanelDockerStatsCopyWith(_PanelDockerStats value, $Res Function(_PanelDockerStats) _then) = __$PanelDockerStatsCopyWithImpl;
@override @useResult
$Res call({
 String id, double cpuPercent, int memUsed, int memLimit, int netRx, int netTx
});




}
/// @nodoc
class __$PanelDockerStatsCopyWithImpl<$Res>
    implements _$PanelDockerStatsCopyWith<$Res> {
  __$PanelDockerStatsCopyWithImpl(this._self, this._then);

  final _PanelDockerStats _self;
  final $Res Function(_PanelDockerStats) _then;

/// Create a copy of PanelDockerStats
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? cpuPercent = null,Object? memUsed = null,Object? memLimit = null,Object? netRx = null,Object? netTx = null,}) {
  return _then(_PanelDockerStats(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,cpuPercent: null == cpuPercent ? _self.cpuPercent : cpuPercent // ignore: cast_nullable_to_non_nullable
as double,memUsed: null == memUsed ? _self.memUsed : memUsed // ignore: cast_nullable_to_non_nullable
as int,memLimit: null == memLimit ? _self.memLimit : memLimit // ignore: cast_nullable_to_non_nullable
as int,netRx: null == netRx ? _self.netRx : netRx // ignore: cast_nullable_to_non_nullable
as int,netTx: null == netTx ? _self.netTx : netTx // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}


/// @nodoc
mixin _$PanelSite {

 String get id; List<String> get domains; List<int> get ports; bool get https; String get kind; String get target; bool get managed; String get file;
/// Create a copy of PanelSite
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PanelSiteCopyWith<PanelSite> get copyWith => _$PanelSiteCopyWithImpl<PanelSite>(this as PanelSite, _$identity);

  /// Serializes this PanelSite to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as PanelSite;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is PanelSite&&(identical(other.id, _this.id) || other.id == _this.id)&&const DeepCollectionEquality().equals(other.domains, _this.domains)&&const DeepCollectionEquality().equals(other.ports, _this.ports)&&(identical(other.https, _this.https) || other.https == _this.https)&&(identical(other.kind, _this.kind) || other.kind == _this.kind)&&(identical(other.target, _this.target) || other.target == _this.target)&&(identical(other.managed, _this.managed) || other.managed == _this.managed)&&(identical(other.file, _this.file) || other.file == _this.file));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as PanelSite;
  return Object.hash(runtimeType,_this.id,const DeepCollectionEquality().hash(_this.domains),const DeepCollectionEquality().hash(_this.ports),_this.https,_this.kind,_this.target,_this.managed,_this.file);
}

@override
String toString() {
  final _this = this as PanelSite;
  return 'PanelSite(id: ${_this.id}, domains: ${_this.domains}, ports: ${_this.ports}, https: ${_this.https}, kind: ${_this.kind}, target: ${_this.target}, managed: ${_this.managed}, file: ${_this.file})';
}


}

/// @nodoc
abstract mixin class $PanelSiteCopyWith<$Res>  {
  factory $PanelSiteCopyWith(PanelSite value, $Res Function(PanelSite) _then) = _$PanelSiteCopyWithImpl;
@useResult
$Res call({
 String id, List<String> domains, List<int> ports, bool https, String kind, String target, bool managed, String file
});




}
/// @nodoc
class _$PanelSiteCopyWithImpl<$Res>
    implements $PanelSiteCopyWith<$Res> {
  _$PanelSiteCopyWithImpl(this._self, this._then);

  final PanelSite _self;
  final $Res Function(PanelSite) _then;

/// Create a copy of PanelSite
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? domains = null,Object? ports = null,Object? https = null,Object? kind = null,Object? target = null,Object? managed = null,Object? file = null,}) {
  return _then(PanelSite(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,domains: null == domains ? _self.domains : domains // ignore: cast_nullable_to_non_nullable
as List<String>,ports: null == ports ? _self.ports : ports // ignore: cast_nullable_to_non_nullable
as List<int>,https: null == https ? _self.https : https // ignore: cast_nullable_to_non_nullable
as bool,kind: null == kind ? _self.kind : kind // ignore: cast_nullable_to_non_nullable
as String,target: null == target ? _self.target : target // ignore: cast_nullable_to_non_nullable
as String,managed: null == managed ? _self.managed : managed // ignore: cast_nullable_to_non_nullable
as bool,file: null == file ? _self.file : file // ignore: cast_nullable_to_non_nullable
as String,
  ));
}

}


/// Adds pattern-matching-related methods to [PanelSite].
extension PanelSitePatterns on PanelSite {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _PanelSite value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _PanelSite() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _PanelSite value)  $default,){
final _that = this;
switch (_that) {
case _PanelSite():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _PanelSite value)?  $default,){
final _that = this;
switch (_that) {
case _PanelSite() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String id,  List<String> domains,  List<int> ports,  bool https,  String kind,  String target,  bool managed,  String file)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _PanelSite() when $default != null:
return $default(_that.id,_that.domains,_that.ports,_that.https,_that.kind,_that.target,_that.managed,_that.file);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String id,  List<String> domains,  List<int> ports,  bool https,  String kind,  String target,  bool managed,  String file)  $default,) {final _that = this;
switch (_that) {
case _PanelSite():
return $default(_that.id,_that.domains,_that.ports,_that.https,_that.kind,_that.target,_that.managed,_that.file);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String id,  List<String> domains,  List<int> ports,  bool https,  String kind,  String target,  bool managed,  String file)?  $default,) {final _that = this;
switch (_that) {
case _PanelSite() when $default != null:
return $default(_that.id,_that.domains,_that.ports,_that.https,_that.kind,_that.target,_that.managed,_that.file);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _PanelSite implements PanelSite {
  const _PanelSite({this.id = '',  List<String> domains = const [],  List<int> ports = const [], this.https = false, this.kind = 'other', this.target = '', this.managed = false, this.file = ''}): _domains = domains,_ports = ports;
  factory _PanelSite.fromJson(Map<String, dynamic> json) => _$PanelSiteFromJson(json);

@override@JsonKey() final  String id;
 final  List<String> _domains;
@override@JsonKey() List<String> get domains {
  if (_domains is EqualUnmodifiableListView) return _domains;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_domains);
}

 final  List<int> _ports;
@override@JsonKey() List<int> get ports {
  if (_ports is EqualUnmodifiableListView) return _ports;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_ports);
}

@override@JsonKey() final  bool https;
@override@JsonKey() final  String kind;
@override@JsonKey() final  String target;
@override@JsonKey() final  bool managed;
@override@JsonKey() final  String file;

/// Create a copy of PanelSite
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PanelSiteCopyWith<_PanelSite> get copyWith => __$PanelSiteCopyWithImpl<_PanelSite>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$PanelSiteToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _PanelSite&&(identical(other.id, id) || other.id == id)&&const DeepCollectionEquality().equals(other.domains, _domains)&&const DeepCollectionEquality().equals(other.ports, _ports)&&(identical(other.https, https) || other.https == https)&&(identical(other.kind, kind) || other.kind == kind)&&(identical(other.target, target) || other.target == target)&&(identical(other.managed, managed) || other.managed == managed)&&(identical(other.file, file) || other.file == file));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,const DeepCollectionEquality().hash(_domains),const DeepCollectionEquality().hash(_ports),https,kind,target,managed,file);
}

@override
String toString() {
    return 'PanelSite(id: $id, domains: $domains, ports: $ports, https: $https, kind: $kind, target: $target, managed: $managed, file: $file)';
}


}

/// @nodoc
abstract mixin class _$PanelSiteCopyWith<$Res> implements $PanelSiteCopyWith<$Res> {
  factory _$PanelSiteCopyWith(_PanelSite value, $Res Function(_PanelSite) _then) = __$PanelSiteCopyWithImpl;
@override @useResult
$Res call({
 String id, List<String> domains, List<int> ports, bool https, String kind, String target, bool managed, String file
});




}
/// @nodoc
class __$PanelSiteCopyWithImpl<$Res>
    implements _$PanelSiteCopyWith<$Res> {
  __$PanelSiteCopyWithImpl(this._self, this._then);

  final _PanelSite _self;
  final $Res Function(_PanelSite) _then;

/// Create a copy of PanelSite
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? domains = null,Object? ports = null,Object? https = null,Object? kind = null,Object? target = null,Object? managed = null,Object? file = null,}) {
  return _then(_PanelSite(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,domains: null == domains ? _self._domains : domains // ignore: cast_nullable_to_non_nullable
as List<String>,ports: null == ports ? _self._ports : ports // ignore: cast_nullable_to_non_nullable
as List<int>,https: null == https ? _self.https : https // ignore: cast_nullable_to_non_nullable
as bool,kind: null == kind ? _self.kind : kind // ignore: cast_nullable_to_non_nullable
as String,target: null == target ? _self.target : target // ignore: cast_nullable_to_non_nullable
as String,managed: null == managed ? _self.managed : managed // ignore: cast_nullable_to_non_nullable
as bool,file: null == file ? _self.file : file // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}


/// @nodoc
mixin _$PanelSites {

 bool get supported; String get reason; bool get installed; bool get running; bool get configOk; String get configError; List<PanelSite> get sites;
/// Create a copy of PanelSites
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PanelSitesCopyWith<PanelSites> get copyWith => _$PanelSitesCopyWithImpl<PanelSites>(this as PanelSites, _$identity);

  /// Serializes this PanelSites to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as PanelSites;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is PanelSites&&(identical(other.supported, _this.supported) || other.supported == _this.supported)&&(identical(other.reason, _this.reason) || other.reason == _this.reason)&&(identical(other.installed, _this.installed) || other.installed == _this.installed)&&(identical(other.running, _this.running) || other.running == _this.running)&&(identical(other.configOk, _this.configOk) || other.configOk == _this.configOk)&&(identical(other.configError, _this.configError) || other.configError == _this.configError)&&const DeepCollectionEquality().equals(other.sites, _this.sites));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as PanelSites;
  return Object.hash(runtimeType,_this.supported,_this.reason,_this.installed,_this.running,_this.configOk,_this.configError,const DeepCollectionEquality().hash(_this.sites));
}

@override
String toString() {
  final _this = this as PanelSites;
  return 'PanelSites(supported: ${_this.supported}, reason: ${_this.reason}, installed: ${_this.installed}, running: ${_this.running}, configOk: ${_this.configOk}, configError: ${_this.configError}, sites: ${_this.sites})';
}


}

/// @nodoc
abstract mixin class $PanelSitesCopyWith<$Res>  {
  factory $PanelSitesCopyWith(PanelSites value, $Res Function(PanelSites) _then) = _$PanelSitesCopyWithImpl;
@useResult
$Res call({
 bool supported, String reason, bool installed, bool running, bool configOk, String configError, List<PanelSite> sites
});




}
/// @nodoc
class _$PanelSitesCopyWithImpl<$Res>
    implements $PanelSitesCopyWith<$Res> {
  _$PanelSitesCopyWithImpl(this._self, this._then);

  final PanelSites _self;
  final $Res Function(PanelSites) _then;

/// Create a copy of PanelSites
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? supported = null,Object? reason = null,Object? installed = null,Object? running = null,Object? configOk = null,Object? configError = null,Object? sites = null,}) {
  return _then(PanelSites(
supported: null == supported ? _self.supported : supported // ignore: cast_nullable_to_non_nullable
as bool,reason: null == reason ? _self.reason : reason // ignore: cast_nullable_to_non_nullable
as String,installed: null == installed ? _self.installed : installed // ignore: cast_nullable_to_non_nullable
as bool,running: null == running ? _self.running : running // ignore: cast_nullable_to_non_nullable
as bool,configOk: null == configOk ? _self.configOk : configOk // ignore: cast_nullable_to_non_nullable
as bool,configError: null == configError ? _self.configError : configError // ignore: cast_nullable_to_non_nullable
as String,sites: null == sites ? _self.sites : sites // ignore: cast_nullable_to_non_nullable
as List<PanelSite>,
  ));
}

}


/// Adds pattern-matching-related methods to [PanelSites].
extension PanelSitesPatterns on PanelSites {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _PanelSites value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _PanelSites() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _PanelSites value)  $default,){
final _that = this;
switch (_that) {
case _PanelSites():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _PanelSites value)?  $default,){
final _that = this;
switch (_that) {
case _PanelSites() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( bool supported,  String reason,  bool installed,  bool running,  bool configOk,  String configError,  List<PanelSite> sites)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _PanelSites() when $default != null:
return $default(_that.supported,_that.reason,_that.installed,_that.running,_that.configOk,_that.configError,_that.sites);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( bool supported,  String reason,  bool installed,  bool running,  bool configOk,  String configError,  List<PanelSite> sites)  $default,) {final _that = this;
switch (_that) {
case _PanelSites():
return $default(_that.supported,_that.reason,_that.installed,_that.running,_that.configOk,_that.configError,_that.sites);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( bool supported,  String reason,  bool installed,  bool running,  bool configOk,  String configError,  List<PanelSite> sites)?  $default,) {final _that = this;
switch (_that) {
case _PanelSites() when $default != null:
return $default(_that.supported,_that.reason,_that.installed,_that.running,_that.configOk,_that.configError,_that.sites);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _PanelSites implements PanelSites {
  const _PanelSites({this.supported = false, this.reason = '', this.installed = false, this.running = false, this.configOk = true, this.configError = '',  List<PanelSite> sites = const []}): _sites = sites;
  factory _PanelSites.fromJson(Map<String, dynamic> json) => _$PanelSitesFromJson(json);

@override@JsonKey() final  bool supported;
@override@JsonKey() final  String reason;
@override@JsonKey() final  bool installed;
@override@JsonKey() final  bool running;
@override@JsonKey() final  bool configOk;
@override@JsonKey() final  String configError;
 final  List<PanelSite> _sites;
@override@JsonKey() List<PanelSite> get sites {
  if (_sites is EqualUnmodifiableListView) return _sites;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_sites);
}


/// Create a copy of PanelSites
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PanelSitesCopyWith<_PanelSites> get copyWith => __$PanelSitesCopyWithImpl<_PanelSites>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$PanelSitesToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _PanelSites&&(identical(other.supported, supported) || other.supported == supported)&&(identical(other.reason, reason) || other.reason == reason)&&(identical(other.installed, installed) || other.installed == installed)&&(identical(other.running, running) || other.running == running)&&(identical(other.configOk, configOk) || other.configOk == configOk)&&(identical(other.configError, configError) || other.configError == configError)&&const DeepCollectionEquality().equals(other.sites, _sites));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,supported,reason,installed,running,configOk,configError,const DeepCollectionEquality().hash(_sites));
}

@override
String toString() {
    return 'PanelSites(supported: $supported, reason: $reason, installed: $installed, running: $running, configOk: $configOk, configError: $configError, sites: $sites)';
}


}

/// @nodoc
abstract mixin class _$PanelSitesCopyWith<$Res> implements $PanelSitesCopyWith<$Res> {
  factory _$PanelSitesCopyWith(_PanelSites value, $Res Function(_PanelSites) _then) = __$PanelSitesCopyWithImpl;
@override @useResult
$Res call({
 bool supported, String reason, bool installed, bool running, bool configOk, String configError, List<PanelSite> sites
});




}
/// @nodoc
class __$PanelSitesCopyWithImpl<$Res>
    implements _$PanelSitesCopyWith<$Res> {
  __$PanelSitesCopyWithImpl(this._self, this._then);

  final _PanelSites _self;
  final $Res Function(_PanelSites) _then;

/// Create a copy of PanelSites
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? supported = null,Object? reason = null,Object? installed = null,Object? running = null,Object? configOk = null,Object? configError = null,Object? sites = null,}) {
  return _then(_PanelSites(
supported: null == supported ? _self.supported : supported // ignore: cast_nullable_to_non_nullable
as bool,reason: null == reason ? _self.reason : reason // ignore: cast_nullable_to_non_nullable
as String,installed: null == installed ? _self.installed : installed // ignore: cast_nullable_to_non_nullable
as bool,running: null == running ? _self.running : running // ignore: cast_nullable_to_non_nullable
as bool,configOk: null == configOk ? _self.configOk : configOk // ignore: cast_nullable_to_non_nullable
as bool,configError: null == configError ? _self.configError : configError // ignore: cast_nullable_to_non_nullable
as String,sites: null == sites ? _self._sites : sites // ignore: cast_nullable_to_non_nullable
as List<PanelSite>,
  ));
}


}


/// @nodoc
mixin _$PanelSiteInput {

 String get domain; int get port; String get kind; String get target; bool get https;
/// Create a copy of PanelSiteInput
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PanelSiteInputCopyWith<PanelSiteInput> get copyWith => _$PanelSiteInputCopyWithImpl<PanelSiteInput>(this as PanelSiteInput, _$identity);

  /// Serializes this PanelSiteInput to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as PanelSiteInput;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is PanelSiteInput&&(identical(other.domain, _this.domain) || other.domain == _this.domain)&&(identical(other.port, _this.port) || other.port == _this.port)&&(identical(other.kind, _this.kind) || other.kind == _this.kind)&&(identical(other.target, _this.target) || other.target == _this.target)&&(identical(other.https, _this.https) || other.https == _this.https));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as PanelSiteInput;
  return Object.hash(runtimeType,_this.domain,_this.port,_this.kind,_this.target,_this.https);
}

@override
String toString() {
  final _this = this as PanelSiteInput;
  return 'PanelSiteInput(domain: ${_this.domain}, port: ${_this.port}, kind: ${_this.kind}, target: ${_this.target}, https: ${_this.https})';
}


}

/// @nodoc
abstract mixin class $PanelSiteInputCopyWith<$Res>  {
  factory $PanelSiteInputCopyWith(PanelSiteInput value, $Res Function(PanelSiteInput) _then) = _$PanelSiteInputCopyWithImpl;
@useResult
$Res call({
 String domain, int port, String kind, String target, bool https
});




}
/// @nodoc
class _$PanelSiteInputCopyWithImpl<$Res>
    implements $PanelSiteInputCopyWith<$Res> {
  _$PanelSiteInputCopyWithImpl(this._self, this._then);

  final PanelSiteInput _self;
  final $Res Function(PanelSiteInput) _then;

/// Create a copy of PanelSiteInput
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? domain = null,Object? port = null,Object? kind = null,Object? target = null,Object? https = null,}) {
  return _then(PanelSiteInput(
domain: null == domain ? _self.domain : domain // ignore: cast_nullable_to_non_nullable
as String,port: null == port ? _self.port : port // ignore: cast_nullable_to_non_nullable
as int,kind: null == kind ? _self.kind : kind // ignore: cast_nullable_to_non_nullable
as String,target: null == target ? _self.target : target // ignore: cast_nullable_to_non_nullable
as String,https: null == https ? _self.https : https // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}

}


/// Adds pattern-matching-related methods to [PanelSiteInput].
extension PanelSiteInputPatterns on PanelSiteInput {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _PanelSiteInput value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _PanelSiteInput() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _PanelSiteInput value)  $default,){
final _that = this;
switch (_that) {
case _PanelSiteInput():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _PanelSiteInput value)?  $default,){
final _that = this;
switch (_that) {
case _PanelSiteInput() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String domain,  int port,  String kind,  String target,  bool https)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _PanelSiteInput() when $default != null:
return $default(_that.domain,_that.port,_that.kind,_that.target,_that.https);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String domain,  int port,  String kind,  String target,  bool https)  $default,) {final _that = this;
switch (_that) {
case _PanelSiteInput():
return $default(_that.domain,_that.port,_that.kind,_that.target,_that.https);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String domain,  int port,  String kind,  String target,  bool https)?  $default,) {final _that = this;
switch (_that) {
case _PanelSiteInput() when $default != null:
return $default(_that.domain,_that.port,_that.kind,_that.target,_that.https);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _PanelSiteInput implements PanelSiteInput {
  const _PanelSiteInput({this.domain = '', this.port = 80, this.kind = 'proxy', this.target = '', this.https = false});
  factory _PanelSiteInput.fromJson(Map<String, dynamic> json) => _$PanelSiteInputFromJson(json);

@override@JsonKey() final  String domain;
@override@JsonKey() final  int port;
@override@JsonKey() final  String kind;
@override@JsonKey() final  String target;
@override@JsonKey() final  bool https;

/// Create a copy of PanelSiteInput
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PanelSiteInputCopyWith<_PanelSiteInput> get copyWith => __$PanelSiteInputCopyWithImpl<_PanelSiteInput>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$PanelSiteInputToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _PanelSiteInput&&(identical(other.domain, domain) || other.domain == domain)&&(identical(other.port, port) || other.port == port)&&(identical(other.kind, kind) || other.kind == kind)&&(identical(other.target, target) || other.target == target)&&(identical(other.https, https) || other.https == https));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,domain,port,kind,target,https);
}

@override
String toString() {
    return 'PanelSiteInput(domain: $domain, port: $port, kind: $kind, target: $target, https: $https)';
}


}

/// @nodoc
abstract mixin class _$PanelSiteInputCopyWith<$Res> implements $PanelSiteInputCopyWith<$Res> {
  factory _$PanelSiteInputCopyWith(_PanelSiteInput value, $Res Function(_PanelSiteInput) _then) = __$PanelSiteInputCopyWithImpl;
@override @useResult
$Res call({
 String domain, int port, String kind, String target, bool https
});




}
/// @nodoc
class __$PanelSiteInputCopyWithImpl<$Res>
    implements _$PanelSiteInputCopyWith<$Res> {
  __$PanelSiteInputCopyWithImpl(this._self, this._then);

  final _PanelSiteInput _self;
  final $Res Function(_PanelSiteInput) _then;

/// Create a copy of PanelSiteInput
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? domain = null,Object? port = null,Object? kind = null,Object? target = null,Object? https = null,}) {
  return _then(_PanelSiteInput(
domain: null == domain ? _self.domain : domain // ignore: cast_nullable_to_non_nullable
as String,port: null == port ? _self.port : port // ignore: cast_nullable_to_non_nullable
as int,kind: null == kind ? _self.kind : kind // ignore: cast_nullable_to_non_nullable
as String,target: null == target ? _self.target : target // ignore: cast_nullable_to_non_nullable
as String,https: null == https ? _self.https : https // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}


}


/// @nodoc
mixin _$PanelFileEntry {

 String get name; String get kind; int get size; String get mode; String get owner; DateTime? get modifiedAt; String get target; String get targetKind;
/// Create a copy of PanelFileEntry
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PanelFileEntryCopyWith<PanelFileEntry> get copyWith => _$PanelFileEntryCopyWithImpl<PanelFileEntry>(this as PanelFileEntry, _$identity);

  /// Serializes this PanelFileEntry to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as PanelFileEntry;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is PanelFileEntry&&(identical(other.name, _this.name) || other.name == _this.name)&&(identical(other.kind, _this.kind) || other.kind == _this.kind)&&(identical(other.size, _this.size) || other.size == _this.size)&&(identical(other.mode, _this.mode) || other.mode == _this.mode)&&(identical(other.owner, _this.owner) || other.owner == _this.owner)&&(identical(other.modifiedAt, _this.modifiedAt) || other.modifiedAt == _this.modifiedAt)&&(identical(other.target, _this.target) || other.target == _this.target)&&(identical(other.targetKind, _this.targetKind) || other.targetKind == _this.targetKind));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as PanelFileEntry;
  return Object.hash(runtimeType,_this.name,_this.kind,_this.size,_this.mode,_this.owner,_this.modifiedAt,_this.target,_this.targetKind);
}

@override
String toString() {
  final _this = this as PanelFileEntry;
  return 'PanelFileEntry(name: ${_this.name}, kind: ${_this.kind}, size: ${_this.size}, mode: ${_this.mode}, owner: ${_this.owner}, modifiedAt: ${_this.modifiedAt}, target: ${_this.target}, targetKind: ${_this.targetKind})';
}


}

/// @nodoc
abstract mixin class $PanelFileEntryCopyWith<$Res>  {
  factory $PanelFileEntryCopyWith(PanelFileEntry value, $Res Function(PanelFileEntry) _then) = _$PanelFileEntryCopyWithImpl;
@useResult
$Res call({
 String name, String kind, int size, String mode, String owner, DateTime? modifiedAt, String target, String targetKind
});




}
/// @nodoc
class _$PanelFileEntryCopyWithImpl<$Res>
    implements $PanelFileEntryCopyWith<$Res> {
  _$PanelFileEntryCopyWithImpl(this._self, this._then);

  final PanelFileEntry _self;
  final $Res Function(PanelFileEntry) _then;

/// Create a copy of PanelFileEntry
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? name = null,Object? kind = null,Object? size = null,Object? mode = null,Object? owner = null,Object? modifiedAt = freezed,Object? target = null,Object? targetKind = null,}) {
  return _then(PanelFileEntry(
name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,kind: null == kind ? _self.kind : kind // ignore: cast_nullable_to_non_nullable
as String,size: null == size ? _self.size : size // ignore: cast_nullable_to_non_nullable
as int,mode: null == mode ? _self.mode : mode // ignore: cast_nullable_to_non_nullable
as String,owner: null == owner ? _self.owner : owner // ignore: cast_nullable_to_non_nullable
as String,modifiedAt: freezed == modifiedAt ? _self.modifiedAt : modifiedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,target: null == target ? _self.target : target // ignore: cast_nullable_to_non_nullable
as String,targetKind: null == targetKind ? _self.targetKind : targetKind // ignore: cast_nullable_to_non_nullable
as String,
  ));
}

}


/// Adds pattern-matching-related methods to [PanelFileEntry].
extension PanelFileEntryPatterns on PanelFileEntry {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _PanelFileEntry value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _PanelFileEntry() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _PanelFileEntry value)  $default,){
final _that = this;
switch (_that) {
case _PanelFileEntry():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _PanelFileEntry value)?  $default,){
final _that = this;
switch (_that) {
case _PanelFileEntry() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String name,  String kind,  int size,  String mode,  String owner,  DateTime? modifiedAt,  String target,  String targetKind)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _PanelFileEntry() when $default != null:
return $default(_that.name,_that.kind,_that.size,_that.mode,_that.owner,_that.modifiedAt,_that.target,_that.targetKind);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String name,  String kind,  int size,  String mode,  String owner,  DateTime? modifiedAt,  String target,  String targetKind)  $default,) {final _that = this;
switch (_that) {
case _PanelFileEntry():
return $default(_that.name,_that.kind,_that.size,_that.mode,_that.owner,_that.modifiedAt,_that.target,_that.targetKind);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String name,  String kind,  int size,  String mode,  String owner,  DateTime? modifiedAt,  String target,  String targetKind)?  $default,) {final _that = this;
switch (_that) {
case _PanelFileEntry() when $default != null:
return $default(_that.name,_that.kind,_that.size,_that.mode,_that.owner,_that.modifiedAt,_that.target,_that.targetKind);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _PanelFileEntry implements PanelFileEntry {
  const _PanelFileEntry({this.name = '', this.kind = 'file', this.size = 0, this.mode = '', this.owner = '', this.modifiedAt, this.target = '', this.targetKind = ''});
  factory _PanelFileEntry.fromJson(Map<String, dynamic> json) => _$PanelFileEntryFromJson(json);

@override@JsonKey() final  String name;
@override@JsonKey() final  String kind;
@override@JsonKey() final  int size;
@override@JsonKey() final  String mode;
@override@JsonKey() final  String owner;
@override final  DateTime? modifiedAt;
@override@JsonKey() final  String target;
@override@JsonKey() final  String targetKind;

/// Create a copy of PanelFileEntry
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PanelFileEntryCopyWith<_PanelFileEntry> get copyWith => __$PanelFileEntryCopyWithImpl<_PanelFileEntry>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$PanelFileEntryToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _PanelFileEntry&&(identical(other.name, name) || other.name == name)&&(identical(other.kind, kind) || other.kind == kind)&&(identical(other.size, size) || other.size == size)&&(identical(other.mode, mode) || other.mode == mode)&&(identical(other.owner, owner) || other.owner == owner)&&(identical(other.modifiedAt, modifiedAt) || other.modifiedAt == modifiedAt)&&(identical(other.target, target) || other.target == target)&&(identical(other.targetKind, targetKind) || other.targetKind == targetKind));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,name,kind,size,mode,owner,modifiedAt,target,targetKind);
}

@override
String toString() {
    return 'PanelFileEntry(name: $name, kind: $kind, size: $size, mode: $mode, owner: $owner, modifiedAt: $modifiedAt, target: $target, targetKind: $targetKind)';
}


}

/// @nodoc
abstract mixin class _$PanelFileEntryCopyWith<$Res> implements $PanelFileEntryCopyWith<$Res> {
  factory _$PanelFileEntryCopyWith(_PanelFileEntry value, $Res Function(_PanelFileEntry) _then) = __$PanelFileEntryCopyWithImpl;
@override @useResult
$Res call({
 String name, String kind, int size, String mode, String owner, DateTime? modifiedAt, String target, String targetKind
});




}
/// @nodoc
class __$PanelFileEntryCopyWithImpl<$Res>
    implements _$PanelFileEntryCopyWith<$Res> {
  __$PanelFileEntryCopyWithImpl(this._self, this._then);

  final _PanelFileEntry _self;
  final $Res Function(_PanelFileEntry) _then;

/// Create a copy of PanelFileEntry
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? name = null,Object? kind = null,Object? size = null,Object? mode = null,Object? owner = null,Object? modifiedAt = freezed,Object? target = null,Object? targetKind = null,}) {
  return _then(_PanelFileEntry(
name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,kind: null == kind ? _self.kind : kind // ignore: cast_nullable_to_non_nullable
as String,size: null == size ? _self.size : size // ignore: cast_nullable_to_non_nullable
as int,mode: null == mode ? _self.mode : mode // ignore: cast_nullable_to_non_nullable
as String,owner: null == owner ? _self.owner : owner // ignore: cast_nullable_to_non_nullable
as String,modifiedAt: freezed == modifiedAt ? _self.modifiedAt : modifiedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,target: null == target ? _self.target : target // ignore: cast_nullable_to_non_nullable
as String,targetKind: null == targetKind ? _self.targetKind : targetKind // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}


/// @nodoc
mixin _$PanelFolder {

 String get path; List<PanelFileEntry> get entries; bool get truncated;/// Bytes its disk still takes; null when the server cannot tell.
 int? get free;
/// Create a copy of PanelFolder
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PanelFolderCopyWith<PanelFolder> get copyWith => _$PanelFolderCopyWithImpl<PanelFolder>(this as PanelFolder, _$identity);

  /// Serializes this PanelFolder to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as PanelFolder;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is PanelFolder&&(identical(other.path, _this.path) || other.path == _this.path)&&const DeepCollectionEquality().equals(other.entries, _this.entries)&&(identical(other.truncated, _this.truncated) || other.truncated == _this.truncated)&&(identical(other.free, _this.free) || other.free == _this.free));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as PanelFolder;
  return Object.hash(runtimeType,_this.path,const DeepCollectionEquality().hash(_this.entries),_this.truncated,_this.free);
}

@override
String toString() {
  final _this = this as PanelFolder;
  return 'PanelFolder(path: ${_this.path}, entries: ${_this.entries}, truncated: ${_this.truncated}, free: ${_this.free})';
}


}

/// @nodoc
abstract mixin class $PanelFolderCopyWith<$Res>  {
  factory $PanelFolderCopyWith(PanelFolder value, $Res Function(PanelFolder) _then) = _$PanelFolderCopyWithImpl;
@useResult
$Res call({
 String path, List<PanelFileEntry> entries, bool truncated, int? free
});




}
/// @nodoc
class _$PanelFolderCopyWithImpl<$Res>
    implements $PanelFolderCopyWith<$Res> {
  _$PanelFolderCopyWithImpl(this._self, this._then);

  final PanelFolder _self;
  final $Res Function(PanelFolder) _then;

/// Create a copy of PanelFolder
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? path = null,Object? entries = null,Object? truncated = null,Object? free = freezed,}) {
  return _then(PanelFolder(
path: null == path ? _self.path : path // ignore: cast_nullable_to_non_nullable
as String,entries: null == entries ? _self.entries : entries // ignore: cast_nullable_to_non_nullable
as List<PanelFileEntry>,truncated: null == truncated ? _self.truncated : truncated // ignore: cast_nullable_to_non_nullable
as bool,free: freezed == free ? _self.free : free // ignore: cast_nullable_to_non_nullable
as int?,
  ));
}

}


/// Adds pattern-matching-related methods to [PanelFolder].
extension PanelFolderPatterns on PanelFolder {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _PanelFolder value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _PanelFolder() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _PanelFolder value)  $default,){
final _that = this;
switch (_that) {
case _PanelFolder():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _PanelFolder value)?  $default,){
final _that = this;
switch (_that) {
case _PanelFolder() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String path,  List<PanelFileEntry> entries,  bool truncated,  int? free)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _PanelFolder() when $default != null:
return $default(_that.path,_that.entries,_that.truncated,_that.free);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String path,  List<PanelFileEntry> entries,  bool truncated,  int? free)  $default,) {final _that = this;
switch (_that) {
case _PanelFolder():
return $default(_that.path,_that.entries,_that.truncated,_that.free);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String path,  List<PanelFileEntry> entries,  bool truncated,  int? free)?  $default,) {final _that = this;
switch (_that) {
case _PanelFolder() when $default != null:
return $default(_that.path,_that.entries,_that.truncated,_that.free);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _PanelFolder implements PanelFolder {
  const _PanelFolder({this.path = '/',  List<PanelFileEntry> entries = const [], this.truncated = false, this.free}): _entries = entries;
  factory _PanelFolder.fromJson(Map<String, dynamic> json) => _$PanelFolderFromJson(json);

@override@JsonKey() final  String path;
 final  List<PanelFileEntry> _entries;
@override@JsonKey() List<PanelFileEntry> get entries {
  if (_entries is EqualUnmodifiableListView) return _entries;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_entries);
}

@override@JsonKey() final  bool truncated;
/// Bytes its disk still takes; null when the server cannot tell.
@override final  int? free;

/// Create a copy of PanelFolder
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PanelFolderCopyWith<_PanelFolder> get copyWith => __$PanelFolderCopyWithImpl<_PanelFolder>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$PanelFolderToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _PanelFolder&&(identical(other.path, path) || other.path == path)&&const DeepCollectionEquality().equals(other.entries, _entries)&&(identical(other.truncated, truncated) || other.truncated == truncated)&&(identical(other.free, free) || other.free == free));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,path,const DeepCollectionEquality().hash(_entries),truncated,free);
}

@override
String toString() {
    return 'PanelFolder(path: $path, entries: $entries, truncated: $truncated, free: $free)';
}


}

/// @nodoc
abstract mixin class _$PanelFolderCopyWith<$Res> implements $PanelFolderCopyWith<$Res> {
  factory _$PanelFolderCopyWith(_PanelFolder value, $Res Function(_PanelFolder) _then) = __$PanelFolderCopyWithImpl;
@override @useResult
$Res call({
 String path, List<PanelFileEntry> entries, bool truncated, int? free
});




}
/// @nodoc
class __$PanelFolderCopyWithImpl<$Res>
    implements _$PanelFolderCopyWith<$Res> {
  __$PanelFolderCopyWithImpl(this._self, this._then);

  final _PanelFolder _self;
  final $Res Function(_PanelFolder) _then;

/// Create a copy of PanelFolder
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? path = null,Object? entries = null,Object? truncated = null,Object? free = freezed,}) {
  return _then(_PanelFolder(
path: null == path ? _self.path : path // ignore: cast_nullable_to_non_nullable
as String,entries: null == entries ? _self._entries : entries // ignore: cast_nullable_to_non_nullable
as List<PanelFileEntry>,truncated: null == truncated ? _self.truncated : truncated // ignore: cast_nullable_to_non_nullable
as bool,free: freezed == free ? _self.free : free // ignore: cast_nullable_to_non_nullable
as int?,
  ));
}


}


/// @nodoc
mixin _$PanelTextFile {

 String get text; String get revision;
/// Create a copy of PanelTextFile
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PanelTextFileCopyWith<PanelTextFile> get copyWith => _$PanelTextFileCopyWithImpl<PanelTextFile>(this as PanelTextFile, _$identity);

  /// Serializes this PanelTextFile to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as PanelTextFile;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is PanelTextFile&&(identical(other.text, _this.text) || other.text == _this.text)&&(identical(other.revision, _this.revision) || other.revision == _this.revision));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as PanelTextFile;
  return Object.hash(runtimeType,_this.text,_this.revision);
}

@override
String toString() {
  final _this = this as PanelTextFile;
  return 'PanelTextFile(text: ${_this.text}, revision: ${_this.revision})';
}


}

/// @nodoc
abstract mixin class $PanelTextFileCopyWith<$Res>  {
  factory $PanelTextFileCopyWith(PanelTextFile value, $Res Function(PanelTextFile) _then) = _$PanelTextFileCopyWithImpl;
@useResult
$Res call({
 String text, String revision
});




}
/// @nodoc
class _$PanelTextFileCopyWithImpl<$Res>
    implements $PanelTextFileCopyWith<$Res> {
  _$PanelTextFileCopyWithImpl(this._self, this._then);

  final PanelTextFile _self;
  final $Res Function(PanelTextFile) _then;

/// Create a copy of PanelTextFile
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? text = null,Object? revision = null,}) {
  return _then(PanelTextFile(
text: null == text ? _self.text : text // ignore: cast_nullable_to_non_nullable
as String,revision: null == revision ? _self.revision : revision // ignore: cast_nullable_to_non_nullable
as String,
  ));
}

}


/// Adds pattern-matching-related methods to [PanelTextFile].
extension PanelTextFilePatterns on PanelTextFile {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _PanelTextFile value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _PanelTextFile() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _PanelTextFile value)  $default,){
final _that = this;
switch (_that) {
case _PanelTextFile():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _PanelTextFile value)?  $default,){
final _that = this;
switch (_that) {
case _PanelTextFile() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String text,  String revision)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _PanelTextFile() when $default != null:
return $default(_that.text,_that.revision);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String text,  String revision)  $default,) {final _that = this;
switch (_that) {
case _PanelTextFile():
return $default(_that.text,_that.revision);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String text,  String revision)?  $default,) {final _that = this;
switch (_that) {
case _PanelTextFile() when $default != null:
return $default(_that.text,_that.revision);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _PanelTextFile implements PanelTextFile {
  const _PanelTextFile({this.text = '', this.revision = ''});
  factory _PanelTextFile.fromJson(Map<String, dynamic> json) => _$PanelTextFileFromJson(json);

@override@JsonKey() final  String text;
@override@JsonKey() final  String revision;

/// Create a copy of PanelTextFile
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PanelTextFileCopyWith<_PanelTextFile> get copyWith => __$PanelTextFileCopyWithImpl<_PanelTextFile>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$PanelTextFileToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _PanelTextFile&&(identical(other.text, text) || other.text == text)&&(identical(other.revision, revision) || other.revision == revision));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,text,revision);
}

@override
String toString() {
    return 'PanelTextFile(text: $text, revision: $revision)';
}


}

/// @nodoc
abstract mixin class _$PanelTextFileCopyWith<$Res> implements $PanelTextFileCopyWith<$Res> {
  factory _$PanelTextFileCopyWith(_PanelTextFile value, $Res Function(_PanelTextFile) _then) = __$PanelTextFileCopyWithImpl;
@override @useResult
$Res call({
 String text, String revision
});




}
/// @nodoc
class __$PanelTextFileCopyWithImpl<$Res>
    implements _$PanelTextFileCopyWith<$Res> {
  __$PanelTextFileCopyWithImpl(this._self, this._then);

  final _PanelTextFile _self;
  final $Res Function(_PanelTextFile) _then;

/// Create a copy of PanelTextFile
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? text = null,Object? revision = null,}) {
  return _then(_PanelTextFile(
text: null == text ? _self.text : text // ignore: cast_nullable_to_non_nullable
as String,revision: null == revision ? _self.revision : revision // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}


/// @nodoc
mixin _$PanelBannedAddress {

 String get ip; DateTime? get since; DateTime? get until;
/// Create a copy of PanelBannedAddress
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PanelBannedAddressCopyWith<PanelBannedAddress> get copyWith => _$PanelBannedAddressCopyWithImpl<PanelBannedAddress>(this as PanelBannedAddress, _$identity);

  /// Serializes this PanelBannedAddress to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as PanelBannedAddress;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is PanelBannedAddress&&(identical(other.ip, _this.ip) || other.ip == _this.ip)&&(identical(other.since, _this.since) || other.since == _this.since)&&(identical(other.until, _this.until) || other.until == _this.until));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as PanelBannedAddress;
  return Object.hash(runtimeType,_this.ip,_this.since,_this.until);
}

@override
String toString() {
  final _this = this as PanelBannedAddress;
  return 'PanelBannedAddress(ip: ${_this.ip}, since: ${_this.since}, until: ${_this.until})';
}


}

/// @nodoc
abstract mixin class $PanelBannedAddressCopyWith<$Res>  {
  factory $PanelBannedAddressCopyWith(PanelBannedAddress value, $Res Function(PanelBannedAddress) _then) = _$PanelBannedAddressCopyWithImpl;
@useResult
$Res call({
 String ip, DateTime? since, DateTime? until
});




}
/// @nodoc
class _$PanelBannedAddressCopyWithImpl<$Res>
    implements $PanelBannedAddressCopyWith<$Res> {
  _$PanelBannedAddressCopyWithImpl(this._self, this._then);

  final PanelBannedAddress _self;
  final $Res Function(PanelBannedAddress) _then;

/// Create a copy of PanelBannedAddress
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? ip = null,Object? since = freezed,Object? until = freezed,}) {
  return _then(PanelBannedAddress(
ip: null == ip ? _self.ip : ip // ignore: cast_nullable_to_non_nullable
as String,since: freezed == since ? _self.since : since // ignore: cast_nullable_to_non_nullable
as DateTime?,until: freezed == until ? _self.until : until // ignore: cast_nullable_to_non_nullable
as DateTime?,
  ));
}

}


/// Adds pattern-matching-related methods to [PanelBannedAddress].
extension PanelBannedAddressPatterns on PanelBannedAddress {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _PanelBannedAddress value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _PanelBannedAddress() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _PanelBannedAddress value)  $default,){
final _that = this;
switch (_that) {
case _PanelBannedAddress():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _PanelBannedAddress value)?  $default,){
final _that = this;
switch (_that) {
case _PanelBannedAddress() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String ip,  DateTime? since,  DateTime? until)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _PanelBannedAddress() when $default != null:
return $default(_that.ip,_that.since,_that.until);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String ip,  DateTime? since,  DateTime? until)  $default,) {final _that = this;
switch (_that) {
case _PanelBannedAddress():
return $default(_that.ip,_that.since,_that.until);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String ip,  DateTime? since,  DateTime? until)?  $default,) {final _that = this;
switch (_that) {
case _PanelBannedAddress() when $default != null:
return $default(_that.ip,_that.since,_that.until);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _PanelBannedAddress implements PanelBannedAddress {
  const _PanelBannedAddress({this.ip = '', this.since, this.until});
  factory _PanelBannedAddress.fromJson(Map<String, dynamic> json) => _$PanelBannedAddressFromJson(json);

@override@JsonKey() final  String ip;
@override final  DateTime? since;
@override final  DateTime? until;

/// Create a copy of PanelBannedAddress
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PanelBannedAddressCopyWith<_PanelBannedAddress> get copyWith => __$PanelBannedAddressCopyWithImpl<_PanelBannedAddress>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$PanelBannedAddressToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _PanelBannedAddress&&(identical(other.ip, ip) || other.ip == ip)&&(identical(other.since, since) || other.since == since)&&(identical(other.until, until) || other.until == until));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,ip,since,until);
}

@override
String toString() {
    return 'PanelBannedAddress(ip: $ip, since: $since, until: $until)';
}


}

/// @nodoc
abstract mixin class _$PanelBannedAddressCopyWith<$Res> implements $PanelBannedAddressCopyWith<$Res> {
  factory _$PanelBannedAddressCopyWith(_PanelBannedAddress value, $Res Function(_PanelBannedAddress) _then) = __$PanelBannedAddressCopyWithImpl;
@override @useResult
$Res call({
 String ip, DateTime? since, DateTime? until
});




}
/// @nodoc
class __$PanelBannedAddressCopyWithImpl<$Res>
    implements _$PanelBannedAddressCopyWith<$Res> {
  __$PanelBannedAddressCopyWithImpl(this._self, this._then);

  final _PanelBannedAddress _self;
  final $Res Function(_PanelBannedAddress) _then;

/// Create a copy of PanelBannedAddress
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? ip = null,Object? since = freezed,Object? until = freezed,}) {
  return _then(_PanelBannedAddress(
ip: null == ip ? _self.ip : ip // ignore: cast_nullable_to_non_nullable
as String,since: freezed == since ? _self.since : since // ignore: cast_nullable_to_non_nullable
as DateTime?,until: freezed == until ? _self.until : until // ignore: cast_nullable_to_non_nullable
as DateTime?,
  ));
}


}


/// @nodoc
mixin _$PanelBanDay {

 String get date; int get bans;
/// Create a copy of PanelBanDay
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PanelBanDayCopyWith<PanelBanDay> get copyWith => _$PanelBanDayCopyWithImpl<PanelBanDay>(this as PanelBanDay, _$identity);

  /// Serializes this PanelBanDay to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as PanelBanDay;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is PanelBanDay&&(identical(other.date, _this.date) || other.date == _this.date)&&(identical(other.bans, _this.bans) || other.bans == _this.bans));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as PanelBanDay;
  return Object.hash(runtimeType,_this.date,_this.bans);
}

@override
String toString() {
  final _this = this as PanelBanDay;
  return 'PanelBanDay(date: ${_this.date}, bans: ${_this.bans})';
}


}

/// @nodoc
abstract mixin class $PanelBanDayCopyWith<$Res>  {
  factory $PanelBanDayCopyWith(PanelBanDay value, $Res Function(PanelBanDay) _then) = _$PanelBanDayCopyWithImpl;
@useResult
$Res call({
 String date, int bans
});




}
/// @nodoc
class _$PanelBanDayCopyWithImpl<$Res>
    implements $PanelBanDayCopyWith<$Res> {
  _$PanelBanDayCopyWithImpl(this._self, this._then);

  final PanelBanDay _self;
  final $Res Function(PanelBanDay) _then;

/// Create a copy of PanelBanDay
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? date = null,Object? bans = null,}) {
  return _then(PanelBanDay(
date: null == date ? _self.date : date // ignore: cast_nullable_to_non_nullable
as String,bans: null == bans ? _self.bans : bans // ignore: cast_nullable_to_non_nullable
as int,
  ));
}

}


/// Adds pattern-matching-related methods to [PanelBanDay].
extension PanelBanDayPatterns on PanelBanDay {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _PanelBanDay value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _PanelBanDay() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _PanelBanDay value)  $default,){
final _that = this;
switch (_that) {
case _PanelBanDay():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _PanelBanDay value)?  $default,){
final _that = this;
switch (_that) {
case _PanelBanDay() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String date,  int bans)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _PanelBanDay() when $default != null:
return $default(_that.date,_that.bans);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String date,  int bans)  $default,) {final _that = this;
switch (_that) {
case _PanelBanDay():
return $default(_that.date,_that.bans);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String date,  int bans)?  $default,) {final _that = this;
switch (_that) {
case _PanelBanDay() when $default != null:
return $default(_that.date,_that.bans);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _PanelBanDay implements PanelBanDay {
  const _PanelBanDay({this.date = '', this.bans = 0});
  factory _PanelBanDay.fromJson(Map<String, dynamic> json) => _$PanelBanDayFromJson(json);

@override@JsonKey() final  String date;
@override@JsonKey() final  int bans;

/// Create a copy of PanelBanDay
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PanelBanDayCopyWith<_PanelBanDay> get copyWith => __$PanelBanDayCopyWithImpl<_PanelBanDay>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$PanelBanDayToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _PanelBanDay&&(identical(other.date, date) || other.date == date)&&(identical(other.bans, bans) || other.bans == bans));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,date,bans);
}

@override
String toString() {
    return 'PanelBanDay(date: $date, bans: $bans)';
}


}

/// @nodoc
abstract mixin class _$PanelBanDayCopyWith<$Res> implements $PanelBanDayCopyWith<$Res> {
  factory _$PanelBanDayCopyWith(_PanelBanDay value, $Res Function(_PanelBanDay) _then) = __$PanelBanDayCopyWithImpl;
@override @useResult
$Res call({
 String date, int bans
});




}
/// @nodoc
class __$PanelBanDayCopyWithImpl<$Res>
    implements _$PanelBanDayCopyWith<$Res> {
  __$PanelBanDayCopyWithImpl(this._self, this._then);

  final _PanelBanDay _self;
  final $Res Function(_PanelBanDay) _then;

/// Create a copy of PanelBanDay
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? date = null,Object? bans = null,}) {
  return _then(_PanelBanDay(
date: null == date ? _self.date : date // ignore: cast_nullable_to_non_nullable
as String,bans: null == bans ? _self.bans : bans // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}


/// @nodoc
mixin _$PanelFail2banSettings {

 int get maxRetry; int get findTimeSec; int get banTimeSec; List<String> get ignore; String get port;@JsonKey(includeToJson: false) bool get editable;
/// Create a copy of PanelFail2banSettings
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PanelFail2banSettingsCopyWith<PanelFail2banSettings> get copyWith => _$PanelFail2banSettingsCopyWithImpl<PanelFail2banSettings>(this as PanelFail2banSettings, _$identity);

  /// Serializes this PanelFail2banSettings to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as PanelFail2banSettings;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is PanelFail2banSettings&&(identical(other.maxRetry, _this.maxRetry) || other.maxRetry == _this.maxRetry)&&(identical(other.findTimeSec, _this.findTimeSec) || other.findTimeSec == _this.findTimeSec)&&(identical(other.banTimeSec, _this.banTimeSec) || other.banTimeSec == _this.banTimeSec)&&const DeepCollectionEquality().equals(other.ignore, _this.ignore)&&(identical(other.port, _this.port) || other.port == _this.port)&&(identical(other.editable, _this.editable) || other.editable == _this.editable));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as PanelFail2banSettings;
  return Object.hash(runtimeType,_this.maxRetry,_this.findTimeSec,_this.banTimeSec,const DeepCollectionEquality().hash(_this.ignore),_this.port,_this.editable);
}

@override
String toString() {
  final _this = this as PanelFail2banSettings;
  return 'PanelFail2banSettings(maxRetry: ${_this.maxRetry}, findTimeSec: ${_this.findTimeSec}, banTimeSec: ${_this.banTimeSec}, ignore: ${_this.ignore}, port: ${_this.port}, editable: ${_this.editable})';
}


}

/// @nodoc
abstract mixin class $PanelFail2banSettingsCopyWith<$Res>  {
  factory $PanelFail2banSettingsCopyWith(PanelFail2banSettings value, $Res Function(PanelFail2banSettings) _then) = _$PanelFail2banSettingsCopyWithImpl;
@useResult
$Res call({
 int maxRetry, int findTimeSec, int banTimeSec, List<String> ignore, String port,@JsonKey(includeToJson: false) bool editable
});




}
/// @nodoc
class _$PanelFail2banSettingsCopyWithImpl<$Res>
    implements $PanelFail2banSettingsCopyWith<$Res> {
  _$PanelFail2banSettingsCopyWithImpl(this._self, this._then);

  final PanelFail2banSettings _self;
  final $Res Function(PanelFail2banSettings) _then;

/// Create a copy of PanelFail2banSettings
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? maxRetry = null,Object? findTimeSec = null,Object? banTimeSec = null,Object? ignore = null,Object? port = null,Object? editable = null,}) {
  return _then(PanelFail2banSettings(
maxRetry: null == maxRetry ? _self.maxRetry : maxRetry // ignore: cast_nullable_to_non_nullable
as int,findTimeSec: null == findTimeSec ? _self.findTimeSec : findTimeSec // ignore: cast_nullable_to_non_nullable
as int,banTimeSec: null == banTimeSec ? _self.banTimeSec : banTimeSec // ignore: cast_nullable_to_non_nullable
as int,ignore: null == ignore ? _self.ignore : ignore // ignore: cast_nullable_to_non_nullable
as List<String>,port: null == port ? _self.port : port // ignore: cast_nullable_to_non_nullable
as String,editable: null == editable ? _self.editable : editable // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}

}


/// Adds pattern-matching-related methods to [PanelFail2banSettings].
extension PanelFail2banSettingsPatterns on PanelFail2banSettings {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _PanelFail2banSettings value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _PanelFail2banSettings() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _PanelFail2banSettings value)  $default,){
final _that = this;
switch (_that) {
case _PanelFail2banSettings():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _PanelFail2banSettings value)?  $default,){
final _that = this;
switch (_that) {
case _PanelFail2banSettings() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( int maxRetry,  int findTimeSec,  int banTimeSec,  List<String> ignore,  String port, @JsonKey(includeToJson: false)  bool editable)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _PanelFail2banSettings() when $default != null:
return $default(_that.maxRetry,_that.findTimeSec,_that.banTimeSec,_that.ignore,_that.port,_that.editable);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( int maxRetry,  int findTimeSec,  int banTimeSec,  List<String> ignore,  String port, @JsonKey(includeToJson: false)  bool editable)  $default,) {final _that = this;
switch (_that) {
case _PanelFail2banSettings():
return $default(_that.maxRetry,_that.findTimeSec,_that.banTimeSec,_that.ignore,_that.port,_that.editable);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( int maxRetry,  int findTimeSec,  int banTimeSec,  List<String> ignore,  String port, @JsonKey(includeToJson: false)  bool editable)?  $default,) {final _that = this;
switch (_that) {
case _PanelFail2banSettings() when $default != null:
return $default(_that.maxRetry,_that.findTimeSec,_that.banTimeSec,_that.ignore,_that.port,_that.editable);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _PanelFail2banSettings implements PanelFail2banSettings {
  const _PanelFail2banSettings({this.maxRetry = 5, this.findTimeSec = 600, this.banTimeSec = 600,  List<String> ignore = const [], this.port = '', @JsonKey(includeToJson: false) this.editable = true}): _ignore = ignore;
  factory _PanelFail2banSettings.fromJson(Map<String, dynamic> json) => _$PanelFail2banSettingsFromJson(json);

@override@JsonKey() final  int maxRetry;
@override@JsonKey() final  int findTimeSec;
@override@JsonKey() final  int banTimeSec;
 final  List<String> _ignore;
@override@JsonKey() List<String> get ignore {
  if (_ignore is EqualUnmodifiableListView) return _ignore;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_ignore);
}

@override@JsonKey() final  String port;
@override@JsonKey(includeToJson: false) final  bool editable;

/// Create a copy of PanelFail2banSettings
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PanelFail2banSettingsCopyWith<_PanelFail2banSettings> get copyWith => __$PanelFail2banSettingsCopyWithImpl<_PanelFail2banSettings>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$PanelFail2banSettingsToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _PanelFail2banSettings&&(identical(other.maxRetry, maxRetry) || other.maxRetry == maxRetry)&&(identical(other.findTimeSec, findTimeSec) || other.findTimeSec == findTimeSec)&&(identical(other.banTimeSec, banTimeSec) || other.banTimeSec == banTimeSec)&&const DeepCollectionEquality().equals(other.ignore, _ignore)&&(identical(other.port, port) || other.port == port)&&(identical(other.editable, editable) || other.editable == editable));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,maxRetry,findTimeSec,banTimeSec,const DeepCollectionEquality().hash(_ignore),port,editable);
}

@override
String toString() {
    return 'PanelFail2banSettings(maxRetry: $maxRetry, findTimeSec: $findTimeSec, banTimeSec: $banTimeSec, ignore: $ignore, port: $port, editable: $editable)';
}


}

/// @nodoc
abstract mixin class _$PanelFail2banSettingsCopyWith<$Res> implements $PanelFail2banSettingsCopyWith<$Res> {
  factory _$PanelFail2banSettingsCopyWith(_PanelFail2banSettings value, $Res Function(_PanelFail2banSettings) _then) = __$PanelFail2banSettingsCopyWithImpl;
@override @useResult
$Res call({
 int maxRetry, int findTimeSec, int banTimeSec, List<String> ignore, String port,@JsonKey(includeToJson: false) bool editable
});




}
/// @nodoc
class __$PanelFail2banSettingsCopyWithImpl<$Res>
    implements _$PanelFail2banSettingsCopyWith<$Res> {
  __$PanelFail2banSettingsCopyWithImpl(this._self, this._then);

  final _PanelFail2banSettings _self;
  final $Res Function(_PanelFail2banSettings) _then;

/// Create a copy of PanelFail2banSettings
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? maxRetry = null,Object? findTimeSec = null,Object? banTimeSec = null,Object? ignore = null,Object? port = null,Object? editable = null,}) {
  return _then(_PanelFail2banSettings(
maxRetry: null == maxRetry ? _self.maxRetry : maxRetry // ignore: cast_nullable_to_non_nullable
as int,findTimeSec: null == findTimeSec ? _self.findTimeSec : findTimeSec // ignore: cast_nullable_to_non_nullable
as int,banTimeSec: null == banTimeSec ? _self.banTimeSec : banTimeSec // ignore: cast_nullable_to_non_nullable
as int,ignore: null == ignore ? _self._ignore : ignore // ignore: cast_nullable_to_non_nullable
as List<String>,port: null == port ? _self.port : port // ignore: cast_nullable_to_non_nullable
as String,editable: null == editable ? _self.editable : editable // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}


}


/// @nodoc
mixin _$PanelFail2ban {

 bool get supported; String get reason; bool get installed; bool get running; int get bannedNow; int get bannedTotal; int get failedNow; int get failedTotal; List<PanelBannedAddress> get addresses; List<PanelBanDay> get days; PanelFail2banSettings get settings;
/// Create a copy of PanelFail2ban
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PanelFail2banCopyWith<PanelFail2ban> get copyWith => _$PanelFail2banCopyWithImpl<PanelFail2ban>(this as PanelFail2ban, _$identity);

  /// Serializes this PanelFail2ban to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as PanelFail2ban;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is PanelFail2ban&&(identical(other.supported, _this.supported) || other.supported == _this.supported)&&(identical(other.reason, _this.reason) || other.reason == _this.reason)&&(identical(other.installed, _this.installed) || other.installed == _this.installed)&&(identical(other.running, _this.running) || other.running == _this.running)&&(identical(other.bannedNow, _this.bannedNow) || other.bannedNow == _this.bannedNow)&&(identical(other.bannedTotal, _this.bannedTotal) || other.bannedTotal == _this.bannedTotal)&&(identical(other.failedNow, _this.failedNow) || other.failedNow == _this.failedNow)&&(identical(other.failedTotal, _this.failedTotal) || other.failedTotal == _this.failedTotal)&&const DeepCollectionEquality().equals(other.addresses, _this.addresses)&&const DeepCollectionEquality().equals(other.days, _this.days)&&(identical(other.settings, _this.settings) || other.settings == _this.settings));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as PanelFail2ban;
  return Object.hash(runtimeType,_this.supported,_this.reason,_this.installed,_this.running,_this.bannedNow,_this.bannedTotal,_this.failedNow,_this.failedTotal,const DeepCollectionEquality().hash(_this.addresses),const DeepCollectionEquality().hash(_this.days),_this.settings);
}

@override
String toString() {
  final _this = this as PanelFail2ban;
  return 'PanelFail2ban(supported: ${_this.supported}, reason: ${_this.reason}, installed: ${_this.installed}, running: ${_this.running}, bannedNow: ${_this.bannedNow}, bannedTotal: ${_this.bannedTotal}, failedNow: ${_this.failedNow}, failedTotal: ${_this.failedTotal}, addresses: ${_this.addresses}, days: ${_this.days}, settings: ${_this.settings})';
}


}

/// @nodoc
abstract mixin class $PanelFail2banCopyWith<$Res>  {
  factory $PanelFail2banCopyWith(PanelFail2ban value, $Res Function(PanelFail2ban) _then) = _$PanelFail2banCopyWithImpl;
@useResult
$Res call({
 bool supported, String reason, bool installed, bool running, int bannedNow, int bannedTotal, int failedNow, int failedTotal, List<PanelBannedAddress> addresses, List<PanelBanDay> days, PanelFail2banSettings settings
});


$PanelFail2banSettingsCopyWith<$Res> get settings;

}
/// @nodoc
class _$PanelFail2banCopyWithImpl<$Res>
    implements $PanelFail2banCopyWith<$Res> {
  _$PanelFail2banCopyWithImpl(this._self, this._then);

  final PanelFail2ban _self;
  final $Res Function(PanelFail2ban) _then;

/// Create a copy of PanelFail2ban
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? supported = null,Object? reason = null,Object? installed = null,Object? running = null,Object? bannedNow = null,Object? bannedTotal = null,Object? failedNow = null,Object? failedTotal = null,Object? addresses = null,Object? days = null,Object? settings = null,}) {
  return _then(PanelFail2ban(
supported: null == supported ? _self.supported : supported // ignore: cast_nullable_to_non_nullable
as bool,reason: null == reason ? _self.reason : reason // ignore: cast_nullable_to_non_nullable
as String,installed: null == installed ? _self.installed : installed // ignore: cast_nullable_to_non_nullable
as bool,running: null == running ? _self.running : running // ignore: cast_nullable_to_non_nullable
as bool,bannedNow: null == bannedNow ? _self.bannedNow : bannedNow // ignore: cast_nullable_to_non_nullable
as int,bannedTotal: null == bannedTotal ? _self.bannedTotal : bannedTotal // ignore: cast_nullable_to_non_nullable
as int,failedNow: null == failedNow ? _self.failedNow : failedNow // ignore: cast_nullable_to_non_nullable
as int,failedTotal: null == failedTotal ? _self.failedTotal : failedTotal // ignore: cast_nullable_to_non_nullable
as int,addresses: null == addresses ? _self.addresses : addresses // ignore: cast_nullable_to_non_nullable
as List<PanelBannedAddress>,days: null == days ? _self.days : days // ignore: cast_nullable_to_non_nullable
as List<PanelBanDay>,settings: null == settings ? _self.settings : settings // ignore: cast_nullable_to_non_nullable
as PanelFail2banSettings,
  ));
}
/// Create a copy of PanelFail2ban
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$PanelFail2banSettingsCopyWith<$Res> get settings {
  
  return $PanelFail2banSettingsCopyWith<$Res>(_self.settings, (value) {
    return _then(_self.copyWith(settings: value));
  });
}
}


/// Adds pattern-matching-related methods to [PanelFail2ban].
extension PanelFail2banPatterns on PanelFail2ban {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _PanelFail2ban value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _PanelFail2ban() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _PanelFail2ban value)  $default,){
final _that = this;
switch (_that) {
case _PanelFail2ban():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _PanelFail2ban value)?  $default,){
final _that = this;
switch (_that) {
case _PanelFail2ban() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( bool supported,  String reason,  bool installed,  bool running,  int bannedNow,  int bannedTotal,  int failedNow,  int failedTotal,  List<PanelBannedAddress> addresses,  List<PanelBanDay> days,  PanelFail2banSettings settings)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _PanelFail2ban() when $default != null:
return $default(_that.supported,_that.reason,_that.installed,_that.running,_that.bannedNow,_that.bannedTotal,_that.failedNow,_that.failedTotal,_that.addresses,_that.days,_that.settings);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( bool supported,  String reason,  bool installed,  bool running,  int bannedNow,  int bannedTotal,  int failedNow,  int failedTotal,  List<PanelBannedAddress> addresses,  List<PanelBanDay> days,  PanelFail2banSettings settings)  $default,) {final _that = this;
switch (_that) {
case _PanelFail2ban():
return $default(_that.supported,_that.reason,_that.installed,_that.running,_that.bannedNow,_that.bannedTotal,_that.failedNow,_that.failedTotal,_that.addresses,_that.days,_that.settings);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( bool supported,  String reason,  bool installed,  bool running,  int bannedNow,  int bannedTotal,  int failedNow,  int failedTotal,  List<PanelBannedAddress> addresses,  List<PanelBanDay> days,  PanelFail2banSettings settings)?  $default,) {final _that = this;
switch (_that) {
case _PanelFail2ban() when $default != null:
return $default(_that.supported,_that.reason,_that.installed,_that.running,_that.bannedNow,_that.bannedTotal,_that.failedNow,_that.failedTotal,_that.addresses,_that.days,_that.settings);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _PanelFail2ban implements PanelFail2ban {
  const _PanelFail2ban({this.supported = false, this.reason = '', this.installed = false, this.running = false, this.bannedNow = 0, this.bannedTotal = 0, this.failedNow = 0, this.failedTotal = 0,  List<PanelBannedAddress> addresses = const [],  List<PanelBanDay> days = const [], this.settings = const PanelFail2banSettings()}): _addresses = addresses,_days = days;
  factory _PanelFail2ban.fromJson(Map<String, dynamic> json) => _$PanelFail2banFromJson(json);

@override@JsonKey() final  bool supported;
@override@JsonKey() final  String reason;
@override@JsonKey() final  bool installed;
@override@JsonKey() final  bool running;
@override@JsonKey() final  int bannedNow;
@override@JsonKey() final  int bannedTotal;
@override@JsonKey() final  int failedNow;
@override@JsonKey() final  int failedTotal;
 final  List<PanelBannedAddress> _addresses;
@override@JsonKey() List<PanelBannedAddress> get addresses {
  if (_addresses is EqualUnmodifiableListView) return _addresses;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_addresses);
}

 final  List<PanelBanDay> _days;
@override@JsonKey() List<PanelBanDay> get days {
  if (_days is EqualUnmodifiableListView) return _days;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_days);
}

@override@JsonKey() final  PanelFail2banSettings settings;

/// Create a copy of PanelFail2ban
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PanelFail2banCopyWith<_PanelFail2ban> get copyWith => __$PanelFail2banCopyWithImpl<_PanelFail2ban>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$PanelFail2banToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _PanelFail2ban&&(identical(other.supported, supported) || other.supported == supported)&&(identical(other.reason, reason) || other.reason == reason)&&(identical(other.installed, installed) || other.installed == installed)&&(identical(other.running, running) || other.running == running)&&(identical(other.bannedNow, bannedNow) || other.bannedNow == bannedNow)&&(identical(other.bannedTotal, bannedTotal) || other.bannedTotal == bannedTotal)&&(identical(other.failedNow, failedNow) || other.failedNow == failedNow)&&(identical(other.failedTotal, failedTotal) || other.failedTotal == failedTotal)&&const DeepCollectionEquality().equals(other.addresses, _addresses)&&const DeepCollectionEquality().equals(other.days, _days)&&(identical(other.settings, settings) || other.settings == settings));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,supported,reason,installed,running,bannedNow,bannedTotal,failedNow,failedTotal,const DeepCollectionEquality().hash(_addresses),const DeepCollectionEquality().hash(_days),settings);
}

@override
String toString() {
    return 'PanelFail2ban(supported: $supported, reason: $reason, installed: $installed, running: $running, bannedNow: $bannedNow, bannedTotal: $bannedTotal, failedNow: $failedNow, failedTotal: $failedTotal, addresses: $addresses, days: $days, settings: $settings)';
}


}

/// @nodoc
abstract mixin class _$PanelFail2banCopyWith<$Res> implements $PanelFail2banCopyWith<$Res> {
  factory _$PanelFail2banCopyWith(_PanelFail2ban value, $Res Function(_PanelFail2ban) _then) = __$PanelFail2banCopyWithImpl;
@override @useResult
$Res call({
 bool supported, String reason, bool installed, bool running, int bannedNow, int bannedTotal, int failedNow, int failedTotal, List<PanelBannedAddress> addresses, List<PanelBanDay> days, PanelFail2banSettings settings
});


@override $PanelFail2banSettingsCopyWith<$Res> get settings;

}
/// @nodoc
class __$PanelFail2banCopyWithImpl<$Res>
    implements _$PanelFail2banCopyWith<$Res> {
  __$PanelFail2banCopyWithImpl(this._self, this._then);

  final _PanelFail2ban _self;
  final $Res Function(_PanelFail2ban) _then;

/// Create a copy of PanelFail2ban
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? supported = null,Object? reason = null,Object? installed = null,Object? running = null,Object? bannedNow = null,Object? bannedTotal = null,Object? failedNow = null,Object? failedTotal = null,Object? addresses = null,Object? days = null,Object? settings = null,}) {
  return _then(_PanelFail2ban(
supported: null == supported ? _self.supported : supported // ignore: cast_nullable_to_non_nullable
as bool,reason: null == reason ? _self.reason : reason // ignore: cast_nullable_to_non_nullable
as String,installed: null == installed ? _self.installed : installed // ignore: cast_nullable_to_non_nullable
as bool,running: null == running ? _self.running : running // ignore: cast_nullable_to_non_nullable
as bool,bannedNow: null == bannedNow ? _self.bannedNow : bannedNow // ignore: cast_nullable_to_non_nullable
as int,bannedTotal: null == bannedTotal ? _self.bannedTotal : bannedTotal // ignore: cast_nullable_to_non_nullable
as int,failedNow: null == failedNow ? _self.failedNow : failedNow // ignore: cast_nullable_to_non_nullable
as int,failedTotal: null == failedTotal ? _self.failedTotal : failedTotal // ignore: cast_nullable_to_non_nullable
as int,addresses: null == addresses ? _self._addresses : addresses // ignore: cast_nullable_to_non_nullable
as List<PanelBannedAddress>,days: null == days ? _self._days : days // ignore: cast_nullable_to_non_nullable
as List<PanelBanDay>,settings: null == settings ? _self.settings : settings // ignore: cast_nullable_to_non_nullable
as PanelFail2banSettings,
  ));
}

/// Create a copy of PanelFail2ban
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$PanelFail2banSettingsCopyWith<$Res> get settings {
  
  return $PanelFail2banSettingsCopyWith<$Res>(_self.settings, (value) {
    return _then(_self.copyWith(settings: value));
  });
}
}


/// @nodoc
mixin _$PanelTrafficSlot {

 DateTime get at;@JsonKey(readValue: _readServerTime, includeToJson: false) DateTime get serverTime; int get rx; int get tx;
/// Create a copy of PanelTrafficSlot
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PanelTrafficSlotCopyWith<PanelTrafficSlot> get copyWith => _$PanelTrafficSlotCopyWithImpl<PanelTrafficSlot>(this as PanelTrafficSlot, _$identity);

  /// Serializes this PanelTrafficSlot to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as PanelTrafficSlot;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is PanelTrafficSlot&&(identical(other.at, _this.at) || other.at == _this.at)&&(identical(other.serverTime, _this.serverTime) || other.serverTime == _this.serverTime)&&(identical(other.rx, _this.rx) || other.rx == _this.rx)&&(identical(other.tx, _this.tx) || other.tx == _this.tx));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as PanelTrafficSlot;
  return Object.hash(runtimeType,_this.at,_this.serverTime,_this.rx,_this.tx);
}

@override
String toString() {
  final _this = this as PanelTrafficSlot;
  return 'PanelTrafficSlot(at: ${_this.at}, serverTime: ${_this.serverTime}, rx: ${_this.rx}, tx: ${_this.tx})';
}


}

/// @nodoc
abstract mixin class $PanelTrafficSlotCopyWith<$Res>  {
  factory $PanelTrafficSlotCopyWith(PanelTrafficSlot value, $Res Function(PanelTrafficSlot) _then) = _$PanelTrafficSlotCopyWithImpl;
@useResult
$Res call({
 DateTime at,@JsonKey(readValue: _readServerTime, includeToJson: false) DateTime serverTime, int rx, int tx
});




}
/// @nodoc
class _$PanelTrafficSlotCopyWithImpl<$Res>
    implements $PanelTrafficSlotCopyWith<$Res> {
  _$PanelTrafficSlotCopyWithImpl(this._self, this._then);

  final PanelTrafficSlot _self;
  final $Res Function(PanelTrafficSlot) _then;

/// Create a copy of PanelTrafficSlot
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? at = null,Object? serverTime = null,Object? rx = null,Object? tx = null,}) {
  return _then(PanelTrafficSlot(
at: null == at ? _self.at : at // ignore: cast_nullable_to_non_nullable
as DateTime,serverTime: null == serverTime ? _self.serverTime : serverTime // ignore: cast_nullable_to_non_nullable
as DateTime,rx: null == rx ? _self.rx : rx // ignore: cast_nullable_to_non_nullable
as int,tx: null == tx ? _self.tx : tx // ignore: cast_nullable_to_non_nullable
as int,
  ));
}

}


/// Adds pattern-matching-related methods to [PanelTrafficSlot].
extension PanelTrafficSlotPatterns on PanelTrafficSlot {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _PanelTrafficSlot value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _PanelTrafficSlot() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _PanelTrafficSlot value)  $default,){
final _that = this;
switch (_that) {
case _PanelTrafficSlot():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _PanelTrafficSlot value)?  $default,){
final _that = this;
switch (_that) {
case _PanelTrafficSlot() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( DateTime at, @JsonKey(readValue: _readServerTime, includeToJson: false)  DateTime serverTime,  int rx,  int tx)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _PanelTrafficSlot() when $default != null:
return $default(_that.at,_that.serverTime,_that.rx,_that.tx);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( DateTime at, @JsonKey(readValue: _readServerTime, includeToJson: false)  DateTime serverTime,  int rx,  int tx)  $default,) {final _that = this;
switch (_that) {
case _PanelTrafficSlot():
return $default(_that.at,_that.serverTime,_that.rx,_that.tx);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( DateTime at, @JsonKey(readValue: _readServerTime, includeToJson: false)  DateTime serverTime,  int rx,  int tx)?  $default,) {final _that = this;
switch (_that) {
case _PanelTrafficSlot() when $default != null:
return $default(_that.at,_that.serverTime,_that.rx,_that.tx);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _PanelTrafficSlot implements PanelTrafficSlot {
  const _PanelTrafficSlot({required this.at, @JsonKey(readValue: _readServerTime, includeToJson: false) required this.serverTime, this.rx = 0, this.tx = 0});
  factory _PanelTrafficSlot.fromJson(Map<String, dynamic> json) => _$PanelTrafficSlotFromJson(json);

@override final  DateTime at;
@override@JsonKey(readValue: _readServerTime, includeToJson: false) final  DateTime serverTime;
@override@JsonKey() final  int rx;
@override@JsonKey() final  int tx;

/// Create a copy of PanelTrafficSlot
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PanelTrafficSlotCopyWith<_PanelTrafficSlot> get copyWith => __$PanelTrafficSlotCopyWithImpl<_PanelTrafficSlot>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$PanelTrafficSlotToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _PanelTrafficSlot&&(identical(other.at, at) || other.at == at)&&(identical(other.serverTime, serverTime) || other.serverTime == serverTime)&&(identical(other.rx, rx) || other.rx == rx)&&(identical(other.tx, tx) || other.tx == tx));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,at,serverTime,rx,tx);
}

@override
String toString() {
    return 'PanelTrafficSlot(at: $at, serverTime: $serverTime, rx: $rx, tx: $tx)';
}


}

/// @nodoc
abstract mixin class _$PanelTrafficSlotCopyWith<$Res> implements $PanelTrafficSlotCopyWith<$Res> {
  factory _$PanelTrafficSlotCopyWith(_PanelTrafficSlot value, $Res Function(_PanelTrafficSlot) _then) = __$PanelTrafficSlotCopyWithImpl;
@override @useResult
$Res call({
 DateTime at,@JsonKey(readValue: _readServerTime, includeToJson: false) DateTime serverTime, int rx, int tx
});




}
/// @nodoc
class __$PanelTrafficSlotCopyWithImpl<$Res>
    implements _$PanelTrafficSlotCopyWith<$Res> {
  __$PanelTrafficSlotCopyWithImpl(this._self, this._then);

  final _PanelTrafficSlot _self;
  final $Res Function(_PanelTrafficSlot) _then;

/// Create a copy of PanelTrafficSlot
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? at = null,Object? serverTime = null,Object? rx = null,Object? tx = null,}) {
  return _then(_PanelTrafficSlot(
at: null == at ? _self.at : at // ignore: cast_nullable_to_non_nullable
as DateTime,serverTime: null == serverTime ? _self.serverTime : serverTime // ignore: cast_nullable_to_non_nullable
as DateTime,rx: null == rx ? _self.rx : rx // ignore: cast_nullable_to_non_nullable
as int,tx: null == tx ? _self.tx : tx // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}


/// @nodoc
mixin _$PanelTrafficInterface {

 String get name; int get rx; int get tx; List<PanelTrafficSlot> get hours; List<PanelTrafficSlot> get days; List<PanelTrafficSlot> get months;
/// Create a copy of PanelTrafficInterface
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PanelTrafficInterfaceCopyWith<PanelTrafficInterface> get copyWith => _$PanelTrafficInterfaceCopyWithImpl<PanelTrafficInterface>(this as PanelTrafficInterface, _$identity);

  /// Serializes this PanelTrafficInterface to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as PanelTrafficInterface;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is PanelTrafficInterface&&(identical(other.name, _this.name) || other.name == _this.name)&&(identical(other.rx, _this.rx) || other.rx == _this.rx)&&(identical(other.tx, _this.tx) || other.tx == _this.tx)&&const DeepCollectionEquality().equals(other.hours, _this.hours)&&const DeepCollectionEquality().equals(other.days, _this.days)&&const DeepCollectionEquality().equals(other.months, _this.months));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as PanelTrafficInterface;
  return Object.hash(runtimeType,_this.name,_this.rx,_this.tx,const DeepCollectionEquality().hash(_this.hours),const DeepCollectionEquality().hash(_this.days),const DeepCollectionEquality().hash(_this.months));
}

@override
String toString() {
  final _this = this as PanelTrafficInterface;
  return 'PanelTrafficInterface(name: ${_this.name}, rx: ${_this.rx}, tx: ${_this.tx}, hours: ${_this.hours}, days: ${_this.days}, months: ${_this.months})';
}


}

/// @nodoc
abstract mixin class $PanelTrafficInterfaceCopyWith<$Res>  {
  factory $PanelTrafficInterfaceCopyWith(PanelTrafficInterface value, $Res Function(PanelTrafficInterface) _then) = _$PanelTrafficInterfaceCopyWithImpl;
@useResult
$Res call({
 String name, int rx, int tx, List<PanelTrafficSlot> hours, List<PanelTrafficSlot> days, List<PanelTrafficSlot> months
});




}
/// @nodoc
class _$PanelTrafficInterfaceCopyWithImpl<$Res>
    implements $PanelTrafficInterfaceCopyWith<$Res> {
  _$PanelTrafficInterfaceCopyWithImpl(this._self, this._then);

  final PanelTrafficInterface _self;
  final $Res Function(PanelTrafficInterface) _then;

/// Create a copy of PanelTrafficInterface
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? name = null,Object? rx = null,Object? tx = null,Object? hours = null,Object? days = null,Object? months = null,}) {
  return _then(PanelTrafficInterface(
name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,rx: null == rx ? _self.rx : rx // ignore: cast_nullable_to_non_nullable
as int,tx: null == tx ? _self.tx : tx // ignore: cast_nullable_to_non_nullable
as int,hours: null == hours ? _self.hours : hours // ignore: cast_nullable_to_non_nullable
as List<PanelTrafficSlot>,days: null == days ? _self.days : days // ignore: cast_nullable_to_non_nullable
as List<PanelTrafficSlot>,months: null == months ? _self.months : months // ignore: cast_nullable_to_non_nullable
as List<PanelTrafficSlot>,
  ));
}

}


/// Adds pattern-matching-related methods to [PanelTrafficInterface].
extension PanelTrafficInterfacePatterns on PanelTrafficInterface {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _PanelTrafficInterface value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _PanelTrafficInterface() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _PanelTrafficInterface value)  $default,){
final _that = this;
switch (_that) {
case _PanelTrafficInterface():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _PanelTrafficInterface value)?  $default,){
final _that = this;
switch (_that) {
case _PanelTrafficInterface() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String name,  int rx,  int tx,  List<PanelTrafficSlot> hours,  List<PanelTrafficSlot> days,  List<PanelTrafficSlot> months)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _PanelTrafficInterface() when $default != null:
return $default(_that.name,_that.rx,_that.tx,_that.hours,_that.days,_that.months);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String name,  int rx,  int tx,  List<PanelTrafficSlot> hours,  List<PanelTrafficSlot> days,  List<PanelTrafficSlot> months)  $default,) {final _that = this;
switch (_that) {
case _PanelTrafficInterface():
return $default(_that.name,_that.rx,_that.tx,_that.hours,_that.days,_that.months);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String name,  int rx,  int tx,  List<PanelTrafficSlot> hours,  List<PanelTrafficSlot> days,  List<PanelTrafficSlot> months)?  $default,) {final _that = this;
switch (_that) {
case _PanelTrafficInterface() when $default != null:
return $default(_that.name,_that.rx,_that.tx,_that.hours,_that.days,_that.months);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _PanelTrafficInterface implements PanelTrafficInterface {
  const _PanelTrafficInterface({this.name = '', this.rx = 0, this.tx = 0,  List<PanelTrafficSlot> hours = const [],  List<PanelTrafficSlot> days = const [],  List<PanelTrafficSlot> months = const []}): _hours = hours,_days = days,_months = months;
  factory _PanelTrafficInterface.fromJson(Map<String, dynamic> json) => _$PanelTrafficInterfaceFromJson(json);

@override@JsonKey() final  String name;
@override@JsonKey() final  int rx;
@override@JsonKey() final  int tx;
 final  List<PanelTrafficSlot> _hours;
@override@JsonKey() List<PanelTrafficSlot> get hours {
  if (_hours is EqualUnmodifiableListView) return _hours;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_hours);
}

 final  List<PanelTrafficSlot> _days;
@override@JsonKey() List<PanelTrafficSlot> get days {
  if (_days is EqualUnmodifiableListView) return _days;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_days);
}

 final  List<PanelTrafficSlot> _months;
@override@JsonKey() List<PanelTrafficSlot> get months {
  if (_months is EqualUnmodifiableListView) return _months;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_months);
}


/// Create a copy of PanelTrafficInterface
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PanelTrafficInterfaceCopyWith<_PanelTrafficInterface> get copyWith => __$PanelTrafficInterfaceCopyWithImpl<_PanelTrafficInterface>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$PanelTrafficInterfaceToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _PanelTrafficInterface&&(identical(other.name, name) || other.name == name)&&(identical(other.rx, rx) || other.rx == rx)&&(identical(other.tx, tx) || other.tx == tx)&&const DeepCollectionEquality().equals(other.hours, _hours)&&const DeepCollectionEquality().equals(other.days, _days)&&const DeepCollectionEquality().equals(other.months, _months));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,name,rx,tx,const DeepCollectionEquality().hash(_hours),const DeepCollectionEquality().hash(_days),const DeepCollectionEquality().hash(_months));
}

@override
String toString() {
    return 'PanelTrafficInterface(name: $name, rx: $rx, tx: $tx, hours: $hours, days: $days, months: $months)';
}


}

/// @nodoc
abstract mixin class _$PanelTrafficInterfaceCopyWith<$Res> implements $PanelTrafficInterfaceCopyWith<$Res> {
  factory _$PanelTrafficInterfaceCopyWith(_PanelTrafficInterface value, $Res Function(_PanelTrafficInterface) _then) = __$PanelTrafficInterfaceCopyWithImpl;
@override @useResult
$Res call({
 String name, int rx, int tx, List<PanelTrafficSlot> hours, List<PanelTrafficSlot> days, List<PanelTrafficSlot> months
});




}
/// @nodoc
class __$PanelTrafficInterfaceCopyWithImpl<$Res>
    implements _$PanelTrafficInterfaceCopyWith<$Res> {
  __$PanelTrafficInterfaceCopyWithImpl(this._self, this._then);

  final _PanelTrafficInterface _self;
  final $Res Function(_PanelTrafficInterface) _then;

/// Create a copy of PanelTrafficInterface
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? name = null,Object? rx = null,Object? tx = null,Object? hours = null,Object? days = null,Object? months = null,}) {
  return _then(_PanelTrafficInterface(
name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,rx: null == rx ? _self.rx : rx // ignore: cast_nullable_to_non_nullable
as int,tx: null == tx ? _self.tx : tx // ignore: cast_nullable_to_non_nullable
as int,hours: null == hours ? _self._hours : hours // ignore: cast_nullable_to_non_nullable
as List<PanelTrafficSlot>,days: null == days ? _self._days : days // ignore: cast_nullable_to_non_nullable
as List<PanelTrafficSlot>,months: null == months ? _self._months : months // ignore: cast_nullable_to_non_nullable
as List<PanelTrafficSlot>,
  ));
}


}


/// @nodoc
mixin _$PanelVnstat {

 bool get supported; String get reason; bool get installed; bool get running; List<PanelTrafficInterface> get interfaces;
/// Create a copy of PanelVnstat
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PanelVnstatCopyWith<PanelVnstat> get copyWith => _$PanelVnstatCopyWithImpl<PanelVnstat>(this as PanelVnstat, _$identity);

  /// Serializes this PanelVnstat to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as PanelVnstat;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is PanelVnstat&&(identical(other.supported, _this.supported) || other.supported == _this.supported)&&(identical(other.reason, _this.reason) || other.reason == _this.reason)&&(identical(other.installed, _this.installed) || other.installed == _this.installed)&&(identical(other.running, _this.running) || other.running == _this.running)&&const DeepCollectionEquality().equals(other.interfaces, _this.interfaces));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as PanelVnstat;
  return Object.hash(runtimeType,_this.supported,_this.reason,_this.installed,_this.running,const DeepCollectionEquality().hash(_this.interfaces));
}

@override
String toString() {
  final _this = this as PanelVnstat;
  return 'PanelVnstat(supported: ${_this.supported}, reason: ${_this.reason}, installed: ${_this.installed}, running: ${_this.running}, interfaces: ${_this.interfaces})';
}


}

/// @nodoc
abstract mixin class $PanelVnstatCopyWith<$Res>  {
  factory $PanelVnstatCopyWith(PanelVnstat value, $Res Function(PanelVnstat) _then) = _$PanelVnstatCopyWithImpl;
@useResult
$Res call({
 bool supported, String reason, bool installed, bool running, List<PanelTrafficInterface> interfaces
});




}
/// @nodoc
class _$PanelVnstatCopyWithImpl<$Res>
    implements $PanelVnstatCopyWith<$Res> {
  _$PanelVnstatCopyWithImpl(this._self, this._then);

  final PanelVnstat _self;
  final $Res Function(PanelVnstat) _then;

/// Create a copy of PanelVnstat
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? supported = null,Object? reason = null,Object? installed = null,Object? running = null,Object? interfaces = null,}) {
  return _then(PanelVnstat(
supported: null == supported ? _self.supported : supported // ignore: cast_nullable_to_non_nullable
as bool,reason: null == reason ? _self.reason : reason // ignore: cast_nullable_to_non_nullable
as String,installed: null == installed ? _self.installed : installed // ignore: cast_nullable_to_non_nullable
as bool,running: null == running ? _self.running : running // ignore: cast_nullable_to_non_nullable
as bool,interfaces: null == interfaces ? _self.interfaces : interfaces // ignore: cast_nullable_to_non_nullable
as List<PanelTrafficInterface>,
  ));
}

}


/// Adds pattern-matching-related methods to [PanelVnstat].
extension PanelVnstatPatterns on PanelVnstat {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _PanelVnstat value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _PanelVnstat() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _PanelVnstat value)  $default,){
final _that = this;
switch (_that) {
case _PanelVnstat():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _PanelVnstat value)?  $default,){
final _that = this;
switch (_that) {
case _PanelVnstat() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( bool supported,  String reason,  bool installed,  bool running,  List<PanelTrafficInterface> interfaces)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _PanelVnstat() when $default != null:
return $default(_that.supported,_that.reason,_that.installed,_that.running,_that.interfaces);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( bool supported,  String reason,  bool installed,  bool running,  List<PanelTrafficInterface> interfaces)  $default,) {final _that = this;
switch (_that) {
case _PanelVnstat():
return $default(_that.supported,_that.reason,_that.installed,_that.running,_that.interfaces);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( bool supported,  String reason,  bool installed,  bool running,  List<PanelTrafficInterface> interfaces)?  $default,) {final _that = this;
switch (_that) {
case _PanelVnstat() when $default != null:
return $default(_that.supported,_that.reason,_that.installed,_that.running,_that.interfaces);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _PanelVnstat implements PanelVnstat {
  const _PanelVnstat({this.supported = false, this.reason = '', this.installed = false, this.running = false,  List<PanelTrafficInterface> interfaces = const []}): _interfaces = interfaces;
  factory _PanelVnstat.fromJson(Map<String, dynamic> json) => _$PanelVnstatFromJson(json);

@override@JsonKey() final  bool supported;
@override@JsonKey() final  String reason;
@override@JsonKey() final  bool installed;
@override@JsonKey() final  bool running;
 final  List<PanelTrafficInterface> _interfaces;
@override@JsonKey() List<PanelTrafficInterface> get interfaces {
  if (_interfaces is EqualUnmodifiableListView) return _interfaces;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_interfaces);
}


/// Create a copy of PanelVnstat
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PanelVnstatCopyWith<_PanelVnstat> get copyWith => __$PanelVnstatCopyWithImpl<_PanelVnstat>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$PanelVnstatToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _PanelVnstat&&(identical(other.supported, supported) || other.supported == supported)&&(identical(other.reason, reason) || other.reason == reason)&&(identical(other.installed, installed) || other.installed == installed)&&(identical(other.running, running) || other.running == running)&&const DeepCollectionEquality().equals(other.interfaces, _interfaces));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,supported,reason,installed,running,const DeepCollectionEquality().hash(_interfaces));
}

@override
String toString() {
    return 'PanelVnstat(supported: $supported, reason: $reason, installed: $installed, running: $running, interfaces: $interfaces)';
}


}

/// @nodoc
abstract mixin class _$PanelVnstatCopyWith<$Res> implements $PanelVnstatCopyWith<$Res> {
  factory _$PanelVnstatCopyWith(_PanelVnstat value, $Res Function(_PanelVnstat) _then) = __$PanelVnstatCopyWithImpl;
@override @useResult
$Res call({
 bool supported, String reason, bool installed, bool running, List<PanelTrafficInterface> interfaces
});




}
/// @nodoc
class __$PanelVnstatCopyWithImpl<$Res>
    implements _$PanelVnstatCopyWith<$Res> {
  __$PanelVnstatCopyWithImpl(this._self, this._then);

  final _PanelVnstat _self;
  final $Res Function(_PanelVnstat) _then;

/// Create a copy of PanelVnstat
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? supported = null,Object? reason = null,Object? installed = null,Object? running = null,Object? interfaces = null,}) {
  return _then(_PanelVnstat(
supported: null == supported ? _self.supported : supported // ignore: cast_nullable_to_non_nullable
as bool,reason: null == reason ? _self.reason : reason // ignore: cast_nullable_to_non_nullable
as String,installed: null == installed ? _self.installed : installed // ignore: cast_nullable_to_non_nullable
as bool,running: null == running ? _self.running : running // ignore: cast_nullable_to_non_nullable
as bool,interfaces: null == interfaces ? _self._interfaces : interfaces // ignore: cast_nullable_to_non_nullable
as List<PanelTrafficInterface>,
  ));
}


}


/// @nodoc
mixin _$PanelIperf3Listener {

 String get host; int get port; DateTime? get until;
/// Create a copy of PanelIperf3Listener
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PanelIperf3ListenerCopyWith<PanelIperf3Listener> get copyWith => _$PanelIperf3ListenerCopyWithImpl<PanelIperf3Listener>(this as PanelIperf3Listener, _$identity);

  /// Serializes this PanelIperf3Listener to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as PanelIperf3Listener;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is PanelIperf3Listener&&(identical(other.host, _this.host) || other.host == _this.host)&&(identical(other.port, _this.port) || other.port == _this.port)&&(identical(other.until, _this.until) || other.until == _this.until));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as PanelIperf3Listener;
  return Object.hash(runtimeType,_this.host,_this.port,_this.until);
}

@override
String toString() {
  final _this = this as PanelIperf3Listener;
  return 'PanelIperf3Listener(host: ${_this.host}, port: ${_this.port}, until: ${_this.until})';
}


}

/// @nodoc
abstract mixin class $PanelIperf3ListenerCopyWith<$Res>  {
  factory $PanelIperf3ListenerCopyWith(PanelIperf3Listener value, $Res Function(PanelIperf3Listener) _then) = _$PanelIperf3ListenerCopyWithImpl;
@useResult
$Res call({
 String host, int port, DateTime? until
});




}
/// @nodoc
class _$PanelIperf3ListenerCopyWithImpl<$Res>
    implements $PanelIperf3ListenerCopyWith<$Res> {
  _$PanelIperf3ListenerCopyWithImpl(this._self, this._then);

  final PanelIperf3Listener _self;
  final $Res Function(PanelIperf3Listener) _then;

/// Create a copy of PanelIperf3Listener
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? host = null,Object? port = null,Object? until = freezed,}) {
  return _then(PanelIperf3Listener(
host: null == host ? _self.host : host // ignore: cast_nullable_to_non_nullable
as String,port: null == port ? _self.port : port // ignore: cast_nullable_to_non_nullable
as int,until: freezed == until ? _self.until : until // ignore: cast_nullable_to_non_nullable
as DateTime?,
  ));
}

}


/// Adds pattern-matching-related methods to [PanelIperf3Listener].
extension PanelIperf3ListenerPatterns on PanelIperf3Listener {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _PanelIperf3Listener value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _PanelIperf3Listener() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _PanelIperf3Listener value)  $default,){
final _that = this;
switch (_that) {
case _PanelIperf3Listener():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _PanelIperf3Listener value)?  $default,){
final _that = this;
switch (_that) {
case _PanelIperf3Listener() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String host,  int port,  DateTime? until)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _PanelIperf3Listener() when $default != null:
return $default(_that.host,_that.port,_that.until);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String host,  int port,  DateTime? until)  $default,) {final _that = this;
switch (_that) {
case _PanelIperf3Listener():
return $default(_that.host,_that.port,_that.until);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String host,  int port,  DateTime? until)?  $default,) {final _that = this;
switch (_that) {
case _PanelIperf3Listener() when $default != null:
return $default(_that.host,_that.port,_that.until);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _PanelIperf3Listener implements PanelIperf3Listener {
  const _PanelIperf3Listener({this.host = '', this.port = 0, this.until});
  factory _PanelIperf3Listener.fromJson(Map<String, dynamic> json) => _$PanelIperf3ListenerFromJson(json);

@override@JsonKey() final  String host;
@override@JsonKey() final  int port;
@override final  DateTime? until;

/// Create a copy of PanelIperf3Listener
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PanelIperf3ListenerCopyWith<_PanelIperf3Listener> get copyWith => __$PanelIperf3ListenerCopyWithImpl<_PanelIperf3Listener>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$PanelIperf3ListenerToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _PanelIperf3Listener&&(identical(other.host, host) || other.host == host)&&(identical(other.port, port) || other.port == port)&&(identical(other.until, until) || other.until == until));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,host,port,until);
}

@override
String toString() {
    return 'PanelIperf3Listener(host: $host, port: $port, until: $until)';
}


}

/// @nodoc
abstract mixin class _$PanelIperf3ListenerCopyWith<$Res> implements $PanelIperf3ListenerCopyWith<$Res> {
  factory _$PanelIperf3ListenerCopyWith(_PanelIperf3Listener value, $Res Function(_PanelIperf3Listener) _then) = __$PanelIperf3ListenerCopyWithImpl;
@override @useResult
$Res call({
 String host, int port, DateTime? until
});




}
/// @nodoc
class __$PanelIperf3ListenerCopyWithImpl<$Res>
    implements _$PanelIperf3ListenerCopyWith<$Res> {
  __$PanelIperf3ListenerCopyWithImpl(this._self, this._then);

  final _PanelIperf3Listener _self;
  final $Res Function(_PanelIperf3Listener) _then;

/// Create a copy of PanelIperf3Listener
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? host = null,Object? port = null,Object? until = freezed,}) {
  return _then(_PanelIperf3Listener(
host: null == host ? _self.host : host // ignore: cast_nullable_to_non_nullable
as String,port: null == port ? _self.port : port // ignore: cast_nullable_to_non_nullable
as int,until: freezed == until ? _self.until : until // ignore: cast_nullable_to_non_nullable
as DateTime?,
  ));
}


}


/// @nodoc
mixin _$PanelIperf3 {

 bool get supported; String get reason; bool get installed; PanelIperf3Listener? get listening;
/// Create a copy of PanelIperf3
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PanelIperf3CopyWith<PanelIperf3> get copyWith => _$PanelIperf3CopyWithImpl<PanelIperf3>(this as PanelIperf3, _$identity);

  /// Serializes this PanelIperf3 to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as PanelIperf3;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is PanelIperf3&&(identical(other.supported, _this.supported) || other.supported == _this.supported)&&(identical(other.reason, _this.reason) || other.reason == _this.reason)&&(identical(other.installed, _this.installed) || other.installed == _this.installed)&&(identical(other.listening, _this.listening) || other.listening == _this.listening));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as PanelIperf3;
  return Object.hash(runtimeType,_this.supported,_this.reason,_this.installed,_this.listening);
}

@override
String toString() {
  final _this = this as PanelIperf3;
  return 'PanelIperf3(supported: ${_this.supported}, reason: ${_this.reason}, installed: ${_this.installed}, listening: ${_this.listening})';
}


}

/// @nodoc
abstract mixin class $PanelIperf3CopyWith<$Res>  {
  factory $PanelIperf3CopyWith(PanelIperf3 value, $Res Function(PanelIperf3) _then) = _$PanelIperf3CopyWithImpl;
@useResult
$Res call({
 bool supported, String reason, bool installed, PanelIperf3Listener? listening
});


$PanelIperf3ListenerCopyWith<$Res>? get listening;

}
/// @nodoc
class _$PanelIperf3CopyWithImpl<$Res>
    implements $PanelIperf3CopyWith<$Res> {
  _$PanelIperf3CopyWithImpl(this._self, this._then);

  final PanelIperf3 _self;
  final $Res Function(PanelIperf3) _then;

/// Create a copy of PanelIperf3
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? supported = null,Object? reason = null,Object? installed = null,Object? listening = freezed,}) {
  return _then(PanelIperf3(
supported: null == supported ? _self.supported : supported // ignore: cast_nullable_to_non_nullable
as bool,reason: null == reason ? _self.reason : reason // ignore: cast_nullable_to_non_nullable
as String,installed: null == installed ? _self.installed : installed // ignore: cast_nullable_to_non_nullable
as bool,listening: freezed == listening ? _self.listening : listening // ignore: cast_nullable_to_non_nullable
as PanelIperf3Listener?,
  ));
}
/// Create a copy of PanelIperf3
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$PanelIperf3ListenerCopyWith<$Res>? get listening {
    if (_self.listening == null) {
    return null;
  }

  return $PanelIperf3ListenerCopyWith<$Res>(_self.listening!, (value) {
    return _then(_self.copyWith(listening: value));
  });
}
}


/// Adds pattern-matching-related methods to [PanelIperf3].
extension PanelIperf3Patterns on PanelIperf3 {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _PanelIperf3 value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _PanelIperf3() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _PanelIperf3 value)  $default,){
final _that = this;
switch (_that) {
case _PanelIperf3():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _PanelIperf3 value)?  $default,){
final _that = this;
switch (_that) {
case _PanelIperf3() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( bool supported,  String reason,  bool installed,  PanelIperf3Listener? listening)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _PanelIperf3() when $default != null:
return $default(_that.supported,_that.reason,_that.installed,_that.listening);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( bool supported,  String reason,  bool installed,  PanelIperf3Listener? listening)  $default,) {final _that = this;
switch (_that) {
case _PanelIperf3():
return $default(_that.supported,_that.reason,_that.installed,_that.listening);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( bool supported,  String reason,  bool installed,  PanelIperf3Listener? listening)?  $default,) {final _that = this;
switch (_that) {
case _PanelIperf3() when $default != null:
return $default(_that.supported,_that.reason,_that.installed,_that.listening);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _PanelIperf3 implements PanelIperf3 {
  const _PanelIperf3({this.supported = false, this.reason = '', this.installed = false, this.listening});
  factory _PanelIperf3.fromJson(Map<String, dynamic> json) => _$PanelIperf3FromJson(json);

@override@JsonKey() final  bool supported;
@override@JsonKey() final  String reason;
@override@JsonKey() final  bool installed;
@override final  PanelIperf3Listener? listening;

/// Create a copy of PanelIperf3
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PanelIperf3CopyWith<_PanelIperf3> get copyWith => __$PanelIperf3CopyWithImpl<_PanelIperf3>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$PanelIperf3ToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _PanelIperf3&&(identical(other.supported, supported) || other.supported == supported)&&(identical(other.reason, reason) || other.reason == reason)&&(identical(other.installed, installed) || other.installed == installed)&&(identical(other.listening, listening) || other.listening == listening));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,supported,reason,installed,listening);
}

@override
String toString() {
    return 'PanelIperf3(supported: $supported, reason: $reason, installed: $installed, listening: $listening)';
}


}

/// @nodoc
abstract mixin class _$PanelIperf3CopyWith<$Res> implements $PanelIperf3CopyWith<$Res> {
  factory _$PanelIperf3CopyWith(_PanelIperf3 value, $Res Function(_PanelIperf3) _then) = __$PanelIperf3CopyWithImpl;
@override @useResult
$Res call({
 bool supported, String reason, bool installed, PanelIperf3Listener? listening
});


@override $PanelIperf3ListenerCopyWith<$Res>? get listening;

}
/// @nodoc
class __$PanelIperf3CopyWithImpl<$Res>
    implements _$PanelIperf3CopyWith<$Res> {
  __$PanelIperf3CopyWithImpl(this._self, this._then);

  final _PanelIperf3 _self;
  final $Res Function(_PanelIperf3) _then;

/// Create a copy of PanelIperf3
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? supported = null,Object? reason = null,Object? installed = null,Object? listening = freezed,}) {
  return _then(_PanelIperf3(
supported: null == supported ? _self.supported : supported // ignore: cast_nullable_to_non_nullable
as bool,reason: null == reason ? _self.reason : reason // ignore: cast_nullable_to_non_nullable
as String,installed: null == installed ? _self.installed : installed // ignore: cast_nullable_to_non_nullable
as bool,listening: freezed == listening ? _self.listening : listening // ignore: cast_nullable_to_non_nullable
as PanelIperf3Listener?,
  ));
}

/// Create a copy of PanelIperf3
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$PanelIperf3ListenerCopyWith<$Res>? get listening {
    if (_self.listening == null) {
    return null;
  }

  return $PanelIperf3ListenerCopyWith<$Res>(_self.listening!, (value) {
    return _then(_self.copyWith(listening: value));
  });
}
}


/// @nodoc
mixin _$PanelIperf3Sample {

 int get second; double get bitsPerSecond;
/// Create a copy of PanelIperf3Sample
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PanelIperf3SampleCopyWith<PanelIperf3Sample> get copyWith => _$PanelIperf3SampleCopyWithImpl<PanelIperf3Sample>(this as PanelIperf3Sample, _$identity);

  /// Serializes this PanelIperf3Sample to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as PanelIperf3Sample;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is PanelIperf3Sample&&(identical(other.second, _this.second) || other.second == _this.second)&&(identical(other.bitsPerSecond, _this.bitsPerSecond) || other.bitsPerSecond == _this.bitsPerSecond));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as PanelIperf3Sample;
  return Object.hash(runtimeType,_this.second,_this.bitsPerSecond);
}

@override
String toString() {
  final _this = this as PanelIperf3Sample;
  return 'PanelIperf3Sample(second: ${_this.second}, bitsPerSecond: ${_this.bitsPerSecond})';
}


}

/// @nodoc
abstract mixin class $PanelIperf3SampleCopyWith<$Res>  {
  factory $PanelIperf3SampleCopyWith(PanelIperf3Sample value, $Res Function(PanelIperf3Sample) _then) = _$PanelIperf3SampleCopyWithImpl;
@useResult
$Res call({
 int second, double bitsPerSecond
});




}
/// @nodoc
class _$PanelIperf3SampleCopyWithImpl<$Res>
    implements $PanelIperf3SampleCopyWith<$Res> {
  _$PanelIperf3SampleCopyWithImpl(this._self, this._then);

  final PanelIperf3Sample _self;
  final $Res Function(PanelIperf3Sample) _then;

/// Create a copy of PanelIperf3Sample
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? second = null,Object? bitsPerSecond = null,}) {
  return _then(PanelIperf3Sample(
second: null == second ? _self.second : second // ignore: cast_nullable_to_non_nullable
as int,bitsPerSecond: null == bitsPerSecond ? _self.bitsPerSecond : bitsPerSecond // ignore: cast_nullable_to_non_nullable
as double,
  ));
}

}


/// Adds pattern-matching-related methods to [PanelIperf3Sample].
extension PanelIperf3SamplePatterns on PanelIperf3Sample {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _PanelIperf3Sample value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _PanelIperf3Sample() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _PanelIperf3Sample value)  $default,){
final _that = this;
switch (_that) {
case _PanelIperf3Sample():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _PanelIperf3Sample value)?  $default,){
final _that = this;
switch (_that) {
case _PanelIperf3Sample() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( int second,  double bitsPerSecond)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _PanelIperf3Sample() when $default != null:
return $default(_that.second,_that.bitsPerSecond);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( int second,  double bitsPerSecond)  $default,) {final _that = this;
switch (_that) {
case _PanelIperf3Sample():
return $default(_that.second,_that.bitsPerSecond);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( int second,  double bitsPerSecond)?  $default,) {final _that = this;
switch (_that) {
case _PanelIperf3Sample() when $default != null:
return $default(_that.second,_that.bitsPerSecond);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _PanelIperf3Sample implements PanelIperf3Sample {
  const _PanelIperf3Sample({this.second = 0, this.bitsPerSecond = 0});
  factory _PanelIperf3Sample.fromJson(Map<String, dynamic> json) => _$PanelIperf3SampleFromJson(json);

@override@JsonKey() final  int second;
@override@JsonKey() final  double bitsPerSecond;

/// Create a copy of PanelIperf3Sample
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PanelIperf3SampleCopyWith<_PanelIperf3Sample> get copyWith => __$PanelIperf3SampleCopyWithImpl<_PanelIperf3Sample>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$PanelIperf3SampleToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _PanelIperf3Sample&&(identical(other.second, second) || other.second == second)&&(identical(other.bitsPerSecond, bitsPerSecond) || other.bitsPerSecond == bitsPerSecond));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,second,bitsPerSecond);
}

@override
String toString() {
    return 'PanelIperf3Sample(second: $second, bitsPerSecond: $bitsPerSecond)';
}


}

/// @nodoc
abstract mixin class _$PanelIperf3SampleCopyWith<$Res> implements $PanelIperf3SampleCopyWith<$Res> {
  factory _$PanelIperf3SampleCopyWith(_PanelIperf3Sample value, $Res Function(_PanelIperf3Sample) _then) = __$PanelIperf3SampleCopyWithImpl;
@override @useResult
$Res call({
 int second, double bitsPerSecond
});




}
/// @nodoc
class __$PanelIperf3SampleCopyWithImpl<$Res>
    implements _$PanelIperf3SampleCopyWith<$Res> {
  __$PanelIperf3SampleCopyWithImpl(this._self, this._then);

  final _PanelIperf3Sample _self;
  final $Res Function(_PanelIperf3Sample) _then;

/// Create a copy of PanelIperf3Sample
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? second = null,Object? bitsPerSecond = null,}) {
  return _then(_PanelIperf3Sample(
second: null == second ? _self.second : second // ignore: cast_nullable_to_non_nullable
as int,bitsPerSecond: null == bitsPerSecond ? _self.bitsPerSecond : bitsPerSecond // ignore: cast_nullable_to_non_nullable
as double,
  ));
}


}


/// @nodoc
mixin _$PanelIperf3Result {

 double get bitsPerSecond; int get retransmits; List<PanelIperf3Sample> get samples;
/// Create a copy of PanelIperf3Result
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PanelIperf3ResultCopyWith<PanelIperf3Result> get copyWith => _$PanelIperf3ResultCopyWithImpl<PanelIperf3Result>(this as PanelIperf3Result, _$identity);

  /// Serializes this PanelIperf3Result to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as PanelIperf3Result;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is PanelIperf3Result&&(identical(other.bitsPerSecond, _this.bitsPerSecond) || other.bitsPerSecond == _this.bitsPerSecond)&&(identical(other.retransmits, _this.retransmits) || other.retransmits == _this.retransmits)&&const DeepCollectionEquality().equals(other.samples, _this.samples));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as PanelIperf3Result;
  return Object.hash(runtimeType,_this.bitsPerSecond,_this.retransmits,const DeepCollectionEquality().hash(_this.samples));
}

@override
String toString() {
  final _this = this as PanelIperf3Result;
  return 'PanelIperf3Result(bitsPerSecond: ${_this.bitsPerSecond}, retransmits: ${_this.retransmits}, samples: ${_this.samples})';
}


}

/// @nodoc
abstract mixin class $PanelIperf3ResultCopyWith<$Res>  {
  factory $PanelIperf3ResultCopyWith(PanelIperf3Result value, $Res Function(PanelIperf3Result) _then) = _$PanelIperf3ResultCopyWithImpl;
@useResult
$Res call({
 double bitsPerSecond, int retransmits, List<PanelIperf3Sample> samples
});




}
/// @nodoc
class _$PanelIperf3ResultCopyWithImpl<$Res>
    implements $PanelIperf3ResultCopyWith<$Res> {
  _$PanelIperf3ResultCopyWithImpl(this._self, this._then);

  final PanelIperf3Result _self;
  final $Res Function(PanelIperf3Result) _then;

/// Create a copy of PanelIperf3Result
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? bitsPerSecond = null,Object? retransmits = null,Object? samples = null,}) {
  return _then(PanelIperf3Result(
bitsPerSecond: null == bitsPerSecond ? _self.bitsPerSecond : bitsPerSecond // ignore: cast_nullable_to_non_nullable
as double,retransmits: null == retransmits ? _self.retransmits : retransmits // ignore: cast_nullable_to_non_nullable
as int,samples: null == samples ? _self.samples : samples // ignore: cast_nullable_to_non_nullable
as List<PanelIperf3Sample>,
  ));
}

}


/// Adds pattern-matching-related methods to [PanelIperf3Result].
extension PanelIperf3ResultPatterns on PanelIperf3Result {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _PanelIperf3Result value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _PanelIperf3Result() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _PanelIperf3Result value)  $default,){
final _that = this;
switch (_that) {
case _PanelIperf3Result():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _PanelIperf3Result value)?  $default,){
final _that = this;
switch (_that) {
case _PanelIperf3Result() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( double bitsPerSecond,  int retransmits,  List<PanelIperf3Sample> samples)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _PanelIperf3Result() when $default != null:
return $default(_that.bitsPerSecond,_that.retransmits,_that.samples);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( double bitsPerSecond,  int retransmits,  List<PanelIperf3Sample> samples)  $default,) {final _that = this;
switch (_that) {
case _PanelIperf3Result():
return $default(_that.bitsPerSecond,_that.retransmits,_that.samples);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( double bitsPerSecond,  int retransmits,  List<PanelIperf3Sample> samples)?  $default,) {final _that = this;
switch (_that) {
case _PanelIperf3Result() when $default != null:
return $default(_that.bitsPerSecond,_that.retransmits,_that.samples);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _PanelIperf3Result implements PanelIperf3Result {
  const _PanelIperf3Result({this.bitsPerSecond = 0, this.retransmits = 0,  List<PanelIperf3Sample> samples = const []}): _samples = samples;
  factory _PanelIperf3Result.fromJson(Map<String, dynamic> json) => _$PanelIperf3ResultFromJson(json);

@override@JsonKey() final  double bitsPerSecond;
@override@JsonKey() final  int retransmits;
 final  List<PanelIperf3Sample> _samples;
@override@JsonKey() List<PanelIperf3Sample> get samples {
  if (_samples is EqualUnmodifiableListView) return _samples;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_samples);
}


/// Create a copy of PanelIperf3Result
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PanelIperf3ResultCopyWith<_PanelIperf3Result> get copyWith => __$PanelIperf3ResultCopyWithImpl<_PanelIperf3Result>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$PanelIperf3ResultToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _PanelIperf3Result&&(identical(other.bitsPerSecond, bitsPerSecond) || other.bitsPerSecond == bitsPerSecond)&&(identical(other.retransmits, retransmits) || other.retransmits == retransmits)&&const DeepCollectionEquality().equals(other.samples, _samples));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,bitsPerSecond,retransmits,const DeepCollectionEquality().hash(_samples));
}

@override
String toString() {
    return 'PanelIperf3Result(bitsPerSecond: $bitsPerSecond, retransmits: $retransmits, samples: $samples)';
}


}

/// @nodoc
abstract mixin class _$PanelIperf3ResultCopyWith<$Res> implements $PanelIperf3ResultCopyWith<$Res> {
  factory _$PanelIperf3ResultCopyWith(_PanelIperf3Result value, $Res Function(_PanelIperf3Result) _then) = __$PanelIperf3ResultCopyWithImpl;
@override @useResult
$Res call({
 double bitsPerSecond, int retransmits, List<PanelIperf3Sample> samples
});




}
/// @nodoc
class __$PanelIperf3ResultCopyWithImpl<$Res>
    implements _$PanelIperf3ResultCopyWith<$Res> {
  __$PanelIperf3ResultCopyWithImpl(this._self, this._then);

  final _PanelIperf3Result _self;
  final $Res Function(_PanelIperf3Result) _then;

/// Create a copy of PanelIperf3Result
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? bitsPerSecond = null,Object? retransmits = null,Object? samples = null,}) {
  return _then(_PanelIperf3Result(
bitsPerSecond: null == bitsPerSecond ? _self.bitsPerSecond : bitsPerSecond // ignore: cast_nullable_to_non_nullable
as double,retransmits: null == retransmits ? _self.retransmits : retransmits // ignore: cast_nullable_to_non_nullable
as int,samples: null == samples ? _self._samples : samples // ignore: cast_nullable_to_non_nullable
as List<PanelIperf3Sample>,
  ));
}


}


/// @nodoc
mixin _$PanelHostProcess {

 int get pid; int get started; String get name; String get command; String get user; double get cpuPercent; int get memory; String get role;
/// Create a copy of PanelHostProcess
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PanelHostProcessCopyWith<PanelHostProcess> get copyWith => _$PanelHostProcessCopyWithImpl<PanelHostProcess>(this as PanelHostProcess, _$identity);

  /// Serializes this PanelHostProcess to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as PanelHostProcess;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is PanelHostProcess&&(identical(other.pid, _this.pid) || other.pid == _this.pid)&&(identical(other.started, _this.started) || other.started == _this.started)&&(identical(other.name, _this.name) || other.name == _this.name)&&(identical(other.command, _this.command) || other.command == _this.command)&&(identical(other.user, _this.user) || other.user == _this.user)&&(identical(other.cpuPercent, _this.cpuPercent) || other.cpuPercent == _this.cpuPercent)&&(identical(other.memory, _this.memory) || other.memory == _this.memory)&&(identical(other.role, _this.role) || other.role == _this.role));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as PanelHostProcess;
  return Object.hash(runtimeType,_this.pid,_this.started,_this.name,_this.command,_this.user,_this.cpuPercent,_this.memory,_this.role);
}

@override
String toString() {
  final _this = this as PanelHostProcess;
  return 'PanelHostProcess(pid: ${_this.pid}, started: ${_this.started}, name: ${_this.name}, command: ${_this.command}, user: ${_this.user}, cpuPercent: ${_this.cpuPercent}, memory: ${_this.memory}, role: ${_this.role})';
}


}

/// @nodoc
abstract mixin class $PanelHostProcessCopyWith<$Res>  {
  factory $PanelHostProcessCopyWith(PanelHostProcess value, $Res Function(PanelHostProcess) _then) = _$PanelHostProcessCopyWithImpl;
@useResult
$Res call({
 int pid, int started, String name, String command, String user, double cpuPercent, int memory, String role
});




}
/// @nodoc
class _$PanelHostProcessCopyWithImpl<$Res>
    implements $PanelHostProcessCopyWith<$Res> {
  _$PanelHostProcessCopyWithImpl(this._self, this._then);

  final PanelHostProcess _self;
  final $Res Function(PanelHostProcess) _then;

/// Create a copy of PanelHostProcess
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? pid = null,Object? started = null,Object? name = null,Object? command = null,Object? user = null,Object? cpuPercent = null,Object? memory = null,Object? role = null,}) {
  return _then(PanelHostProcess(
pid: null == pid ? _self.pid : pid // ignore: cast_nullable_to_non_nullable
as int,started: null == started ? _self.started : started // ignore: cast_nullable_to_non_nullable
as int,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,command: null == command ? _self.command : command // ignore: cast_nullable_to_non_nullable
as String,user: null == user ? _self.user : user // ignore: cast_nullable_to_non_nullable
as String,cpuPercent: null == cpuPercent ? _self.cpuPercent : cpuPercent // ignore: cast_nullable_to_non_nullable
as double,memory: null == memory ? _self.memory : memory // ignore: cast_nullable_to_non_nullable
as int,role: null == role ? _self.role : role // ignore: cast_nullable_to_non_nullable
as String,
  ));
}

}


/// Adds pattern-matching-related methods to [PanelHostProcess].
extension PanelHostProcessPatterns on PanelHostProcess {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _PanelHostProcess value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _PanelHostProcess() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _PanelHostProcess value)  $default,){
final _that = this;
switch (_that) {
case _PanelHostProcess():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _PanelHostProcess value)?  $default,){
final _that = this;
switch (_that) {
case _PanelHostProcess() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( int pid,  int started,  String name,  String command,  String user,  double cpuPercent,  int memory,  String role)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _PanelHostProcess() when $default != null:
return $default(_that.pid,_that.started,_that.name,_that.command,_that.user,_that.cpuPercent,_that.memory,_that.role);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( int pid,  int started,  String name,  String command,  String user,  double cpuPercent,  int memory,  String role)  $default,) {final _that = this;
switch (_that) {
case _PanelHostProcess():
return $default(_that.pid,_that.started,_that.name,_that.command,_that.user,_that.cpuPercent,_that.memory,_that.role);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( int pid,  int started,  String name,  String command,  String user,  double cpuPercent,  int memory,  String role)?  $default,) {final _that = this;
switch (_that) {
case _PanelHostProcess() when $default != null:
return $default(_that.pid,_that.started,_that.name,_that.command,_that.user,_that.cpuPercent,_that.memory,_that.role);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _PanelHostProcess implements PanelHostProcess {
  const _PanelHostProcess({required this.pid, this.started = 0, this.name = '', this.command = '', this.user = '', this.cpuPercent = 0, this.memory = 0, this.role = ''});
  factory _PanelHostProcess.fromJson(Map<String, dynamic> json) => _$PanelHostProcessFromJson(json);

@override final  int pid;
@override@JsonKey() final  int started;
@override@JsonKey() final  String name;
@override@JsonKey() final  String command;
@override@JsonKey() final  String user;
@override@JsonKey() final  double cpuPercent;
@override@JsonKey() final  int memory;
@override@JsonKey() final  String role;

/// Create a copy of PanelHostProcess
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PanelHostProcessCopyWith<_PanelHostProcess> get copyWith => __$PanelHostProcessCopyWithImpl<_PanelHostProcess>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$PanelHostProcessToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _PanelHostProcess&&(identical(other.pid, pid) || other.pid == pid)&&(identical(other.started, started) || other.started == started)&&(identical(other.name, name) || other.name == name)&&(identical(other.command, command) || other.command == command)&&(identical(other.user, user) || other.user == user)&&(identical(other.cpuPercent, cpuPercent) || other.cpuPercent == cpuPercent)&&(identical(other.memory, memory) || other.memory == memory)&&(identical(other.role, role) || other.role == role));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,pid,started,name,command,user,cpuPercent,memory,role);
}

@override
String toString() {
    return 'PanelHostProcess(pid: $pid, started: $started, name: $name, command: $command, user: $user, cpuPercent: $cpuPercent, memory: $memory, role: $role)';
}


}

/// @nodoc
abstract mixin class _$PanelHostProcessCopyWith<$Res> implements $PanelHostProcessCopyWith<$Res> {
  factory _$PanelHostProcessCopyWith(_PanelHostProcess value, $Res Function(_PanelHostProcess) _then) = __$PanelHostProcessCopyWithImpl;
@override @useResult
$Res call({
 int pid, int started, String name, String command, String user, double cpuPercent, int memory, String role
});




}
/// @nodoc
class __$PanelHostProcessCopyWithImpl<$Res>
    implements _$PanelHostProcessCopyWith<$Res> {
  __$PanelHostProcessCopyWithImpl(this._self, this._then);

  final _PanelHostProcess _self;
  final $Res Function(_PanelHostProcess) _then;

/// Create a copy of PanelHostProcess
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? pid = null,Object? started = null,Object? name = null,Object? command = null,Object? user = null,Object? cpuPercent = null,Object? memory = null,Object? role = null,}) {
  return _then(_PanelHostProcess(
pid: null == pid ? _self.pid : pid // ignore: cast_nullable_to_non_nullable
as int,started: null == started ? _self.started : started // ignore: cast_nullable_to_non_nullable
as int,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,command: null == command ? _self.command : command // ignore: cast_nullable_to_non_nullable
as String,user: null == user ? _self.user : user // ignore: cast_nullable_to_non_nullable
as String,cpuPercent: null == cpuPercent ? _self.cpuPercent : cpuPercent // ignore: cast_nullable_to_non_nullable
as double,memory: null == memory ? _self.memory : memory // ignore: cast_nullable_to_non_nullable
as int,role: null == role ? _self.role : role // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}


/// @nodoc
mixin _$PanelFirewallPort {

 int get from; int get to; String get proto; String get line; bool get locked; String get lockedBy;
/// Create a copy of PanelFirewallPort
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PanelFirewallPortCopyWith<PanelFirewallPort> get copyWith => _$PanelFirewallPortCopyWithImpl<PanelFirewallPort>(this as PanelFirewallPort, _$identity);

  /// Serializes this PanelFirewallPort to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as PanelFirewallPort;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is PanelFirewallPort&&(identical(other.from, _this.from) || other.from == _this.from)&&(identical(other.to, _this.to) || other.to == _this.to)&&(identical(other.proto, _this.proto) || other.proto == _this.proto)&&(identical(other.line, _this.line) || other.line == _this.line)&&(identical(other.locked, _this.locked) || other.locked == _this.locked)&&(identical(other.lockedBy, _this.lockedBy) || other.lockedBy == _this.lockedBy));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as PanelFirewallPort;
  return Object.hash(runtimeType,_this.from,_this.to,_this.proto,_this.line,_this.locked,_this.lockedBy);
}

@override
String toString() {
  final _this = this as PanelFirewallPort;
  return 'PanelFirewallPort(from: ${_this.from}, to: ${_this.to}, proto: ${_this.proto}, line: ${_this.line}, locked: ${_this.locked}, lockedBy: ${_this.lockedBy})';
}


}

/// @nodoc
abstract mixin class $PanelFirewallPortCopyWith<$Res>  {
  factory $PanelFirewallPortCopyWith(PanelFirewallPort value, $Res Function(PanelFirewallPort) _then) = _$PanelFirewallPortCopyWithImpl;
@useResult
$Res call({
 int from, int to, String proto, String line, bool locked, String lockedBy
});




}
/// @nodoc
class _$PanelFirewallPortCopyWithImpl<$Res>
    implements $PanelFirewallPortCopyWith<$Res> {
  _$PanelFirewallPortCopyWithImpl(this._self, this._then);

  final PanelFirewallPort _self;
  final $Res Function(PanelFirewallPort) _then;

/// Create a copy of PanelFirewallPort
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? from = null,Object? to = null,Object? proto = null,Object? line = null,Object? locked = null,Object? lockedBy = null,}) {
  return _then(PanelFirewallPort(
from: null == from ? _self.from : from // ignore: cast_nullable_to_non_nullable
as int,to: null == to ? _self.to : to // ignore: cast_nullable_to_non_nullable
as int,proto: null == proto ? _self.proto : proto // ignore: cast_nullable_to_non_nullable
as String,line: null == line ? _self.line : line // ignore: cast_nullable_to_non_nullable
as String,locked: null == locked ? _self.locked : locked // ignore: cast_nullable_to_non_nullable
as bool,lockedBy: null == lockedBy ? _self.lockedBy : lockedBy // ignore: cast_nullable_to_non_nullable
as String,
  ));
}

}


/// Adds pattern-matching-related methods to [PanelFirewallPort].
extension PanelFirewallPortPatterns on PanelFirewallPort {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _PanelFirewallPort value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _PanelFirewallPort() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _PanelFirewallPort value)  $default,){
final _that = this;
switch (_that) {
case _PanelFirewallPort():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _PanelFirewallPort value)?  $default,){
final _that = this;
switch (_that) {
case _PanelFirewallPort() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( int from,  int to,  String proto,  String line,  bool locked,  String lockedBy)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _PanelFirewallPort() when $default != null:
return $default(_that.from,_that.to,_that.proto,_that.line,_that.locked,_that.lockedBy);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( int from,  int to,  String proto,  String line,  bool locked,  String lockedBy)  $default,) {final _that = this;
switch (_that) {
case _PanelFirewallPort():
return $default(_that.from,_that.to,_that.proto,_that.line,_that.locked,_that.lockedBy);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( int from,  int to,  String proto,  String line,  bool locked,  String lockedBy)?  $default,) {final _that = this;
switch (_that) {
case _PanelFirewallPort() when $default != null:
return $default(_that.from,_that.to,_that.proto,_that.line,_that.locked,_that.lockedBy);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _PanelFirewallPort implements PanelFirewallPort {
  const _PanelFirewallPort({this.from = 0, this.to = 0, this.proto = '', this.line = '', this.locked = false, this.lockedBy = ''});
  factory _PanelFirewallPort.fromJson(Map<String, dynamic> json) => _$PanelFirewallPortFromJson(json);

@override@JsonKey() final  int from;
@override@JsonKey() final  int to;
@override@JsonKey() final  String proto;
@override@JsonKey() final  String line;
@override@JsonKey() final  bool locked;
@override@JsonKey() final  String lockedBy;

/// Create a copy of PanelFirewallPort
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PanelFirewallPortCopyWith<_PanelFirewallPort> get copyWith => __$PanelFirewallPortCopyWithImpl<_PanelFirewallPort>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$PanelFirewallPortToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _PanelFirewallPort&&(identical(other.from, from) || other.from == from)&&(identical(other.to, to) || other.to == to)&&(identical(other.proto, proto) || other.proto == proto)&&(identical(other.line, line) || other.line == line)&&(identical(other.locked, locked) || other.locked == locked)&&(identical(other.lockedBy, lockedBy) || other.lockedBy == lockedBy));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,from,to,proto,line,locked,lockedBy);
}

@override
String toString() {
    return 'PanelFirewallPort(from: $from, to: $to, proto: $proto, line: $line, locked: $locked, lockedBy: $lockedBy)';
}


}

/// @nodoc
abstract mixin class _$PanelFirewallPortCopyWith<$Res> implements $PanelFirewallPortCopyWith<$Res> {
  factory _$PanelFirewallPortCopyWith(_PanelFirewallPort value, $Res Function(_PanelFirewallPort) _then) = __$PanelFirewallPortCopyWithImpl;
@override @useResult
$Res call({
 int from, int to, String proto, String line, bool locked, String lockedBy
});




}
/// @nodoc
class __$PanelFirewallPortCopyWithImpl<$Res>
    implements _$PanelFirewallPortCopyWith<$Res> {
  __$PanelFirewallPortCopyWithImpl(this._self, this._then);

  final _PanelFirewallPort _self;
  final $Res Function(_PanelFirewallPort) _then;

/// Create a copy of PanelFirewallPort
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? from = null,Object? to = null,Object? proto = null,Object? line = null,Object? locked = null,Object? lockedBy = null,}) {
  return _then(_PanelFirewallPort(
from: null == from ? _self.from : from // ignore: cast_nullable_to_non_nullable
as int,to: null == to ? _self.to : to // ignore: cast_nullable_to_non_nullable
as int,proto: null == proto ? _self.proto : proto // ignore: cast_nullable_to_non_nullable
as String,line: null == line ? _self.line : line // ignore: cast_nullable_to_non_nullable
as String,locked: null == locked ? _self.locked : locked // ignore: cast_nullable_to_non_nullable
as bool,lockedBy: null == lockedBy ? _self.lockedBy : lockedBy // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}


/// @nodoc
mixin _$PanelFirewall {

 String get backend; List<PanelFirewallPort> get ports;
/// Create a copy of PanelFirewall
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PanelFirewallCopyWith<PanelFirewall> get copyWith => _$PanelFirewallCopyWithImpl<PanelFirewall>(this as PanelFirewall, _$identity);

  /// Serializes this PanelFirewall to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as PanelFirewall;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is PanelFirewall&&(identical(other.backend, _this.backend) || other.backend == _this.backend)&&const DeepCollectionEquality().equals(other.ports, _this.ports));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as PanelFirewall;
  return Object.hash(runtimeType,_this.backend,const DeepCollectionEquality().hash(_this.ports));
}

@override
String toString() {
  final _this = this as PanelFirewall;
  return 'PanelFirewall(backend: ${_this.backend}, ports: ${_this.ports})';
}


}

/// @nodoc
abstract mixin class $PanelFirewallCopyWith<$Res>  {
  factory $PanelFirewallCopyWith(PanelFirewall value, $Res Function(PanelFirewall) _then) = _$PanelFirewallCopyWithImpl;
@useResult
$Res call({
 String backend, List<PanelFirewallPort> ports
});




}
/// @nodoc
class _$PanelFirewallCopyWithImpl<$Res>
    implements $PanelFirewallCopyWith<$Res> {
  _$PanelFirewallCopyWithImpl(this._self, this._then);

  final PanelFirewall _self;
  final $Res Function(PanelFirewall) _then;

/// Create a copy of PanelFirewall
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? backend = null,Object? ports = null,}) {
  return _then(PanelFirewall(
backend: null == backend ? _self.backend : backend // ignore: cast_nullable_to_non_nullable
as String,ports: null == ports ? _self.ports : ports // ignore: cast_nullable_to_non_nullable
as List<PanelFirewallPort>,
  ));
}

}


/// Adds pattern-matching-related methods to [PanelFirewall].
extension PanelFirewallPatterns on PanelFirewall {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _PanelFirewall value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _PanelFirewall() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _PanelFirewall value)  $default,){
final _that = this;
switch (_that) {
case _PanelFirewall():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _PanelFirewall value)?  $default,){
final _that = this;
switch (_that) {
case _PanelFirewall() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String backend,  List<PanelFirewallPort> ports)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _PanelFirewall() when $default != null:
return $default(_that.backend,_that.ports);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String backend,  List<PanelFirewallPort> ports)  $default,) {final _that = this;
switch (_that) {
case _PanelFirewall():
return $default(_that.backend,_that.ports);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String backend,  List<PanelFirewallPort> ports)?  $default,) {final _that = this;
switch (_that) {
case _PanelFirewall() when $default != null:
return $default(_that.backend,_that.ports);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _PanelFirewall implements PanelFirewall {
  const _PanelFirewall({this.backend = '',  List<PanelFirewallPort> ports = const []}): _ports = ports;
  factory _PanelFirewall.fromJson(Map<String, dynamic> json) => _$PanelFirewallFromJson(json);

@override@JsonKey() final  String backend;
 final  List<PanelFirewallPort> _ports;
@override@JsonKey() List<PanelFirewallPort> get ports {
  if (_ports is EqualUnmodifiableListView) return _ports;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_ports);
}


/// Create a copy of PanelFirewall
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PanelFirewallCopyWith<_PanelFirewall> get copyWith => __$PanelFirewallCopyWithImpl<_PanelFirewall>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$PanelFirewallToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _PanelFirewall&&(identical(other.backend, backend) || other.backend == backend)&&const DeepCollectionEquality().equals(other.ports, _ports));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,backend,const DeepCollectionEquality().hash(_ports));
}

@override
String toString() {
    return 'PanelFirewall(backend: $backend, ports: $ports)';
}


}

/// @nodoc
abstract mixin class _$PanelFirewallCopyWith<$Res> implements $PanelFirewallCopyWith<$Res> {
  factory _$PanelFirewallCopyWith(_PanelFirewall value, $Res Function(_PanelFirewall) _then) = __$PanelFirewallCopyWithImpl;
@override @useResult
$Res call({
 String backend, List<PanelFirewallPort> ports
});




}
/// @nodoc
class __$PanelFirewallCopyWithImpl<$Res>
    implements _$PanelFirewallCopyWith<$Res> {
  __$PanelFirewallCopyWithImpl(this._self, this._then);

  final _PanelFirewall _self;
  final $Res Function(_PanelFirewall) _then;

/// Create a copy of PanelFirewall
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? backend = null,Object? ports = null,}) {
  return _then(_PanelFirewall(
backend: null == backend ? _self.backend : backend // ignore: cast_nullable_to_non_nullable
as String,ports: null == ports ? _self._ports : ports // ignore: cast_nullable_to_non_nullable
as List<PanelFirewallPort>,
  ));
}


}


/// @nodoc
mixin _$PanelNetworkBoost {

 bool get supported; bool get on; String get congestion; String get qdisc;
/// Create a copy of PanelNetworkBoost
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PanelNetworkBoostCopyWith<PanelNetworkBoost> get copyWith => _$PanelNetworkBoostCopyWithImpl<PanelNetworkBoost>(this as PanelNetworkBoost, _$identity);

  /// Serializes this PanelNetworkBoost to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as PanelNetworkBoost;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is PanelNetworkBoost&&(identical(other.supported, _this.supported) || other.supported == _this.supported)&&(identical(other.on, _this.on) || other.on == _this.on)&&(identical(other.congestion, _this.congestion) || other.congestion == _this.congestion)&&(identical(other.qdisc, _this.qdisc) || other.qdisc == _this.qdisc));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as PanelNetworkBoost;
  return Object.hash(runtimeType,_this.supported,_this.on,_this.congestion,_this.qdisc);
}

@override
String toString() {
  final _this = this as PanelNetworkBoost;
  return 'PanelNetworkBoost(supported: ${_this.supported}, on: ${_this.on}, congestion: ${_this.congestion}, qdisc: ${_this.qdisc})';
}


}

/// @nodoc
abstract mixin class $PanelNetworkBoostCopyWith<$Res>  {
  factory $PanelNetworkBoostCopyWith(PanelNetworkBoost value, $Res Function(PanelNetworkBoost) _then) = _$PanelNetworkBoostCopyWithImpl;
@useResult
$Res call({
 bool supported, bool on, String congestion, String qdisc
});




}
/// @nodoc
class _$PanelNetworkBoostCopyWithImpl<$Res>
    implements $PanelNetworkBoostCopyWith<$Res> {
  _$PanelNetworkBoostCopyWithImpl(this._self, this._then);

  final PanelNetworkBoost _self;
  final $Res Function(PanelNetworkBoost) _then;

/// Create a copy of PanelNetworkBoost
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? supported = null,Object? on = null,Object? congestion = null,Object? qdisc = null,}) {
  return _then(PanelNetworkBoost(
supported: null == supported ? _self.supported : supported // ignore: cast_nullable_to_non_nullable
as bool,on: null == on ? _self.on : on // ignore: cast_nullable_to_non_nullable
as bool,congestion: null == congestion ? _self.congestion : congestion // ignore: cast_nullable_to_non_nullable
as String,qdisc: null == qdisc ? _self.qdisc : qdisc // ignore: cast_nullable_to_non_nullable
as String,
  ));
}

}


/// Adds pattern-matching-related methods to [PanelNetworkBoost].
extension PanelNetworkBoostPatterns on PanelNetworkBoost {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _PanelNetworkBoost value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _PanelNetworkBoost() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _PanelNetworkBoost value)  $default,){
final _that = this;
switch (_that) {
case _PanelNetworkBoost():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _PanelNetworkBoost value)?  $default,){
final _that = this;
switch (_that) {
case _PanelNetworkBoost() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( bool supported,  bool on,  String congestion,  String qdisc)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _PanelNetworkBoost() when $default != null:
return $default(_that.supported,_that.on,_that.congestion,_that.qdisc);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( bool supported,  bool on,  String congestion,  String qdisc)  $default,) {final _that = this;
switch (_that) {
case _PanelNetworkBoost():
return $default(_that.supported,_that.on,_that.congestion,_that.qdisc);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( bool supported,  bool on,  String congestion,  String qdisc)?  $default,) {final _that = this;
switch (_that) {
case _PanelNetworkBoost() when $default != null:
return $default(_that.supported,_that.on,_that.congestion,_that.qdisc);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _PanelNetworkBoost implements PanelNetworkBoost {
  const _PanelNetworkBoost({this.supported = false, this.on = false, this.congestion = '', this.qdisc = ''});
  factory _PanelNetworkBoost.fromJson(Map<String, dynamic> json) => _$PanelNetworkBoostFromJson(json);

@override@JsonKey() final  bool supported;
@override@JsonKey() final  bool on;
@override@JsonKey() final  String congestion;
@override@JsonKey() final  String qdisc;

/// Create a copy of PanelNetworkBoost
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PanelNetworkBoostCopyWith<_PanelNetworkBoost> get copyWith => __$PanelNetworkBoostCopyWithImpl<_PanelNetworkBoost>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$PanelNetworkBoostToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _PanelNetworkBoost&&(identical(other.supported, supported) || other.supported == supported)&&(identical(other.on, on) || other.on == on)&&(identical(other.congestion, congestion) || other.congestion == congestion)&&(identical(other.qdisc, qdisc) || other.qdisc == qdisc));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,supported,on,congestion,qdisc);
}

@override
String toString() {
    return 'PanelNetworkBoost(supported: $supported, on: $on, congestion: $congestion, qdisc: $qdisc)';
}


}

/// @nodoc
abstract mixin class _$PanelNetworkBoostCopyWith<$Res> implements $PanelNetworkBoostCopyWith<$Res> {
  factory _$PanelNetworkBoostCopyWith(_PanelNetworkBoost value, $Res Function(_PanelNetworkBoost) _then) = __$PanelNetworkBoostCopyWithImpl;
@override @useResult
$Res call({
 bool supported, bool on, String congestion, String qdisc
});




}
/// @nodoc
class __$PanelNetworkBoostCopyWithImpl<$Res>
    implements _$PanelNetworkBoostCopyWith<$Res> {
  __$PanelNetworkBoostCopyWithImpl(this._self, this._then);

  final _PanelNetworkBoost _self;
  final $Res Function(_PanelNetworkBoost) _then;

/// Create a copy of PanelNetworkBoost
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? supported = null,Object? on = null,Object? congestion = null,Object? qdisc = null,}) {
  return _then(_PanelNetworkBoost(
supported: null == supported ? _self.supported : supported // ignore: cast_nullable_to_non_nullable
as bool,on: null == on ? _self.on : on // ignore: cast_nullable_to_non_nullable
as bool,congestion: null == congestion ? _self.congestion : congestion // ignore: cast_nullable_to_non_nullable
as String,qdisc: null == qdisc ? _self.qdisc : qdisc // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}


/// @nodoc
mixin _$PanelHostNetwork {

 PanelFirewall get firewall; PanelNetworkBoost get boost;
/// Create a copy of PanelHostNetwork
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PanelHostNetworkCopyWith<PanelHostNetwork> get copyWith => _$PanelHostNetworkCopyWithImpl<PanelHostNetwork>(this as PanelHostNetwork, _$identity);

  /// Serializes this PanelHostNetwork to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as PanelHostNetwork;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is PanelHostNetwork&&(identical(other.firewall, _this.firewall) || other.firewall == _this.firewall)&&(identical(other.boost, _this.boost) || other.boost == _this.boost));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as PanelHostNetwork;
  return Object.hash(runtimeType,_this.firewall,_this.boost);
}

@override
String toString() {
  final _this = this as PanelHostNetwork;
  return 'PanelHostNetwork(firewall: ${_this.firewall}, boost: ${_this.boost})';
}


}

/// @nodoc
abstract mixin class $PanelHostNetworkCopyWith<$Res>  {
  factory $PanelHostNetworkCopyWith(PanelHostNetwork value, $Res Function(PanelHostNetwork) _then) = _$PanelHostNetworkCopyWithImpl;
@useResult
$Res call({
 PanelFirewall firewall, PanelNetworkBoost boost
});


$PanelFirewallCopyWith<$Res> get firewall;$PanelNetworkBoostCopyWith<$Res> get boost;

}
/// @nodoc
class _$PanelHostNetworkCopyWithImpl<$Res>
    implements $PanelHostNetworkCopyWith<$Res> {
  _$PanelHostNetworkCopyWithImpl(this._self, this._then);

  final PanelHostNetwork _self;
  final $Res Function(PanelHostNetwork) _then;

/// Create a copy of PanelHostNetwork
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? firewall = null,Object? boost = null,}) {
  return _then(PanelHostNetwork(
firewall: null == firewall ? _self.firewall : firewall // ignore: cast_nullable_to_non_nullable
as PanelFirewall,boost: null == boost ? _self.boost : boost // ignore: cast_nullable_to_non_nullable
as PanelNetworkBoost,
  ));
}
/// Create a copy of PanelHostNetwork
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$PanelFirewallCopyWith<$Res> get firewall {
  
  return $PanelFirewallCopyWith<$Res>(_self.firewall, (value) {
    return _then(_self.copyWith(firewall: value));
  });
}/// Create a copy of PanelHostNetwork
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$PanelNetworkBoostCopyWith<$Res> get boost {
  
  return $PanelNetworkBoostCopyWith<$Res>(_self.boost, (value) {
    return _then(_self.copyWith(boost: value));
  });
}
}


/// Adds pattern-matching-related methods to [PanelHostNetwork].
extension PanelHostNetworkPatterns on PanelHostNetwork {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _PanelHostNetwork value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _PanelHostNetwork() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _PanelHostNetwork value)  $default,){
final _that = this;
switch (_that) {
case _PanelHostNetwork():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _PanelHostNetwork value)?  $default,){
final _that = this;
switch (_that) {
case _PanelHostNetwork() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( PanelFirewall firewall,  PanelNetworkBoost boost)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _PanelHostNetwork() when $default != null:
return $default(_that.firewall,_that.boost);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( PanelFirewall firewall,  PanelNetworkBoost boost)  $default,) {final _that = this;
switch (_that) {
case _PanelHostNetwork():
return $default(_that.firewall,_that.boost);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( PanelFirewall firewall,  PanelNetworkBoost boost)?  $default,) {final _that = this;
switch (_that) {
case _PanelHostNetwork() when $default != null:
return $default(_that.firewall,_that.boost);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _PanelHostNetwork implements PanelHostNetwork {
  const _PanelHostNetwork({this.firewall = const PanelFirewall(), this.boost = const PanelNetworkBoost()});
  factory _PanelHostNetwork.fromJson(Map<String, dynamic> json) => _$PanelHostNetworkFromJson(json);

@override@JsonKey() final  PanelFirewall firewall;
@override@JsonKey() final  PanelNetworkBoost boost;

/// Create a copy of PanelHostNetwork
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PanelHostNetworkCopyWith<_PanelHostNetwork> get copyWith => __$PanelHostNetworkCopyWithImpl<_PanelHostNetwork>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$PanelHostNetworkToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _PanelHostNetwork&&(identical(other.firewall, firewall) || other.firewall == firewall)&&(identical(other.boost, boost) || other.boost == boost));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,firewall,boost);
}

@override
String toString() {
    return 'PanelHostNetwork(firewall: $firewall, boost: $boost)';
}


}

/// @nodoc
abstract mixin class _$PanelHostNetworkCopyWith<$Res> implements $PanelHostNetworkCopyWith<$Res> {
  factory _$PanelHostNetworkCopyWith(_PanelHostNetwork value, $Res Function(_PanelHostNetwork) _then) = __$PanelHostNetworkCopyWithImpl;
@override @useResult
$Res call({
 PanelFirewall firewall, PanelNetworkBoost boost
});


@override $PanelFirewallCopyWith<$Res> get firewall;@override $PanelNetworkBoostCopyWith<$Res> get boost;

}
/// @nodoc
class __$PanelHostNetworkCopyWithImpl<$Res>
    implements _$PanelHostNetworkCopyWith<$Res> {
  __$PanelHostNetworkCopyWithImpl(this._self, this._then);

  final _PanelHostNetwork _self;
  final $Res Function(_PanelHostNetwork) _then;

/// Create a copy of PanelHostNetwork
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? firewall = null,Object? boost = null,}) {
  return _then(_PanelHostNetwork(
firewall: null == firewall ? _self.firewall : firewall // ignore: cast_nullable_to_non_nullable
as PanelFirewall,boost: null == boost ? _self.boost : boost // ignore: cast_nullable_to_non_nullable
as PanelNetworkBoost,
  ));
}

/// Create a copy of PanelHostNetwork
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$PanelFirewallCopyWith<$Res> get firewall {
  
  return $PanelFirewallCopyWith<$Res>(_self.firewall, (value) {
    return _then(_self.copyWith(firewall: value));
  });
}/// Create a copy of PanelHostNetwork
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$PanelNetworkBoostCopyWith<$Res> get boost {
  
  return $PanelNetworkBoostCopyWith<$Res>(_self.boost, (value) {
    return _then(_self.copyWith(boost: value));
  });
}
}


/// @nodoc
mixin _$PanelCodingAgentCommands {

 String get open; String get signIn; String get signOut; String get update;
/// Create a copy of PanelCodingAgentCommands
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PanelCodingAgentCommandsCopyWith<PanelCodingAgentCommands> get copyWith => _$PanelCodingAgentCommandsCopyWithImpl<PanelCodingAgentCommands>(this as PanelCodingAgentCommands, _$identity);

  /// Serializes this PanelCodingAgentCommands to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as PanelCodingAgentCommands;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is PanelCodingAgentCommands&&(identical(other.open, _this.open) || other.open == _this.open)&&(identical(other.signIn, _this.signIn) || other.signIn == _this.signIn)&&(identical(other.signOut, _this.signOut) || other.signOut == _this.signOut)&&(identical(other.update, _this.update) || other.update == _this.update));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as PanelCodingAgentCommands;
  return Object.hash(runtimeType,_this.open,_this.signIn,_this.signOut,_this.update);
}

@override
String toString() {
  final _this = this as PanelCodingAgentCommands;
  return 'PanelCodingAgentCommands(open: ${_this.open}, signIn: ${_this.signIn}, signOut: ${_this.signOut}, update: ${_this.update})';
}


}

/// @nodoc
abstract mixin class $PanelCodingAgentCommandsCopyWith<$Res>  {
  factory $PanelCodingAgentCommandsCopyWith(PanelCodingAgentCommands value, $Res Function(PanelCodingAgentCommands) _then) = _$PanelCodingAgentCommandsCopyWithImpl;
@useResult
$Res call({
 String open, String signIn, String signOut, String update
});




}
/// @nodoc
class _$PanelCodingAgentCommandsCopyWithImpl<$Res>
    implements $PanelCodingAgentCommandsCopyWith<$Res> {
  _$PanelCodingAgentCommandsCopyWithImpl(this._self, this._then);

  final PanelCodingAgentCommands _self;
  final $Res Function(PanelCodingAgentCommands) _then;

/// Create a copy of PanelCodingAgentCommands
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? open = null,Object? signIn = null,Object? signOut = null,Object? update = null,}) {
  return _then(PanelCodingAgentCommands(
open: null == open ? _self.open : open // ignore: cast_nullable_to_non_nullable
as String,signIn: null == signIn ? _self.signIn : signIn // ignore: cast_nullable_to_non_nullable
as String,signOut: null == signOut ? _self.signOut : signOut // ignore: cast_nullable_to_non_nullable
as String,update: null == update ? _self.update : update // ignore: cast_nullable_to_non_nullable
as String,
  ));
}

}


/// Adds pattern-matching-related methods to [PanelCodingAgentCommands].
extension PanelCodingAgentCommandsPatterns on PanelCodingAgentCommands {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _PanelCodingAgentCommands value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _PanelCodingAgentCommands() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _PanelCodingAgentCommands value)  $default,){
final _that = this;
switch (_that) {
case _PanelCodingAgentCommands():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _PanelCodingAgentCommands value)?  $default,){
final _that = this;
switch (_that) {
case _PanelCodingAgentCommands() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String open,  String signIn,  String signOut,  String update)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _PanelCodingAgentCommands() when $default != null:
return $default(_that.open,_that.signIn,_that.signOut,_that.update);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String open,  String signIn,  String signOut,  String update)  $default,) {final _that = this;
switch (_that) {
case _PanelCodingAgentCommands():
return $default(_that.open,_that.signIn,_that.signOut,_that.update);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String open,  String signIn,  String signOut,  String update)?  $default,) {final _that = this;
switch (_that) {
case _PanelCodingAgentCommands() when $default != null:
return $default(_that.open,_that.signIn,_that.signOut,_that.update);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _PanelCodingAgentCommands implements PanelCodingAgentCommands {
  const _PanelCodingAgentCommands({this.open = '', this.signIn = '', this.signOut = '', this.update = ''});
  factory _PanelCodingAgentCommands.fromJson(Map<String, dynamic> json) => _$PanelCodingAgentCommandsFromJson(json);

@override@JsonKey() final  String open;
@override@JsonKey() final  String signIn;
@override@JsonKey() final  String signOut;
@override@JsonKey() final  String update;

/// Create a copy of PanelCodingAgentCommands
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PanelCodingAgentCommandsCopyWith<_PanelCodingAgentCommands> get copyWith => __$PanelCodingAgentCommandsCopyWithImpl<_PanelCodingAgentCommands>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$PanelCodingAgentCommandsToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _PanelCodingAgentCommands&&(identical(other.open, open) || other.open == open)&&(identical(other.signIn, signIn) || other.signIn == signIn)&&(identical(other.signOut, signOut) || other.signOut == signOut)&&(identical(other.update, update) || other.update == update));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,open,signIn,signOut,update);
}

@override
String toString() {
    return 'PanelCodingAgentCommands(open: $open, signIn: $signIn, signOut: $signOut, update: $update)';
}


}

/// @nodoc
abstract mixin class _$PanelCodingAgentCommandsCopyWith<$Res> implements $PanelCodingAgentCommandsCopyWith<$Res> {
  factory _$PanelCodingAgentCommandsCopyWith(_PanelCodingAgentCommands value, $Res Function(_PanelCodingAgentCommands) _then) = __$PanelCodingAgentCommandsCopyWithImpl;
@override @useResult
$Res call({
 String open, String signIn, String signOut, String update
});




}
/// @nodoc
class __$PanelCodingAgentCommandsCopyWithImpl<$Res>
    implements _$PanelCodingAgentCommandsCopyWith<$Res> {
  __$PanelCodingAgentCommandsCopyWithImpl(this._self, this._then);

  final _PanelCodingAgentCommands _self;
  final $Res Function(_PanelCodingAgentCommands) _then;

/// Create a copy of PanelCodingAgentCommands
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? open = null,Object? signIn = null,Object? signOut = null,Object? update = null,}) {
  return _then(_PanelCodingAgentCommands(
open: null == open ? _self.open : open // ignore: cast_nullable_to_non_nullable
as String,signIn: null == signIn ? _self.signIn : signIn // ignore: cast_nullable_to_non_nullable
as String,signOut: null == signOut ? _self.signOut : signOut // ignore: cast_nullable_to_non_nullable
as String,update: null == update ? _self.update : update // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}


/// @nodoc
mixin _$PanelCodingAgent {

 String get id; bool get installed; String get version; bool? get signedIn; String get account; String get plan; String get model; List<String> get models; PanelCodingAgentCommands get commands;
/// Create a copy of PanelCodingAgent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PanelCodingAgentCopyWith<PanelCodingAgent> get copyWith => _$PanelCodingAgentCopyWithImpl<PanelCodingAgent>(this as PanelCodingAgent, _$identity);

  /// Serializes this PanelCodingAgent to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as PanelCodingAgent;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is PanelCodingAgent&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.installed, _this.installed) || other.installed == _this.installed)&&(identical(other.version, _this.version) || other.version == _this.version)&&(identical(other.signedIn, _this.signedIn) || other.signedIn == _this.signedIn)&&(identical(other.account, _this.account) || other.account == _this.account)&&(identical(other.plan, _this.plan) || other.plan == _this.plan)&&(identical(other.model, _this.model) || other.model == _this.model)&&const DeepCollectionEquality().equals(other.models, _this.models)&&(identical(other.commands, _this.commands) || other.commands == _this.commands));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as PanelCodingAgent;
  return Object.hash(runtimeType,_this.id,_this.installed,_this.version,_this.signedIn,_this.account,_this.plan,_this.model,const DeepCollectionEquality().hash(_this.models),_this.commands);
}

@override
String toString() {
  final _this = this as PanelCodingAgent;
  return 'PanelCodingAgent(id: ${_this.id}, installed: ${_this.installed}, version: ${_this.version}, signedIn: ${_this.signedIn}, account: ${_this.account}, plan: ${_this.plan}, model: ${_this.model}, models: ${_this.models}, commands: ${_this.commands})';
}


}

/// @nodoc
abstract mixin class $PanelCodingAgentCopyWith<$Res>  {
  factory $PanelCodingAgentCopyWith(PanelCodingAgent value, $Res Function(PanelCodingAgent) _then) = _$PanelCodingAgentCopyWithImpl;
@useResult
$Res call({
 String id, bool installed, String version, bool? signedIn, String account, String plan, String model, List<String> models, PanelCodingAgentCommands commands
});


$PanelCodingAgentCommandsCopyWith<$Res> get commands;

}
/// @nodoc
class _$PanelCodingAgentCopyWithImpl<$Res>
    implements $PanelCodingAgentCopyWith<$Res> {
  _$PanelCodingAgentCopyWithImpl(this._self, this._then);

  final PanelCodingAgent _self;
  final $Res Function(PanelCodingAgent) _then;

/// Create a copy of PanelCodingAgent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? installed = null,Object? version = null,Object? signedIn = freezed,Object? account = null,Object? plan = null,Object? model = null,Object? models = null,Object? commands = null,}) {
  return _then(PanelCodingAgent(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,installed: null == installed ? _self.installed : installed // ignore: cast_nullable_to_non_nullable
as bool,version: null == version ? _self.version : version // ignore: cast_nullable_to_non_nullable
as String,signedIn: freezed == signedIn ? _self.signedIn : signedIn // ignore: cast_nullable_to_non_nullable
as bool?,account: null == account ? _self.account : account // ignore: cast_nullable_to_non_nullable
as String,plan: null == plan ? _self.plan : plan // ignore: cast_nullable_to_non_nullable
as String,model: null == model ? _self.model : model // ignore: cast_nullable_to_non_nullable
as String,models: null == models ? _self.models : models // ignore: cast_nullable_to_non_nullable
as List<String>,commands: null == commands ? _self.commands : commands // ignore: cast_nullable_to_non_nullable
as PanelCodingAgentCommands,
  ));
}
/// Create a copy of PanelCodingAgent
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$PanelCodingAgentCommandsCopyWith<$Res> get commands {
  
  return $PanelCodingAgentCommandsCopyWith<$Res>(_self.commands, (value) {
    return _then(_self.copyWith(commands: value));
  });
}
}


/// Adds pattern-matching-related methods to [PanelCodingAgent].
extension PanelCodingAgentPatterns on PanelCodingAgent {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _PanelCodingAgent value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _PanelCodingAgent() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _PanelCodingAgent value)  $default,){
final _that = this;
switch (_that) {
case _PanelCodingAgent():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _PanelCodingAgent value)?  $default,){
final _that = this;
switch (_that) {
case _PanelCodingAgent() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String id,  bool installed,  String version,  bool? signedIn,  String account,  String plan,  String model,  List<String> models,  PanelCodingAgentCommands commands)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _PanelCodingAgent() when $default != null:
return $default(_that.id,_that.installed,_that.version,_that.signedIn,_that.account,_that.plan,_that.model,_that.models,_that.commands);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String id,  bool installed,  String version,  bool? signedIn,  String account,  String plan,  String model,  List<String> models,  PanelCodingAgentCommands commands)  $default,) {final _that = this;
switch (_that) {
case _PanelCodingAgent():
return $default(_that.id,_that.installed,_that.version,_that.signedIn,_that.account,_that.plan,_that.model,_that.models,_that.commands);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String id,  bool installed,  String version,  bool? signedIn,  String account,  String plan,  String model,  List<String> models,  PanelCodingAgentCommands commands)?  $default,) {final _that = this;
switch (_that) {
case _PanelCodingAgent() when $default != null:
return $default(_that.id,_that.installed,_that.version,_that.signedIn,_that.account,_that.plan,_that.model,_that.models,_that.commands);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _PanelCodingAgent implements PanelCodingAgent {
  const _PanelCodingAgent({required this.id, this.installed = false, this.version = '', this.signedIn, this.account = '', this.plan = '', this.model = '',  List<String> models = const [], this.commands = const PanelCodingAgentCommands()}): _models = models;
  factory _PanelCodingAgent.fromJson(Map<String, dynamic> json) => _$PanelCodingAgentFromJson(json);

@override final  String id;
@override@JsonKey() final  bool installed;
@override@JsonKey() final  String version;
@override final  bool? signedIn;
@override@JsonKey() final  String account;
@override@JsonKey() final  String plan;
@override@JsonKey() final  String model;
 final  List<String> _models;
@override@JsonKey() List<String> get models {
  if (_models is EqualUnmodifiableListView) return _models;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_models);
}

@override@JsonKey() final  PanelCodingAgentCommands commands;

/// Create a copy of PanelCodingAgent
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PanelCodingAgentCopyWith<_PanelCodingAgent> get copyWith => __$PanelCodingAgentCopyWithImpl<_PanelCodingAgent>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$PanelCodingAgentToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _PanelCodingAgent&&(identical(other.id, id) || other.id == id)&&(identical(other.installed, installed) || other.installed == installed)&&(identical(other.version, version) || other.version == version)&&(identical(other.signedIn, signedIn) || other.signedIn == signedIn)&&(identical(other.account, account) || other.account == account)&&(identical(other.plan, plan) || other.plan == plan)&&(identical(other.model, model) || other.model == model)&&const DeepCollectionEquality().equals(other.models, _models)&&(identical(other.commands, commands) || other.commands == commands));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,installed,version,signedIn,account,plan,model,const DeepCollectionEquality().hash(_models),commands);
}

@override
String toString() {
    return 'PanelCodingAgent(id: $id, installed: $installed, version: $version, signedIn: $signedIn, account: $account, plan: $plan, model: $model, models: $models, commands: $commands)';
}


}

/// @nodoc
abstract mixin class _$PanelCodingAgentCopyWith<$Res> implements $PanelCodingAgentCopyWith<$Res> {
  factory _$PanelCodingAgentCopyWith(_PanelCodingAgent value, $Res Function(_PanelCodingAgent) _then) = __$PanelCodingAgentCopyWithImpl;
@override @useResult
$Res call({
 String id, bool installed, String version, bool? signedIn, String account, String plan, String model, List<String> models, PanelCodingAgentCommands commands
});


@override $PanelCodingAgentCommandsCopyWith<$Res> get commands;

}
/// @nodoc
class __$PanelCodingAgentCopyWithImpl<$Res>
    implements _$PanelCodingAgentCopyWith<$Res> {
  __$PanelCodingAgentCopyWithImpl(this._self, this._then);

  final _PanelCodingAgent _self;
  final $Res Function(_PanelCodingAgent) _then;

/// Create a copy of PanelCodingAgent
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? installed = null,Object? version = null,Object? signedIn = freezed,Object? account = null,Object? plan = null,Object? model = null,Object? models = null,Object? commands = null,}) {
  return _then(_PanelCodingAgent(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,installed: null == installed ? _self.installed : installed // ignore: cast_nullable_to_non_nullable
as bool,version: null == version ? _self.version : version // ignore: cast_nullable_to_non_nullable
as String,signedIn: freezed == signedIn ? _self.signedIn : signedIn // ignore: cast_nullable_to_non_nullable
as bool?,account: null == account ? _self.account : account // ignore: cast_nullable_to_non_nullable
as String,plan: null == plan ? _self.plan : plan // ignore: cast_nullable_to_non_nullable
as String,model: null == model ? _self.model : model // ignore: cast_nullable_to_non_nullable
as String,models: null == models ? _self._models : models // ignore: cast_nullable_to_non_nullable
as List<String>,commands: null == commands ? _self.commands : commands // ignore: cast_nullable_to_non_nullable
as PanelCodingAgentCommands,
  ));
}

/// Create a copy of PanelCodingAgent
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$PanelCodingAgentCommandsCopyWith<$Res> get commands {
  
  return $PanelCodingAgentCommandsCopyWith<$Res>(_self.commands, (value) {
    return _then(_self.copyWith(commands: value));
  });
}
}


/// @nodoc
mixin _$PanelCodingAgents {

 bool get supported; String get reason; List<PanelCodingAgent> get agents;
/// Create a copy of PanelCodingAgents
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PanelCodingAgentsCopyWith<PanelCodingAgents> get copyWith => _$PanelCodingAgentsCopyWithImpl<PanelCodingAgents>(this as PanelCodingAgents, _$identity);

  /// Serializes this PanelCodingAgents to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as PanelCodingAgents;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is PanelCodingAgents&&(identical(other.supported, _this.supported) || other.supported == _this.supported)&&(identical(other.reason, _this.reason) || other.reason == _this.reason)&&const DeepCollectionEquality().equals(other.agents, _this.agents));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as PanelCodingAgents;
  return Object.hash(runtimeType,_this.supported,_this.reason,const DeepCollectionEquality().hash(_this.agents));
}

@override
String toString() {
  final _this = this as PanelCodingAgents;
  return 'PanelCodingAgents(supported: ${_this.supported}, reason: ${_this.reason}, agents: ${_this.agents})';
}


}

/// @nodoc
abstract mixin class $PanelCodingAgentsCopyWith<$Res>  {
  factory $PanelCodingAgentsCopyWith(PanelCodingAgents value, $Res Function(PanelCodingAgents) _then) = _$PanelCodingAgentsCopyWithImpl;
@useResult
$Res call({
 bool supported, String reason, List<PanelCodingAgent> agents
});




}
/// @nodoc
class _$PanelCodingAgentsCopyWithImpl<$Res>
    implements $PanelCodingAgentsCopyWith<$Res> {
  _$PanelCodingAgentsCopyWithImpl(this._self, this._then);

  final PanelCodingAgents _self;
  final $Res Function(PanelCodingAgents) _then;

/// Create a copy of PanelCodingAgents
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? supported = null,Object? reason = null,Object? agents = null,}) {
  return _then(PanelCodingAgents(
supported: null == supported ? _self.supported : supported // ignore: cast_nullable_to_non_nullable
as bool,reason: null == reason ? _self.reason : reason // ignore: cast_nullable_to_non_nullable
as String,agents: null == agents ? _self.agents : agents // ignore: cast_nullable_to_non_nullable
as List<PanelCodingAgent>,
  ));
}

}


/// Adds pattern-matching-related methods to [PanelCodingAgents].
extension PanelCodingAgentsPatterns on PanelCodingAgents {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _PanelCodingAgents value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _PanelCodingAgents() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _PanelCodingAgents value)  $default,){
final _that = this;
switch (_that) {
case _PanelCodingAgents():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _PanelCodingAgents value)?  $default,){
final _that = this;
switch (_that) {
case _PanelCodingAgents() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( bool supported,  String reason,  List<PanelCodingAgent> agents)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _PanelCodingAgents() when $default != null:
return $default(_that.supported,_that.reason,_that.agents);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( bool supported,  String reason,  List<PanelCodingAgent> agents)  $default,) {final _that = this;
switch (_that) {
case _PanelCodingAgents():
return $default(_that.supported,_that.reason,_that.agents);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( bool supported,  String reason,  List<PanelCodingAgent> agents)?  $default,) {final _that = this;
switch (_that) {
case _PanelCodingAgents() when $default != null:
return $default(_that.supported,_that.reason,_that.agents);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _PanelCodingAgents implements PanelCodingAgents {
  const _PanelCodingAgents({this.supported = false, this.reason = '',  List<PanelCodingAgent> agents = const []}): _agents = agents;
  factory _PanelCodingAgents.fromJson(Map<String, dynamic> json) => _$PanelCodingAgentsFromJson(json);

@override@JsonKey() final  bool supported;
@override@JsonKey() final  String reason;
 final  List<PanelCodingAgent> _agents;
@override@JsonKey() List<PanelCodingAgent> get agents {
  if (_agents is EqualUnmodifiableListView) return _agents;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_agents);
}


/// Create a copy of PanelCodingAgents
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PanelCodingAgentsCopyWith<_PanelCodingAgents> get copyWith => __$PanelCodingAgentsCopyWithImpl<_PanelCodingAgents>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$PanelCodingAgentsToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _PanelCodingAgents&&(identical(other.supported, supported) || other.supported == supported)&&(identical(other.reason, reason) || other.reason == reason)&&const DeepCollectionEquality().equals(other.agents, _agents));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,supported,reason,const DeepCollectionEquality().hash(_agents));
}

@override
String toString() {
    return 'PanelCodingAgents(supported: $supported, reason: $reason, agents: $agents)';
}


}

/// @nodoc
abstract mixin class _$PanelCodingAgentsCopyWith<$Res> implements $PanelCodingAgentsCopyWith<$Res> {
  factory _$PanelCodingAgentsCopyWith(_PanelCodingAgents value, $Res Function(_PanelCodingAgents) _then) = __$PanelCodingAgentsCopyWithImpl;
@override @useResult
$Res call({
 bool supported, String reason, List<PanelCodingAgent> agents
});




}
/// @nodoc
class __$PanelCodingAgentsCopyWithImpl<$Res>
    implements _$PanelCodingAgentsCopyWith<$Res> {
  __$PanelCodingAgentsCopyWithImpl(this._self, this._then);

  final _PanelCodingAgents _self;
  final $Res Function(_PanelCodingAgents) _then;

/// Create a copy of PanelCodingAgents
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? supported = null,Object? reason = null,Object? agents = null,}) {
  return _then(_PanelCodingAgents(
supported: null == supported ? _self.supported : supported // ignore: cast_nullable_to_non_nullable
as bool,reason: null == reason ? _self.reason : reason // ignore: cast_nullable_to_non_nullable
as String,agents: null == agents ? _self._agents : agents // ignore: cast_nullable_to_non_nullable
as List<PanelCodingAgent>,
  ));
}


}


/// @nodoc
mixin _$PanelGraphPoint {

 double get x; double get y;
/// Create a copy of PanelGraphPoint
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PanelGraphPointCopyWith<PanelGraphPoint> get copyWith => _$PanelGraphPointCopyWithImpl<PanelGraphPoint>(this as PanelGraphPoint, _$identity);

  /// Serializes this PanelGraphPoint to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as PanelGraphPoint;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is PanelGraphPoint&&(identical(other.x, _this.x) || other.x == _this.x)&&(identical(other.y, _this.y) || other.y == _this.y));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as PanelGraphPoint;
  return Object.hash(runtimeType,_this.x,_this.y);
}

@override
String toString() {
  final _this = this as PanelGraphPoint;
  return 'PanelGraphPoint(x: ${_this.x}, y: ${_this.y})';
}


}

/// @nodoc
abstract mixin class $PanelGraphPointCopyWith<$Res>  {
  factory $PanelGraphPointCopyWith(PanelGraphPoint value, $Res Function(PanelGraphPoint) _then) = _$PanelGraphPointCopyWithImpl;
@useResult
$Res call({
 double x, double y
});




}
/// @nodoc
class _$PanelGraphPointCopyWithImpl<$Res>
    implements $PanelGraphPointCopyWith<$Res> {
  _$PanelGraphPointCopyWithImpl(this._self, this._then);

  final PanelGraphPoint _self;
  final $Res Function(PanelGraphPoint) _then;

/// Create a copy of PanelGraphPoint
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? x = null,Object? y = null,}) {
  return _then(PanelGraphPoint(
x: null == x ? _self.x : x // ignore: cast_nullable_to_non_nullable
as double,y: null == y ? _self.y : y // ignore: cast_nullable_to_non_nullable
as double,
  ));
}

}


/// Adds pattern-matching-related methods to [PanelGraphPoint].
extension PanelGraphPointPatterns on PanelGraphPoint {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _PanelGraphPoint value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _PanelGraphPoint() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _PanelGraphPoint value)  $default,){
final _that = this;
switch (_that) {
case _PanelGraphPoint():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _PanelGraphPoint value)?  $default,){
final _that = this;
switch (_that) {
case _PanelGraphPoint() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( double x,  double y)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _PanelGraphPoint() when $default != null:
return $default(_that.x,_that.y);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( double x,  double y)  $default,) {final _that = this;
switch (_that) {
case _PanelGraphPoint():
return $default(_that.x,_that.y);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( double x,  double y)?  $default,) {final _that = this;
switch (_that) {
case _PanelGraphPoint() when $default != null:
return $default(_that.x,_that.y);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _PanelGraphPoint implements PanelGraphPoint {
  const _PanelGraphPoint({this.x = 0, this.y = 0});
  factory _PanelGraphPoint.fromJson(Map<String, dynamic> json) => _$PanelGraphPointFromJson(json);

@override@JsonKey() final  double x;
@override@JsonKey() final  double y;

/// Create a copy of PanelGraphPoint
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PanelGraphPointCopyWith<_PanelGraphPoint> get copyWith => __$PanelGraphPointCopyWithImpl<_PanelGraphPoint>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$PanelGraphPointToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _PanelGraphPoint&&(identical(other.x, x) || other.x == x)&&(identical(other.y, y) || other.y == y));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,x,y);
}

@override
String toString() {
    return 'PanelGraphPoint(x: $x, y: $y)';
}


}

/// @nodoc
abstract mixin class _$PanelGraphPointCopyWith<$Res> implements $PanelGraphPointCopyWith<$Res> {
  factory _$PanelGraphPointCopyWith(_PanelGraphPoint value, $Res Function(_PanelGraphPoint) _then) = __$PanelGraphPointCopyWithImpl;
@override @useResult
$Res call({
 double x, double y
});




}
/// @nodoc
class __$PanelGraphPointCopyWithImpl<$Res>
    implements _$PanelGraphPointCopyWith<$Res> {
  __$PanelGraphPointCopyWithImpl(this._self, this._then);

  final _PanelGraphPoint _self;
  final $Res Function(_PanelGraphPoint) _then;

/// Create a copy of PanelGraphPoint
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? x = null,Object? y = null,}) {
  return _then(_PanelGraphPoint(
x: null == x ? _self.x : x // ignore: cast_nullable_to_non_nullable
as double,y: null == y ? _self.y : y // ignore: cast_nullable_to_non_nullable
as double,
  ));
}


}


/// @nodoc
mixin _$PanelGraphLayout {

 Map<String, PanelGraphPoint> get positions;
/// Create a copy of PanelGraphLayout
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PanelGraphLayoutCopyWith<PanelGraphLayout> get copyWith => _$PanelGraphLayoutCopyWithImpl<PanelGraphLayout>(this as PanelGraphLayout, _$identity);

  /// Serializes this PanelGraphLayout to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as PanelGraphLayout;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is PanelGraphLayout&&const DeepCollectionEquality().equals(other.positions, _this.positions));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as PanelGraphLayout;
  return Object.hash(runtimeType,const DeepCollectionEquality().hash(_this.positions));
}

@override
String toString() {
  final _this = this as PanelGraphLayout;
  return 'PanelGraphLayout(positions: ${_this.positions})';
}


}

/// @nodoc
abstract mixin class $PanelGraphLayoutCopyWith<$Res>  {
  factory $PanelGraphLayoutCopyWith(PanelGraphLayout value, $Res Function(PanelGraphLayout) _then) = _$PanelGraphLayoutCopyWithImpl;
@useResult
$Res call({
 Map<String, PanelGraphPoint> positions
});




}
/// @nodoc
class _$PanelGraphLayoutCopyWithImpl<$Res>
    implements $PanelGraphLayoutCopyWith<$Res> {
  _$PanelGraphLayoutCopyWithImpl(this._self, this._then);

  final PanelGraphLayout _self;
  final $Res Function(PanelGraphLayout) _then;

/// Create a copy of PanelGraphLayout
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? positions = null,}) {
  return _then(PanelGraphLayout(
positions: null == positions ? _self.positions : positions // ignore: cast_nullable_to_non_nullable
as Map<String, PanelGraphPoint>,
  ));
}

}


/// Adds pattern-matching-related methods to [PanelGraphLayout].
extension PanelGraphLayoutPatterns on PanelGraphLayout {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _PanelGraphLayout value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _PanelGraphLayout() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _PanelGraphLayout value)  $default,){
final _that = this;
switch (_that) {
case _PanelGraphLayout():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _PanelGraphLayout value)?  $default,){
final _that = this;
switch (_that) {
case _PanelGraphLayout() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( Map<String, PanelGraphPoint> positions)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _PanelGraphLayout() when $default != null:
return $default(_that.positions);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( Map<String, PanelGraphPoint> positions)  $default,) {final _that = this;
switch (_that) {
case _PanelGraphLayout():
return $default(_that.positions);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( Map<String, PanelGraphPoint> positions)?  $default,) {final _that = this;
switch (_that) {
case _PanelGraphLayout() when $default != null:
return $default(_that.positions);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _PanelGraphLayout implements PanelGraphLayout {
  const _PanelGraphLayout({ Map<String, PanelGraphPoint> positions = const {}}): _positions = positions;
  factory _PanelGraphLayout.fromJson(Map<String, dynamic> json) => _$PanelGraphLayoutFromJson(json);

 final  Map<String, PanelGraphPoint> _positions;
@override@JsonKey() Map<String, PanelGraphPoint> get positions {
  if (_positions is EqualUnmodifiableMapView) return _positions;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableMapView(_positions);
}


/// Create a copy of PanelGraphLayout
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PanelGraphLayoutCopyWith<_PanelGraphLayout> get copyWith => __$PanelGraphLayoutCopyWithImpl<_PanelGraphLayout>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$PanelGraphLayoutToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _PanelGraphLayout&&const DeepCollectionEquality().equals(other.positions, _positions));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,const DeepCollectionEquality().hash(_positions));
}

@override
String toString() {
    return 'PanelGraphLayout(positions: $positions)';
}


}

/// @nodoc
abstract mixin class _$PanelGraphLayoutCopyWith<$Res> implements $PanelGraphLayoutCopyWith<$Res> {
  factory _$PanelGraphLayoutCopyWith(_PanelGraphLayout value, $Res Function(_PanelGraphLayout) _then) = __$PanelGraphLayoutCopyWithImpl;
@override @useResult
$Res call({
 Map<String, PanelGraphPoint> positions
});




}
/// @nodoc
class __$PanelGraphLayoutCopyWithImpl<$Res>
    implements _$PanelGraphLayoutCopyWith<$Res> {
  __$PanelGraphLayoutCopyWithImpl(this._self, this._then);

  final _PanelGraphLayout _self;
  final $Res Function(_PanelGraphLayout) _then;

/// Create a copy of PanelGraphLayout
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? positions = null,}) {
  return _then(_PanelGraphLayout(
positions: null == positions ? _self._positions : positions // ignore: cast_nullable_to_non_nullable
as Map<String, PanelGraphPoint>,
  ));
}


}

// dart format on
