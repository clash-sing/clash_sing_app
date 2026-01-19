// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'update_subs_vm.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$UpdateResult {

 int get profileId; UpdateSubsStatus get status; String? get errorMsg;
/// Create a copy of UpdateResult
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$UpdateResultCopyWith<UpdateResult> get copyWith => _$UpdateResultCopyWithImpl<UpdateResult>(this as UpdateResult, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is UpdateResult&&(identical(other.profileId, profileId) || other.profileId == profileId)&&(identical(other.status, status) || other.status == status)&&(identical(other.errorMsg, errorMsg) || other.errorMsg == errorMsg));
}


@override
int get hashCode => Object.hash(runtimeType,profileId,status,errorMsg);

@override
String toString() {
  return 'UpdateResult(profileId: $profileId, status: $status, errorMsg: $errorMsg)';
}


}

/// @nodoc
abstract mixin class $UpdateResultCopyWith<$Res>  {
  factory $UpdateResultCopyWith(UpdateResult value, $Res Function(UpdateResult) _then) = _$UpdateResultCopyWithImpl;
@useResult
$Res call({
 int profileId, UpdateSubsStatus status, String? errorMsg
});




}
/// @nodoc
class _$UpdateResultCopyWithImpl<$Res>
    implements $UpdateResultCopyWith<$Res> {
  _$UpdateResultCopyWithImpl(this._self, this._then);

  final UpdateResult _self;
  final $Res Function(UpdateResult) _then;

/// Create a copy of UpdateResult
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? profileId = null,Object? status = null,Object? errorMsg = freezed,}) {
  return _then(_self.copyWith(
profileId: null == profileId ? _self.profileId : profileId // ignore: cast_nullable_to_non_nullable
as int,status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as UpdateSubsStatus,errorMsg: freezed == errorMsg ? _self.errorMsg : errorMsg // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}

}


/// Adds pattern-matching-related methods to [UpdateResult].
extension UpdateResultPatterns on UpdateResult {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _UpdateResult value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _UpdateResult() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _UpdateResult value)  $default,){
final _that = this;
switch (_that) {
case _UpdateResult():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _UpdateResult value)?  $default,){
final _that = this;
switch (_that) {
case _UpdateResult() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( int profileId,  UpdateSubsStatus status,  String? errorMsg)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _UpdateResult() when $default != null:
return $default(_that.profileId,_that.status,_that.errorMsg);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( int profileId,  UpdateSubsStatus status,  String? errorMsg)  $default,) {final _that = this;
switch (_that) {
case _UpdateResult():
return $default(_that.profileId,_that.status,_that.errorMsg);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( int profileId,  UpdateSubsStatus status,  String? errorMsg)?  $default,) {final _that = this;
switch (_that) {
case _UpdateResult() when $default != null:
return $default(_that.profileId,_that.status,_that.errorMsg);case _:
  return null;

}
}

}

/// @nodoc


class _UpdateResult implements UpdateResult {
  const _UpdateResult({required this.profileId, required this.status, this.errorMsg});
  

@override final  int profileId;
@override final  UpdateSubsStatus status;
@override final  String? errorMsg;

/// Create a copy of UpdateResult
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$UpdateResultCopyWith<_UpdateResult> get copyWith => __$UpdateResultCopyWithImpl<_UpdateResult>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is _UpdateResult&&(identical(other.profileId, profileId) || other.profileId == profileId)&&(identical(other.status, status) || other.status == status)&&(identical(other.errorMsg, errorMsg) || other.errorMsg == errorMsg));
}


@override
int get hashCode => Object.hash(runtimeType,profileId,status,errorMsg);

@override
String toString() {
  return 'UpdateResult(profileId: $profileId, status: $status, errorMsg: $errorMsg)';
}


}

/// @nodoc
abstract mixin class _$UpdateResultCopyWith<$Res> implements $UpdateResultCopyWith<$Res> {
  factory _$UpdateResultCopyWith(_UpdateResult value, $Res Function(_UpdateResult) _then) = __$UpdateResultCopyWithImpl;
@override @useResult
$Res call({
 int profileId, UpdateSubsStatus status, String? errorMsg
});




}
/// @nodoc
class __$UpdateResultCopyWithImpl<$Res>
    implements _$UpdateResultCopyWith<$Res> {
  __$UpdateResultCopyWithImpl(this._self, this._then);

  final _UpdateResult _self;
  final $Res Function(_UpdateResult) _then;

/// Create a copy of UpdateResult
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? profileId = null,Object? status = null,Object? errorMsg = freezed,}) {
  return _then(_UpdateResult(
profileId: null == profileId ? _self.profileId : profileId // ignore: cast_nullable_to_non_nullable
as int,status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as UpdateSubsStatus,errorMsg: freezed == errorMsg ? _self.errorMsg : errorMsg // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}


}

// dart format on
