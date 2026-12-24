import 'dart:io';

import 'package:flutter/material.dart';
import 'package:fusionreflow/ui/core/theme/app_dimens.dart';
import 'package:fusionreflow/ui/core/theme/app_text_theme.dart';

/// Обложка книги 2:3: картинка по [coverPath] или цветная заглушка из палитры.
class BookCover extends StatelessWidget {
  /// Creates the cover; [title] is already the text to show in the placeholder.
  const new({
    required this.title,
    required this.color,
    this.author,
    this.coverPath,
    this.showPlaceholderText = true,
    this.cacheWidth = defaultCacheWidth,
    this.child,
    super.key,
  });

  /// Default decode width in physical pixels to keep image cache memory
  /// bounded.
  static const int defaultCacheWidth = 360;

  final String title;
  final String? author;
  final Color color;

  /// Local file path to the cached cover image; null shows the placeholder.
  final String? coverPath;

  /// Whether the colored placeholder displays [author] and [title].
  final bool showPlaceholderText;

  /// Decode width passed to [Image.file].
  final int? cacheWidth;

  /// Поверх обложки (затемнение и прогресс импорта).
  final Widget? child;

  Widget _placeholder(TextTheme text) {
    if (!showPlaceholderText) return ColoredBox(color: color);
    final authorText = author;
    return ColoredBox(
      color: color,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.s8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (authorText != null)
              Text(
                authorText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: text.labelSmall?.copyWith(color: Colors.white70),
              ),
            // Expanded + Align: название прижато к низу, а на маленькой
            // обложке сжимается, а не вылезает за край.
            Expanded(
              child: Align(
                alignment: Alignment.bottomLeft,
                child: Text(
                  title,
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                  style: text.titleSmall?.copyWith(
                    color: Colors.white,
                    fontFamily: AppFonts.book,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final path = coverPath;
    return AspectRatio(
      aspectRatio: 2 / 3,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.cover),
        child: ColoredBox(
          color: color,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (path != null)
                Image.file(
                  File(path),
                  fit: BoxFit.cover,
                  cacheWidth: cacheWidth,
                  errorBuilder: (_, _, _) => _placeholder(text),
                )
              else
                _placeholder(text),
              ?child,
            ],
          ),
        ),
      ),
    );
  }
}
