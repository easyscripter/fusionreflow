// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'reader_layout_snapshot.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Holds the latest [ReaderLayoutSnapshot] reported by the UI.

@ProviderFor(ReaderLayoutSnapshotNotifier)
final readerLayoutSnapshotProvider = ReaderLayoutSnapshotNotifierProvider._();

/// Holds the latest [ReaderLayoutSnapshot] reported by the UI.
final class ReaderLayoutSnapshotNotifierProvider
    extends
        $NotifierProvider<ReaderLayoutSnapshotNotifier, ReaderLayoutSnapshot?> {
  /// Holds the latest [ReaderLayoutSnapshot] reported by the UI.
  ReaderLayoutSnapshotNotifierProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'readerLayoutSnapshotProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$readerLayoutSnapshotNotifierHash();

  @$internal
  @override
  ReaderLayoutSnapshotNotifier create() => ReaderLayoutSnapshotNotifier();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ReaderLayoutSnapshot? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ReaderLayoutSnapshot?>(value),
    );
  }
}

String _$readerLayoutSnapshotNotifierHash() =>
    r'1a21615b6b0696e5b98f8aca18658a92b80396b9';

/// Holds the latest [ReaderLayoutSnapshot] reported by the UI.

abstract class _$ReaderLayoutSnapshotNotifier
    extends $Notifier<ReaderLayoutSnapshot?> {
  ReaderLayoutSnapshot? build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<ReaderLayoutSnapshot?, ReaderLayoutSnapshot?>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<ReaderLayoutSnapshot?, ReaderLayoutSnapshot?>,
              ReaderLayoutSnapshot?,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
