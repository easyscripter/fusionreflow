// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'background_processing_service.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Provides the [BackgroundProcessingService].

@ProviderFor(backgroundProcessingService)
final backgroundProcessingServiceProvider =
    BackgroundProcessingServiceProvider._();

/// Provides the [BackgroundProcessingService].

final class BackgroundProcessingServiceProvider
    extends
        $FunctionalProvider<
          BackgroundProcessingService,
          BackgroundProcessingService,
          BackgroundProcessingService
        >
    with $Provider<BackgroundProcessingService> {
  /// Provides the [BackgroundProcessingService].
  BackgroundProcessingServiceProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'backgroundProcessingServiceProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$backgroundProcessingServiceHash();

  @$internal
  @override
  $ProviderElement<BackgroundProcessingService> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  BackgroundProcessingService create(Ref ref) {
    return backgroundProcessingService(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(BackgroundProcessingService value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<BackgroundProcessingService>(value),
    );
  }
}

String _$backgroundProcessingServiceHash() =>
    r'a29b2c34f5096fb31d59315d03e0f9a17865afc6';
