// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'reader_settings.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$ReaderSettings {

 ReaderTheme get theme; ReaderFont get font; int get fontSize; double get lineHeight; ReaderMargin get margin; bool get justify; bool get hyphenate;
/// Create a copy of ReaderSettings
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ReaderSettingsCopyWith<ReaderSettings> get copyWith => _$ReaderSettingsCopyWithImpl<ReaderSettings>(this as ReaderSettings, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as ReaderSettings;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ReaderSettings&&(identical(other.theme, _this.theme) || other.theme == _this.theme)&&(identical(other.font, _this.font) || other.font == _this.font)&&(identical(other.fontSize, _this.fontSize) || other.fontSize == _this.fontSize)&&(identical(other.lineHeight, _this.lineHeight) || other.lineHeight == _this.lineHeight)&&(identical(other.margin, _this.margin) || other.margin == _this.margin)&&(identical(other.justify, _this.justify) || other.justify == _this.justify)&&(identical(other.hyphenate, _this.hyphenate) || other.hyphenate == _this.hyphenate));
}


@override
int get hashCode {
  final _this = this as ReaderSettings;
  return Object.hash(runtimeType,_this.theme,_this.font,_this.fontSize,_this.lineHeight,_this.margin,_this.justify,_this.hyphenate);
}

@override
String toString() {
  final _this = this as ReaderSettings;
  return 'ReaderSettings(theme: ${_this.theme}, font: ${_this.font}, fontSize: ${_this.fontSize}, lineHeight: ${_this.lineHeight}, margin: ${_this.margin}, justify: ${_this.justify}, hyphenate: ${_this.hyphenate})';
}


}

/// @nodoc
abstract mixin class $ReaderSettingsCopyWith<$Res>  {
  factory $ReaderSettingsCopyWith(ReaderSettings value, $Res Function(ReaderSettings) _then) = _$ReaderSettingsCopyWithImpl;
@useResult
$Res call({
 ReaderTheme theme, ReaderFont font, int fontSize, double lineHeight, ReaderMargin margin, bool justify, bool hyphenate
});




}
/// @nodoc
class _$ReaderSettingsCopyWithImpl<$Res>
    implements $ReaderSettingsCopyWith<$Res> {
  _$ReaderSettingsCopyWithImpl(this._self, this._then);

  final ReaderSettings _self;
  final $Res Function(ReaderSettings) _then;

/// Create a copy of ReaderSettings
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? theme = null,Object? font = null,Object? fontSize = null,Object? lineHeight = null,Object? margin = null,Object? justify = null,Object? hyphenate = null,}) {
  return _then(ReaderSettings(
theme: null == theme ? _self.theme : theme // ignore: cast_nullable_to_non_nullable
as ReaderTheme,font: null == font ? _self.font : font // ignore: cast_nullable_to_non_nullable
as ReaderFont,fontSize: null == fontSize ? _self.fontSize : fontSize // ignore: cast_nullable_to_non_nullable
as int,lineHeight: null == lineHeight ? _self.lineHeight : lineHeight // ignore: cast_nullable_to_non_nullable
as double,margin: null == margin ? _self.margin : margin // ignore: cast_nullable_to_non_nullable
as ReaderMargin,justify: null == justify ? _self.justify : justify // ignore: cast_nullable_to_non_nullable
as bool,hyphenate: null == hyphenate ? _self.hyphenate : hyphenate // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}

}


/// Adds pattern-matching-related methods to [ReaderSettings].
extension ReaderSettingsPatterns on ReaderSettings {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ReaderSettings value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ReaderSettings() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ReaderSettings value)  $default,){
final _that = this;
switch (_that) {
case _ReaderSettings():
return $default(_that);}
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ReaderSettings value)?  $default,){
final _that = this;
switch (_that) {
case _ReaderSettings() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( ReaderTheme theme,  ReaderFont font,  int fontSize,  double lineHeight,  ReaderMargin margin,  bool justify,  bool hyphenate)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ReaderSettings() when $default != null:
return $default(_that.theme,_that.font,_that.fontSize,_that.lineHeight,_that.margin,_that.justify,_that.hyphenate);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( ReaderTheme theme,  ReaderFont font,  int fontSize,  double lineHeight,  ReaderMargin margin,  bool justify,  bool hyphenate)  $default,) {final _that = this;
switch (_that) {
case _ReaderSettings():
return $default(_that.theme,_that.font,_that.fontSize,_that.lineHeight,_that.margin,_that.justify,_that.hyphenate);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( ReaderTheme theme,  ReaderFont font,  int fontSize,  double lineHeight,  ReaderMargin margin,  bool justify,  bool hyphenate)?  $default,) {final _that = this;
switch (_that) {
case _ReaderSettings() when $default != null:
return $default(_that.theme,_that.font,_that.fontSize,_that.lineHeight,_that.margin,_that.justify,_that.hyphenate);case _:
  return null;

}
}

}

/// @nodoc


class _ReaderSettings extends ReaderSettings {
  const _ReaderSettings({this.theme = ReaderTheme.system, this.font = ReaderFont.literata, this.fontSize = 18, this.lineHeight = 1.5, this.margin = ReaderMargin.medium, this.justify = true, this.hyphenate = true}): super._();
  

@override@JsonKey() final  ReaderTheme theme;
@override@JsonKey() final  ReaderFont font;
@override@JsonKey() final  int fontSize;
@override@JsonKey() final  double lineHeight;
@override@JsonKey() final  ReaderMargin margin;
@override@JsonKey() final  bool justify;
@override@JsonKey() final  bool hyphenate;

/// Create a copy of ReaderSettings
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ReaderSettingsCopyWith<_ReaderSettings> get copyWith => __$ReaderSettingsCopyWithImpl<_ReaderSettings>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _ReaderSettings&&(identical(other.theme, theme) || other.theme == theme)&&(identical(other.font, font) || other.font == font)&&(identical(other.fontSize, fontSize) || other.fontSize == fontSize)&&(identical(other.lineHeight, lineHeight) || other.lineHeight == lineHeight)&&(identical(other.margin, margin) || other.margin == margin)&&(identical(other.justify, justify) || other.justify == justify)&&(identical(other.hyphenate, hyphenate) || other.hyphenate == hyphenate));
}


@override
int get hashCode {
    return Object.hash(runtimeType,theme,font,fontSize,lineHeight,margin,justify,hyphenate);
}

@override
String toString() {
    return 'ReaderSettings(theme: $theme, font: $font, fontSize: $fontSize, lineHeight: $lineHeight, margin: $margin, justify: $justify, hyphenate: $hyphenate)';
}


}

/// @nodoc
abstract mixin class _$ReaderSettingsCopyWith<$Res> implements $ReaderSettingsCopyWith<$Res> {
  factory _$ReaderSettingsCopyWith(_ReaderSettings value, $Res Function(_ReaderSettings) _then) = __$ReaderSettingsCopyWithImpl;
@override @useResult
$Res call({
 ReaderTheme theme, ReaderFont font, int fontSize, double lineHeight, ReaderMargin margin, bool justify, bool hyphenate
});




}
/// @nodoc
class __$ReaderSettingsCopyWithImpl<$Res>
    implements _$ReaderSettingsCopyWith<$Res> {
  __$ReaderSettingsCopyWithImpl(this._self, this._then);

  final _ReaderSettings _self;
  final $Res Function(_ReaderSettings) _then;

/// Create a copy of ReaderSettings
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? theme = null,Object? font = null,Object? fontSize = null,Object? lineHeight = null,Object? margin = null,Object? justify = null,Object? hyphenate = null,}) {
  return _then(_ReaderSettings(
theme: null == theme ? _self.theme : theme // ignore: cast_nullable_to_non_nullable
as ReaderTheme,font: null == font ? _self.font : font // ignore: cast_nullable_to_non_nullable
as ReaderFont,fontSize: null == fontSize ? _self.fontSize : fontSize // ignore: cast_nullable_to_non_nullable
as int,lineHeight: null == lineHeight ? _self.lineHeight : lineHeight // ignore: cast_nullable_to_non_nullable
as double,margin: null == margin ? _self.margin : margin // ignore: cast_nullable_to_non_nullable
as ReaderMargin,justify: null == justify ? _self.justify : justify // ignore: cast_nullable_to_non_nullable
as bool,hyphenate: null == hyphenate ? _self.hyphenate : hyphenate // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}


}

// dart format on
