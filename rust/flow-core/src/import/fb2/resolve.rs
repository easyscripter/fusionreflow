//! Second pass for FB2: resolves images, links, footnotes, TOC indices, and hyphenation.
use std::collections::{HashMap, HashSet};

use super::binary::BinaryStore;
use super::draft::{DraftBlock, DraftInline, DraftNode, ParsedBody};
use crate::import::common::{hyphenate_blocks, is_external_url, push_text};
use crate::import::xml::collapse;
use crate::model::{Block, BlockNode, Inline, LinkTarget, Resource, ResourceId, Table, TocEntry};
use crate::text::Hyphenator;

pub(super) struct ResolvedBook {
    pub cover: Option<ResourceId>,
    pub toc: Vec<TocEntry>,
    pub blocks: Vec<BlockNode>,
    pub resources: Vec<Resource>,
}

pub(super) fn resolve(
    parsed: ParsedBody,
    cover_href: Option<&str>,
    mut binaries: BinaryStore,
    hyphenator: Option<&Hyphenator>,
) -> ResolvedBook {
    // Load cover first so it is always ResourceId(0).
    let cover = cover_href.and_then(|href| binaries.load(href));

    // Pre-pass: determine which top-level blocks survive (invalid Figures are dropped)
    // and map old top-level indices -> final indices so anchors & TOC stay exact.
    let mut old_to_new: Vec<Option<usize>> = Vec::with_capacity(parsed.blocks.len());
    let mut kept_indices: Vec<usize> = Vec::new();
    let mut resolved_figures: HashMap<usize, ResourceId> = HashMap::new();
    let mut next_idx = 0usize;
    for (old_idx, node) in parsed.blocks.iter().enumerate() {
        if let DraftBlock::Figure { href, .. } = &node.block {
            if let Some(res) = binaries.load(href) {
                resolved_figures.insert(old_idx, res);
                old_to_new.push(Some(next_idx));
                kept_indices.push(old_idx);
                next_idx += 1;
            } else {
                old_to_new.push(None);
            }
        } else {
            old_to_new.push(Some(next_idx));
            kept_indices.push(old_idx);
            next_idx += 1;
        }
    }

    // Build anchor map using final indices (fallback to next surviving block when dropped).
    let mut anchors: HashMap<String, usize> = HashMap::new();
    for (old_idx, node) in parsed.blocks.iter().enumerate() {
        if let Some(target_idx) = map_index(&old_to_new, old_idx) {
            for id in &node.anchors {
                anchors.entry(id.clone()).or_insert(target_idx);
            }
        }
    }

    let mut ctx = ResolveCtx {
        anchors: &anchors,
        notes: &parsed.notes,
        binaries: &mut binaries,
        used_notes: Vec::new(),
        used_notes_set: HashSet::new(),
    };

    let mut blocks: Vec<BlockNode> = Vec::with_capacity(kept_indices.len());
    for (old_idx, node) in parsed.blocks.into_iter().enumerate() {
        if old_to_new.get(old_idx).copied().flatten().is_none() {
            continue;
        }
        let block = if let Some(&res) = resolved_figures.get(&old_idx) {
            let caption = match node.block {
                DraftBlock::Figure { caption, .. } => ctx.resolve_inlines(caption),
                _ => Vec::new(),
            };
            Block::Figure {
                image: res,
                caption,
            }
        } else if let Some(b) = ctx.resolve_block(node.block) {
            b
        } else {
            continue;
        };
        blocks.push(BlockNode { block, src: None });
    }

    // Append referenced footnotes in order of first mention.
    let used_notes = std::mem::take(&mut ctx.used_notes);
    for note_id in used_notes {
        if let Some(note_drafts) = parsed.notes.get(&note_id) {
            let note_blocks: Vec<BlockNode> = note_drafts
                .iter()
                .filter_map(|n| ctx.resolve_block_ref(&n.block))
                .map(|block| BlockNode { block, src: None })
                .collect();
            if !note_blocks.is_empty() {
                blocks.push(BlockNode {
                    block: Block::Footnote {
                        id: note_id,
                        blocks: note_blocks,
                    },
                    src: None,
                });
            }
        }
    }

    let toc: Vec<TocEntry> = parsed
        .toc
        .into_iter()
        .filter(|entry| !entry.title.is_empty())
        .filter_map(|entry| {
            let block = map_index(&old_to_new, entry.block_idx)?;
            Some(TocEntry {
                level: entry.level,
                title: entry.title,
                block,
            })
        })
        .collect();

    if let Some(h) = hyphenator {
        hyphenate_blocks(&mut blocks, h);
    }

    ResolvedBook {
        cover,
        toc,
        blocks,
        resources: binaries.into_resources(),
    }
}

fn map_index(old_to_new: &[Option<usize>], old_idx: usize) -> Option<usize> {
    old_to_new.get(old_idx..)?.iter().copied().flatten().next()
}

struct ResolveCtx<'a> {
    anchors: &'a HashMap<String, usize>,
    notes: &'a HashMap<String, Vec<DraftNode>>,
    binaries: &'a mut BinaryStore,
    used_notes: Vec<String>,
    used_notes_set: HashSet<String>,
}

impl ResolveCtx<'_> {
    fn resolve_block(&mut self, block: DraftBlock) -> Option<Block> {
        Some(match block {
            DraftBlock::Heading { level, inlines } => Block::Heading {
                level,
                inlines: self.resolve_inlines(inlines),
            },
            DraftBlock::Paragraph { inlines } => Block::Paragraph {
                inlines: self.resolve_inlines(inlines),
            },
            DraftBlock::Quote { blocks } => {
                let resolved: Vec<BlockNode> = blocks
                    .into_iter()
                    .filter_map(|n| self.resolve_block(n.block))
                    .map(|block| BlockNode { block, src: None })
                    .collect();
                if resolved.is_empty() {
                    return None;
                }
                Block::Quote { blocks: resolved }
            }
            DraftBlock::Figure { href, caption } => {
                let image = self.binaries.load(&href)?;
                Block::Figure {
                    image,
                    caption: self.resolve_inlines(caption),
                }
            }
            DraftBlock::Table { rows } => Block::Table(Table {
                rows: rows
                    .into_iter()
                    .map(|row| {
                        row.into_iter()
                            .map(|cell| self.resolve_inlines(cell))
                            .collect()
                    })
                    .collect(),
            }),
            DraftBlock::Separator => Block::Separator,
        })
    }

    fn resolve_block_ref(&mut self, block: &DraftBlock) -> Option<Block> {
        Some(match block {
            DraftBlock::Heading { level, inlines } => Block::Heading {
                level: *level,
                inlines: self.resolve_inlines(inlines.clone()),
            },
            DraftBlock::Paragraph { inlines } => Block::Paragraph {
                inlines: self.resolve_inlines(inlines.clone()),
            },
            DraftBlock::Quote { blocks } => {
                let resolved: Vec<BlockNode> = blocks
                    .iter()
                    .filter_map(|n| self.resolve_block_ref(&n.block))
                    .map(|block| BlockNode { block, src: None })
                    .collect();
                if resolved.is_empty() {
                    return None;
                }
                Block::Quote { blocks: resolved }
            }
            DraftBlock::Figure { href, caption } => {
                let image = self.binaries.load(href)?;
                Block::Figure {
                    image,
                    caption: self.resolve_inlines(caption.clone()),
                }
            }
            DraftBlock::Table { rows } => Block::Table(Table {
                rows: rows
                    .iter()
                    .map(|row| {
                        row.iter()
                            .map(|cell| self.resolve_inlines(cell.clone()))
                            .collect()
                    })
                    .collect(),
            }),
            DraftBlock::Separator => Block::Separator,
        })
    }

    fn resolve_inlines(&mut self, draft: Vec<DraftInline>) -> Vec<Inline> {
        let mut out = Vec::new();
        for item in draft {
            match item {
                DraftInline::Text { text, style } => push_text(&mut out, &text, style),
                DraftInline::Image { href } => {
                    if let Some(res) = self.binaries.load(&href) {
                        out.push(Inline::Image {
                            res,
                            height_em: 1.0,
                        });
                    }
                }
                DraftInline::Link {
                    href,
                    is_note,
                    inlines,
                } => {
                    if let Some(frag) = href.strip_prefix('#') {
                        if is_note && self.notes.contains_key(frag) {
                            let label = collapse(&plain_resolved(&self.resolve_inlines(inlines)));
                            let label = if label.is_empty() {
                                frag.to_owned()
                            } else {
                                label
                            };
                            if self.used_notes_set.insert(frag.to_owned()) {
                                self.used_notes.push(frag.to_owned());
                            }
                            out.push(Inline::NoteRef {
                                id: frag.to_owned(),
                                label,
                            });
                            continue;
                        }
                        let resolved = self.resolve_inlines(inlines);
                        if let Some(&idx) = self.anchors.get(frag) {
                            if !resolved.is_empty() {
                                out.push(Inline::Link {
                                    target: LinkTarget::Internal(idx),
                                    inlines: resolved,
                                });
                            }
                        } else {
                            append_inlines(&mut out, resolved);
                        }
                    } else if is_external_url(&href) {
                        let resolved = self.resolve_inlines(inlines);
                        if !resolved.is_empty() {
                            out.push(Inline::Link {
                                target: LinkTarget::External(href),
                                inlines: resolved,
                            });
                        }
                    } else {
                        let resolved = self.resolve_inlines(inlines);
                        append_inlines(&mut out, resolved);
                    }
                }
            }
        }
        out
    }
}

fn append_inlines(dst: &mut Vec<Inline>, src: Vec<Inline>) {
    for item in src {
        match item {
            Inline::Text { text, style } => push_text(dst, &text, style),
            other => dst.push(other),
        }
    }
}

fn plain_resolved(inlines: &[Inline]) -> String {
    let mut out = String::new();
    for item in inlines {
        match item {
            Inline::Text { text, .. } => out.push_str(text),
            Inline::Link { inlines, .. } => out.push_str(&plain_resolved(inlines)),
            Inline::NoteRef { label, .. } => out.push_str(label),
            Inline::Image { .. } => {}
        }
    }
    out
}
