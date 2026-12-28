import 'dart:ui' show Size;

import 'package:flow_render/flow_render.dart';
import 'package:freezed_annotation/freezed_annotation.dart' show immutable;
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'reader_layout_snapshot.g.dart';

/// Last known reader viewport and text style so background page counting can
/// start after import even when `LibraryScreen` is not mounted.
@immutable
class ReaderLayoutSnapshot {
  /// Creates a snapshot.
  const new({required this.viewport, required this.style});

  /// Available text viewport size.
  final Size viewport;

  /// Active render style.
  final FlowStyle style;

  @override
  bool operator ==(Object other) =>
      other is ReaderLayoutSnapshot &&
      other.viewport == viewport &&
      other.style == style;

  @override
  int get hashCode => Object.hash(viewport, style);
}

/// Holds the latest [ReaderLayoutSnapshot] reported by the UI.
@Riverpod(keepAlive: true)
class ReaderLayoutSnapshotNotifier extends _$ReaderLayoutSnapshotNotifier {
  @override
  ReaderLayoutSnapshot? build() => null;

  /// Updates the snapshot if changed.
  void update(Size viewport, FlowStyle style) {
    final next = ReaderLayoutSnapshot(viewport: viewport, style: style);
    if (state != next) state = next;
  }
}
