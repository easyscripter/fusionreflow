// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'page_count_queue_view_model.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Keeps a sequential background queue that counts exact pages per chapter
/// for books and persists results to [PageCountRepository].

@ProviderFor(PageCountQueueViewModel)
final pageCountQueueViewModelProvider = PageCountQueueViewModelProvider._();

/// Keeps a sequential background queue that counts exact pages per chapter
/// for books and persists results to [PageCountRepository].
final class PageCountQueueViewModelProvider
    extends
        $NotifierProvider<
          PageCountQueueViewModel,
          Map<String, PageCountTaskStatus>
        > {
  /// Keeps a sequential background queue that counts exact pages per chapter
  /// for books and persists results to [PageCountRepository].
  PageCountQueueViewModelProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'pageCountQueueViewModelProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$pageCountQueueViewModelHash();

  @$internal
  @override
  PageCountQueueViewModel create() => PageCountQueueViewModel();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(Map<String, PageCountTaskStatus> value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<Map<String, PageCountTaskStatus>>(
        value,
      ),
    );
  }
}

String _$pageCountQueueViewModelHash() =>
    r'0be2f0c26908d7201df49dc6ad4d1da394113c72';

/// Keeps a sequential background queue that counts exact pages per chapter
/// for books and persists results to [PageCountRepository].

abstract class _$PageCountQueueViewModel
    extends $Notifier<Map<String, PageCountTaskStatus>> {
  Map<String, PageCountTaskStatus> build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref =
        this.ref
            as $Ref<
              Map<String, PageCountTaskStatus>,
              Map<String, PageCountTaskStatus>
            >;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<
                Map<String, PageCountTaskStatus>,
                Map<String, PageCountTaskStatus>
              >,
              Map<String, PageCountTaskStatus>,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
