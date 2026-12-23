mod common;

use common::fb2::{
    import_fb2, import_fb2_zip, import_with_progress, pixel_png_base64, pixel_png_bytes,
    plain_block, plain_inlines, zip_files,
};
use encoding_rs::WINDOWS_1251;
use flow_core::codec::{decode, encode};
use flow_core::import::{
    CancelToken, Converter, Fb2Converter, ImportError, Progress, SourceKind, Stage,
    FB2_CONVERTER_VERSION,
};
use flow_core::model::{Block, Inline, LinkTarget, ResourceId, Script};
use sha2::{Digest, Sha256};
use std::io::{Cursor, Seek, SeekFrom};

fn sha256_hex(bytes: &[u8]) -> String {
    Sha256::digest(bytes)
        .iter()
        .map(|b| format!("{b:02x}"))
        .collect()
}

fn minimal_xml(body: &str) -> String {
    format!(
        r#"<?xml version="1.0" encoding="utf-8"?>
<FictionBook xmlns="http://www.gribuser.ru/xml/fictionbook/2.0" xmlns:l="http://www.w3.org/1999/xlink">
  <description>
    <title-info>
      <author><first-name>Иван</first-name><middle-name>Иванович</middle-name><last-name>Иванов</last-name></author>
      <author><nickname>Писатель</nickname></author>
      <book-title>  Тестовая   книга  </book-title>
      <lang>ru</lang>
    </title-info>
  </description>
  <body>{body}</body>
</FictionBook>"#
    )
}

#[test]
fn non_fb2_kind_is_unsupported() {
    let mut events = 0usize;
    let err = Fb2Converter
        .convert(
            &mut Cursor::new(Vec::<u8>::new()),
            SourceKind::Pdf,
            &mut |_| events += 1,
            &CancelToken::new(),
        )
        .expect_err("must reject Pdf");
    assert_eq!(err, ImportError::Unsupported(SourceKind::Pdf));
    assert_eq!(events, 0);
}

#[test]
fn minimal_utf8_metadata_and_sections() {
    let xml = minimal_xml(
        r#"
    <section>
      <title><p>Глава 1</p><p>Начало</p></title>
      <p>Первый абзац.</p>
      <section>
        <title><p>Подраздел</p></title>
        <p>Второй абзац.</p>
      </section>
    </section>"#,
    );
    let book = import_fb2(xml.as_bytes()).expect("import ok");
    assert_eq!(book.meta.title, "Тестовая книга");
    assert_eq!(book.meta.authors, vec!["Иван Иванович Иванов", "Писатель"]);
    assert_eq!(book.meta.language.as_deref(), Some("ru"));
    assert_eq!(book.meta.cover, None);
    assert_eq!(book.toc.len(), 2);
    assert_eq!(book.toc[0].level, 1);
    assert_eq!(book.toc[0].title, "Глава 1 Начало");
    assert_eq!(book.toc[0].block, 0);
    assert_eq!(book.toc[1].level, 2);
    assert_eq!(book.toc[1].title, "Подраздел");
    assert_eq!(book.toc[1].block, 2);
    assert!(matches!(
        &book.blocks[0].block,
        Block::Heading { level: 1, .. }
    ));
    assert_eq!(
        plain_block(&book.blocks[0].block).replace('\u{00AD}', ""),
        "Глава 1\nНачало"
    );
    assert!(matches!(
        &book.blocks[2].block,
        Block::Heading { level: 2, .. }
    ));
}

#[test]
fn windows1251_declared_encoding() {
    let xml = r#"<?xml version="1.0" encoding="windows-1251"?>
<FictionBook>
  <description><title-info><book-title>Заголовок CP1251</book-title><lang>ru</lang></title-info></description>
  <body><section><p>Привет мир</p></section></body>
</FictionBook>"#;
    let (bytes, _, _) = WINDOWS_1251.encode(xml);
    let book = import_fb2(&bytes).expect("cp1251 ok");
    assert_eq!(book.meta.title, "Заголовок CP1251");
    assert_eq!(
        plain_block(&book.blocks[0].block).replace('\u{00AD}', ""),
        "Привет мир"
    );
}

#[test]
fn windows1251_without_declaration_fallback() {
    let xml = r#"<FictionBook>
  <description><title-info><book-title>Без декларации</book-title></title-info></description>
  <body><section><p>Текст кириллицей</p></section></body>
</FictionBook>"#;
    let (bytes, _, _) = WINDOWS_1251.encode(xml);
    let book = import_fb2(&bytes).expect("cp1251 fallback ok");
    assert_eq!(book.meta.title, "Без декларации");
    assert_eq!(
        plain_block(&book.blocks[0].block).replace('\u{00AD}', ""),
        "Текст кириллицей"
    );
}

#[test]
fn utf16_bom_encoding() {
    let xml = minimal_xml("<section><p>Юникод</p></section>");
    let mut le = vec![0xFFu8, 0xFE];
    for u in xml.encode_utf16() {
        le.extend_from_slice(&u.to_le_bytes());
    }
    let mut be = vec![0xFEu8, 0xFF];
    for u in xml.encode_utf16() {
        be.extend_from_slice(&u.to_be_bytes());
    }
    let b_le = import_fb2(&le).expect("utf16le ok");
    let b_be = import_fb2(&be).expect("utf16be ok");
    assert_eq!(
        plain_block(&b_le.blocks[0].block).replace('\u{00AD}', ""),
        "Юникод"
    );
    assert_eq!(
        plain_block(&b_be.blocks[0].block).replace('\u{00AD}', ""),
        "Юникод"
    );
}

#[test]
fn annotation_is_not_in_body_blocks() {
    let xml = r#"<?xml version="1.0" encoding="utf-8"?>
<FictionBook>
  <description>
    <title-info>
      <book-title>Книга</book-title>
      <annotation><p>Первая строка аннотации.</p><p>Вторая строка.</p></annotation>
    </title-info>
  </description>
  <body><section><p>Основной текст.</p></section></body>
</FictionBook>"#;
    let book = import_fb2(xml.as_bytes()).expect("import ok");
    assert_eq!(
        book.meta.description.as_deref(),
        Some("Первая строка аннотации.\n\nВторая строка.")
    );
    assert_eq!(book.blocks.len(), 1);
    assert!(!plain_block(&book.blocks[0].block).contains("аннотации"));
}

#[test]
fn fb2_zip_imports_first_fb2_and_skips_macosx() {
    let a = minimal_xml("<section><p>Первая книга</p></section>");
    let b = minimal_xml("<section><p>Вторая книга</p></section>");
    let archive = zip_files(&[
        ("__MACOSX/._a.fb2", b"junk"),
        ("._hidden.fb2", b"junk"),
        ("b.fb2", b.as_bytes()),
        ("a.fb2", a.as_bytes()),
    ]);
    let book = import_fb2_zip(&archive).expect("fb2.zip ok");
    assert_eq!(
        plain_block(&book.blocks[0].block).replace('\u{00AD}', ""),
        "Первая книга"
    );
    assert_eq!(book.source_hash, sha256_hex(&archive));
}

#[test]
fn fb2_zip_without_fb2_entry_is_corrupted() {
    let archive = zip_files(&[("readme.txt", b"hello")]);
    let err = import_fb2_zip(&archive).expect_err("must fail");
    assert_eq!(
        err,
        ImportError::Corrupted("fb2: no .fb2 file in archive".into())
    );
}

#[test]
fn epigraph_cite_poem_and_empty_line() {
    let xml = minimal_xml(
        r#"
    <section>
      <epigraph>
        <p>Эпиграф</p>
        <text-author>Автор</text-author>
      </epigraph>
      <p>До разрыва</p>
      <empty-line/>
      <empty-line/>
      <cite><p>Цитата</p></cite>
      <poem>
        <stanza>
          <v>Строка 1</v>
          <v>Строка 2</v>
        </stanza>
        <text-author>Поэт</text-author>
      </poem>
    </section>"#,
    );
    let book = import_fb2(xml.as_bytes()).expect("import ok");
    assert!(matches!(&book.blocks[0].block, Block::Quote { blocks } if blocks.len() == 2));
    if let Block::Quote { blocks } = &book.blocks[0].block {
        if let Block::Paragraph { inlines } = &blocks[1].block {
            assert!(matches!(
                inlines.first(),
                Some(Inline::Text { style, .. }) if style.italic
            ));
        } else {
            panic!("expected paragraph for text-author");
        }
    }
    assert!(matches!(&book.blocks[1].block, Block::Paragraph { .. }));
    assert!(matches!(&book.blocks[2].block, Block::Separator));
    assert!(matches!(&book.blocks[3].block, Block::Quote { .. }));
    assert!(matches!(&book.blocks[4].block, Block::Quote { .. }));
    if let Block::Quote { blocks } = &book.blocks[4].block {
        assert_eq!(
            plain_block(&blocks[0].block).replace('\u{00AD}', ""),
            "Строка 1\nСтрока 2"
        );
    }
}

#[test]
fn inline_styles_table_and_entities() {
    let xml = minimal_xml(
        r#"
    <section>
      <p><strong>ж</strong><emphasis>к</emphasis><code>c</code><sup>1</sup><sub>2</sub><strikethrough>s</strikethrough>&mdash;&nbsp;ok</p>
      <table>
        <tr><th>H1</th><th>H2</th></tr>
        <tr><td>A</td><td>B</td></tr>
      </table>
    </section>"#,
    );
    let book = import_fb2(xml.as_bytes()).expect("import ok");
    let Block::Paragraph { inlines } = &book.blocks[0].block else {
        panic!("expected paragraph");
    };
    assert!(inlines.iter().any(|i| matches!(
        i,
        Inline::Text { text, style } if text == "ж" && style.bold
    )));
    assert!(inlines.iter().any(|i| matches!(
        i,
        Inline::Text { text, style } if text == "к" && style.italic
    )));
    assert!(inlines.iter().any(|i| matches!(
        i,
        Inline::Text { text, style } if text == "c" && style.code
    )));
    assert!(inlines.iter().any(|i| matches!(
        i,
        Inline::Text { text, style } if text == "1" && style.script == Script::Sup
    )));
    assert!(inlines.iter().any(|i| matches!(
        i,
        Inline::Text { text, style } if text == "2" && style.script == Script::Sub
    )));
    assert!(plain_inlines(inlines).contains("s\u{2014}\u{00A0}ok"));

    let Block::Table(table) = &book.blocks[1].block else {
        panic!("expected table");
    };
    assert_eq!(table.rows.len(), 2);
    assert_eq!(plain_inlines(&table.rows[0][0]), "H1");
    assert_eq!(plain_inlines(&table.rows[1][1]), "B");
}

#[test]
fn cover_and_images_from_binary_deduplicated() {
    let b64 = pixel_png_base64();
    let xml = format!(
        r##"<?xml version="1.0" encoding="utf-8"?>
<FictionBook xmlns:l="http://www.w3.org/1999/xlink">
  <description>
    <title-info>
      <book-title>С картинками</book-title>
      <coverpage><image l:href="#cover.png"/></coverpage>
    </title-info>
  </description>
  <body>
    <section>
      <image l:href="#fig1.png" title="Подпись"/>
      <p>Текст <image l:href="#FIG1.PNG"/> далее</p>
    </section>
  </body>
  <binary id="cover.png" content-type="image/png">{b64}</binary>
  <binary id="fig1.png" content-type="image/png">
    {b64}
  </binary>
  <binary id="unused.png" content-type="image/png">{b64}</binary>
</FictionBook>"##
    );
    let book = import_fb2(xml.as_bytes()).expect("import ok");
    assert_eq!(book.meta.cover, Some(ResourceId(0)));
    assert_eq!(book.resources.len(), 2);
    assert_eq!(book.resources[0].id, ResourceId(0));
    assert_eq!(book.resources[0].mime, "image/png");
    assert_eq!(book.resources[0].data, pixel_png_bytes());
    assert!(matches!(
        &book.blocks[0].block,
        Block::Figure { image: ResourceId(1), caption } if plain_inlines(caption).replace('\u{00AD}', "") == "Подпись"
    ));
    let Block::Paragraph { inlines } = &book.blocks[1].block else {
        panic!("expected paragraph");
    };
    assert!(inlines.iter().any(|i| matches!(
        i,
        Inline::Image { res: ResourceId(1), height_em } if (*height_em - 1.0).abs() < f32::EPSILON
    )));
}

#[test]
fn invalid_base64_or_non_image_binary_skipped() {
    let b64 = pixel_png_base64();
    let xml = format!(
        r##"<?xml version="1.0" encoding="utf-8"?>
<FictionBook xmlns:l="http://www.w3.org/1999/xlink">
  <description><title-info><book-title>T</book-title></title-info></description>
  <body>
    <section>
      <image l:href="#bad.png"/>
      <image l:href="#txt.bin"/>
      <p>Нормальный текст</p>
    </section>
  </body>
  <binary id="bad.png" content-type="image/png">!!!not_base64!!!</binary>
  <binary id="txt.bin" content-type="text/plain">{b64}</binary>
</FictionBook>"##
    );
    let book = import_fb2(xml.as_bytes()).expect("import ok");
    assert!(book.resources.is_empty());
    assert_eq!(book.blocks.len(), 1);
}

#[test]
fn footnotes_and_internal_external_links() {
    let xml = r##"<?xml version="1.0" encoding="utf-8"?>
<FictionBook xmlns:l="http://www.w3.org/1999/xlink">
  <description><title-info><book-title>T</book-title></title-info></description>
  <body>
    <section>
      <p>Сноска<a type="note" l:href="#n1">[1]</a>, <a l:href="#sec2">внутрь</a>, <a l:href="https://example.org">вне</a>, <a l:href="#missing">битая</a>, <a l:href="javascript:alert(1)">js</a>.</p>
    </section>
    <section id="sec2">
      <p>Целевая секция</p>
    </section>
  </body>
  <body name="notes">
    <section id="n1">
      <title><p>1</p></title>
      <p>Текст сноски.</p>
    </section>
  </body>
</FictionBook>"##;
    let book = import_fb2(xml.as_bytes()).expect("import ok");
    let Block::Paragraph { inlines } = &book.blocks[0].block else {
        panic!("expected paragraph");
    };
    assert!(inlines.iter().any(|i| matches!(
        i,
        Inline::NoteRef { id, label } if id == "n1" && label == "[1]"
    )));
    assert!(inlines.iter().any(|i| matches!(
        i,
        Inline::Link {
            target: LinkTarget::Internal(1),
            ..
        }
    )));
    assert!(inlines.iter().any(|i| matches!(
        i,
        Inline::Link { target: LinkTarget::External(u), .. } if u == "https://example.org"
    )));
    let text = plain_inlines(inlines).replace('\u{00AD}', "");
    assert!(text.contains("битая"));
    assert!(text.contains("js"));
    assert!(book.blocks.iter().any(|n| matches!(
        &n.block,
        Block::Footnote { id, blocks } if id == "n1" && !blocks.is_empty()
    )));
}

#[test]
fn hyphenation_applied_ru_and_skipped_for_code_and_de() {
    let ru = minimal_xml(
        r##"
    <section>
      <title><p>Программирование</p></title>
      <p>Программирование <code>программирование</code><a type="note" l:href="#n1">программирование</a></p>
    </section>
  </body>
  <body name="notes"><section id="n1"><p>Сноска</p></section>"##,
    );
    let book_ru = import_fb2(ru.as_bytes()).expect("ru ok");
    assert!(!book_ru.toc[0].title.contains('\u{00AD}'));
    let Block::Paragraph { inlines } = &book_ru.blocks[1].block else {
        panic!("expected paragraph");
    };
    assert!(inlines.iter().any(|i| matches!(
        i,
        Inline::Text { text, style } if !style.code && text.contains('\u{00AD}')
    )));
    assert!(inlines.iter().any(|i| matches!(
        i,
        Inline::Text { text, style } if style.code && !text.contains('\u{00AD}')
    )));
    assert!(inlines.iter().any(|i| matches!(
        i,
        Inline::NoteRef { label, .. } if !label.contains('\u{00AD}')
    )));

    let de = r#"<?xml version="1.0" encoding="utf-8"?>
<FictionBook>
  <description><title-info><book-title>DE</book-title><lang>de</lang></title-info></description>
  <body><section><p>internationalization</p></section></body>
</FictionBook>"#;
    let book_de = import_fb2(de.as_bytes()).expect("de ok");
    assert!(!plain_block(&book_de.blocks[0].block).contains('\u{00AD}'));
}

#[test]
fn progress_and_cancel() {
    let xml = minimal_xml("<section><p>Текст</p></section>");
    let mut events = Vec::new();
    let _ = import_with_progress(
        xml.as_bytes(),
        SourceKind::Fb2,
        &mut |p| events.push(p),
        &CancelToken::new(),
    )
    .expect("ok");
    assert_eq!(
        events,
        vec![
            Progress {
                stage: Stage::Pages,
                done: 1,
                total: 3
            },
            Progress {
                stage: Stage::Pages,
                done: 2,
                total: 3
            },
            Progress {
                stage: Stage::Pages,
                done: 3,
                total: 3
            },
        ]
    );

    let pre = CancelToken::new();
    pre.cancel();
    let mut pre_events = 0usize;
    let err = import_with_progress(
        xml.as_bytes(),
        SourceKind::Fb2,
        &mut |_| pre_events += 1,
        &pre,
    )
    .expect_err("must cancel");
    assert_eq!(err, ImportError::Cancelled);
    assert_eq!(pre_events, 0);

    let mid = CancelToken::new();
    let mid_cb = mid.clone();
    let mut mid_events = 0usize;
    let err = import_with_progress(
        xml.as_bytes(),
        SourceKind::Fb2,
        &mut |_| {
            mid_events += 1;
            mid_cb.cancel();
        },
        &mid,
    )
    .expect_err("must cancel mid");
    assert_eq!(err, ImportError::Cancelled);
    assert_eq!(mid_events, 1);
}

#[test]
fn source_hash_version_and_cbor_roundtrip() {
    let xml = minimal_xml("<section><p>Проверка</p></section>");
    let bytes = xml.as_bytes().to_vec();
    let mut cursor = Cursor::new(bytes.clone());
    cursor.seek(SeekFrom::Start(10)).expect("seek");
    let book = Fb2Converter
        .convert(
            &mut cursor,
            SourceKind::Fb2,
            &mut |_| {},
            &CancelToken::new(),
        )
        .expect("ok");
    assert_eq!(book.format_version, flow_core::FORMAT_VERSION);
    assert_eq!(book.converter_version, FB2_CONVERTER_VERSION);
    assert_eq!(book.source_hash, sha256_hex(&bytes));
    let encoded = encode(&book).expect("encode");
    let decoded = decode(&encoded).expect("decode");
    assert_eq!(decoded, book);
}

#[test]
fn garbage_truncated_and_empty_is_corrupted() {
    for bad in [
        b"".as_slice(),
        b"not xml at all",
        b"<FictionBook></FictionBook>",
    ] {
        let err = import_fb2(bad).expect_err("must fail");
        assert!(
            matches!(&err, ImportError::Corrupted(m) if m.starts_with("fb2:")),
            "unexpected: {err:?}"
        );
    }
    let valid_zip = zip_files(&[(
        "a.fb2",
        minimal_xml("<section><p>A</p></section>").as_bytes(),
    )]);
    let truncated = &valid_zip[..valid_zip.len() / 2];
    let err = import_fb2_zip(truncated).expect_err("truncated zip must fail");
    assert!(matches!(&err, ImportError::Corrupted(m) if m.starts_with("fb2:")));
}

#[test]
fn malformed_xml_in_body_keeps_prefix() {
    let xml = r#"<?xml version="1.0" encoding="utf-8"?>
<FictionBook>
  <description><title-info><book-title>T</book-title></title-info></description>
  <body><section><p>Первый абзац</p><p>Обрыв <broken attr="unclosed"#;
    let book = import_fb2(xml.as_bytes()).expect("keeps prefix");
    assert!(!book.blocks.is_empty());
    assert_eq!(
        plain_block(&book.blocks[0].block).replace('\u{00AD}', ""),
        "Первый абзац"
    );
}

#[test]
fn oversized_and_deep_nesting_protected() {
    let mut deep = String::from(r#"<?xml version="1.0" encoding="utf-8"?><FictionBook><body>"#);
    for _ in 0..300 {
        deep.push_str("<section>");
    }
    deep.push_str("<p>Глубоко</p>");
    for _ in 0..300 {
        deep.push_str("</section>");
    }
    deep.push_str("</body></FictionBook>");
    let book = import_fb2(deep.as_bytes()).expect("deep nesting ok");
    assert_eq!(
        plain_block(&book.blocks[0].block).replace('\u{00AD}', ""),
        "Глубоко"
    );
}

#[test]
fn stanza_subtitle_and_title_do_not_swallow_verses() {
    let xml = minimal_xml(
        r#"
    <section>
      <poem>
        <stanza>
          <subtitle>Часть I</subtitle>
          <v>Первая строка</v>
          <v>Вторая строка</v>
        </stanza>
        <stanza>
          <title><p>Часть II</p></title>
          <v>Третья строка</v>
        </stanza>
      </poem>
    </section>"#,
    );
    let book = import_fb2(xml.as_bytes()).expect("poem ok");
    let Block::Quote { blocks } = &book.blocks[0].block else {
        panic!("expected poem quote");
    };
    assert_eq!(
        blocks.len(),
        4,
        "expected subtitle, stanza1, title, stanza2: {blocks:?}"
    );
    assert_eq!(
        plain_block(&blocks[0].block).replace('\u{00AD}', ""),
        "Часть I"
    );
    assert_eq!(
        plain_block(&blocks[1].block).replace('\u{00AD}', ""),
        "Первая строка\nВторая строка"
    );
    assert_eq!(
        plain_block(&blocks[2].block).replace('\u{00AD}', ""),
        "Часть II"
    );
    assert_eq!(
        plain_block(&blocks[3].block).replace('\u{00AD}', ""),
        "Третья строка"
    );
}

#[test]
fn deep_cite_containers_do_not_pop_outer_quotes() {
    let mut inner = String::from("<p>Внутри</p>");
    for _ in 0..40 {
        inner = format!("<cite>{inner}</cite>");
    }
    let xml = minimal_xml(&format!(
        "<section><epigraph>{inner}<p>После цитаты в эпиграфе</p></epigraph><p>Снаружи</p></section>"
    ));
    let book = import_fb2(xml.as_bytes()).expect("deep cite ok");
    assert_eq!(
        book.blocks.len(),
        2,
        "expected [Quote(epigraph), Paragraph(outside)]: {:?}",
        book.blocks
    );
    assert!(matches!(&book.blocks[0].block, Block::Quote { .. }));
    assert_eq!(
        plain_block(&book.blocks[1].block).replace('\u{00AD}', ""),
        "Снаружи"
    );
}

#[test]
fn empty_quote_after_broken_image_keeps_toc_and_links_exact() {
    let xml = r##"<?xml version="1.0" encoding="utf-8"?>
<FictionBook xmlns:l="http://www.w3.org/1999/xlink">
  <description><title-info><book-title>T</book-title></title-info></description>
  <body>
    <section>
      <p>Ссылка <a l:href="#target">сюда</a> и <a l:href="#in_quote">в цитату</a>.</p>
      <cite><image l:href="#missing.png"/></cite>
      <cite><p id="in_quote">Якорь внутри цитаты</p></cite>
    </section>
    <section id="target">
      <title><p>Глава 2</p></title>
      <p>Конец</p>
    </section>
  </body>
</FictionBook>"##;
    let book = import_fb2(xml.as_bytes()).expect("ok");
    // Blocks: 0 = Paragraph(links), 1 = Quote(in_quote), 2 = Heading("Глава 2"), 3 = Paragraph("Конец")
    assert_eq!(book.blocks.len(), 4);
    assert_eq!(book.toc.len(), 1);
    assert_eq!(book.toc[0].block, 2);
    let Block::Paragraph { inlines } = &book.blocks[0].block else {
        panic!("expected paragraph");
    };
    assert!(inlines.iter().any(|i| matches!(
        i,
        Inline::Link {
            target: LinkTarget::Internal(2),
            ..
        }
    )));
    assert!(inlines.iter().any(|i| matches!(
        i,
        Inline::Link {
            target: LinkTarget::Internal(1),
            ..
        }
    )));
}

#[test]
fn resource_ids_follow_first_encounter_order_and_xlink_bare_href() {
    let b64 = pixel_png_base64();
    let xml = format!(
        r##"<?xml version="1.0" encoding="utf-8"?>
<FictionBook xmlns:xlink="http://www.w3.org/1999/xlink">
  <description>
    <title-info>
      <book-title>Order</book-title>
      <coverpage><image xlink:href="#cover.png"/></coverpage>
    </title-info>
  </description>
  <body>
    <section>
      <p>Inline <image xlink:href="#inline.png"/> first</p>
      <cite><image href="#quote.png"/></cite>
      <image href="#fig.png"/>
    </section>
  </body>
  <binary id="cover.png" content-type="image/png">{b64}</binary>
  <binary id="inline.png" content-type="image/png">{b64}</binary>
  <binary id="quote.png" content-type="image/png">{b64}</binary>
  <binary id="fig.png" content-type="image/png">{b64}</binary>
</FictionBook>"##
    );
    let book = import_fb2(xml.as_bytes()).expect("ok");
    assert_eq!(book.meta.cover, Some(ResourceId(0)));
    assert_eq!(book.resources.len(), 4);
    let Block::Paragraph { inlines } = &book.blocks[0].block else {
        panic!("expected paragraph");
    };
    assert!(inlines.iter().any(|i| matches!(
        i,
        Inline::Image {
            res: ResourceId(1),
            ..
        }
    )));
    let Block::Quote { blocks } = &book.blocks[1].block else {
        panic!("expected quote");
    };
    assert!(matches!(
        &blocks[0].block,
        Block::Figure {
            image: ResourceId(2),
            ..
        }
    ));
    assert!(matches!(
        &book.blocks[2].block,
        Block::Figure {
            image: ResourceId(3),
            ..
        }
    ));
}

#[test]
fn non_fictionbook_html_with_body_is_rejected() {
    let html = b"<html><body><p>Not FB2</p></body></html>";
    let err = import_fb2(html).expect_err("must reject HTML without FictionBook");
    assert_eq!(err, ImportError::Corrupted("fb2: no content".into()));
}

#[test]
fn invalid_utf8_bytes_with_utf8_declaration_become_replacement_char() {
    let mut bytes =
        b"<?xml version=\"1.0\" encoding=\"utf-8\"?><FictionBook><body><section><p>ok ".to_vec();
    bytes.extend_from_slice(&[0xFF, 0xFE]);
    bytes.extend_from_slice(b" end</p></section></body></FictionBook>");
    let book = import_fb2(&bytes).expect("lossy utf8 ok");
    let text = plain_block(&book.blocks[0].block);
    assert!(
        text.contains('\u{FFFD}'),
        "expected replacement char in {text:?}"
    );
}
