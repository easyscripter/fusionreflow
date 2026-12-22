//! Character encoding detection and lossy decoding for FB2 XML documents.
use encoding_rs::{Encoding, UTF_16BE, UTF_16LE, UTF_8, WINDOWS_1251};

const HEADER_SCAN_BYTES: usize = 512;

/// Decodes raw FB2 XML bytes to UTF-8 text:
/// 1. BOM (UTF-8, UTF-16LE, UTF-16BE);
/// 2. XML declaration `encoding="..."` in the first 512 bytes;
/// 3. Strict UTF-8, falling back to `windows-1251` when invalid UTF-8.
pub(super) fn decode_fb2_bytes(bytes: &[u8]) -> String {
    if let Some(rest) = bytes.strip_prefix(&[0xEF, 0xBB, 0xBF]) {
        return UTF_8.decode_without_bom_handling(rest).0.into_owned();
    }
    if let Some(rest) = bytes.strip_prefix(&[0xFF, 0xFE]) {
        return UTF_16LE.decode_without_bom_handling(rest).0.into_owned();
    }
    if let Some(rest) = bytes.strip_prefix(&[0xFE, 0xFF]) {
        return UTF_16BE.decode_without_bom_handling(rest).0.into_owned();
    }

    if let Some(label) = extract_xml_encoding(bytes) {
        if let Some(enc) = Encoding::for_label(label.as_bytes()) {
            return enc.decode_without_bom_handling(bytes).0.into_owned();
        }
    }

    match std::str::from_utf8(bytes) {
        Ok(s) => s.to_owned(),
        Err(_) => WINDOWS_1251
            .decode_without_bom_handling(bytes)
            .0
            .into_owned(),
    }
}

/// Extracts `encoding="..."` or `encoding='...'` from an ASCII XML prolog.
fn extract_xml_encoding(bytes: &[u8]) -> Option<String> {
    let head = bytes.get(..bytes.len().min(HEADER_SCAN_BYTES))?;
    let ascii: String = head
        .iter()
        .map(|&b| if b < 0x80 { char::from(b) } else { ' ' })
        .collect();
    let lower = ascii.to_ascii_lowercase();
    let start = lower.find("<?xml")?;
    let end = lower.get(start..)?.find("?>").map(|i| start + i)?;
    let prolog = ascii.get(start..end)?;
    let prolog_lower = lower.get(start..end)?;
    let enc_pos = prolog_lower.find("encoding")?;
    let after = prolog.get(enc_pos + "encoding".len()..)?.trim_start();
    let after_eq = after.strip_prefix('=')?.trim_start();
    let quote = after_eq.chars().next().filter(|&c| c == '"' || c == '\'')?;
    let rest = after_eq.get(1..)?;
    let close = rest.find(quote)?;
    let label = rest.get(..close)?.trim();
    (!label.is_empty()).then(|| label.to_owned())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn decodes_declared_koi8_r() {
        let xml = "<?xml version=\"1.0\" encoding='koi8-r'?><p>Тест</p>";
        let (bytes, _, _) = encoding_rs::KOI8_R.encode(xml);
        assert_eq!(decode_fb2_bytes(&bytes), xml);
    }

    #[test]
    fn decodes_utf8_bom() {
        let mut bytes = vec![0xEF, 0xBB, 0xBF];
        bytes.extend_from_slice("Привет".as_bytes());
        assert_eq!(decode_fb2_bytes(&bytes), "Привет");
    }

    #[test]
    fn unknown_encoding_falls_back_to_utf8_or_cp1251() {
        let xml = "<?xml version=\"1.0\" encoding=\"nonexistent\"?><p>Привет</p>";
        assert_eq!(decode_fb2_bytes(xml.as_bytes()), xml);
        let (cp, _, _) = WINDOWS_1251.encode(xml);
        assert_eq!(decode_fb2_bytes(&cp), xml);
    }
}
