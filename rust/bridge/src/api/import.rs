//! Import API exposed to Dart. The source arrives only as a file descriptor.
//!
//! Design: `SourceKind`, `Stage`, `Progress` and `ImportError` are mirrored from
//! `flow_core::import` (small, flat types). `ImportEvent::Done` carries the book
//! as CBOR bytes (`flow_core::encode`) instead of mirroring the whole `Book`
//! tree; Dart decodes lazily or hands the bytes on.

use std::collections::HashMap;
use std::panic::AssertUnwindSafe;
use std::sync::atomic::{AtomicI64, Ordering};
use std::sync::{LazyLock, Mutex};

#[cfg(not(feature = "pdf"))]
use flow_core::import::StubConverter;
use flow_core::import::{CancelToken, Converter, EpubConverter, Fb2Converter, ReadSeek};
pub use flow_core::import::{ImportError, Progress, SourceKind, Stage};
use flutter_rust_bridge::frb;

use crate::frb_generated::StreamSink;

#[cfg(feature = "pdf")]
static PDF_MODEL: std::sync::OnceLock<std::sync::Arc<flow_pdf::layout::LayoutModel>> =
    std::sync::OnceLock::new();

#[frb(mirror(SourceKind))]
pub enum _SourceKind {
    Pdf,
    Epub,
    Fb2,
    Fb2Zip,
}

#[frb(mirror(Stage))]
pub enum _Stage {
    Sampling,
    Pages,
    Assembling,
}

#[frb(mirror(Progress))]
pub struct _Progress {
    pub stage: Stage,
    pub done: u32,
    pub total: u32,
}

#[frb(mirror(ImportError))]
pub enum _ImportError {
    NoTextLayer,
    Corrupted(String),
    OutOfMemory,
    Unsupported(SourceKind),
    Cancelled,
}

pub enum ImportEvent {
    Started(i64),
    Progress(Progress),
    /// CBOR-encoded `Book` (`flow_core::encode`).
    Done(Vec<u8>),
    Failed(ImportError),
}

static NEXT_JOB: AtomicI64 = AtomicI64::new(1);
static JOBS: LazyLock<Mutex<HashMap<i64, CancelToken>>> =
    LazyLock::new(|| Mutex::new(HashMap::new()));

/// Returns `true` only when built with the real closed PDF converter.
#[frb(sync)]
pub fn pdf_supported() -> bool {
    cfg!(all(feature = "pdf", pdf_real))
}

/// Lowers the calling thread's scheduling priority on Android to
/// `THREAD_PRIORITY_BACKGROUND` (nice +10) so background conversion and any
/// child threads it spawns do not starve the UI and raster threads.
#[cfg(target_os = "android")]
fn lower_current_thread_priority() {
    const PRIO_PROCESS: i32 = 0;
    const THREAD_PRIORITY_BACKGROUND: i32 = 10;
    unsafe extern "C" {
        fn setpriority(which: i32, who: u32, prio: i32) -> i32;
    }
    // SAFETY: `setpriority(PRIO_PROCESS, 0, prio)` is a standard POSIX/Bionic
    // call that adjusts only the calling thread's nice value on Android.
    let _ = unsafe { setpriority(PRIO_PROCESS, 0, THREAD_PRIORITY_BACKGROUND) };
}

#[cfg(not(target_os = "android"))]
fn lower_current_thread_priority() {}

/// Lazily loads the PDF layout model once into memory.
///
/// Subsequent calls are no-ops once loaded. In the open build without the
/// `pdf` feature this returns `Ok(())` without retaining the bytes.
pub fn init_pdf_model(bytes: Vec<u8>) -> Result<(), String> {
    #[cfg(feature = "pdf")]
    {
        if PDF_MODEL.get().is_some() {
            return Ok(());
        }
        // Load on a dedicated low-priority thread so ONNX Runtime's worker
        // pool inherits background priority without altering FRB's pool.
        let model = std::thread::spawn(move || {
            lower_current_thread_priority();
            flow_pdf::layout::LayoutModel::load_default(&bytes).map_err(|e| e.to_string())
        })
        .join()
        .map_err(|_| "internal error: pdf model loader panicked".to_string())??;
        let _ = PDF_MODEL.set(std::sync::Arc::new(model));
        Ok(())
    }
    #[cfg(not(feature = "pdf"))]
    {
        let _ = bytes;
        Ok(())
    }
}

/// Chooses the converter for a source kind. EPUB is imported by
/// [`EpubConverter`], FB2 / FB2.ZIP by [`Fb2Converter`], and PDF by
/// `flow_pdf::PdfConverter` when built with the `pdf` feature.
pub(crate) fn converter_for(kind: SourceKind) -> Box<dyn Converter> {
    match kind {
        SourceKind::Epub => Box::new(EpubConverter),
        SourceKind::Fb2 | SourceKind::Fb2Zip => Box::new(Fb2Converter),
        #[cfg(feature = "pdf")]
        SourceKind::Pdf => {
            if let Some(model) = PDF_MODEL.get() {
                Box::new(flow_pdf::PdfConverter::with_model(std::sync::Arc::clone(
                    model,
                )))
            } else {
                Box::new(flow_pdf::PdfConverter::new())
            }
        }
        #[cfg(not(feature = "pdf"))]
        SourceKind::Pdf => Box::new(StubConverter),
    }
}

#[cfg(unix)]
fn source_from_fd(fd: i32) -> Result<Box<dyn ReadSeek>, ImportError> {
    use std::os::unix::io::FromRawFd;
    if fd < 0 {
        return Err(ImportError::Corrupted("invalid file descriptor".into()));
    }
    // SAFETY: the caller transfers ownership of `fd`; we close it on drop.
    Ok(Box::new(unsafe { std::fs::File::from_raw_fd(fd) }))
}

#[cfg(not(unix))]
fn source_from_fd(_fd: i32) -> Result<Box<dyn ReadSeek>, ImportError> {
    Err(ImportError::Corrupted(
        "file descriptors are unsupported on this platform".into(),
    ))
}

/// Runs one import job to completion: always removes the registry entry and
/// emits exactly one terminal event (`Done` or `Failed`), even if the
/// converter panics.
fn run_job(
    job_id: i64,
    converter: &dyn Converter,
    source: Result<Box<dyn ReadSeek>, ImportError>,
    kind: SourceKind,
    token: &CancelToken,
    emit: &mut dyn FnMut(ImportEvent),
) {
    let result = match source {
        Err(e) => Err(e),
        Ok(mut src) => {
            let outcome = std::panic::catch_unwind(AssertUnwindSafe(|| {
                let mut on_progress = |p: Progress| emit(ImportEvent::Progress(p));
                converter.convert(&mut *src, kind, &mut on_progress, token)
            }));
            match outcome {
                Ok(r) => r.and_then(|book| {
                    flow_core::encode(&book)
                        .map_err(|e| ImportError::Corrupted(format!("cannot encode book: {e}")))
                }),
                Err(_) => Err(ImportError::Corrupted(
                    "internal error: converter panicked".into(),
                )),
            }
        }
    };
    JOBS.lock()
        .unwrap_or_else(|e| e.into_inner())
        .remove(&job_id);
    emit(match result {
        Ok(bytes) => ImportEvent::Done(bytes),
        Err(e) => ImportEvent::Failed(e),
    });
}

/// Starts an import on a background thread. Rust takes ownership of `fd` and
/// closes it. The first event is `Started(jobId)`; the stream ends after
/// `Done` or `Failed`.
pub fn import_book(fd: i32, kind: SourceKind, sink: StreamSink<ImportEvent>) {
    let job_id = NEXT_JOB.fetch_add(1, Ordering::SeqCst);
    let token = CancelToken::new();
    JOBS.lock()
        .unwrap_or_else(|e| e.into_inner())
        .insert(job_id, token.clone());
    // Take ownership of the fd before spawning so it is closed on every path.
    let source = source_from_fd(fd);
    let _ = sink.add(ImportEvent::Started(job_id));
    std::thread::spawn(move || {
        lower_current_thread_priority();
        let converter = converter_for(kind);
        run_job(job_id, &*converter, source, kind, &token, &mut |e| {
            let _ = sink.add(e);
        });
    });
}

/// Requests cancellation of a running import. Unknown ids are ignored.
pub fn cancel_import(job_id: i64) {
    if let Some(t) = JOBS.lock().unwrap_or_else(|e| e.into_inner()).get(&job_id) {
        t.cancel();
    }
}

fn open_fd_guarded(path: &str, debug: bool) -> Result<i32, String> {
    if !debug {
        return Err("debug_open_fd is only available in debug builds".into());
    }
    #[cfg(unix)]
    {
        use std::os::unix::io::IntoRawFd;
        std::fs::File::open(path)
            .map(|f| f.into_raw_fd())
            .map_err(|e| e.to_string())
    }
    #[cfg(not(unix))]
    {
        let _ = path;
        Err("file descriptors are unsupported on this platform".into())
    }
}

/// TEST-ONLY: opens `path` read-only and returns the raw fd (ownership passes
/// to the caller, e.g. to `import_book`). Refuses (without touching the
/// filesystem) in release builds, so the app never opens sources by path.
pub fn debug_open_fd(path: String) -> Result<i32, String> {
    open_fd_guarded(&path, cfg!(debug_assertions))
}

#[cfg(test)]
mod tests {
    use super::*;
    use flow_core::model::Book;

    struct Panicker;
    impl Converter for Panicker {
        fn convert(
            &self,
            _: &mut dyn ReadSeek,
            _: SourceKind,
            _: &mut dyn FnMut(Progress),
            _: &CancelToken,
        ) -> Result<Book, ImportError> {
            panic!("boom");
        }
    }

    #[test]
    fn panic_yields_single_failed_and_cleans_registry() {
        let id = 9_000_001;
        let token = CancelToken::new();
        JOBS.lock().unwrap().insert(id, token.clone());
        let mut events = Vec::new();
        let src: Result<Box<dyn ReadSeek>, ImportError> =
            Ok(Box::new(std::io::Cursor::new(Vec::<u8>::new())));
        run_job(id, &Panicker, src, SourceKind::Pdf, &token, &mut |e| {
            events.push(e)
        });
        assert_eq!(events.len(), 1);
        assert!(matches!(
            &events[0],
            ImportEvent::Failed(ImportError::Corrupted(m)) if m.contains("panicked")
        ));
        assert!(!JOBS.lock().unwrap().contains_key(&id));
    }

    #[test]
    fn debug_guard_refuses_in_release() {
        assert!(open_fd_guarded("/nonexistent/x", false).is_err());
        assert!(open_fd_guarded("/nonexistent/x", true).is_err()); // reaches fs, not found
        let e = open_fd_guarded("/nonexistent/x", false).unwrap_err();
        assert!(e.contains("debug builds"));
    }

    struct Succeeder;
    impl Converter for Succeeder {
        fn convert(
            &self,
            _: &mut dyn ReadSeek,
            _: SourceKind,
            progress: &mut dyn FnMut(Progress),
            _: &CancelToken,
        ) -> Result<Book, ImportError> {
            progress(Progress {
                stage: Stage::Pages,
                done: 1,
                total: 1,
            });
            Ok(Book {
                format_version: flow_core::FORMAT_VERSION,
                converter_version: "test".into(),
                source_hash: String::new(),
                meta: flow_core::model::Meta {
                    title: "T".into(),
                    authors: vec![],
                    language: None,
                    cover: None,
                    description: None,
                },
                toc: vec![],
                blocks: vec![],
                resources: vec![],
            })
        }
    }

    fn empty_source() -> Result<Box<dyn ReadSeek>, ImportError> {
        Ok(Box::new(std::io::Cursor::new(Vec::<u8>::new())))
    }

    #[test]
    fn success_emits_progress_then_done_with_decodable_book() {
        let id = 9_000_002;
        let token = CancelToken::new();
        JOBS.lock().unwrap().insert(id, token.clone());
        let mut events = Vec::new();
        run_job(
            id,
            &Succeeder,
            empty_source(),
            SourceKind::Epub,
            &token,
            &mut |e| events.push(e),
        );
        assert_eq!(events.len(), 2);
        assert!(matches!(&events[0], ImportEvent::Progress(p) if p.done == 1));
        let ImportEvent::Done(bytes) = &events[1] else {
            panic!("expected Done");
        };
        assert_eq!(flow_core::decode(bytes).unwrap().meta.title, "T");
        assert!(!JOBS.lock().unwrap().contains_key(&id));
    }

    #[test]
    fn source_error_is_reported_as_failed() {
        let id = 9_000_003;
        let token = CancelToken::new();
        JOBS.lock().unwrap().insert(id, token.clone());
        let mut events = Vec::new();
        run_job(
            id,
            &Succeeder,
            Err(ImportError::Corrupted("bad fd".into())),
            SourceKind::Pdf,
            &token,
            &mut |e| events.push(e),
        );
        assert_eq!(events.len(), 1);
        assert!(matches!(
            &events[0],
            ImportEvent::Failed(ImportError::Corrupted(m)) if m == "bad fd"
        ));
        assert!(!JOBS.lock().unwrap().contains_key(&id));
    }

    #[test]
    fn cancel_import_cancels_registered_job_and_ignores_unknown() {
        let id = 9_000_004;
        let token = CancelToken::new();
        JOBS.lock().unwrap().insert(id, token.clone());
        cancel_import(id + 1000); // unknown id: no effect, no panic
        assert!(!token.is_cancelled());
        cancel_import(id);
        assert!(token.is_cancelled());
        JOBS.lock().unwrap().remove(&id);
    }

    #[test]
    fn open_source_kinds_use_the_stub_converter() {
        let token = CancelToken::new();
        let mut src = std::io::Cursor::new(Vec::<u8>::new());
        let result =
            converter_for(SourceKind::Pdf).convert(&mut src, SourceKind::Pdf, &mut |_| {}, &token);
        assert!(matches!(
            result,
            Err(ImportError::Unsupported(SourceKind::Pdf))
        ));
    }

    #[test]
    fn epub_kind_uses_epub_converter() {
        let token = CancelToken::new();
        let mut src = std::io::Cursor::new(b"not an epub".to_vec());
        let result = converter_for(SourceKind::Epub).convert(
            &mut src,
            SourceKind::Epub,
            &mut |_| {},
            &token,
        );
        assert!(matches!(result, Err(ImportError::Corrupted(m)) if m.starts_with("epub:")));
    }

    #[test]
    fn fb2_and_fb2_zip_use_fb2_converter() {
        let token = CancelToken::new();
        for kind in [SourceKind::Fb2, SourceKind::Fb2Zip] {
            let mut src = std::io::Cursor::new(b"not an fb2".to_vec());
            let result = converter_for(kind).convert(&mut src, kind, &mut |_| {}, &token);
            assert!(
                matches!(&result, Err(ImportError::Corrupted(m)) if m.starts_with("fb2:")),
                "unexpected for {kind:?}: {result:?}"
            );
        }
    }

    #[cfg(not(unix))]
    #[test]
    fn fd_sources_unsupported_off_unix() {
        assert!(matches!(source_from_fd(3), Err(ImportError::Corrupted(_))));
    }

    #[cfg(unix)]
    #[test]
    fn negative_fd_rejected() {
        assert!(matches!(source_from_fd(-1), Err(ImportError::Corrupted(_))));
    }

    #[test]
    fn pdf_supported_is_false_without_real_converter() {
        assert!(!pdf_supported());
    }

    #[test]
    fn init_pdf_model_rejects_garbage_and_is_safe() {
        let result = init_pdf_model(b"bad".to_vec());
        if cfg!(feature = "pdf") {
            assert!(result.is_err());
        } else {
            assert!(result.is_ok());
        }
    }
}
