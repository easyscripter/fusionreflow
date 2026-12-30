// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'reader_settings_view_model.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Manages the active [ReaderSettings] with optimistic updates and persistence.

@ProviderFor(ReaderSettingsViewModel)
final readerSettingsViewModelProvider = ReaderSettingsViewModelProvider._();

/// Manages the active [ReaderSettings] with optimistic updates and persistence.
final class ReaderSettingsViewModelProvider
    extends $AsyncNotifierProvider<ReaderSettingsViewModel, ReaderSettings> {
  /// Manages the active [ReaderSettings] with optimistic updates and persistence.
  ReaderSettingsViewModelProvider._()
    : super(
        from: null,
        argument: null,
        retry: noRetry,
        name: r'readerSettingsViewModelProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$readerSettingsViewModelHash();

  @$internal
  @override
  ReaderSettingsViewModel create() => ReaderSettingsViewModel();
}

String _$readerSettingsViewModelHash() =>
    r'36d5f0f733beca6101c3f2b605a54df5661c5461';

/// Manages the active [ReaderSettings] with optimistic updates and persistence.

abstract class _$ReaderSettingsViewModel
    extends $AsyncNotifier<ReaderSettings> {
  FutureOr<ReaderSettings> build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<AsyncValue<ReaderSettings>, ReaderSettings>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<AsyncValue<ReaderSettings>, ReaderSettings>,
              AsyncValue<ReaderSettings>,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
