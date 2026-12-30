// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'reader_settings_repository.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(readerSettingsRepository)
final readerSettingsRepositoryProvider = ReaderSettingsRepositoryProvider._();

final class ReaderSettingsRepositoryProvider
    extends
        $FunctionalProvider<
          ReaderSettingsRepository,
          ReaderSettingsRepository,
          ReaderSettingsRepository
        >
    with $Provider<ReaderSettingsRepository> {
  ReaderSettingsRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'readerSettingsRepositoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$readerSettingsRepositoryHash();

  @$internal
  @override
  $ProviderElement<ReaderSettingsRepository> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  ReaderSettingsRepository create(Ref ref) {
    return readerSettingsRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ReaderSettingsRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ReaderSettingsRepository>(value),
    );
  }
}

String _$readerSettingsRepositoryHash() =>
    r'd65b78b5e678379180b2166d641cfc0f91d23341';
