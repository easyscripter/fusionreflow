//! Draft AST types and inline text accumulator for FB2 body parsing.
use std::collections::HashMap;

use crate::model::Style;

#[derive(Debug, Clone)]
pub(super) enum DraftInline {
    Text {
        text: String,
        style: Style,
    },
    Link {
        href: String,
        is_note: bool,
        inlines: Vec<DraftInline>,
    },
    Image {
        href: String,
    },
}

#[derive(Debug)]
pub(super) enum DraftBlock {
    Heading {
        level: u8,
        inlines: Vec<DraftInline>,
    },
    Paragraph {
        inlines: Vec<DraftInline>,
    },
    Quote {
        blocks: Vec<DraftNode>,
    },
    Figure {
        href: String,
        caption: Vec<DraftInline>,
    },
    Table {
        rows: Vec<Vec<Vec<DraftInline>>>,
    },
    Separator,
}

#[derive(Debug)]
pub(super) struct DraftNode {
    pub anchors: Vec<String>,
    pub block: DraftBlock,
}

#[derive(Debug)]
pub(super) struct DraftToc {
    pub level: u8,
    pub title: String,
    pub block_idx: usize,
}

#[derive(Default)]
pub(super) struct ParsedBody {
    pub blocks: Vec<DraftNode>,
    pub toc: Vec<DraftToc>,
    pub notes: HashMap<String, Vec<DraftNode>>,
}

pub(super) struct InlineState {
    inlines: Vec<DraftInline>,
    pub style_stack: Vec<Style>,
    pub link: Option<(String, bool, Vec<DraftInline>)>,
    pending_space: bool,
}

impl InlineState {
    pub(super) fn new(base_style: Style) -> Self {
        Self {
            inlines: Vec::new(),
            style_stack: vec![base_style],
            link: None,
            pending_space: false,
        }
    }

    pub(super) fn current_style(&self) -> Style {
        self.style_stack.last().cloned().unwrap_or_default()
    }

    pub(super) fn push_raw_text(&mut self, text: &str) {
        let mut out = String::new();
        for ch in text.chars() {
            if matches!(ch, ' ' | '\t' | '\r' | '\n') {
                self.pending_space = true;
            } else {
                if self.pending_space && (!self.is_empty() || !out.is_empty()) {
                    out.push(' ');
                }
                self.pending_space = false;
                out.push(ch);
            }
        }
        if !out.is_empty() {
            self.push_inline(DraftInline::Text {
                text: out,
                style: self.current_style(),
            });
        }
    }

    pub(super) fn push_image(&mut self, href: String) {
        if self.pending_space && !self.is_empty() {
            self.push_inline(DraftInline::Text {
                text: " ".to_owned(),
                style: self.current_style(),
            });
        }
        self.pending_space = false;
        self.push_inline(DraftInline::Image { href });
    }

    pub(super) fn push_inline(&mut self, item: DraftInline) {
        let target = match &mut self.link {
            Some((_, _, list)) => list,
            None => &mut self.inlines,
        };
        if let (
            Some(DraftInline::Text {
                text: prev,
                style: prev_style,
            }),
            DraftInline::Text { text, style },
        ) = (target.last_mut(), &item)
        {
            if prev_style == style {
                prev.push_str(text);
                return;
            }
        }
        target.push(item);
    }

    fn is_empty(&self) -> bool {
        self.inlines.is_empty()
            && self
                .link
                .as_ref()
                .is_none_or(|(_, _, list)| list.is_empty())
    }

    pub(super) fn finish(mut self) -> Vec<DraftInline> {
        if let Some((href, is_note, list)) = self.link.take() {
            if !list.is_empty() {
                self.inlines.push(DraftInline::Link {
                    href,
                    is_note,
                    inlines: list,
                });
            }
        }
        trim_inlines(&mut self.inlines);
        self.inlines
    }
}

pub(super) fn trim_inlines(inlines: &mut Vec<DraftInline>) {
    while let Some(DraftInline::Text { text, .. }) = inlines.first_mut() {
        let trimmed = text.trim_start_matches(' ');
        if trimmed.is_empty() {
            inlines.remove(0);
        } else {
            if trimmed.len() != text.len() {
                *text = trimmed.to_owned();
            }
            break;
        }
    }
    while let Some(DraftInline::Text { text, .. }) = inlines.last_mut() {
        let trimmed = text.trim_end_matches(' ');
        if trimmed.is_empty() {
            inlines.pop();
        } else {
            if trimmed.len() != text.len() {
                *text = trimmed.to_owned();
            }
            break;
        }
    }
}

pub(super) fn plain_draft_inlines(inlines: &[DraftInline]) -> String {
    let mut out = String::new();
    for item in inlines {
        match item {
            DraftInline::Text { text, .. } => out.push_str(text),
            DraftInline::Link { inlines, .. } => out.push_str(&plain_draft_inlines(inlines)),
            DraftInline::Image { .. } => {}
        }
    }
    out
}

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

pub(super) fn pop_trailing_separators(blocks: &mut Vec<DraftNode>) {
    while matches!(
        blocks.last(),
        Some(DraftNode {
            block: DraftBlock::Separator,
            ..
        })
    ) {
        blocks.pop();
    }
}
