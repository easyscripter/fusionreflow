//! Lazy decoding and deduplication of FB2 `<binary>` image resources.
use std::collections::HashMap;

use base64::Engine as _;

use crate::import::common::mime_by_extension;
use crate::model::{Resource, ResourceId};

/// Maximum decoded size of a single `<binary>` image resource (32 MiB).
pub(super) const MAX_BINARY_BYTES: usize = 32 * 1024 * 1024;

struct BinaryEntry {
    content_type: Option<String>,
    raw_base64: String,
}

/// Holds raw `<binary>` entries and decodes only those referenced by the book.
pub(super) struct BinaryStore {
    entries: HashMap<String, BinaryEntry>,
    lower: HashMap<String, String>,
    loaded: HashMap<String, Option<ResourceId>>,
    resources: Vec<Resource>,
    max_binary_bytes: usize,
}

impl BinaryStore {
    pub(super) fn new() -> Self {
        Self::with_limit(MAX_BINARY_BYTES)
    }

    pub(super) fn with_limit(max_binary_bytes: usize) -> Self {
        Self {
            entries: HashMap::new(),
            lower: HashMap::new(),
            loaded: HashMap::new(),
            resources: Vec::new(),
            max_binary_bytes,
        }
    }

    pub(super) fn insert(&mut self, id: String, content_type: Option<String>, raw_base64: String) {
        if id.is_empty() {
            return;
        }
        let lower = id.to_lowercase();
        self.lower.entry(lower).or_insert_with(|| id.clone());
        self.entries.entry(id).or_insert(BinaryEntry {
            content_type,
            raw_base64,
        });
    }

    /// Loads (or returns cached) image resource referenced by `href` (e.g. `#cover.png`).
    pub(super) fn load(&mut self, href: &str) -> Option<ResourceId> {
        let key = href.trim().strip_prefix('#').unwrap_or(href.trim());
        if key.is_empty() {
            return None;
        }
        let canon = if self.entries.contains_key(key) {
            key.to_owned()
        } else {
            self.lower.get(&key.to_lowercase())?.clone()
        };
        if let Some(&cached) = self.loaded.get(&canon) {
            return cached;
        }
        let res = self.decode_entry(&canon);
        self.loaded.insert(canon, res);
        res
    }

    fn decode_entry(&mut self, canon: &str) -> Option<ResourceId> {
        let entry = self.entries.get(canon)?;
        let mime = resolve_image_mime(entry.content_type.as_deref(), canon)?;
        let cleaned: String = entry
            .raw_base64
            .chars()
            .filter(|c| !c.is_ascii_whitespace())
            .collect();
        if cleaned.is_empty() {
            return None;
        }
        // Upper bound on decoded bytes: 3 bytes per 4 base64 chars (up to 2 padding bytes).
        let est = (cleaned.len() / 4).saturating_mul(3);
        if est > self.max_binary_bytes.saturating_add(2) {
            return None;
        }
        let data = base64::engine::general_purpose::STANDARD
            .decode(cleaned.as_bytes())
            .ok()?;
        if data.is_empty() || data.len() > self.max_binary_bytes {
            return None;
        }
        let id = ResourceId(u32::try_from(self.resources.len()).ok()?);
        self.resources.push(Resource { id, mime, data });
        Some(id)
    }

    pub(super) fn into_resources(self) -> Vec<Resource> {
        self.resources
    }
}

fn resolve_image_mime(content_type: Option<&str>, id: &str) -> Option<String> {
    if let Some(ct) = content_type {
        let norm = ct.trim().to_ascii_lowercase();
        if norm.starts_with("image/") {
            return Some(norm);
        }
        if !norm.is_empty() {
            return None;
        }
    }
    mime_by_extension(id).map(str::to_owned)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn enforces_max_binary_bytes_and_infers_mime() {
        let mut store = BinaryStore::with_limit(4);
        let small = base64::engine::general_purpose::STANDARD.encode(b"1234");
        let big = base64::engine::general_purpose::STANDARD.encode(b"12345678");
        store.insert("ok.png".into(), None, small);
        store.insert("big.png".into(), Some("image/png".into()), big);
        assert_eq!(store.load("#ok.png"), Some(ResourceId(0)));
        assert_eq!(store.load("#OK.PNG"), Some(ResourceId(0)));
        assert_eq!(store.load("#big.png"), None);
        assert_eq!(store.load("#missing.png"), None);
        let res = store.into_resources();
        assert_eq!(res.len(), 1);
        assert_eq!(res[0].mime, "image/png");
    }
}
