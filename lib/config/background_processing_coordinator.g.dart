// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'background_processing_coordinator.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Injectable clock for throttling tests.

@ProviderFor(backgroundClock)
final backgroundClockProvider = BackgroundClockProvider._();

/// Injectable clock for throttling tests.

final class BackgroundClockProvider
    extends
        $FunctionalProvider<
          DateTime Function(),
          DateTime Function(),
          DateTime Function()
        >
    with $Provider<DateTime Function()> {
  /// Injectable clock for throttling tests.
  BackgroundClockProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'backgroundClockProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$backgroundClockHash();

  @$internal
  @override
  $ProviderElement<DateTime Function()> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  DateTime Function() create(Ref ref) {
    return backgroundClock(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(DateTime Function() value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<DateTime Function()>(value),
    );
  }
}

String _$backgroundClockHash() => r'9a62c9e9c29b8e99a4de7aaf27b9c55a8b4426da';

/// Coordinates conversion, automatic background page counting, Android
/// foreground-service notifications, cancel actions, and notification taps.

@ProviderFor(BackgroundProcessingCoordinator)
final backgroundProcessingCoordinatorProvider =
    BackgroundProcessingCoordinatorProvider._();

/// Coordinates conversion, automatic background page counting, Android
/// foreground-service notifications, cancel actions, and notification taps.
final class BackgroundProcessingCoordinatorProvider
    extends $NotifierProvider<BackgroundProcessingCoordinator, void> {
  /// Coordinates conversion, automatic background page counting, Android
  /// foreground-service notifications, cancel actions, and notification taps.
  BackgroundProcessingCoordinatorProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'backgroundProcessingCoordinatorProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$backgroundProcessingCoordinatorHash();

  @$internal
  @override
  BackgroundProcessingCoordinator create() => BackgroundProcessingCoordinator();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(void value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<void>(value),
    );
  }
}

String _$backgroundProcessingCoordinatorHash() =>
    r'c7a91b54e68d0d7a4fe0757a6058b554d9d4e6e9';

/// Coordinates conversion, automatic background page counting, Android
/// foreground-service notifications, cancel actions, and notification taps.

abstract class _$BackgroundProcessingCoordinator extends $Notifier<void> {
  void build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<void, void>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<void, void>,
              void,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
