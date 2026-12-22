//! Import of source files into the block format.
//!
//! `api` defines the contract every importer implements; [`StubConverter`]
//! is the placeholder used when no real converter is linked in.

mod api;
mod archive;
mod common;
mod entities;
mod epub;
mod fb2;
mod stub;
mod xml;

pub use api::{CancelToken, Converter, ImportError, Progress, ReadSeek, SourceKind, Stage};
pub use epub::{EpubConverter, EPUB_CONVERTER_VERSION};
pub use fb2::{Fb2Converter, FB2_CONVERTER_VERSION};
pub use stub::StubConverter;
