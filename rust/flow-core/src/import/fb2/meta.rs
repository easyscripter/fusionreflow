//! Parsing of FB2 `<description><title-info>` metadata.
use std::collections::HashSet;

use quick_xml::events::{BytesStart, Event};

use crate::import::xml::{attr, collapse, end_name, event_text, name};

const MAX_DESCRIPTION_CHARS: usize = 10_000;

/// Extracted metadata from `<description><title-info>`.
#[derive(Default)]
pub(super) struct Fb2Meta {
    pub title: String,
    pub authors: Vec<String>,
    pub language: Option<String>,
    pub cover_href: Option<String>,
    pub description: Option<String>,
}

#[derive(Default)]
struct AuthorDraft {
    first: String,
    middle: String,
    last: String,
    nick: String,
}

impl AuthorDraft {
    fn finish(self) -> Option<String> {
        let parts: Vec<String> = [self.first, self.middle, self.last]
            .into_iter()
            .map(|p| collapse(&p))
            .filter(|p| !p.is_empty())
            .collect();
        if !parts.is_empty() {
            return Some(parts.join(" "));
        }
        let nick = collapse(&self.nick);
        (!nick.is_empty()).then_some(nick)
    }
}

/// Incremental state machine consuming XML events inside `<description>`.
#[derive(Default)]
pub(super) struct MetaParser {
    pub meta: Fb2Meta,
    seen_authors: HashSet<String>,
    in_title_info: bool,
    in_coverpage: bool,
    in_annotation: bool,
    in_annotation_para: bool,
    annotation_paras: Vec<String>,
    cur_annotation: String,
    author: Option<AuthorDraft>,
    field: Option<String>,
    buf: String,
}

impl MetaParser {
    pub(super) fn on_event(&mut self, ev: &Event<'_>) {
        match ev {
            Event::Start(e) => self.on_start(e, false),
            Event::Empty(e) => self.on_start(e, true),
            Event::End(e) => self.on_end(&end_name(e)),
            _ => {
                if let Some(t) = event_text(ev) {
                    self.on_text(&t);
                }
            }
        }
    }

    fn on_start(&mut self, e: &BytesStart<'_>, empty: bool) {
        let tag = name(e);
        if tag == "title-info" && !empty {
            self.in_title_info = true;
            return;
        }
        if !self.in_title_info {
            return;
        }
        match tag.as_str() {
            "coverpage" if !empty => self.in_coverpage = true,
            "image" if self.in_coverpage && self.meta.cover_href.is_none() => {
                if let Some(href) = attr(e, "href") {
                    let trimmed = href.trim();
                    if !trimmed.is_empty() {
                        self.meta.cover_href = Some(trimmed.to_owned());
                    }
                }
            }
            "annotation" if !empty => self.in_annotation = true,
            "p" | "v" | "subtitle" if self.in_annotation && !empty => {
                self.in_annotation_para = true;
                self.cur_annotation.clear();
            }
            "author" if !self.in_annotation && !empty => {
                self.author = Some(AuthorDraft::default());
            }
            "book-title" | "lang" if !self.in_annotation && self.author.is_none() && !empty => {
                self.field = Some(tag);
                self.buf.clear();
            }
            "first-name" | "middle-name" | "last-name" | "nickname"
                if self.author.is_some() && !empty =>
            {
                self.field = Some(tag);
                self.buf.clear();
            }
            _ => {}
        }
    }

    fn on_text(&mut self, text: &str) {
        if self.in_annotation_para {
            self.cur_annotation.push_str(text);
        } else if self.field.is_some() {
            self.buf.push_str(text);
        }
    }

    fn on_end(&mut self, tag: &str) {
        if tag == "title-info" {
            self.in_title_info = false;
            self.in_coverpage = false;
            self.in_annotation = false;
            self.in_annotation_para = false;
            self.author = None;
            self.field = None;
            self.finalize_annotation();
            return;
        }
        if !self.in_title_info {
            return;
        }
        match tag {
            "coverpage" => self.in_coverpage = false,
            "annotation" => {
                self.flush_annotation_para();
                self.in_annotation = false;
                self.finalize_annotation();
            }
            "p" | "v" | "subtitle" if self.in_annotation => {
                self.flush_annotation_para();
            }
            "author" => {
                if let Some(a) = self.author.take().and_then(AuthorDraft::finish) {
                    if self.seen_authors.insert(a.clone()) {
                        self.meta.authors.push(a);
                    }
                }
                self.field = None;
            }
            "book-title" if self.field.as_deref() == Some("book-title") => {
                if self.meta.title.is_empty() {
                    self.meta.title = collapse(&self.buf);
                }
                self.field = None;
            }
            "lang" if self.field.as_deref() == Some("lang") => {
                if self.meta.language.is_none() {
                    let lang = collapse(&self.buf);
                    if !lang.is_empty() {
                        self.meta.language = Some(lang);
                    }
                }
                self.field = None;
            }
            "first-name" | "middle-name" | "last-name" | "nickname"
                if self.field.as_deref() == Some(tag) =>
            {
                if let Some(a) = self.author.as_mut() {
                    match tag {
                        "first-name" => a.first.push_str(&self.buf),
                        "middle-name" => a.middle.push_str(&self.buf),
                        "last-name" => a.last.push_str(&self.buf),
                        "nickname" => a.nick.push_str(&self.buf),
                        _ => {}
                    }
                }
                self.field = None;
            }
            _ => {}
        }
    }

    fn flush_annotation_para(&mut self) {
        if self.in_annotation_para {
            let text = collapse(&self.cur_annotation);
            if !text.is_empty() {
                self.annotation_paras.push(text);
            }
            self.cur_annotation.clear();
            self.in_annotation_para = false;
        }
    }

    fn finalize_annotation(&mut self) {
        if self.meta.description.is_some() || self.annotation_paras.is_empty() {
            return;
        }
        let mut joined = self.annotation_paras.join("\n\n");
        if let Some((cut, _)) = joined.char_indices().nth(MAX_DESCRIPTION_CHARS) {
            joined.truncate(cut);
            joined.push('…');
        }
        if !joined.is_empty() {
            self.meta.description = Some(joined);
        }
    }
}
