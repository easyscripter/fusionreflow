import 'package:flow_render/flow_render.dart';
import 'package:flutter/scheduler.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'flow_paginator_provider.g.dart';

/// Yields between layout slices: when a frame is scheduled, waits for it to
/// finish so loading spinners and active reading stay smooth; otherwise yields
/// one event-loop turn.
Future<void> _yieldForFrame() async {
  final binding = SchedulerBinding.instance;
  if (binding.hasScheduledFrame ||
      binding.schedulerPhase != SchedulerPhase.idle) {
    await binding.endOfFrame;
    return;
  }
  await yieldToEventLoop();
}

/// Splits chapters into pages (replaceable in tests). Waits for scheduled
/// frames between slices so loading animations stay smooth while opening.
@Riverpod(keepAlive: true)
FlowPaginator flowPaginator(Ref ref) =>
    const FlowPaginator(pause: _yieldForFrame);

/// Pause function used between background page-counting chapters so active UI
/// frames stay smooth.
@Riverpod(keepAlive: true)
Future<void> Function() backgroundLayoutPause(Ref ref) => _yieldForFrame;

/// Paginator for background page counting: yields to frames both between
/// chapters and inside each chapter.
@Riverpod(keepAlive: true)
FlowPaginator backgroundFlowPaginator(Ref ref) =>
    FlowPaginator(pause: ref.watch(backgroundLayoutPauseProvider));
