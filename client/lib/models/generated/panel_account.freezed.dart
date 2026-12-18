// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of '../panel_account.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$PanelToken {

 int get id; String get name; String get scope; DateTime? get createdAt; DateTime? get lastUsedAt;
/// Create a copy of PanelToken
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PanelTokenCopyWith<PanelToken> get copyWith => _$PanelTokenCopyWithImpl<PanelToken>(this as PanelToken, _$identity);

  /// Serializes this PanelToken to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as PanelToken;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is PanelToken&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.name, _this.name) || other.name == _this.name)&&(identical(other.scope, _this.scope) || other.scope == _this.scope)&&(identical(other.createdAt, _this.createdAt) || other.createdAt == _this.createdAt)&&(identical(other.lastUsedAt, _this.lastUsedAt) || other.lastUsedAt == _this.lastUsedAt));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as PanelToken;
  return Object.hash(runtimeType,_this.id,_this.name,_this.scope,_this.createdAt,_this.lastUsedAt);
}

@override
String toString() {
  final _this = this as PanelToken;
  return 'PanelToken(id: ${_this.id}, name: ${_this.name}, scope: ${_this.scope}, createdAt: ${_this.createdAt}, lastUsedAt: ${_this.lastUsedAt})';
}


}

/// @nodoc
abstract mixin class $PanelTokenCopyWith<$Res>  {
  factory $PanelTokenCopyWith(PanelToken value, $Res Function(PanelToken) _then) = _$PanelTokenCopyWithImpl;
@useResult
$Res call({
 int id, String name, String scope, DateTime? createdAt, DateTime? lastUsedAt
});




}
/// @nodoc
class _$PanelTokenCopyWithImpl<$Res>
    implements $PanelTokenCopyWith<$Res> {
  _$PanelTokenCopyWithImpl(this._self, this._then);

  final PanelToken _self;
  final $Res Function(PanelToken) _then;

/// Create a copy of PanelToken
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? name = null,Object? scope = null,Object? createdAt = freezed,Object? lastUsedAt = freezed,}) {
  return _then(PanelToken(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as int,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,scope: null == scope ? _self.scope : scope // ignore: cast_nullable_to_non_nullable
as String,createdAt: freezed == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as DateTime?,lastUsedAt: freezed == lastUsedAt ? _self.lastUsedAt : lastUsedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,
  ));
}

}


/// Adds pattern-matching-related methods to [PanelToken].
extension PanelTokenPatterns on PanelToken {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _PanelToken value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _PanelToken() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _PanelToken value)  $default,){
final _that = this;
switch (_that) {
case _PanelToken():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _PanelToken value)?  $default,){
final _that = this;
switch (_that) {
case _PanelToken() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( int id,  String name,  String scope,  DateTime? createdAt,  DateTime? lastUsedAt)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _PanelToken() when $default != null:
return $default(_that.id,_that.name,_that.scope,_that.createdAt,_that.lastUsedAt);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( int id,  String name,  String scope,  DateTime? createdAt,  DateTime? lastUsedAt)  $default,) {final _that = this;
switch (_that) {
case _PanelToken():
return $default(_that.id,_that.name,_that.scope,_that.createdAt,_that.lastUsedAt);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( int id,  String name,  String scope,  DateTime? createdAt,  DateTime? lastUsedAt)?  $default,) {final _that = this;
switch (_that) {
case _PanelToken() when $default != null:
return $default(_that.id,_that.name,_that.scope,_that.createdAt,_that.lastUsedAt);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _PanelToken implements PanelToken {
  const _PanelToken({required this.id, this.name = '', this.scope = PanelTokenScope.read, this.createdAt, this.lastUsedAt});
  factory _PanelToken.fromJson(Map<String, dynamic> json) => _$PanelTokenFromJson(json);

@override final  int id;
@override@JsonKey() final  String name;
@override@JsonKey() final  String scope;
@override final  DateTime? createdAt;
@override final  DateTime? lastUsedAt;

/// Create a copy of PanelToken
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PanelTokenCopyWith<_PanelToken> get copyWith => __$PanelTokenCopyWithImpl<_PanelToken>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$PanelTokenToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _PanelToken&&(identical(other.id, id) || other.id == id)&&(identical(other.name, name) || other.name == name)&&(identical(other.scope, scope) || other.scope == scope)&&(identical(other.createdAt, createdAt) || other.createdAt == createdAt)&&(identical(other.lastUsedAt, lastUsedAt) || other.lastUsedAt == lastUsedAt));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,name,scope,createdAt,lastUsedAt);
}

@override
String toString() {
    return 'PanelToken(id: $id, name: $name, scope: $scope, createdAt: $createdAt, lastUsedAt: $lastUsedAt)';
}


}

/// @nodoc
abstract mixin class _$PanelTokenCopyWith<$Res> implements $PanelTokenCopyWith<$Res> {
  factory _$PanelTokenCopyWith(_PanelToken value, $Res Function(_PanelToken) _then) = __$PanelTokenCopyWithImpl;
@override @useResult
$Res call({
 int id, String name, String scope, DateTime? createdAt, DateTime? lastUsedAt
});




}
/// @nodoc
class __$PanelTokenCopyWithImpl<$Res>
    implements _$PanelTokenCopyWith<$Res> {
  __$PanelTokenCopyWithImpl(this._self, this._then);

  final _PanelToken _self;
  final $Res Function(_PanelToken) _then;

/// Create a copy of PanelToken
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? name = null,Object? scope = null,Object? createdAt = freezed,Object? lastUsedAt = freezed,}) {
  return _then(_PanelToken(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as int,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,scope: null == scope ? _self.scope : scope // ignore: cast_nullable_to_non_nullable
as String,createdAt: freezed == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as DateTime?,lastUsedAt: freezed == lastUsedAt ? _self.lastUsedAt : lastUsedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,
  ));
}


}


/// @nodoc
mixin _$PanelLoginKey {

 int get id; String get name; String get algorithm; bool get hardware; String get scope; String get publicKey; DateTime? get createdAt; DateTime? get lastUsedAt;
/// Create a copy of PanelLoginKey
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PanelLoginKeyCopyWith<PanelLoginKey> get copyWith => _$PanelLoginKeyCopyWithImpl<PanelLoginKey>(this as PanelLoginKey, _$identity);

  /// Serializes this PanelLoginKey to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as PanelLoginKey;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is PanelLoginKey&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.name, _this.name) || other.name == _this.name)&&(identical(other.algorithm, _this.algorithm) || other.algorithm == _this.algorithm)&&(identical(other.hardware, _this.hardware) || other.hardware == _this.hardware)&&(identical(other.scope, _this.scope) || other.scope == _this.scope)&&(identical(other.publicKey, _this.publicKey) || other.publicKey == _this.publicKey)&&(identical(other.createdAt, _this.createdAt) || other.createdAt == _this.createdAt)&&(identical(other.lastUsedAt, _this.lastUsedAt) || other.lastUsedAt == _this.lastUsedAt));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as PanelLoginKey;
  return Object.hash(runtimeType,_this.id,_this.name,_this.algorithm,_this.hardware,_this.scope,_this.publicKey,_this.createdAt,_this.lastUsedAt);
}

@override
String toString() {
  final _this = this as PanelLoginKey;
  return 'PanelLoginKey(id: ${_this.id}, name: ${_this.name}, algorithm: ${_this.algorithm}, hardware: ${_this.hardware}, scope: ${_this.scope}, publicKey: ${_this.publicKey}, createdAt: ${_this.createdAt}, lastUsedAt: ${_this.lastUsedAt})';
}


}

/// @nodoc
abstract mixin class $PanelLoginKeyCopyWith<$Res>  {
  factory $PanelLoginKeyCopyWith(PanelLoginKey value, $Res Function(PanelLoginKey) _then) = _$PanelLoginKeyCopyWithImpl;
@useResult
$Res call({
 int id, String name, String algorithm, bool hardware, String scope, String publicKey, DateTime? createdAt, DateTime? lastUsedAt
});




}
/// @nodoc
class _$PanelLoginKeyCopyWithImpl<$Res>
    implements $PanelLoginKeyCopyWith<$Res> {
  _$PanelLoginKeyCopyWithImpl(this._self, this._then);

  final PanelLoginKey _self;
  final $Res Function(PanelLoginKey) _then;

/// Create a copy of PanelLoginKey
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? name = null,Object? algorithm = null,Object? hardware = null,Object? scope = null,Object? publicKey = null,Object? createdAt = freezed,Object? lastUsedAt = freezed,}) {
  return _then(PanelLoginKey(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as int,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,algorithm: null == algorithm ? _self.algorithm : algorithm // ignore: cast_nullable_to_non_nullable
as String,hardware: null == hardware ? _self.hardware : hardware // ignore: cast_nullable_to_non_nullable
as bool,scope: null == scope ? _self.scope : scope // ignore: cast_nullable_to_non_nullable
as String,publicKey: null == publicKey ? _self.publicKey : publicKey // ignore: cast_nullable_to_non_nullable
as String,createdAt: freezed == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as DateTime?,lastUsedAt: freezed == lastUsedAt ? _self.lastUsedAt : lastUsedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,
  ));
}

}


/// Adds pattern-matching-related methods to [PanelLoginKey].
extension PanelLoginKeyPatterns on PanelLoginKey {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _PanelLoginKey value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _PanelLoginKey() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _PanelLoginKey value)  $default,){
final _that = this;
switch (_that) {
case _PanelLoginKey():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _PanelLoginKey value)?  $default,){
final _that = this;
switch (_that) {
case _PanelLoginKey() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( int id,  String name,  String algorithm,  bool hardware,  String scope,  String publicKey,  DateTime? createdAt,  DateTime? lastUsedAt)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _PanelLoginKey() when $default != null:
return $default(_that.id,_that.name,_that.algorithm,_that.hardware,_that.scope,_that.publicKey,_that.createdAt,_that.lastUsedAt);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( int id,  String name,  String algorithm,  bool hardware,  String scope,  String publicKey,  DateTime? createdAt,  DateTime? lastUsedAt)  $default,) {final _that = this;
switch (_that) {
case _PanelLoginKey():
return $default(_that.id,_that.name,_that.algorithm,_that.hardware,_that.scope,_that.publicKey,_that.createdAt,_that.lastUsedAt);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( int id,  String name,  String algorithm,  bool hardware,  String scope,  String publicKey,  DateTime? createdAt,  DateTime? lastUsedAt)?  $default,) {final _that = this;
switch (_that) {
case _PanelLoginKey() when $default != null:
return $default(_that.id,_that.name,_that.algorithm,_that.hardware,_that.scope,_that.publicKey,_that.createdAt,_that.lastUsedAt);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _PanelLoginKey implements PanelLoginKey {
  const _PanelLoginKey({required this.id, this.name = '', this.algorithm = '', this.hardware = false, this.scope = PanelTokenScope.read, this.publicKey = '', this.createdAt, this.lastUsedAt});
  factory _PanelLoginKey.fromJson(Map<String, dynamic> json) => _$PanelLoginKeyFromJson(json);

@override final  int id;
@override@JsonKey() final  String name;
@override@JsonKey() final  String algorithm;
@override@JsonKey() final  bool hardware;
@override@JsonKey() final  String scope;
@override@JsonKey() final  String publicKey;
@override final  DateTime? createdAt;
@override final  DateTime? lastUsedAt;

/// Create a copy of PanelLoginKey
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PanelLoginKeyCopyWith<_PanelLoginKey> get copyWith => __$PanelLoginKeyCopyWithImpl<_PanelLoginKey>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$PanelLoginKeyToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _PanelLoginKey&&(identical(other.id, id) || other.id == id)&&(identical(other.name, name) || other.name == name)&&(identical(other.algorithm, algorithm) || other.algorithm == algorithm)&&(identical(other.hardware, hardware) || other.hardware == hardware)&&(identical(other.scope, scope) || other.scope == scope)&&(identical(other.publicKey, publicKey) || other.publicKey == publicKey)&&(identical(other.createdAt, createdAt) || other.createdAt == createdAt)&&(identical(other.lastUsedAt, lastUsedAt) || other.lastUsedAt == lastUsedAt));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,name,algorithm,hardware,scope,publicKey,createdAt,lastUsedAt);
}

@override
String toString() {
    return 'PanelLoginKey(id: $id, name: $name, algorithm: $algorithm, hardware: $hardware, scope: $scope, publicKey: $publicKey, createdAt: $createdAt, lastUsedAt: $lastUsedAt)';
}


}

/// @nodoc
abstract mixin class _$PanelLoginKeyCopyWith<$Res> implements $PanelLoginKeyCopyWith<$Res> {
  factory _$PanelLoginKeyCopyWith(_PanelLoginKey value, $Res Function(_PanelLoginKey) _then) = __$PanelLoginKeyCopyWithImpl;
@override @useResult
$Res call({
 int id, String name, String algorithm, bool hardware, String scope, String publicKey, DateTime? createdAt, DateTime? lastUsedAt
});




}
/// @nodoc
class __$PanelLoginKeyCopyWithImpl<$Res>
    implements _$PanelLoginKeyCopyWith<$Res> {
  __$PanelLoginKeyCopyWithImpl(this._self, this._then);

  final _PanelLoginKey _self;
  final $Res Function(_PanelLoginKey) _then;

/// Create a copy of PanelLoginKey
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? name = null,Object? algorithm = null,Object? hardware = null,Object? scope = null,Object? publicKey = null,Object? createdAt = freezed,Object? lastUsedAt = freezed,}) {
  return _then(_PanelLoginKey(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as int,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,algorithm: null == algorithm ? _self.algorithm : algorithm // ignore: cast_nullable_to_non_nullable
as String,hardware: null == hardware ? _self.hardware : hardware // ignore: cast_nullable_to_non_nullable
as bool,scope: null == scope ? _self.scope : scope // ignore: cast_nullable_to_non_nullable
as String,publicKey: null == publicKey ? _self.publicKey : publicKey // ignore: cast_nullable_to_non_nullable
as String,createdAt: freezed == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as DateTime?,lastUsedAt: freezed == lastUsedAt ? _self.lastUsedAt : lastUsedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,
  ));
}


}

/// @nodoc
mixin _$PanelAccountState {

 PanelSession? get session; bool get expired;
/// Create a copy of PanelAccountState
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PanelAccountStateCopyWith<PanelAccountState> get copyWith => _$PanelAccountStateCopyWithImpl<PanelAccountState>(this as PanelAccountState, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as PanelAccountState;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is PanelAccountState&&(identical(other.session, _this.session) || other.session == _this.session)&&(identical(other.expired, _this.expired) || other.expired == _this.expired));
}


@override
int get hashCode {
  final _this = this as PanelAccountState;
  return Object.hash(runtimeType,_this.session,_this.expired);
}

@override
String toString() {
  final _this = this as PanelAccountState;
  return 'PanelAccountState(session: ${_this.session}, expired: ${_this.expired})';
}


}

/// @nodoc
abstract mixin class $PanelAccountStateCopyWith<$Res>  {
  factory $PanelAccountStateCopyWith(PanelAccountState value, $Res Function(PanelAccountState) _then) = _$PanelAccountStateCopyWithImpl;
@useResult
$Res call({
 PanelSession? session, bool expired
});




}
/// @nodoc
class _$PanelAccountStateCopyWithImpl<$Res>
    implements $PanelAccountStateCopyWith<$Res> {
  _$PanelAccountStateCopyWithImpl(this._self, this._then);

  final PanelAccountState _self;
  final $Res Function(PanelAccountState) _then;

/// Create a copy of PanelAccountState
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? session = freezed,Object? expired = null,}) {
  return _then(PanelAccountState(
session: freezed == session ? _self.session : session // ignore: cast_nullable_to_non_nullable
as PanelSession?,expired: null == expired ? _self.expired : expired // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}

}


/// Adds pattern-matching-related methods to [PanelAccountState].
extension PanelAccountStatePatterns on PanelAccountState {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _PanelAccountState value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _PanelAccountState() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _PanelAccountState value)  $default,){
final _that = this;
switch (_that) {
case _PanelAccountState():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _PanelAccountState value)?  $default,){
final _that = this;
switch (_that) {
case _PanelAccountState() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( PanelSession? session,  bool expired)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _PanelAccountState() when $default != null:
return $default(_that.session,_that.expired);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( PanelSession? session,  bool expired)  $default,) {final _that = this;
switch (_that) {
case _PanelAccountState():
return $default(_that.session,_that.expired);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( PanelSession? session,  bool expired)?  $default,) {final _that = this;
switch (_that) {
case _PanelAccountState() when $default != null:
return $default(_that.session,_that.expired);case _:
  return null;

}
}

}

/// @nodoc


class _PanelAccountState implements PanelAccountState {
  const _PanelAccountState({this.session, this.expired = false});
  

@override final  PanelSession? session;
@override@JsonKey() final  bool expired;

/// Create a copy of PanelAccountState
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PanelAccountStateCopyWith<_PanelAccountState> get copyWith => __$PanelAccountStateCopyWithImpl<_PanelAccountState>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _PanelAccountState&&(identical(other.session, session) || other.session == session)&&(identical(other.expired, expired) || other.expired == expired));
}


@override
int get hashCode {
    return Object.hash(runtimeType,session,expired);
}

@override
String toString() {
    return 'PanelAccountState(session: $session, expired: $expired)';
}


}

/// @nodoc
abstract mixin class _$PanelAccountStateCopyWith<$Res> implements $PanelAccountStateCopyWith<$Res> {
  factory _$PanelAccountStateCopyWith(_PanelAccountState value, $Res Function(_PanelAccountState) _then) = __$PanelAccountStateCopyWithImpl;
@override @useResult
$Res call({
 PanelSession? session, bool expired
});




}
/// @nodoc
class __$PanelAccountStateCopyWithImpl<$Res>
    implements _$PanelAccountStateCopyWith<$Res> {
  __$PanelAccountStateCopyWithImpl(this._self, this._then);

  final _PanelAccountState _self;
  final $Res Function(_PanelAccountState) _then;

/// Create a copy of PanelAccountState
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? session = freezed,Object? expired = null,}) {
  return _then(_PanelAccountState(
session: freezed == session ? _self.session : session // ignore: cast_nullable_to_non_nullable
as PanelSession?,expired: null == expired ? _self.expired : expired // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}


}

// dart format on
