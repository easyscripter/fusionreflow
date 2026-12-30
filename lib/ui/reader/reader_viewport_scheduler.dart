import 'dart:async';
import 'dart:ui' show Size;

import 'package:flow_render/flow_render.dart';
import 'package:fusionreflow/ui/reader/reader_page_metrics.dart';

/// Coordinates viewport/style dispatch to the reader view model.
///
/// Rapid layout-affecting changes at the same window size are debounced by
/// [debounceDuration]; theme-only changes, the first layout, and window resizes
/// dispatch immediately. Call [flush] when closing the settings overlay so any
/// pending change applies right away.
class ReaderViewportScheduler {
  new({
    required this.onDispatch,
    required this.onRelayoutingChanged,
    this.debounceDuration = const Duration(milliseconds: 150),
  });

  final Future<void> Function(Size size, FlowStyle style) onDispatch;
  final void Function({required bool isRelayouting}) onRelayoutingChanged;
  final Duration debounceDuration;

  Size? _requestedSize;
  FlowStyle? _requestedStyle;
  Size? _pendingSize;
  FlowStyle? _pendingStyle;
  Timer? _debounce;
  int _token = 0;
  bool _dispatchInFlight = false;
  bool _isRelayouting = false;
  bool _disposed = false;

  bool get isRelayouting => _isRelayouting;

  void _setRelayouting({required bool value}) {
    if (_disposed || _isRelayouting == value) return;
    _isRelayouting = value;
    onRelayoutingChanged(isRelayouting: value);
  }

  void _dispatch(Size size, FlowStyle style) {
    if (_disposed) return;
    _requestedSize = size;
    _requestedStyle = style;
    final token = ++_token;
    _dispatchInFlight = true;
    _setRelayouting(value: true);
    unawaited(
      onDispatch(size, style).whenComplete(() {
        if (!_disposed && token == _token) {
          _dispatchInFlight = false;
          if (_debounce == null) _setRelayouting(value: false);
        }
      }),
    );
  }

  void _cancelPending() {
    _debounce?.cancel();
    _debounce = null;
    _pendingSize = null;
    _pendingStyle = null;
  }

  /// Schedules a viewport/style update, debouncing rapid layout changes.
  ///
  /// When [scheduleImmediate] is provided, immediate dispatches run inside it
  /// (for example `WidgetsBinding.instance.addPostFrameCallback` from `build`).
  void report(
    Size size,
    FlowStyle style, {
    void Function(void Function() callback)? scheduleImmediate,
  }) {
    if (_disposed) return;
    final prevSize = _requestedSize;
    final prevStyle = _requestedStyle;
    // Do not reset the debounce timer when rebuilt with the same pending value.
    if (size == _pendingSize && style == _pendingStyle) return;
    if (size == prevSize && style == prevStyle) {
      if (_pendingStyle != null) {
        // User returned to the currently rendered layout before debounce fired.
        _cancelPending();
        if (!_dispatchInFlight) {
          if (scheduleImmediate != null) {
            scheduleImmediate(() {
              if (!_disposed && !_dispatchInFlight && _pendingStyle == null) {
                _setRelayouting(value: false);
              }
            });
          } else {
            _setRelayouting(value: false);
          }
        }
      }
      return;
    }
    final shouldDebounce =
        prevSize != null &&
        prevStyle != null &&
        prevSize == size &&
        !isFlowLayoutEqual(prevStyle, style);
    if (!shouldDebounce) {
      _cancelPending();
      _requestedSize = size;
      _requestedStyle = style;
      if (scheduleImmediate != null) {
        scheduleImmediate(() => _dispatch(size, style));
      } else {
        _dispatch(size, style);
      }
      return;
    }
    _pendingSize = size;
    _pendingStyle = style;
    if (scheduleImmediate != null) {
      scheduleImmediate(() {
        if (!_disposed && _pendingStyle != null) {
          _setRelayouting(value: true);
        }
      });
    } else {
      _setRelayouting(value: true);
    }
    _debounce?.cancel();
    _debounce = Timer(debounceDuration, flush);
  }

  /// Immediately dispatches any pending debounced update.
  void flush() {
    final size = _pendingSize;
    final style = _pendingStyle;
    _cancelPending();
    if (size != null && style != null && !_disposed) {
      _dispatch(size, style);
    }
  }

  void dispose() {
    _disposed = true;
    _cancelPending();
  }
}
