//! Iterative XML parser for FB2 `<body>` and `<body name="notes|comments">`.
mod inline;

use quick_xml::events::{BytesStart, Event};

use super::draft::{
    plain_draft_inlines, pop_trailing_separators, trim_inlines, DraftBlock, DraftInline, DraftNode,
    DraftToc, InlineState, ParsedBody,
};
use crate::import::xml::{attr, collapse, end_name, event_text, name};
use crate::model::Style;
use inline::InlineTarget;

/// Maximum XML nesting depth tracked by the body parser.
pub(super) const MAX_DEPTH: usize = 256;
/// Maximum nested `Quote` container depth.
pub(super) const MAX_CONTAINER_DEPTH: usize = 32;

pub(super) struct TitleAccum {
    pub level: u8,
    pub for_toc: bool,
    pub toc_level: u8,
    pub as_bold_para: bool,
    pub base_style: Style,
    pub inlines: Vec<DraftInline>,
    pub anchors: Vec<String>,
}

pub(super) struct StanzaAccum {
    pub inlines: Vec<DraftInline>,
    pub anchors: Vec<String>,
}

pub(super) struct TableAccum {
    pub rows: Vec<Vec<Vec<DraftInline>>>,
    pub cur_row: Vec<Vec<DraftInline>>,
    pub anchors: Vec<String>,
}

/// Parses one `<body>` (either main content or `notes`/`comments`).
pub(super) struct BodyParser {
    is_notes_body: bool,
    pub(super) depth: usize,
    section_depth: usize,
    skipped_sections: usize,
    note_section: Option<(String, Vec<DraftNode>)>,
    containers: Vec<(Vec<String>, Vec<DraftNode>)>,
    skipped_containers: usize,
    pub(super) pending_anchors: Vec<String>,
    pub(super) title: Option<TitleAccum>,
    pub(super) stanza: Option<StanzaAccum>,
    pub(super) table: Option<TableAccum>,
    inline: Option<(InlineTarget, InlineState, usize)>,
    out: ParsedBody,
}

impl BodyParser {
    pub(super) fn new() -> Self {
        Self {
            is_notes_body: false,
            depth: 0,
            section_depth: 0,
            skipped_sections: 0,
            note_section: None,
            containers: Vec::new(),
            skipped_containers: 0,
            pending_anchors: Vec::new(),
            title: None,
            stanza: None,
            table: None,
            inline: None,
            out: ParsedBody::default(),
        }
    }

    pub(super) fn start_body(&mut self, is_notes: bool) {
        self.is_notes_body = is_notes;
        self.depth = 0;
        self.section_depth = 0;
        self.skipped_sections = 0;
        self.note_section = None;
        self.containers.clear();
        self.skipped_containers = 0;
        self.pending_anchors.clear();
        self.title = None;
        self.stanza = None;
        self.table = None;
        self.inline = None;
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
            Event::Empty(e) => self.on_start(e, true),
            Event::End(e) => {
                self.on_end(&end_name(e));
                self.depth = self.depth.saturating_sub(1);
            }
            _ => {
                if let Some(t) = event_text(ev) {
                    if let Some((_, st, _)) = &mut self.inline {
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

        let over_depth = self.depth > MAX_DEPTH;
        match tag.as_str() {
            "section" if !empty => {
                if over_depth {
                    self.skipped_sections = self.skipped_sections.saturating_add(1);
                    return;
                }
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
            "title" if !empty && !over_depth => self.start_title(),
            "subtitle" if !empty => {
                if self.stanza.is_some() {
                    self.start_inline(
                        InlineTarget::StanzaSubtitle,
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
                if let Some(title) = &self.title {
                    let style = title.base_style.clone();
                    self.start_inline(InlineTarget::TitlePart, style);
                } else {
                    self.start_inline(InlineTarget::Paragraph, Style::default());
                }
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
                if over_depth || self.containers.len() >= MAX_CONTAINER_DEPTH {
                    self.skipped_containers = self.skipped_containers.saturating_add(1);
                } else {
                    let anchors = std::mem::take(&mut self.pending_anchors);
                    self.containers.push((anchors, Vec::new()));
                }
            }
            "stanza" if !empty && !over_depth => {
                self.stanza = Some(StanzaAccum {
                    inlines: Vec::new(),
                    anchors: std::mem::take(&mut self.pending_anchors),
                });
            }
            "empty-line" => self.push_separator(),
            "table" if !empty && !over_depth => {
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
            "image" => self.push_block_image(e),
            _ => {}
        }
    }

    fn start_title(&mut self) {
        if self.stanza.is_some() {
            self.title = Some(TitleAccum {
                level: 4,
                for_toc: false,
                toc_level: 1,
                as_bold_para: true,
                base_style: Style {
                    bold: true,
                    ..Style::default()
                },
                inlines: Vec::new(),
                anchors: std::mem::take(&mut self.pending_anchors),
            });
            return;
        }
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
            as_bold_para: false,
            base_style: Style::default(),
            inlines: Vec::new(),
            anchors: std::mem::take(&mut self.pending_anchors),
        });
    }

    fn push_block_image(&mut self, e: &BytesStart<'_>) {
        let Some(href) = attr(e, "href")
            .map(|s| s.trim().to_owned())
            .filter(|s| !s.is_empty())
        else {
            return;
        };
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

    fn on_end(&mut self, tag: &str) {
        if self.on_inline_end(tag) {
            return;
        }
        match tag {
            "section" => {
                if self.skipped_sections > 0 {
                    self.skipped_sections -= 1;
                    return;
                }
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
            "title" => self.finish_title(),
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
                if self.skipped_containers > 0 {
                    self.skipped_containers -= 1;
                    return;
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

    fn finish_title(&mut self) {
        let Some(title) = self.title.take() else {
            return;
        };
        let mut inlines = title.inlines;
        trim_inlines(&mut inlines);
        if inlines.is_empty() {
            return;
        }
        if title.as_bold_para {
            self.push_node(DraftNode {
                anchors: title.anchors,
                block: DraftBlock::Paragraph { inlines },
            });
            return;
        }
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

    fn target_blocks(&mut self) -> &mut Vec<DraftNode> {
        if let Some((_, blocks)) = self.containers.last_mut() {
            return blocks;
        }
        if let Some((_, blocks)) = &mut self.note_section {
            return blocks;
        }
        &mut self.out.blocks
    }

    pub(super) fn push_node(&mut self, node: DraftNode) {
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
