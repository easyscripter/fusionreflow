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
    mut parsed: ParsedBody,
    cover_href: Option<&str>,
    mut binaries: BinaryStore,
    hyphenator: Option<&Hyphenator>,
) -> ResolvedBook {
    // Load cover first so it is always ResourceId(0).
    let cover = cover_href.and_then(|href| binaries.load(href));

    // Collect all anchors (including inside nested Quote blocks) mapped to old top-level index.
    let mut raw_anchors: HashMap<String, usize> = HashMap::new();
    for (old_idx, node) in parsed.blocks.iter().enumerate() {
        collect_anchors(node, old_idx, &mut raw_anchors);
    }

    let note_ids: HashSet<String> = parsed.notes.keys().cloned().collect();
    let mut ctx = ResolveCtx {
        raw_anchors: &raw_anchors,
        note_ids: &note_ids,
        binaries: &mut binaries,
        used_notes: Vec::new(),
        used_notes_set: HashSet::new(),
    };

    // Single pass in document order: ResourceIds follow first encounter, and old_to_new tracks
    // every dropped block (invalid Figure or Quote emptied by invalid Figures).
    let mut old_to_new: Vec<Option<usize>> = Vec::with_capacity(parsed.blocks.len());
    let mut blocks: Vec<BlockNode> = Vec::with_capacity(parsed.blocks.len());
    for node in parsed.blocks {
        if let Some(block) = ctx.resolve_block(node.block) {
            old_to_new.push(Some(blocks.len()));
            blocks.push(BlockNode { block, src: None });
        } else {
            old_to_new.push(None);
        }
    }

    // Append referenced footnotes in order of first mention using the same `resolve_block`.
    let used_notes = std::mem::take(&mut ctx.used_notes);
    for note_id in used_notes {
        if let Some(note_drafts) = parsed.notes.remove(&note_id) {
            let note_blocks: Vec<BlockNode> = note_drafts
                .into_iter()
                .filter_map(|n| ctx.resolve_block(n.block))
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

    // Remap internal link targets from old top-level indices to final indices.
    patch_block_links(&mut blocks, &old_to_new);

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

fn collect_anchors(node: &DraftNode, top_idx: usize, anchors: &mut HashMap<String, usize>) {
    for id in &node.anchors {
        anchors.entry(id.clone()).or_insert(top_idx);
    }
    if let DraftBlock::Quote { blocks } = &node.block {
        for child in blocks {
            collect_anchors(child, top_idx, anchors);
        }
    }
}

fn map_index(old_to_new: &[Option<usize>], old_idx: usize) -> Option<usize> {
    old_to_new.get(old_idx..)?.iter().copied().flatten().next()
}

fn patch_block_links(blocks: &mut [BlockNode], old_to_new: &[Option<usize>]) {
    for node in blocks {
        match &mut node.block {
            Block::Heading { inlines, .. }
            | Block::Paragraph { inlines }
            | Block::ListItem { inlines, .. } => patch_inlines(inlines, old_to_new),
            Block::Figure { caption, .. } => patch_inlines(caption, old_to_new),
            Block::Quote { blocks } | Block::Footnote { blocks, .. } => {
                patch_block_links(blocks, old_to_new);
            }
            Block::Table(table) => {
                for row in &mut table.rows {
                    for cell in row {
                        patch_inlines(cell, old_to_new);
                    }
                }
            }
            Block::Code { .. }
            | Block::Formula { .. }
            | Block::Separator
            | Block::FixedPage { .. } => {}
        }
    }
}

fn patch_inlines(dst: &mut Vec<Inline>, old_to_new: &[Option<usize>]) {
    let old = std::mem::take(dst);
    for item in old {
        match item {
            Inline::Link {
                target: LinkTarget::Internal(old_idx),
                mut inlines,
            } => {
                patch_inlines(&mut inlines, old_to_new);
                if let Some(new_idx) = map_index(old_to_new, old_idx) {
                    dst.push(Inline::Link {
                        target: LinkTarget::Internal(new_idx),
                        inlines,
                    });
                } else {
                    append_inlines(dst, inlines);
                }
            }
            Inline::Link {
                target,
                mut inlines,
            } => {
                patch_inlines(&mut inlines, old_to_new);
                dst.push(Inline::Link { target, inlines });
            }
            Inline::Text { text, style } => push_text(dst, &text, style),
            other => dst.push(other),
        }
    }
}

struct ResolveCtx<'a> {
    raw_anchors: &'a HashMap<String, usize>,
    note_ids: &'a HashSet<String>,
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
                        if is_note && self.note_ids.contains(frag) {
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
                        if let Some(&old_idx) = self.raw_anchors.get(frag) {
                            if !resolved.is_empty() {
                                out.push(Inline::Link {
                                    target: LinkTarget::Internal(old_idx),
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
