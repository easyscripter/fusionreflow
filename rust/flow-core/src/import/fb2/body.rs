//! Iterative XML parser for FB2 `<body>` and `<body name="notes|comments">`.
use quick_xml::events::{BytesStart, Event};

use super::draft::{
    plain_draft_inlines, pop_trailing_separators, trim_inlines, DraftBlock, DraftInline, DraftNode,
    DraftToc, InlineState, ParsedBody,
};
use crate::import::xml::{attr, collapse, end_name, event_text, name};
use crate::model::{Script, Style};

/// Maximum XML nesting depth tracked by the body parser.
pub(super) const MAX_DEPTH: usize = 256;
/// Maximum nested `Quote` container depth.
pub(super) const MAX_CONTAINER_DEPTH: usize = 32;

enum InlineTarget {
    Paragraph,
    Subtitle { level: u8 },
    TextAuthor,
    TitlePart,
    StanzaLine,
    TableCell,
}

struct TitleAccum {
    level: u8,
    for_toc: bool,
    toc_level: u8,
    inlines: Vec<DraftInline>,
    anchors: Vec<String>,
}

struct StanzaAccum {
    inlines: Vec<DraftInline>,
    anchors: Vec<String>,
}

struct TableAccum {
    rows: Vec<Vec<Vec<DraftInline>>>,
    cur_row: Vec<Vec<DraftInline>>,
    anchors: Vec<String>,
}

/// Parses one `<body>` (either main content or `notes`/`comments`).
pub(super) struct BodyParser {
    is_notes_body: bool,
    depth: usize,
    section_depth: usize,
    note_section: Option<(String, Vec<DraftNode>)>,
    containers: Vec<(Vec<String>, Vec<DraftNode>)>,
    pending_anchors: Vec<String>,
    title: Option<TitleAccum>,
    stanza: Option<StanzaAccum>,
    table: Option<TableAccum>,
    inline: Option<(InlineTarget, InlineState)>,
    in_poem: usize,
    out: ParsedBody,
}

impl BodyParser {
    pub(super) fn new() -> Self {
        Self {
            is_notes_body: false,
            depth: 0,
            section_depth: 0,
            note_section: None,
            containers: Vec::new(),
            pending_anchors: Vec::new(),
            title: None,
            stanza: None,
            table: None,
            inline: None,
            in_poem: 0,
            out: ParsedBody::default(),
        }
    }

    pub(super) fn start_body(&mut self, is_notes: bool) {
        self.is_notes_body = is_notes;
        self.depth = 0;
        self.section_depth = 0;
        self.note_section = None;
        self.containers.clear();
        self.pending_anchors.clear();
        self.title = None;
        self.stanza = None;
        self.table = None;
        self.inline = None;
        self.in_poem = 0;
    }

    pub(super) fn finish_body(&mut self) {
        self.flush_inline();
        while let Some((anchors, mut blocks)) = self.containers.pop() {
            pop_trailing_separators(&mut blocks);
            if !blocks.is_empty() {
                self.push_node(DraftNode {
                    anchors,
                    block: DraftBlock::Quote { blocks },
                });
            }
        }
        if let Some((id, mut blocks)) = self.note_section.take() {
            pop_trailing_separators(&mut blocks);
            if !blocks.is_empty() {
                self.out.notes.entry(id).or_insert(blocks);
            }
        }
        pop_trailing_separators(&mut self.out.blocks);
    }

    pub(super) fn into_parsed(mut self) -> ParsedBody {
        self.finish_body();
        self.out
    }

    pub(super) fn at_top_level_section(&self) -> bool {
        self.section_depth <= 1
    }

    pub(super) fn on_event(&mut self, ev: &Event<'_>) {
        match ev {
            Event::Start(e) => {
                self.depth = self.depth.saturating_add(1);
                self.on_start(e, false);
            }
            Event::Empty(e) => {
                self.on_start(e, true);
            }
            Event::End(e) => {
                self.on_end(&end_name(e));
                self.depth = self.depth.saturating_sub(1);
            }
            _ => {
                if let Some(t) = event_text(ev) {
                    if let Some((_, st)) = &mut self.inline {
                        st.push_raw_text(&t);
                    }
                }
            }
        }
    }

    fn on_start(&mut self, e: &BytesStart<'_>, empty: bool) {
        let tag = name(e);
        if let Some(id) = attr(e, "id").filter(|s| !s.trim().is_empty()) {
            if !(self.is_notes_body && tag == "section" && self.section_depth == 0) {
                self.pending_anchors.push(id.trim().to_owned());
            }
        }

        if self.inline.is_some() {
            self.on_inline_start(&tag, e, empty);
            return;
        }

        match tag.as_str() {
            "section" if !empty => {
                if self.is_notes_body && self.section_depth == 0 {
                    if let Some(id) = attr(e, "id")
                        .map(|s| s.trim().to_owned())
                        .filter(|s| !s.is_empty())
                    {
                        self.note_section = Some((id, Vec::new()));
                    }
                }
                self.section_depth = self.section_depth.saturating_add(1);
            }
            "title" if !empty => {
                if self.stanza.is_some() {
                    self.start_inline(
                        InlineTarget::Paragraph,
                        Style {
                            bold: true,
                            ..Style::default()
                        },
                    );
                } else {
                    let in_quote = !self.containers.is_empty();
                    let level = if in_quote {
                        u8::try_from(self.section_depth.saturating_add(1).min(4)).unwrap_or(4)
                    } else {
                        u8::try_from(self.section_depth.clamp(1, 4)).unwrap_or(4)
                    };
                    let toc_level = u8::try_from(self.section_depth.clamp(1, 255)).unwrap_or(255);
                    self.title = Some(TitleAccum {
                        level,
                        for_toc: !self.is_notes_body && !in_quote && self.section_depth > 0,
                        toc_level,
                        inlines: Vec::new(),
                        anchors: std::mem::take(&mut self.pending_anchors),
                    });
                }
            }
            "subtitle" if !empty => {
                if self.stanza.is_some() {
                    self.start_inline(
                        InlineTarget::Paragraph,
                        Style {
                            bold: true,
                            ..Style::default()
                        },
                    );
                } else {
                    let level =
                        u8::try_from(self.section_depth.saturating_add(1).clamp(1, 4)).unwrap_or(4);
                    self.start_inline(InlineTarget::Subtitle { level }, Style::default());
                }
            }
            "p" if !empty => {
                let target = if self.title.is_some() {
                    InlineTarget::TitlePart
                } else {
                    InlineTarget::Paragraph
                };
                self.start_inline(target, Style::default());
            }
            "v" if !empty => {
                let target = if self.stanza.is_some() {
                    InlineTarget::StanzaLine
                } else {
                    InlineTarget::Paragraph
                };
                self.start_inline(target, Style::default());
            }
            "text-author" | "date" if !empty => {
                self.start_inline(
                    InlineTarget::TextAuthor,
                    Style {
                        italic: true,
                        ..Style::default()
                    },
                );
            }
            "epigraph" | "cite" | "poem" if !empty => {
                if tag == "poem" {
                    self.in_poem = self.in_poem.saturating_add(1);
                }
                if self.containers.len() < MAX_CONTAINER_DEPTH {
                    let anchors = std::mem::take(&mut self.pending_anchors);
                    self.containers.push((anchors, Vec::new()));
                }
            }
            "stanza" if !empty => {
                self.stanza = Some(StanzaAccum {
                    inlines: Vec::new(),
                    anchors: std::mem::take(&mut self.pending_anchors),
                });
            }
            "empty-line" => {
                self.push_separator();
            }
            "table" if !empty => {
                self.table = Some(TableAccum {
                    rows: Vec::new(),
                    cur_row: Vec::new(),
                    anchors: std::mem::take(&mut self.pending_anchors),
                });
            }
            "tr" if self.table.is_some() && !empty => {
                if let Some(t) = &mut self.table {
                    t.cur_row.clear();
                }
            }
            "th" if self.table.is_some() && !empty => {
                self.start_inline(
                    InlineTarget::TableCell,
                    Style {
                        bold: true,
                        ..Style::default()
                    },
                );
            }
            "td" if self.table.is_some() && !empty => {
                self.start_inline(InlineTarget::TableCell, Style::default());
            }
            "image" => {
                if let Some(href) = attr(e, "href")
                    .map(|s| s.trim().to_owned())
                    .filter(|s| !s.is_empty())
                {
                    let caption = attr(e, "title")
                        .map(|t| collapse(&t))
                        .filter(|t| !t.is_empty())
                        .map(|text| {
                            vec![DraftInline::Text {
                                text,
                                style: Style::default(),
                            }]
                        })
                        .unwrap_or_default();
                    let anchors = std::mem::take(&mut self.pending_anchors);
                    self.push_node(DraftNode {
                        anchors,
                        block: DraftBlock::Figure { href, caption },
                    });
                }
            }
            _ => {}
        }
    }

    fn on_inline_start(&mut self, tag: &str, e: &BytesStart<'_>, empty: bool) {
        let Some((_, st)) = &mut self.inline else {
            return;
        };
        match tag {
            "image" => {
                if let Some(href) = attr(e, "href")
                    .map(|s| s.trim().to_owned())
                    .filter(|s| !s.is_empty())
                {
                    st.push_image(href);
                }
            }
            "a" if !empty => {
                if let Some(href) = attr(e, "href")
                    .map(|s| s.trim().to_owned())
                    .filter(|s| !s.is_empty())
                {
                    let is_note =
                        attr(e, "type").is_some_and(|t| t.trim().eq_ignore_ascii_case("note"));
                    if st.link.is_none() {
                        st.link = Some((href, is_note, Vec::new()));
                    }
                }
            }
            "strong" | "emphasis" | "code" | "sup" | "sub" | "strikethrough" | "style"
                if !empty =>
            {
                let mut next = st.current_style();
                match tag {
                    "strong" => next.bold = true,
                    "emphasis" => next.italic = true,
                    "code" => next.code = true,
                    "sup" => next.script = Script::Sup,
                    "sub" => next.script = Script::Sub,
                    _ => {}
                }
                if st.style_stack.len() < MAX_DEPTH {
                    st.style_stack.push(next);
                }
            }
            _ => {}
        }
    }

    fn on_end(&mut self, tag: &str) {
        if let Some((target, _)) = &self.inline {
            let closes_inline = matches!(
                (target, tag),
                (InlineTarget::Paragraph, "p" | "v")
                    | (InlineTarget::Subtitle { .. }, "subtitle")
                    | (InlineTarget::TextAuthor, "text-author" | "date")
                    | (InlineTarget::TitlePart, "p")
                    | (InlineTarget::StanzaLine, "v")
                    | (InlineTarget::TableCell, "td" | "th")
            );
            if closes_inline {
                self.flush_inline();
                return;
            }
            if let Some((_, st)) = &mut self.inline {
                match tag {
                    "a" => {
                        if let Some((href, is_note, list)) = st.link.take() {
                            if !list.is_empty() {
                                st.push_inline(DraftInline::Link {
                                    href,
                                    is_note,
                                    inlines: list,
                                });
                            }
                        }
                    }
                    "strong" | "emphasis" | "code" | "sup" | "sub" | "strikethrough" | "style"
                        if st.style_stack.len() > 1 =>
                    {
                        st.style_stack.pop();
                    }
                    _ => {}
                }
            }
            return;
        }

        match tag {
            "section" => {
                if self.is_notes_body && self.section_depth == 1 {
                    if let Some((id, mut blocks)) = self.note_section.take() {
                        pop_trailing_separators(&mut blocks);
                        if !blocks.is_empty() {
                            self.out.notes.entry(id).or_insert(blocks);
                        }
                    }
                }
                self.section_depth = self.section_depth.saturating_sub(1);
            }
            "title" => {
                if let Some(title) = self.title.take() {
                    let mut inlines = title.inlines;
                    trim_inlines(&mut inlines);
                    if !inlines.is_empty() {
                        let toc_title = collapse(&plain_draft_inlines(&inlines));
                        let block_idx = self.out.blocks.len();
                        let should_toc = title.for_toc && !toc_title.is_empty();
                        self.push_node(DraftNode {
                            anchors: title.anchors,
                            block: DraftBlock::Heading {
                                level: title.level,
                                inlines,
                            },
                        });
                        if should_toc {
                            self.out.toc.push(DraftToc {
                                level: title.toc_level,
                                title: toc_title,
                                block_idx,
                            });
                        }
                    }
                }
            }
            "stanza" => {
                if let Some(stanza) = self.stanza.take() {
                    let mut inlines = stanza.inlines;
                    trim_inlines(&mut inlines);
                    if !inlines.is_empty() {
                        self.push_node(DraftNode {
                            anchors: stanza.anchors,
                            block: DraftBlock::Paragraph { inlines },
                        });
                    }
                }
            }
            "epigraph" | "cite" | "poem" => {
                if tag == "poem" {
                    self.in_poem = self.in_poem.saturating_sub(1);
                }
                if let Some((anchors, mut blocks)) = self.containers.pop() {
                    pop_trailing_separators(&mut blocks);
                    if !blocks.is_empty() {
                        self.push_node(DraftNode {
                            anchors,
                            block: DraftBlock::Quote { blocks },
                        });
                    }
                }
            }
            "tr" => {
                if let Some(t) = &mut self.table {
                    if !t.cur_row.is_empty() {
                        let row = std::mem::take(&mut t.cur_row);
                        t.rows.push(row);
                    }
                }
            }
            "table" => {
                if let Some(t) = self.table.take() {
                    if !t.rows.is_empty() {
                        self.push_node(DraftNode {
                            anchors: t.anchors,
                            block: DraftBlock::Table { rows: t.rows },
                        });
                    }
                }
            }
            _ => {}
        }
    }

    fn start_inline(&mut self, target: InlineTarget, style: Style) {
        self.inline = Some((target, InlineState::new(style)));
    }

    fn flush_inline(&mut self) {
        let Some((target, st)) = self.inline.take() else {
            return;
        };
        let inlines = st.finish();
        match target {
            InlineTarget::TitlePart => {
                if let Some(title) = &mut self.title {
                    if !inlines.is_empty() {
                        if !title.inlines.is_empty() {
                            title.inlines.push(DraftInline::Text {
                                text: "\n".to_owned(),
                                style: Style::default(),
                            });
                        }
                        title.inlines.extend(inlines);
                    }
                }
            }
            InlineTarget::StanzaLine => {
                if let Some(stanza) = &mut self.stanza {
                    if !inlines.is_empty() {
                        if !stanza.inlines.is_empty() {
                            stanza.inlines.push(DraftInline::Text {
                                text: "\n".to_owned(),
                                style: Style::default(),
                            });
                        }
                        stanza.inlines.extend(inlines);
                    }
                }
            }
            InlineTarget::TableCell => {
                if let Some(t) = &mut self.table {
                    t.cur_row.push(inlines);
                }
            }
            InlineTarget::Subtitle { level } => {
                if !inlines.is_empty() {
                    let anchors = std::mem::take(&mut self.pending_anchors);
                    self.push_node(DraftNode {
                        anchors,
                        block: DraftBlock::Heading { level, inlines },
                    });
                }
            }
            InlineTarget::Paragraph | InlineTarget::TextAuthor => {
                if inlines.is_empty() {
                    return;
                }
                let anchors = std::mem::take(&mut self.pending_anchors);
                if inlines.len() == 1 {
                    if let Some(DraftInline::Image { href }) = inlines.first() {
                        self.push_node(DraftNode {
                            anchors,
                            block: DraftBlock::Figure {
                                href: href.clone(),
                                caption: Vec::new(),
                            },
                        });
                        return;
                    }
                }
                self.push_node(DraftNode {
                    anchors,
                    block: DraftBlock::Paragraph { inlines },
                });
            }
        }
    }

    fn target_blocks(&mut self) -> &mut Vec<DraftNode> {
        if let Some((_, blocks)) = self.containers.last_mut() {
            return blocks;
        }
        if let Some((_, blocks)) = &mut self.note_section {
            return blocks;
        }
        &mut self.out.blocks
    }

    fn push_node(&mut self, node: DraftNode) {
        self.target_blocks().push(node);
    }

    fn push_separator(&mut self) {
        let target = self.target_blocks();
        if target.is_empty()
            || matches!(
                target.last(),
                Some(DraftNode {
                    block: DraftBlock::Separator,
                    ..
                })
            )
        {
            return;
        }
        target.push(DraftNode {
            anchors: Vec::new(),
            block: DraftBlock::Separator,
        });
    }
}
