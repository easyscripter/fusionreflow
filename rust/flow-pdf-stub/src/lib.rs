#![deny(missing_docs)]
//! Open-build stub for the closed `flow-pdf` converter crate.
//!
//! Mirrors the minimal public API used by `rust/bridge` so that the open
//! workspace compiles and tests `--features pdf` without the private
//! `fusionreflow-converter` repository.

use std::sync::Arc;

use flow_core::import::{CancelToken, Converter, ImportError, Progress, ReadSeek, SourceKind};
use flow_core::model::Book;

/// Stub layout model module matching `flow_pdf::layout`.
pub mod layout {
    /// Stub layout model that always refuses to load in the open build.
    #[derive(Debug, Default)]
    pub struct LayoutModel;

    impl LayoutModel {
        /// Stub loader: always returns an error because no ONNX runtime is linked.
        pub fn load_default(_model_bytes: &[u8]) -> Result<Self, String> {
            Err("PDF layout model is unavailable in open build".into())
        }
    }
}

/// Stub PDF converter that always returns [`ImportError::Unsupported`].
#[derive(Debug, Default, Clone)]
pub struct PdfConverter;

impl PdfConverter {
    /// Creates a new stub converter without a layout model.
    #[must_use]
    pub const fn new() -> Self {
        Self
    }

    /// Creates a new stub converter ignoring the provided model.
    #[must_use]
    pub fn with_model(_model: Arc<layout::LayoutModel>) -> Self {
        Self
    }
}

impl Converter for PdfConverter {
    fn convert(
        &self,
        _src: &mut dyn ReadSeek,
        _kind: SourceKind,
        _progress: &mut dyn FnMut(Progress),
        _cancel: &CancelToken,
    ) -> Result<Book, ImportError> {
        Err(ImportError::Unsupported(SourceKind::Pdf))
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn flow_pdf_stub_returns_unsupported_pdf() {
        let token = CancelToken::new();
        let mut src = std::io::Cursor::new(Vec::<u8>::new());
        let result = PdfConverter::new().convert(&mut src, SourceKind::Pdf, &mut |_| {}, &token);
        assert!(matches!(
            result,
            Err(ImportError::Unsupported(SourceKind::Pdf))
        ));
    }

    #[test]
    fn flow_pdf_stub_layout_model_rejects_load_and_with_model_works() {
        assert!(layout::LayoutModel::load_default(b"bad").is_err());
        let converter = PdfConverter::with_model(Arc::new(layout::LayoutModel));
        let token = CancelToken::new();
        let mut src = std::io::Cursor::new(Vec::<u8>::new());
        let result = converter.convert(&mut src, SourceKind::Pdf, &mut |_| {}, &token);
        assert!(matches!(
            result,
            Err(ImportError::Unsupported(SourceKind::Pdf))
        ));
    }
}
