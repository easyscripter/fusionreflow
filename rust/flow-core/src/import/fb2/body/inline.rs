//! Inline-level XML event handling for FB2 `<body>` paragraphs, titles, stanzas, and table cells.
use quick_xml::events::BytesStart;

use super::super::draft::{
    plain_draft_inlines, trim_inlines, DraftBlock, DraftInline, DraftNode, DraftToc, InlineState,
    TitleAccum,
};
use super::{BodyParser, MAX_DEPTH};
use crate::import::xml::{attr, collapse};
use crate::model::{Script, Style};

pub(super) enum InlineTarget {
    Paragraph,
    Subtitle { level: u8 },
    StanzaSubtitle,
    TextAuthor,
    TitlePart,
    StanzaLine,
    TableCell,
}

impl BodyParser {
    pub(super) fn start_inline(&mut self, target: InlineTarget, style: Style) {
        self.inline = Some((target, InlineState::new(style), 0));
    }

    pub(super) fn on_inline_start(&mut self, tag: &str, e: &BytesStart<'_>, empty: bool) {
        let over_depth = self.depth > MAX_DEPTH;
        let Some((_, st, skipped_styles)) = &mut self.inline else {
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
            "a" if !empty && !over_depth => {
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
                if over_depth || st.style_stack.len() >= MAX_DEPTH {
                    *skipped_styles = skipped_styles.saturating_add(1);
                    return;
                }
                let mut next = st.current_style();
                match tag {
                    "strong" => next.bold = true,
                    "emphasis" => next.italic = true,
                    "code" => next.code = true,
                    "sup" => next.script = Script::Sup,
                    "sub" => next.script = Script::Sub,
                    _ => {}
                }
                st.style_stack.push(next);
            }
            _ => {}
        }
    }

    pub(super) fn on_inline_end(&mut self, tag: &str) -> bool {
        let Some((target, _, _)) = &self.inline else {
            return false;
        };
        let closes_inline = matches!(
            (target, tag),
            (InlineTarget::Paragraph, "p" | "v")
                | (InlineTarget::Subtitle { .. }, "subtitle")
                | (InlineTarget::StanzaSubtitle, "subtitle")
                | (InlineTarget::TextAuthor, "text-author" | "date")
                | (InlineTarget::TitlePart, "p")
                | (InlineTarget::StanzaLine, "v")
                | (InlineTarget::TableCell, "td" | "th")
        );
        if closes_inline {
            self.flush_inline();
            return true;
        }
        if let Some((_, st, skipped_styles)) = &mut self.inline {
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
                "strong" | "emphasis" | "code" | "sup" | "sub" | "strikethrough" | "style" => {
                    if *skipped_styles > 0 {
                        *skipped_styles -= 1;
                    } else if st.style_stack.len() > 1 {
                        st.style_stack.pop();
                    }
                }
                _ => {}
            }
        }
        true
    }

    pub(super) fn flush_inline(&mut self) {
        let Some((target, st, _)) = self.inline.take() else {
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
                                style: title.base_style.clone(),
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
            InlineTarget::StanzaSubtitle => {
                if !inlines.is_empty() {
                    let anchors = std::mem::take(&mut self.pending_anchors);
                    self.push_node(DraftNode {
                        anchors,
                        block: DraftBlock::Paragraph { inlines },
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

    pub(super) fn start_title(&mut self) {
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

    pub(super) fn finish_title(&mut self) {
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

    pub(super) fn push_block_image(&mut self, e: &BytesStart<'_>) {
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
}
