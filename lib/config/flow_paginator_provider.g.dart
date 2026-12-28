// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'flow_paginator_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Splits chapters into pages (replaceable in tests). Waits for scheduled
/// frames between slices so loading animations stay smooth while opening.

@ProviderFor(flowPaginator)
final flowPaginatorProvider = FlowPaginatorProvider._();

/// Splits chapters into pages (replaceable in tests). Waits for scheduled
/// frames between slices so loading animations stay smooth while opening.

final class FlowPaginatorProvider
    extends $FunctionalProvider<FlowPaginator, FlowPaginator, FlowPaginator>
    with $Provider<FlowPaginator> {
  /// Splits chapters into pages (replaceable in tests). Waits for scheduled
  /// frames between slices so loading animations stay smooth while opening.
  FlowPaginatorProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'flowPaginatorProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$flowPaginatorHash();

  @$internal
  @override
  $ProviderElement<FlowPaginator> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  FlowPaginator create(Ref ref) {
    return flowPaginator(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(FlowPaginator value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<FlowPaginator>(value),
    );
  }
}

String _$flowPaginatorHash() => r'fb47a112d29d58e21c3dc37b4c928535de0b3c06';

/// Pause function used between background page-counting chapters so active UI
/// frames stay smooth.

@ProviderFor(backgroundLayoutPause)
final backgroundLayoutPauseProvider = BackgroundLayoutPauseProvider._();

/// Pause function used between background page-counting chapters so active UI
/// frames stay smooth.

final class BackgroundLayoutPauseProvider
    extends
        $FunctionalProvider<
          Future<void> Function(),
          Future<void> Function(),
          Future<void> Function()
        >
    with $Provider<Future<void> Function()> {
  /// Pause function used between background page-counting chapters so active UI
  /// frames stay smooth.
  BackgroundLayoutPauseProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'backgroundLayoutPauseProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$backgroundLayoutPauseHash();

  @$internal
  @override
  $ProviderElement<Future<void> Function()> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  Future<void> Function() create(Ref ref) {
    return backgroundLayoutPause(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(Future<void> Function() value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<Future<void> Function()>(value),
    );
  }
}

String _$backgroundLayoutPauseHash() =>
    r'efd79e7b8ca35379b56ac7519f450ff00599204c';

/// Paginator for background page counting: yields to frames both between
/// chapters and inside each chapter.

@ProviderFor(backgroundFlowPaginator)
final backgroundFlowPaginatorProvider = BackgroundFlowPaginatorProvider._();

/// Paginator for background page counting: yields to frames both between
/// chapters and inside each chapter.

final class BackgroundFlowPaginatorProvider
    extends $FunctionalProvider<FlowPaginator, FlowPaginator, FlowPaginator>
    with $Provider<FlowPaginator> {
  /// Paginator for background page counting: yields to frames both between
  /// chapters and inside each chapter.
  BackgroundFlowPaginatorProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'backgroundFlowPaginatorProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$backgroundFlowPaginatorHash();

  @$internal
  @override
  $ProviderElement<FlowPaginator> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  FlowPaginator create(Ref ref) {
    return backgroundFlowPaginator(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(FlowPaginator value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<FlowPaginator>(value),
    );
  }
}

String _$backgroundFlowPaginatorHash() =>
    r'8ed8252a1b916fe70baf515ec17f193e6b661dc6';
