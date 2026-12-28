// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'page_count_key.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$PageCountKey {

 int get width; int get height; double get fontSize; double get lineHeight; String get fontFamily; double get paddingHorizontal; bool get justify; bool get hyphenate; int get chapterCount; int get chapterLengthsHash;
/// Create a copy of PageCountKey
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PageCountKeyCopyWith<PageCountKey> get copyWith => _$PageCountKeyCopyWithImpl<PageCountKey>(this as PageCountKey, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as PageCountKey;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is PageCountKey&&(identical(other.width, _this.width) || other.width == _this.width)&&(identical(other.height, _this.height) || other.height == _this.height)&&(identical(other.fontSize, _this.fontSize) || other.fontSize == _this.fontSize)&&(identical(other.lineHeight, _this.lineHeight) || other.lineHeight == _this.lineHeight)&&(identical(other.fontFamily, _this.fontFamily) || other.fontFamily == _this.fontFamily)&&(identical(other.paddingHorizontal, _this.paddingHorizontal) || other.paddingHorizontal == _this.paddingHorizontal)&&(identical(other.justify, _this.justify) || other.justify == _this.justify)&&(identical(other.hyphenate, _this.hyphenate) || other.hyphenate == _this.hyphenate)&&(identical(other.chapterCount, _this.chapterCount) || other.chapterCount == _this.chapterCount)&&(identical(other.chapterLengthsHash, _this.chapterLengthsHash) || other.chapterLengthsHash == _this.chapterLengthsHash));
}


@override
int get hashCode {
  final _this = this as PageCountKey;
  return Object.hash(runtimeType,_this.width,_this.height,_this.fontSize,_this.lineHeight,_this.fontFamily,_this.paddingHorizontal,_this.justify,_this.hyphenate,_this.chapterCount,_this.chapterLengthsHash);
}

@override
String toString() {
  final _this = this as PageCountKey;
  return 'PageCountKey(width: ${_this.width}, height: ${_this.height}, fontSize: ${_this.fontSize}, lineHeight: ${_this.lineHeight}, fontFamily: ${_this.fontFamily}, paddingHorizontal: ${_this.paddingHorizontal}, justify: ${_this.justify}, hyphenate: ${_this.hyphenate}, chapterCount: ${_this.chapterCount}, chapterLengthsHash: ${_this.chapterLengthsHash})';
}


}

/// @nodoc
abstract mixin class $PageCountKeyCopyWith<$Res>  {
  factory $PageCountKeyCopyWith(PageCountKey value, $Res Function(PageCountKey) _then) = _$PageCountKeyCopyWithImpl;
@useResult
$Res call({
 int width, int height, double fontSize, double lineHeight, String fontFamily, double paddingHorizontal, bool justify, bool hyphenate, int chapterCount, int chapterLengthsHash
});




}
/// @nodoc
class _$PageCountKeyCopyWithImpl<$Res>
    implements $PageCountKeyCopyWith<$Res> {
  _$PageCountKeyCopyWithImpl(this._self, this._then);

  final PageCountKey _self;
  final $Res Function(PageCountKey) _then;

/// Create a copy of PageCountKey
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? width = null,Object? height = null,Object? fontSize = null,Object? lineHeight = null,Object? fontFamily = null,Object? paddingHorizontal = null,Object? justify = null,Object? hyphenate = null,Object? chapterCount = null,Object? chapterLengthsHash = null,}) {
  return _then(PageCountKey(
width: null == width ? _self.width : width // ignore: cast_nullable_to_non_nullable
as int,height: null == height ? _self.height : height // ignore: cast_nullable_to_non_nullable
as int,fontSize: null == fontSize ? _self.fontSize : fontSize // ignore: cast_nullable_to_non_nullable
as double,lineHeight: null == lineHeight ? _self.lineHeight : lineHeight // ignore: cast_nullable_to_non_nullable
as double,fontFamily: null == fontFamily ? _self.fontFamily : fontFamily // ignore: cast_nullable_to_non_nullable
as String,paddingHorizontal: null == paddingHorizontal ? _self.paddingHorizontal : paddingHorizontal // ignore: cast_nullable_to_non_nullable
as double,justify: null == justify ? _self.justify : justify // ignore: cast_nullable_to_non_nullable
as bool,hyphenate: null == hyphenate ? _self.hyphenate : hyphenate // ignore: cast_nullable_to_non_nullable
as bool,chapterCount: null == chapterCount ? _self.chapterCount : chapterCount // ignore: cast_nullable_to_non_nullable
as int,chapterLengthsHash: null == chapterLengthsHash ? _self.chapterLengthsHash : chapterLengthsHash // ignore: cast_nullable_to_non_nullable
as int,
  ));
}

}


/// Adds pattern-matching-related methods to [PageCountKey].
extension PageCountKeyPatterns on PageCountKey {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _PageCountKey value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _PageCountKey() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _PageCountKey value)  $default,){
final _that = this;
switch (_that) {
case _PageCountKey():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _PageCountKey value)?  $default,){
final _that = this;
switch (_that) {
case _PageCountKey() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( int width,  int height,  double fontSize,  double lineHeight,  String fontFamily,  double paddingHorizontal,  bool justify,  bool hyphenate,  int chapterCount,  int chapterLengthsHash)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _PageCountKey() when $default != null:
return $default(_that.width,_that.height,_that.fontSize,_that.lineHeight,_that.fontFamily,_that.paddingHorizontal,_that.justify,_that.hyphenate,_that.chapterCount,_that.chapterLengthsHash);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( int width,  int height,  double fontSize,  double lineHeight,  String fontFamily,  double paddingHorizontal,  bool justify,  bool hyphenate,  int chapterCount,  int chapterLengthsHash)  $default,) {final _that = this;
switch (_that) {
case _PageCountKey():
return $default(_that.width,_that.height,_that.fontSize,_that.lineHeight,_that.fontFamily,_that.paddingHorizontal,_that.justify,_that.hyphenate,_that.chapterCount,_that.chapterLengthsHash);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( int width,  int height,  double fontSize,  double lineHeight,  String fontFamily,  double paddingHorizontal,  bool justify,  bool hyphenate,  int chapterCount,  int chapterLengthsHash)?  $default,) {final _that = this;
switch (_that) {
case _PageCountKey() when $default != null:
return $default(_that.width,_that.height,_that.fontSize,_that.lineHeight,_that.fontFamily,_that.paddingHorizontal,_that.justify,_that.hyphenate,_that.chapterCount,_that.chapterLengthsHash);case _:
  return null;

}
}

}

/// @nodoc


class _PageCountKey extends PageCountKey {
  const _PageCountKey({required this.width, required this.height, required this.fontSize, required this.lineHeight, required this.fontFamily, required this.paddingHorizontal, required this.justify, required this.hyphenate, required this.chapterCount, required this.chapterLengthsHash}): super._();
  

@override final  int width;
@override final  int height;
@override final  double fontSize;
@override final  double lineHeight;
@override final  String fontFamily;
@override final  double paddingHorizontal;
@override final  bool justify;
@override final  bool hyphenate;
@override final  int chapterCount;
@override final  int chapterLengthsHash;

/// Create a copy of PageCountKey
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PageCountKeyCopyWith<_PageCountKey> get copyWith => __$PageCountKeyCopyWithImpl<_PageCountKey>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _PageCountKey&&(identical(other.width, width) || other.width == width)&&(identical(other.height, height) || other.height == height)&&(identical(other.fontSize, fontSize) || other.fontSize == fontSize)&&(identical(other.lineHeight, lineHeight) || other.lineHeight == lineHeight)&&(identical(other.fontFamily, fontFamily) || other.fontFamily == fontFamily)&&(identical(other.paddingHorizontal, paddingHorizontal) || other.paddingHorizontal == paddingHorizontal)&&(identical(other.justify, justify) || other.justify == justify)&&(identical(other.hyphenate, hyphenate) || other.hyphenate == hyphenate)&&(identical(other.chapterCount, chapterCount) || other.chapterCount == chapterCount)&&(identical(other.chapterLengthsHash, chapterLengthsHash) || other.chapterLengthsHash == chapterLengthsHash));
}


@override
int get hashCode {
    return Object.hash(runtimeType,width,height,fontSize,lineHeight,fontFamily,paddingHorizontal,justify,hyphenate,chapterCount,chapterLengthsHash);
}

@override
String toString() {
    return 'PageCountKey(width: $width, height: $height, fontSize: $fontSize, lineHeight: $lineHeight, fontFamily: $fontFamily, paddingHorizontal: $paddingHorizontal, justify: $justify, hyphenate: $hyphenate, chapterCount: $chapterCount, chapterLengthsHash: $chapterLengthsHash)';
}


}

/// @nodoc
abstract mixin class _$PageCountKeyCopyWith<$Res> implements $PageCountKeyCopyWith<$Res> {
  factory _$PageCountKeyCopyWith(_PageCountKey value, $Res Function(_PageCountKey) _then) = __$PageCountKeyCopyWithImpl;
@override @useResult
$Res call({
 int width, int height, double fontSize, double lineHeight, String fontFamily, double paddingHorizontal, bool justify, bool hyphenate, int chapterCount, int chapterLengthsHash
});




}
/// @nodoc
class __$PageCountKeyCopyWithImpl<$Res>
    implements _$PageCountKeyCopyWith<$Res> {
  __$PageCountKeyCopyWithImpl(this._self, this._then);

  final _PageCountKey _self;
  final $Res Function(_PageCountKey) _then;

/// Create a copy of PageCountKey
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? width = null,Object? height = null,Object? fontSize = null,Object? lineHeight = null,Object? fontFamily = null,Object? paddingHorizontal = null,Object? justify = null,Object? hyphenate = null,Object? chapterCount = null,Object? chapterLengthsHash = null,}) {
  return _then(_PageCountKey(
width: null == width ? _self.width : width // ignore: cast_nullable_to_non_nullable
as int,height: null == height ? _self.height : height // ignore: cast_nullable_to_non_nullable
as int,fontSize: null == fontSize ? _self.fontSize : fontSize // ignore: cast_nullable_to_non_nullable
as double,lineHeight: null == lineHeight ? _self.lineHeight : lineHeight // ignore: cast_nullable_to_non_nullable
as double,fontFamily: null == fontFamily ? _self.fontFamily : fontFamily // ignore: cast_nullable_to_non_nullable
as String,paddingHorizontal: null == paddingHorizontal ? _self.paddingHorizontal : paddingHorizontal // ignore: cast_nullable_to_non_nullable
as double,justify: null == justify ? _self.justify : justify // ignore: cast_nullable_to_non_nullable
as bool,hyphenate: null == hyphenate ? _self.hyphenate : hyphenate // ignore: cast_nullable_to_non_nullable
as bool,chapterCount: null == chapterCount ? _self.chapterCount : chapterCount // ignore: cast_nullable_to_non_nullable
as int,chapterLengthsHash: null == chapterLengthsHash ? _self.chapterLengthsHash : chapterLengthsHash // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}

// dart format on
