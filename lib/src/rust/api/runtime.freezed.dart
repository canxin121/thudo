// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'runtime.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$BackendSecondFactorPlan {





@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is BackendSecondFactorPlan);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'BackendSecondFactorPlan()';
}


}

/// @nodoc
class $BackendSecondFactorPlanCopyWith<$Res>  {
$BackendSecondFactorPlanCopyWith(BackendSecondFactorPlan _, $Res Function(BackendSecondFactorPlan) __);
}


/// Adds pattern-matching-related methods to [BackendSecondFactorPlan].
extension BackendSecondFactorPlanPatterns on BackendSecondFactorPlan {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( BackendSecondFactorPlan_SubmitWechat value)?  submitWechat,TResult Function( BackendSecondFactorPlan_Unused value)?  unused,TResult Function( BackendSecondFactorPlan_MissingCode value)?  missingCode,TResult Function( BackendSecondFactorPlan_Unsupported value)?  unsupported,required TResult orElse(),}){
final _that = this;
switch (_that) {
case BackendSecondFactorPlan_SubmitWechat() when submitWechat != null:
return submitWechat(_that);case BackendSecondFactorPlan_Unused() when unused != null:
return unused(_that);case BackendSecondFactorPlan_MissingCode() when missingCode != null:
return missingCode(_that);case BackendSecondFactorPlan_Unsupported() when unsupported != null:
return unsupported(_that);case _:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( BackendSecondFactorPlan_SubmitWechat value)  submitWechat,required TResult Function( BackendSecondFactorPlan_Unused value)  unused,required TResult Function( BackendSecondFactorPlan_MissingCode value)  missingCode,required TResult Function( BackendSecondFactorPlan_Unsupported value)  unsupported,}){
final _that = this;
switch (_that) {
case BackendSecondFactorPlan_SubmitWechat():
return submitWechat(_that);case BackendSecondFactorPlan_Unused():
return unused(_that);case BackendSecondFactorPlan_MissingCode():
return missingCode(_that);case BackendSecondFactorPlan_Unsupported():
return unsupported(_that);}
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( BackendSecondFactorPlan_SubmitWechat value)?  submitWechat,TResult? Function( BackendSecondFactorPlan_Unused value)?  unused,TResult? Function( BackendSecondFactorPlan_MissingCode value)?  missingCode,TResult? Function( BackendSecondFactorPlan_Unsupported value)?  unsupported,}){
final _that = this;
switch (_that) {
case BackendSecondFactorPlan_SubmitWechat() when submitWechat != null:
return submitWechat(_that);case BackendSecondFactorPlan_Unused() when unused != null:
return unused(_that);case BackendSecondFactorPlan_MissingCode() when missingCode != null:
return missingCode(_that);case BackendSecondFactorPlan_Unsupported() when unsupported != null:
return unsupported(_that);case _:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function( String field0)?  submitWechat,TResult Function()?  unused,TResult Function()?  missingCode,TResult Function()?  unsupported,required TResult orElse(),}) {final _that = this;
switch (_that) {
case BackendSecondFactorPlan_SubmitWechat() when submitWechat != null:
return submitWechat(_that.field0);case BackendSecondFactorPlan_Unused() when unused != null:
return unused();case BackendSecondFactorPlan_MissingCode() when missingCode != null:
return missingCode();case BackendSecondFactorPlan_Unsupported() when unsupported != null:
return unsupported();case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function( String field0)  submitWechat,required TResult Function()  unused,required TResult Function()  missingCode,required TResult Function()  unsupported,}) {final _that = this;
switch (_that) {
case BackendSecondFactorPlan_SubmitWechat():
return submitWechat(_that.field0);case BackendSecondFactorPlan_Unused():
return unused();case BackendSecondFactorPlan_MissingCode():
return missingCode();case BackendSecondFactorPlan_Unsupported():
return unsupported();}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function( String field0)?  submitWechat,TResult? Function()?  unused,TResult? Function()?  missingCode,TResult? Function()?  unsupported,}) {final _that = this;
switch (_that) {
case BackendSecondFactorPlan_SubmitWechat() when submitWechat != null:
return submitWechat(_that.field0);case BackendSecondFactorPlan_Unused() when unused != null:
return unused();case BackendSecondFactorPlan_MissingCode() when missingCode != null:
return missingCode();case BackendSecondFactorPlan_Unsupported() when unsupported != null:
return unsupported();case _:
  return null;

}
}

}

/// @nodoc


class BackendSecondFactorPlan_SubmitWechat extends BackendSecondFactorPlan {
  const BackendSecondFactorPlan_SubmitWechat(this.field0): super._();
  

 final  String field0;

/// Create a copy of BackendSecondFactorPlan
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$BackendSecondFactorPlan_SubmitWechatCopyWith<BackendSecondFactorPlan_SubmitWechat> get copyWith => _$BackendSecondFactorPlan_SubmitWechatCopyWithImpl<BackendSecondFactorPlan_SubmitWechat>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is BackendSecondFactorPlan_SubmitWechat&&(identical(other.field0, field0) || other.field0 == field0));
}


@override
int get hashCode {
    return Object.hash(runtimeType,field0);
}

@override
String toString() {
    return 'BackendSecondFactorPlan.submitWechat(field0: $field0)';
}


}

/// @nodoc
abstract mixin class $BackendSecondFactorPlan_SubmitWechatCopyWith<$Res> implements $BackendSecondFactorPlanCopyWith<$Res> {
  factory $BackendSecondFactorPlan_SubmitWechatCopyWith(BackendSecondFactorPlan_SubmitWechat value, $Res Function(BackendSecondFactorPlan_SubmitWechat) _then) = _$BackendSecondFactorPlan_SubmitWechatCopyWithImpl;
@useResult
$Res call({
 String field0
});




}
/// @nodoc
class _$BackendSecondFactorPlan_SubmitWechatCopyWithImpl<$Res>
    implements $BackendSecondFactorPlan_SubmitWechatCopyWith<$Res> {
  _$BackendSecondFactorPlan_SubmitWechatCopyWithImpl(this._self, this._then);

  final BackendSecondFactorPlan_SubmitWechat _self;
  final $Res Function(BackendSecondFactorPlan_SubmitWechat) _then;

/// Create a copy of BackendSecondFactorPlan
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? field0 = null,}) {
  return _then(BackendSecondFactorPlan_SubmitWechat(
null == field0 ? _self.field0 : field0 // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc


class BackendSecondFactorPlan_Unused extends BackendSecondFactorPlan {
  const BackendSecondFactorPlan_Unused(): super._();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is BackendSecondFactorPlan_Unused);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'BackendSecondFactorPlan.unused()';
}


}




/// @nodoc


class BackendSecondFactorPlan_MissingCode extends BackendSecondFactorPlan {
  const BackendSecondFactorPlan_MissingCode(): super._();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is BackendSecondFactorPlan_MissingCode);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'BackendSecondFactorPlan.missingCode()';
}


}




/// @nodoc


class BackendSecondFactorPlan_Unsupported extends BackendSecondFactorPlan {
  const BackendSecondFactorPlan_Unsupported(): super._();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is BackendSecondFactorPlan_Unsupported);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'BackendSecondFactorPlan.unsupported()';
}


}




/// @nodoc
mixin _$BackendWechatSecondFactorAction {





@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is BackendWechatSecondFactorAction);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'BackendWechatSecondFactorAction()';
}


}

/// @nodoc
class $BackendWechatSecondFactorActionCopyWith<$Res>  {
$BackendWechatSecondFactorActionCopyWith(BackendWechatSecondFactorAction _, $Res Function(BackendWechatSecondFactorAction) __);
}


/// Adds pattern-matching-related methods to [BackendWechatSecondFactorAction].
extension BackendWechatSecondFactorActionPatterns on BackendWechatSecondFactorAction {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( BackendWechatSecondFactorAction_Submit value)?  submit,TResult Function( BackendWechatSecondFactorAction_SendOnceThenPrompt value)?  sendOnceThenPrompt,TResult Function( BackendWechatSecondFactorAction_MissingCode value)?  missingCode,TResult Function( BackendWechatSecondFactorAction_Unused value)?  unused,TResult Function( BackendWechatSecondFactorAction_Unsupported value)?  unsupported,required TResult orElse(),}){
final _that = this;
switch (_that) {
case BackendWechatSecondFactorAction_Submit() when submit != null:
return submit(_that);case BackendWechatSecondFactorAction_SendOnceThenPrompt() when sendOnceThenPrompt != null:
return sendOnceThenPrompt(_that);case BackendWechatSecondFactorAction_MissingCode() when missingCode != null:
return missingCode(_that);case BackendWechatSecondFactorAction_Unused() when unused != null:
return unused(_that);case BackendWechatSecondFactorAction_Unsupported() when unsupported != null:
return unsupported(_that);case _:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( BackendWechatSecondFactorAction_Submit value)  submit,required TResult Function( BackendWechatSecondFactorAction_SendOnceThenPrompt value)  sendOnceThenPrompt,required TResult Function( BackendWechatSecondFactorAction_MissingCode value)  missingCode,required TResult Function( BackendWechatSecondFactorAction_Unused value)  unused,required TResult Function( BackendWechatSecondFactorAction_Unsupported value)  unsupported,}){
final _that = this;
switch (_that) {
case BackendWechatSecondFactorAction_Submit():
return submit(_that);case BackendWechatSecondFactorAction_SendOnceThenPrompt():
return sendOnceThenPrompt(_that);case BackendWechatSecondFactorAction_MissingCode():
return missingCode(_that);case BackendWechatSecondFactorAction_Unused():
return unused(_that);case BackendWechatSecondFactorAction_Unsupported():
return unsupported(_that);}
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( BackendWechatSecondFactorAction_Submit value)?  submit,TResult? Function( BackendWechatSecondFactorAction_SendOnceThenPrompt value)?  sendOnceThenPrompt,TResult? Function( BackendWechatSecondFactorAction_MissingCode value)?  missingCode,TResult? Function( BackendWechatSecondFactorAction_Unused value)?  unused,TResult? Function( BackendWechatSecondFactorAction_Unsupported value)?  unsupported,}){
final _that = this;
switch (_that) {
case BackendWechatSecondFactorAction_Submit() when submit != null:
return submit(_that);case BackendWechatSecondFactorAction_SendOnceThenPrompt() when sendOnceThenPrompt != null:
return sendOnceThenPrompt(_that);case BackendWechatSecondFactorAction_MissingCode() when missingCode != null:
return missingCode(_that);case BackendWechatSecondFactorAction_Unused() when unused != null:
return unused(_that);case BackendWechatSecondFactorAction_Unsupported() when unsupported != null:
return unsupported(_that);case _:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function( String field0)?  submit,TResult Function()?  sendOnceThenPrompt,TResult Function()?  missingCode,TResult Function()?  unused,TResult Function()?  unsupported,required TResult orElse(),}) {final _that = this;
switch (_that) {
case BackendWechatSecondFactorAction_Submit() when submit != null:
return submit(_that.field0);case BackendWechatSecondFactorAction_SendOnceThenPrompt() when sendOnceThenPrompt != null:
return sendOnceThenPrompt();case BackendWechatSecondFactorAction_MissingCode() when missingCode != null:
return missingCode();case BackendWechatSecondFactorAction_Unused() when unused != null:
return unused();case BackendWechatSecondFactorAction_Unsupported() when unsupported != null:
return unsupported();case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function( String field0)  submit,required TResult Function()  sendOnceThenPrompt,required TResult Function()  missingCode,required TResult Function()  unused,required TResult Function()  unsupported,}) {final _that = this;
switch (_that) {
case BackendWechatSecondFactorAction_Submit():
return submit(_that.field0);case BackendWechatSecondFactorAction_SendOnceThenPrompt():
return sendOnceThenPrompt();case BackendWechatSecondFactorAction_MissingCode():
return missingCode();case BackendWechatSecondFactorAction_Unused():
return unused();case BackendWechatSecondFactorAction_Unsupported():
return unsupported();}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function( String field0)?  submit,TResult? Function()?  sendOnceThenPrompt,TResult? Function()?  missingCode,TResult? Function()?  unused,TResult? Function()?  unsupported,}) {final _that = this;
switch (_that) {
case BackendWechatSecondFactorAction_Submit() when submit != null:
return submit(_that.field0);case BackendWechatSecondFactorAction_SendOnceThenPrompt() when sendOnceThenPrompt != null:
return sendOnceThenPrompt();case BackendWechatSecondFactorAction_MissingCode() when missingCode != null:
return missingCode();case BackendWechatSecondFactorAction_Unused() when unused != null:
return unused();case BackendWechatSecondFactorAction_Unsupported() when unsupported != null:
return unsupported();case _:
  return null;

}
}

}

/// @nodoc


class BackendWechatSecondFactorAction_Submit extends BackendWechatSecondFactorAction {
  const BackendWechatSecondFactorAction_Submit(this.field0): super._();
  

 final  String field0;

/// Create a copy of BackendWechatSecondFactorAction
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$BackendWechatSecondFactorAction_SubmitCopyWith<BackendWechatSecondFactorAction_Submit> get copyWith => _$BackendWechatSecondFactorAction_SubmitCopyWithImpl<BackendWechatSecondFactorAction_Submit>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is BackendWechatSecondFactorAction_Submit&&(identical(other.field0, field0) || other.field0 == field0));
}


@override
int get hashCode {
    return Object.hash(runtimeType,field0);
}

@override
String toString() {
    return 'BackendWechatSecondFactorAction.submit(field0: $field0)';
}


}

/// @nodoc
abstract mixin class $BackendWechatSecondFactorAction_SubmitCopyWith<$Res> implements $BackendWechatSecondFactorActionCopyWith<$Res> {
  factory $BackendWechatSecondFactorAction_SubmitCopyWith(BackendWechatSecondFactorAction_Submit value, $Res Function(BackendWechatSecondFactorAction_Submit) _then) = _$BackendWechatSecondFactorAction_SubmitCopyWithImpl;
@useResult
$Res call({
 String field0
});




}
/// @nodoc
class _$BackendWechatSecondFactorAction_SubmitCopyWithImpl<$Res>
    implements $BackendWechatSecondFactorAction_SubmitCopyWith<$Res> {
  _$BackendWechatSecondFactorAction_SubmitCopyWithImpl(this._self, this._then);

  final BackendWechatSecondFactorAction_Submit _self;
  final $Res Function(BackendWechatSecondFactorAction_Submit) _then;

/// Create a copy of BackendWechatSecondFactorAction
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? field0 = null,}) {
  return _then(BackendWechatSecondFactorAction_Submit(
null == field0 ? _self.field0 : field0 // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc


class BackendWechatSecondFactorAction_SendOnceThenPrompt extends BackendWechatSecondFactorAction {
  const BackendWechatSecondFactorAction_SendOnceThenPrompt(): super._();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is BackendWechatSecondFactorAction_SendOnceThenPrompt);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'BackendWechatSecondFactorAction.sendOnceThenPrompt()';
}


}




/// @nodoc


class BackendWechatSecondFactorAction_MissingCode extends BackendWechatSecondFactorAction {
  const BackendWechatSecondFactorAction_MissingCode(): super._();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is BackendWechatSecondFactorAction_MissingCode);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'BackendWechatSecondFactorAction.missingCode()';
}


}




/// @nodoc


class BackendWechatSecondFactorAction_Unused extends BackendWechatSecondFactorAction {
  const BackendWechatSecondFactorAction_Unused(): super._();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is BackendWechatSecondFactorAction_Unused);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'BackendWechatSecondFactorAction.unused()';
}


}




/// @nodoc


class BackendWechatSecondFactorAction_Unsupported extends BackendWechatSecondFactorAction {
  const BackendWechatSecondFactorAction_Unsupported(): super._();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is BackendWechatSecondFactorAction_Unsupported);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'BackendWechatSecondFactorAction.unsupported()';
}


}




// dart format on
