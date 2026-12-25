// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'page_count_repository.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Provides the persistent [PageCountRepository].

@ProviderFor(pageCountRepository)
final pageCountRepositoryProvider = PageCountRepositoryProvider._();

/// Provides the persistent [PageCountRepository].

final class PageCountRepositoryProvider
    extends
        $FunctionalProvider<
          PageCountRepository,
          PageCountRepository,
          PageCountRepository
        >
    with $Provider<PageCountRepository> {
  /// Provides the persistent [PageCountRepository].
  PageCountRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'pageCountRepositoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$pageCountRepositoryHash();

  @$internal
  @override
  $ProviderElement<PageCountRepository> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  PageCountRepository create(Ref ref) {
    return pageCountRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(PageCountRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<PageCountRepository>(value),
    );
  }
}

String _$pageCountRepositoryHash() =>
    r'55b6dd19c48c9bfd3e72f57201b56fd4ebc84746';
