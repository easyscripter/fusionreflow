//! FB2 and FB2.ZIP importer into blocks v1.
mod binary;
mod body;
mod draft;
mod encoding;
mod meta;
mod resolve;

use std::io::Read;

use quick_xml::events::Event;

use super::archive::{Archive, Limits};
use super::common::{archive_error, corrupted, hash_source, hyphenation_applies};
use super::xml::{attr, end_name, event_text, name, reader};
use super::{CancelToken, Converter, ImportError, Progress, ReadSeek, SourceKind, Stage};
use crate::model::{Book, Meta};
use crate::text::Hyphenator;
use binary::BinaryStore;
use body::BodyParser;
use encoding::decode_fb2_bytes;
use meta::MetaParser;

/// Converter version stored in imported FB2 books.
pub const FB2_CONVERTER_VERSION: &str = concat!("fb2/", env!("CARGO_PKG_VERSION"));

const TOTAL_STAGES: u32 = 3;

/// Imports FB2 and FB2.ZIP files into blocks v1.
pub struct Fb2Converter;

impl Converter for Fb2Converter {
    fn convert(
        &self,
        src: &mut dyn ReadSeek,
        kind: SourceKind,
        progress: &mut dyn FnMut(Progress),
        cancel: &CancelToken,
    ) -> Result<Book, ImportError> {
        self.convert_with(src, kind, progress, cancel, Limits::DEFAULT)
    }
}

impl Fb2Converter {
    /// [`Converter::convert`] with explicit size limits (small ones in tests).
    fn convert_with(
        &self,
        src: &mut dyn ReadSeek,
        kind: SourceKind,
        progress: &mut dyn FnMut(Progress),
        cancel: &CancelToken,
        limits: Limits,
    ) -> Result<Book, ImportError> {
        if !matches!(kind, SourceKind::Fb2 | SourceKind::Fb2Zip) {
            return Err(ImportError::Unsupported(kind));
        }
        if cancel.is_cancelled() {
            return Err(ImportError::Cancelled);
        }

        let source_hash = hash_source(src, "fb2")?;
        let raw_bytes = match kind {
            SourceKind::Fb2 => read_fb2_stream(src, limits.entry)?,
            SourceKind::Fb2Zip => read_fb2_from_zip(src, limits)?,
            _ => return Err(ImportError::Unsupported(kind)),
        };
        let xml_text = decode_fb2_bytes(&raw_bytes);
        progress(Progress {
            stage: Stage::Pages,
            done: 1,
            total: TOTAL_STAGES,
        });
        if cancel.is_cancelled() {
            return Err(ImportError::Cancelled);
        }

        let (fb2_meta, parsed, binaries) = parse_document(&xml_text, cancel)?;
        progress(Progress {
            stage: Stage::Pages,
            done: 2,
            total: TOTAL_STAGES,
        });
        if cancel.is_cancelled() {
            return Err(ImportError::Cancelled);
        }

        let hyphenator = if hyphenation_applies(fb2_meta.language.as_deref()) {
            Some(
                Hyphenator::new()
                    .map_err(|e| corrupted(format!("fb2: hyphenation dictionary: {e}")))?,
            )
        } else {
            None
        };
        let resolved = resolve::resolve(
            parsed,
            fb2_meta.cover_href.as_deref(),
            binaries,
            hyphenator.as_ref(),
        );
        if resolved.blocks.is_empty() {
            return Err(corrupted("fb2: no content"));
        }

        progress(Progress {
            stage: Stage::Pages,
            done: 3,
            total: TOTAL_STAGES,
        });

        Ok(Book {
            format_version: crate::FORMAT_VERSION,
            converter_version: FB2_CONVERTER_VERSION.to_owned(),
            source_hash,
            meta: Meta {
                title: fb2_meta.title,
                authors: fb2_meta.authors,
                language: fb2_meta.language,
                cover: resolved.cover,
                description: fb2_meta.description,
            },
            toc: resolved.toc,
            blocks: resolved.blocks,
            resources: resolved.resources,
        })
    }
}

fn read_fb2_stream(src: &mut dyn ReadSeek, max_bytes: u64) -> Result<Vec<u8>, ImportError> {
    let mut buf = Vec::new();
    src.take(max_bytes.saturating_add(1))
        .read_to_end(&mut buf)
        .map_err(|e| corrupted(format!("fb2: cannot read source: {e}")))?;
    let len = u64::try_from(buf.len()).unwrap_or(u64::MAX);
    if len > max_bytes {
        return Err(corrupted("fb2: file too large"));
    }
    Ok(buf)
}

fn read_fb2_from_zip(src: &mut dyn ReadSeek, limits: Limits) -> Result<Vec<u8>, ImportError> {
    let mut archive = Archive::open(src, limits).map_err(|e| archive_error("fb2", e))?;
    let mut candidates: Vec<String> = archive
        .file_names()
        .into_iter()
        .filter(|name| !is_ignored_zip_entry(name))
        .filter(|name| name.to_ascii_lowercase().ends_with(".fb2"))
        .map(str::to_owned)
        .collect();
    candidates.sort();
    let entry = candidates
        .into_iter()
        .next()
        .ok_or_else(|| corrupted("fb2: no .fb2 file in archive"))?;
    archive.read(&entry).map_err(|e| archive_error("fb2", e))
}

fn is_ignored_zip_entry(name: &str) -> bool {
    if name.starts_with("__MACOSX/") || name.contains("/__MACOSX/") {
        return true;
    }
    let base = name.rsplit('/').next().unwrap_or(name);
    base.starts_with("._")
}

enum TopState {
    Root,
    Description,
    Body,
    Binary {
        id: String,
        content_type: Option<String>,
        buf: String,
    },
}

fn parse_document(
    xml_text: &str,
    cancel: &CancelToken,
) -> Result<(meta::Fb2Meta, draft::ParsedBody, BinaryStore), ImportError> {
    let mut r = reader(xml_text, false);
    let mut seen_root = false;
    let mut state = TopState::Root;
    let mut meta_parser = MetaParser::default();
    let mut body_parser = BodyParser::new();
    let mut binaries = BinaryStore::new();

    loop {
        match r.read_event() {
            Ok(Event::Eof) | Err(_) => break,
            Ok(ev) => match &mut state {
                TopState::Root => {
                    if let Event::Start(e) = &ev {
                        let tag = name(e);
                        if !seen_root {
                            if tag == "fictionbook" {
                                seen_root = true;
                            }
                            continue;
                        }
                        match tag.as_str() {
                            "description" => state = TopState::Description,
                            "body" => {
                                let is_notes = attr(e, "name").is_some_and(|n| {
                                    let low = n.trim().to_ascii_lowercase();
                                    low == "notes" || low == "comments"
                                });
                                body_parser.start_body(is_notes);
                                state = TopState::Body;
                            }
                            "binary" => {
                                let id = attr(e, "id")
                                    .map(|s| s.trim().to_owned())
                                    .unwrap_or_default();
                                let content_type = attr(e, "content-type");
                                state = TopState::Binary {
                                    id,
                                    content_type,
                                    buf: String::new(),
                                };
                            }
                            _ => {}
                        }
                    }
                }
                TopState::Description => {
                    if matches!(&ev, Event::End(e) if end_name(e) == "description") {
                        state = TopState::Root;
                    } else {
                        meta_parser.on_event(&ev);
                    }
                }
                TopState::Body => {
                    if matches!(&ev, Event::End(e) if end_name(e) == "body") {
                        body_parser.finish_body();
                        state = TopState::Root;
                    } else {
                        if matches!(&ev, Event::Start(e) if name(e) == "section")
                            && body_parser.at_top_level_section()
                            && cancel.is_cancelled()
                        {
                            return Err(ImportError::Cancelled);
                        }
                        body_parser.on_event(&ev);
                    }
                }
                TopState::Binary {
                    id,
                    content_type,
                    buf,
                } => {
                    if matches!(&ev, Event::End(e) if end_name(e) == "binary") {
                        let id = std::mem::take(id);
                        let content_type = content_type.take();
                        let raw = std::mem::take(buf);
                        binaries.insert(id, content_type, raw);
                        state = TopState::Root;
                    } else if let Some(t) = event_text(&ev) {
                        buf.push_str(&t);
                    }
                }
            },
        }
    }

    Ok((meta_parser.meta, body_parser.into_parsed(), binaries))
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::io::{Cursor, Write};
    use zip::write::SimpleFileOptions;

    #[test]
    fn oversized_fb2_rejected() {
        let xml = b"<FictionBook><body><section><p>0123456789</p></section></body></FictionBook>";
        let limits = Limits {
            entry: 20,
            ..Limits::DEFAULT
        };
        let err = Fb2Converter
            .convert_with(
                &mut Cursor::new(xml.to_vec()),
                SourceKind::Fb2,
                &mut |_| {},
                &CancelToken::new(),
                limits,
            )
            .expect_err("must reject oversized fb2");
        assert_eq!(err, corrupted("fb2: file too large"));
    }

    #[test]
    fn oversized_fb2_zip_entry_rejected() {
        let xml = b"<FictionBook><body><section><p>0123456789</p></section></body></FictionBook>";
        let mut z = zip::ZipWriter::new(Cursor::new(Vec::new()));
        z.start_file("book.fb2", SimpleFileOptions::default())
            .expect("start");
        z.write_all(xml).expect("write");
        let bytes = z.finish().expect("finish").into_inner();
        let limits = Limits {
            entry: 20,
            ..Limits::DEFAULT
        };
        let err = Fb2Converter
            .convert_with(
                &mut Cursor::new(bytes),
                SourceKind::Fb2Zip,
                &mut |_| {},
                &CancelToken::new(),
                limits,
            )
            .expect_err("must reject oversized entry");
        assert_eq!(err, corrupted("fb2: entry too large"));
    }
}
