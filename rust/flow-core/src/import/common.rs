//! Shared helpers for importers (`epub`, `fb2`).
use std::io::SeekFrom;

use sha2::{Digest, Sha256};

use super::archive::ArchiveError;
use super::{ImportError, ReadSeek};
use crate::model::{Block, BlockNode, Inline, Style};
use crate::text::Hyphenator;

/// Builds `ImportError::Corrupted` from a message.
pub(super) fn corrupted(msg: impl Into<String>) -> ImportError {
    ImportError::Corrupted(msg.into())
}

/// Converts an archive error into `ImportError::Corrupted` with format `prefix`.
pub(super) fn archive_error(prefix: &str, e: ArchiveError) -> ImportError {
    corrupted(match e {
        ArchiveError::NotZip(m) => format!("{prefix}: not a zip archive: {m}"),
        ArchiveError::TooManyEntries => format!("{prefix}: too many entries"),
        ArchiveError::Missing => format!("{prefix}: missing entry"),
        ArchiveError::EntryTooLarge => format!("{prefix}: entry too large"),
        ArchiveError::TotalTooLarge => format!("{prefix}: too large"),
        ArchiveError::Damaged(m) => format!("{prefix}: damaged entry: {m}"),
    })
}

/// Computes lowercase hex SHA-256 of the entire `src` stream and rewinds it to 0.
pub(super) fn hash_source(src: &mut dyn ReadSeek, prefix: &str) -> Result<String, ImportError> {
    let io = |e: std::io::Error| corrupted(format!("{prefix}: cannot read source: {e}"));
    src.seek(SeekFrom::Start(0)).map_err(io)?;
    let mut hasher = Sha256::new();
    let mut buf = vec![0u8; 64 * 1024];
    loop {
        let n = src.read(&mut buf).map_err(io)?;
        let Some(chunk) = buf.get(..n).filter(|c| !c.is_empty()) else {
            break;
        };
        hasher.update(chunk);
    }
    src.seek(SeekFrom::Start(0)).map_err(io)?;
    Ok(hasher
        .finalize()
        .iter()
        .map(|b| format!("{b:02x}"))
        .collect())
}

/// Infers an image MIME type from a filename or id extension.
pub(super) fn mime_by_extension(name: &str) -> Option<&'static str> {
    let ext = name.rsplit_once('.')?.1.to_ascii_lowercase();
    Some(match ext.as_str() {
        "png" => "image/png",
        "jpg" | "jpeg" => "image/jpeg",
        "gif" => "image/gif",
        "webp" => "image/webp",
        "svg" => "image/svg+xml",
        _ => return None,
    })
}

/// Whether the built-in hyphenation dictionaries (`ru` / `en`) apply to `language`.
pub(super) fn hyphenation_applies(language: Option<&str>) -> bool {
    language.is_none_or(|l| {
        let l = l.to_lowercase();
        l.starts_with("ru") || l.starts_with("en")
    })
}

/// Whether `href` uses an allowed external scheme (`http:`, `https:`, `mailto:`).
pub(super) fn is_external_url(href: &str) -> bool {
    let lower = href.trim().to_ascii_lowercase();
    lower.starts_with("http://") || lower.starts_with("https://") || lower.starts_with("mailto:")
}

/// Appends styled text to `inlines`, merging with the previous `Inline::Text` when styles match.
pub(super) fn push_text(inlines: &mut Vec<Inline>, text: &str, style: Style) {
    if text.is_empty() {
        return;
    }
    if let Some(Inline::Text {
        text: prev,
        style: prev_style,
    }) = inlines.last_mut()
    {
        if *prev_style == style {
            prev.push_str(text);
            return;
        }
    }
    inlines.push(Inline::Text {
        text: text.to_owned(),
        style,
    });
}

/// Applies `hyphenator` to every non-code text run in `blocks`.
pub(super) fn hyphenate_blocks(blocks: &mut [BlockNode], hyphenator: &Hyphenator) {
    for node in blocks {
        match &mut node.block {
            Block::Heading { inlines, .. }
            | Block::Paragraph { inlines }
            | Block::ListItem { inlines, .. } => hyphenate_inlines(inlines, hyphenator),
            Block::Figure { caption, .. } => hyphenate_inlines(caption, hyphenator),
            Block::Quote { blocks } | Block::Footnote { blocks, .. } => {
                hyphenate_blocks(blocks, hyphenator);
            }
            Block::Table(table) => {
                for row in &mut table.rows {
                    for cell in row {
                        hyphenate_inlines(cell, hyphenator);
                    }
                }
            }
            Block::Code { .. }
            | Block::Formula { .. }
            | Block::Separator
            | Block::FixedPage { .. } => {}
        }
    }
}

/// Applies `hyphenator` to non-code text runs inside `inlines` (leaving `NoteRef::label` intact).
pub(super) fn hyphenate_inlines(inlines: &mut [Inline], hyphenator: &Hyphenator) {
    for inline in inlines {
        match inline {
            Inline::Text { text, style } if !style.code => {
                *text = hyphenator.hyphenate(text);
            }
            Inline::Link { inlines, .. } => hyphenate_inlines(inlines, hyphenator),
            Inline::Text { .. } | Inline::NoteRef { .. } | Inline::Image { .. } => {}
        }
    }
}
