import 'dart:ui' as ui;

import 'package:flow_render/src/layout/flow_page.dart';
import 'package:flow_render/src/style/flow_style.dart';
import 'package:flow_render/src/widgets/flow_images.dart';
import 'package:flutter/rendering.dart';

/// Paints one [FlowPage] with the pictures of [images]; repaints when more of
/// them become ready.
class FlowPagePainter extends CustomPainter {
  const new({required this.page, required this.style, required this.images})
    : super(repaint: images);

  final FlowPage page;
  final FlowStyle style;
  final FlowImages images;

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()..color = style.mutedColor;
    final tintText =
        page.textColor != null && page.textColor != style.textColor;
    if (!tintText) {
      _paintAll(canvas, line);
      return;
    }
    // Single saveLayer for all text on the page while theme relayout is still
    // running, keeping images and rules untouched by the color filter.
    canvas.saveLayer(
      Offset.zero & size,
      Paint()..colorFilter = ColorFilter.mode(style.textColor, BlendMode.srcIn),
    );
    _paintTextOnly(canvas);
    canvas.restore();
    _paintNonTextOnly(canvas, line);
  }

  void _paintAll(Canvas canvas, Paint line) {
    FlowPageItem? previous;
    for (final item in page.items) {
      switch (item) {
        case FlowLineItem():
          _paintLineText(canvas, item);
          _paintLineImages(canvas, item);
        case FlowLabelItem():
          item.painter.paint(canvas, item.rect.topLeft);
        case FlowPictureItem():
          _paintPicture(canvas, item);
        case FlowRuleItem():
          canvas.drawRect(item.rect, line);
        case FlowRowItem():
          final joined = _rowsJoined(previous, item);
          _paintRowBorders(canvas, item, line, topBorder: !joined);
          _paintRowText(canvas, item);
          _paintRowImages(canvas, item);
      }
      previous = item;
    }
  }

  void _paintTextOnly(Canvas canvas) {
    for (final item in page.items) {
      switch (item) {
        case FlowLineItem():
          _paintLineText(canvas, item);
        case FlowLabelItem():
          item.painter.paint(canvas, item.rect.topLeft);
        case FlowRowItem():
          _paintRowText(canvas, item);
        case FlowPictureItem() || FlowRuleItem():
      }
    }
  }

  void _paintNonTextOnly(Canvas canvas, Paint line) {
    FlowPageItem? previous;
    for (final item in page.items) {
      switch (item) {
        case FlowLineItem():
          _paintLineImages(canvas, item);
        case FlowPictureItem():
          _paintPicture(canvas, item);
        case FlowRuleItem():
          canvas.drawRect(item.rect, line);
        case FlowRowItem():
          final joined = _rowsJoined(previous, item);
          _paintRowBorders(canvas, item, line, topBorder: !joined);
          _paintRowImages(canvas, item);
        case FlowLabelItem():
      }
      previous = item;
    }
  }

  bool _rowsJoined(FlowPageItem? previous, FlowRowItem item) =>
      previous is FlowRowItem &&
      (previous.rect.bottom - item.rect.top).abs() < 0.01;

  void _paintLineText(Canvas canvas, FlowLineItem item) {
    canvas
      ..save()
      ..translate(item.rect.left, item.rect.top);
    for (final run in item.runs) {
      run.painter.paint(canvas, run.offset);
    }
    canvas.restore();
  }

  void _paintLineImages(Canvas canvas, FlowLineItem item) {
    if (item.inlineImages.isEmpty) return;
    canvas
      ..save()
      ..translate(item.rect.left, item.rect.top);
    for (final inline in item.inlineImages) {
      final decoded = images[inline.bytes];
      if (decoded == null) continue;
      _drawImage(canvas, decoded, inline.box);
    }
    canvas.restore();
  }

  void _paintPicture(Canvas canvas, FlowPictureItem item) {
    final decoded = images[item.bytes];
    if (item.broken || decoded == null) {
      if (item.broken) {
        canvas.drawRect(
          item.rect.deflate(0.5),
          Paint()
            ..color = style.mutedColor
            ..style = PaintingStyle.stroke,
        );
      }
      return;
    }
    _drawImage(canvas, decoded, item.rect);
  }

  void _drawImage(Canvas canvas, ui.Image image, Rect target) =>
      // contain: a small picture grows to its place too.
      paintImage(
        canvas: canvas,
        rect: target,
        image: image,
        fit: BoxFit.contain,
      );

  void _paintRowBorders(
    Canvas canvas,
    FlowRowItem item,
    Paint line, {
    required bool topBorder,
  }) {
    final rect = item.rect;
    if (topBorder) {
      canvas.drawRect(
        Rect.fromLTRB(rect.left, rect.top, rect.right, rect.top + 1),
        line,
      );
    }
    canvas.drawRect(
      Rect.fromLTRB(rect.left, rect.bottom - 1, rect.right, rect.bottom),
      line,
    );
    for (final x in item.columnXs) {
      canvas.drawRect(Rect.fromLTRB(x, rect.top, x + 1, rect.bottom), line);
    }
  }

  void _paintRowText(Canvas canvas, FlowRowItem item) {
    for (final cell in item.cells) {
      cell.painter.paint(canvas, cell.rect.topLeft);
    }
  }

  void _paintRowImages(Canvas canvas, FlowRowItem item) {
    for (final cell in item.cells) {
      for (final inline in cell.inlineImages) {
        final decoded = images[inline.bytes];
        if (decoded == null) continue;
        _drawImage(canvas, decoded, inline.box.shift(cell.rect.topLeft));
      }
    }
  }

  @override
  bool shouldRepaint(FlowPagePainter oldDelegate) =>
      oldDelegate.page != page ||
      oldDelegate.style != style ||
      oldDelegate.images != images;
}
