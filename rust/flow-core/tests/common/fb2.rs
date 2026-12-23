#![allow(dead_code)]
use base64::Engine as _;
use flow_core::import::{CancelToken, Converter, Fb2Converter, ImportError, Progress, SourceKind};
use flow_core::model::{Block, Book, Inline};
use std::io::{Cursor, Write};
use zip::write::SimpleFileOptions;

pub fn pixel_png_bytes() -> Vec<u8> {
    include_bytes!("../fixtures/epub/pixel.png").to_vec()
}

pub fn pixel_png_base64() -> String {
    base64::engine::general_purpose::STANDARD.encode(pixel_png_bytes())
}

pub fn zip_files(files: &[(&str, &[u8])]) -> Vec<u8> {
    let mut z = zip::ZipWriter::new(Cursor::new(Vec::new()));
    for (name, data) in files {
        z.start_file(*name, SimpleFileOptions::default())
            .expect("start zip entry");
        z.write_all(data).expect("write zip entry");
    }
    z.finish().expect("finish zip").into_inner()
}

pub fn import_fb2(bytes: &[u8]) -> Result<Book, ImportError> {
    Fb2Converter.convert(
        &mut Cursor::new(bytes.to_vec()),
        SourceKind::Fb2,
        &mut |_| {},
        &CancelToken::new(),
    )
}

pub fn import_fb2_zip(bytes: &[u8]) -> Result<Book, ImportError> {
    Fb2Converter.convert(
        &mut Cursor::new(bytes.to_vec()),
        SourceKind::Fb2Zip,
        &mut |_| {},
        &CancelToken::new(),
    )
}

pub fn import_with_progress(
    bytes: &[u8],
    kind: SourceKind,
    on_progress: &mut dyn FnMut(Progress),
    cancel: &CancelToken,
) -> Result<Book, ImportError> {
    Fb2Converter.convert(&mut Cursor::new(bytes.to_vec()), kind, on_progress, cancel)
}

pub fn plain_inlines(inlines: &[Inline]) -> String {
    let mut out = String::new();
    for inline in inlines {
        match inline {
            Inline::Text { text, .. } => out.push_str(text),
            Inline::Link { inlines, .. } => out.push_str(&plain_inlines(inlines)),
            Inline::NoteRef { label, .. } => out.push_str(label),
            Inline::Image { .. } => {}
        }
    }
    out
}

pub fn plain_block(block: &Block) -> String {
    match block {
        Block::Heading { inlines, .. }
        | Block::Paragraph { inlines }
        | Block::ListItem { inlines, .. } => plain_inlines(inlines),
        Block::Figure { caption, .. } => plain_inlines(caption),
        Block::Quote { blocks } | Block::Footnote { blocks, .. } => blocks
            .iter()
            .map(|n| plain_block(&n.block))
            .collect::<Vec<_>>()
            .join("\n"),
        Block::Code { lines } => lines.join("\n"),
        Block::Table(t) => t
            .rows
            .iter()
            .map(|r| {
                r.iter()
                    .map(|c| plain_inlines(c))
                    .collect::<Vec<_>>()
                    .join(" | ")
            })
            .collect::<Vec<_>>()
            .join("\n"),
        Block::Formula { .. } | Block::Separator | Block::FixedPage { .. } => String::new(),
    }
}
