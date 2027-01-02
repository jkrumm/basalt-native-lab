// The Exact face of `../core` (all of lab-core, with tests): nothing here but the conversion to the types of
// `../module.contract`. An error is a field of the reply, never an `Err`: Apple hosts replace an `Err`'s text.
use std::sync::Arc;

use exact_lab::{Lab, Paths, Pool, whole};

use super::api::*;

#[derive(Default)]
pub struct Provider {
    lab: Option<Arc<Lab>>,
    thumbnails: Option<Pool>,
}

impl Provider {
    /// The lab, opened on the first call that needs it; a failed open is tried again by the next.
    fn lab(&mut self, context: &Context) -> Result<Arc<Lab>, String> {
        if let Some(lab) = &self.lab {
            return Ok(Arc::clone(lab));
        }
        let lab =
            Lab::open(&Paths::new(context.data_dir()?)).inspect_err(|e| eprintln!("lab: {e}"))?;
        self.lab = Some(Arc::clone(&lab));
        Ok(lab)
    }

    fn pool(&mut self) -> Result<&Pool, String> {
        if self.thumbnails.is_none() {
            self.thumbnails = Some(Pool::per_core().map_err(|e| e.to_string())?);
        }
        self.thumbnails
            .as_ref()
            .ok_or_else(|| "no thumbnail pool".to_owned())
    }
}

fn section_of(section: &exact_lab::Section) -> ReaderSection {
    ReaderSection {
        key: section.key.clone(),
        level: number(section.level),
        title: section.title.clone(),
        blocks: section
            .blocks
            .iter()
            .enumerate()
            .map(|(id, block)| ReaderBlock {
                id: number(id),
                kind: block.kind.name().to_owned(),
                quote: block.quote,
                level: number(block.level),
                marker: block.marker.clone(),
                pieces: block
                    .pieces
                    .iter()
                    .map(|piece| ReaderPiece {
                        id: number(piece.id),
                        md: piece.md.clone(),
                        plain: piece.plain.clone(),
                        spans: piece
                            .spans
                            .iter()
                            .map(|span| ReaderSpan {
                                name: span.name.to_owned(),
                                start: number(span.start),
                                end: number(span.end),
                            })
                            .collect(),
                    })
                    .collect(),
            })
            .collect(),
    }
}

/// A reply's value and error out of the core's result.
fn split<T>(result: Result<T, String>) -> (Option<T>, Option<String>) {
    match result {
        Ok(value) => (Some(value), None),
        Err(e) => (None, Some(e)),
    }
}

/// Counts, sizes, ids and times of the lab are far below 2^53, so an `f64` holds each exactly.
fn number<T: TryInto<i64>>(value: T) -> f64 {
    value.try_into().unwrap_or(i64::MAX) as f64
}

fn photo_of(p: exact_lab::Photo) -> Photo {
    Photo {
        id: p.id,
        url: p.url,
        sha256: p.sha256,
        bytes: number(p.bytes),
        author: p.author,
        author_url: p.author_url,
        landing_url: p.landing_url,
        licence: p.licence,
        title: p.title,
    }
}

fn card_of(c: exact_lab::Card) -> Card {
    Card {
        id: number(c.id),
        column_id: number(c.column_id),
        position: number(c.position),
        title: c.title,
        body: c.body,
        label: c.label,
        created: number(c.created),
        estimate: c.estimate.map(f64::from),
    }
}

fn role_of(r: exact_lab::Role) -> Role {
    Role {
        id: r.id,
        hex: r.hex,
    }
}

fn set_of(s: exact_lab::ThemeSet) -> ThemeSet {
    ThemeSet {
        id: s.id,
        dark: s.dark,
        increased_contrast: s.increased_contrast,
        roles: s.roles.into_iter().map(role_of).collect(),
        scalars: s
            .scalars
            .into_iter()
            .map(|m| Measure {
                id: m.id,
                value: m.value,
            })
            .collect(),
        easings: s
            .easings
            .into_iter()
            .map(|e| {
                let [x1, y1, x2, y2] = e.points;
                Easing {
                    id: e.id,
                    x1,
                    y1,
                    x2,
                    y2,
                }
            })
            .collect(),
    }
}

impl Operations for Provider {
    fn open(&mut self, context: &Context, _: OpenArgs) -> Result<Opened, String> {
        let counts = self.lab(context).and_then(|lab| {
            let mut cards = 0;
            for column in lab.columns()? {
                cards += lab.cards(column.id)?.len();
            }
            Ok((lab.catalogue_count()?, cards))
        });
        let (counts, error) = split(counts);
        let (photos, cards) = counts.unwrap_or_default();
        Ok(Opened {
            photos: number(photos),
            cards: number(cards),
            error,
        })
    }

    fn catalogue_page(
        &mut self,
        context: &Context,
        args: CataloguePageArgs,
    ) -> Result<Photos, String> {
        let page = self
            .lab(context)
            .and_then(|lab| lab.catalogue_page(whole(args.offset)?, whole(args.limit)?));
        let (page, error) = split(page);
        Ok(Photos {
            photos: page.unwrap_or_default().into_iter().map(photo_of).collect(),
            error,
        })
    }

    fn catalogue_count(
        &mut self,
        context: &Context,
        _: CatalogueCountArgs,
    ) -> Result<PhotoCount, String> {
        let (count, error) = split(self.lab(context).and_then(|lab| lab.catalogue_count()));
        Ok(PhotoCount {
            count: number(count.unwrap_or_default()),
            error,
        })
    }

    fn photo(&mut self, context: &Context, args: PhotoArgs) -> Result<PhotoFound, String> {
        let (photo, error) = split(self.lab(context).and_then(|lab| lab.photo(&args.id)));
        Ok(PhotoFound {
            photo: photo.map(photo_of),
            error,
        })
    }

    fn thumb_path(
        &mut self,
        context: &Context,
        args: ThumbPathArgs,
        sender: Sender<Thumb>,
    ) -> Result<(), String> {
        let lab = self.lab(context);
        let reply = |sender: Sender<Thumb>, path: Result<String, String>| {
            let (path, error) = split(path);
            // A closed page is not told; there is nobody left to tell.
            let _ = sender.send(Thumb {
                path: path.unwrap_or_default(),
                error,
            });
        };
        match lab.and_then(|lab| Ok((lab, self.pool()?))) {
            Ok((lab, pool)) => pool.submit(move || {
                if !sender.closed() {
                    let path =
                        whole(args.pixel_size).and_then(|size| lab.thumb_path(&args.id, size));
                    reply(sender, path);
                }
            }),
            Err(e) => reply(sender, Err(e)),
        }
        Ok(())
    }

    fn thumb_paths(
        &mut self,
        context: &Context,
        args: ThumbPathsArgs,
        sender: Sender<Thumbs>,
    ) -> Result<(), String> {
        let sender = Arc::new(sender);
        let failed = |sender: &Sender<Thumbs>, e: String| {
            let _ = sender.send(Thumbs {
                thumbs: Vec::new(),
                error: Some(e),
            });
        };
        let lab = self.lab(context);
        let opened = lab.and_then(|lab| Ok((lab, whole(args.pixel_size)?, self.pool()?)));
        match opened {
            Ok((lab, size, pool)) => {
                let open = Arc::clone(&sender);
                lab.thumbnail_window(
                    pool,
                    &args.ids,
                    size,
                    move || open.closed(),
                    move |window| {
                        // A closed page is not told; there is nobody left to tell.
                        let _ = sender.send(Thumbs {
                            thumbs: window
                                .thumbnails
                                .into_iter()
                                .map(|t| Thumbnail {
                                    id: t.id,
                                    path: t.path,
                                })
                                .collect(),
                            error: window.error,
                        });
                    },
                );
            }
            Err(e) => failed(&sender, e),
        }
        Ok(())
    }

    fn columns(&mut self, context: &Context, _: ColumnsArgs) -> Result<Columns, String> {
        let (columns, error) = split(self.lab(context).and_then(|lab| lab.columns()));
        Ok(Columns {
            columns: columns
                .unwrap_or_default()
                .into_iter()
                .map(|c| BoardColumn {
                    id: number(c.id),
                    position: number(c.position),
                    title: c.title,
                })
                .collect(),
            error,
        })
    }

    fn cards(&mut self, context: &Context, args: CardsArgs) -> Result<Cards, String> {
        let (cards, error) = split(
            self.lab(context)
                .and_then(|lab| lab.cards(whole(args.column_id)?)),
        );
        Ok(Cards {
            cards: cards.unwrap_or_default().into_iter().map(card_of).collect(),
            error,
        })
    }

    fn board(&mut self, context: &Context, _: BoardArgs) -> Result<Board, String> {
        let (board, error) = split(self.lab(context).and_then(|lab| lab.board()));
        let (revision, columns) = board.unwrap_or_default();
        Ok(Board {
            revision: number(revision),
            columns: columns
                .into_iter()
                .map(|(column, cards)| ColumnCards {
                    id: number(column.id),
                    position: number(column.position),
                    title: column.title,
                    cards: cards.into_iter().map(card_of).collect(),
                })
                .collect(),
            error,
        })
    }

    fn search(&mut self, context: &Context, args: SearchArgs) -> Result<Hits, String> {
        let hits = self.lab(context).and_then(|lab| {
            let limit = usize::try_from(whole(args.limit)?).map_err(|e| e.to_string())?;
            lab.search(&args.query, limit, args.commands)
        });
        let (hits, error) = split(hits);
        Ok(Hits {
            hits: hits
                .unwrap_or_default()
                .into_iter()
                .map(|hit| PaletteHit {
                    key: format!("{}{}", hit.command, hit.card),
                    command: hit.command.to_owned(),
                    card: number(hit.card),
                    column: number(hit.column),
                    title: hit.title,
                    context: hit.context,
                })
                .collect(),
            error,
        })
    }

    fn move_card(&mut self, context: &Context, args: MoveCardArgs) -> Result<Done, String> {
        let moved = self.lab(context).and_then(|lab| {
            let (id, column) = (whole(args.id)?, whole(args.to_column)?);
            lab.move_card(id, column, whole(args.to_position)?)
        });
        Ok(Done { error: moved.err() })
    }

    fn rename_card(&mut self, context: &Context, args: RenameCardArgs) -> Result<Done, String> {
        let renamed = self
            .lab(context)
            .and_then(|lab| lab.rename_card(whole(args.id)?, &args.title));
        Ok(Done {
            error: renamed.err(),
        })
    }

    fn duplicate_card(
        &mut self,
        context: &Context,
        args: DuplicateCardArgs,
    ) -> Result<Duplicated, String> {
        let (id, error) = split(
            self.lab(context)
                .and_then(|lab| lab.duplicate_card(whole(args.id)?)),
        );
        Ok(Duplicated {
            id: number(id.unwrap_or_default()),
            error,
        })
    }

    fn delete_card(&mut self, context: &Context, args: DeleteCardArgs) -> Result<Done, String> {
        let deleted = self
            .lab(context)
            .and_then(|lab| lab.delete_card(whole(args.id)?));
        Ok(Done {
            error: deleted.err(),
        })
    }

    fn set_card_estimate(
        &mut self,
        context: &Context,
        args: SetCardEstimateArgs,
    ) -> Result<Done, String> {
        let set = self
            .lab(context)
            .and_then(|lab| lab.set_card_estimate(whole(args.id)?, whole(args.estimate)?));
        Ok(Done { error: set.err() })
    }

    fn undo(&mut self, context: &Context, _: UndoArgs) -> Result<Changed, String> {
        let (changed, error) = split(self.lab(context).and_then(|lab| lab.undo()));
        Ok(Changed {
            changed: changed.unwrap_or_default(),
            error,
        })
    }

    fn redo(&mut self, context: &Context, _: RedoArgs) -> Result<Changed, String> {
        let (changed, error) = split(self.lab(context).and_then(|lab| lab.redo()));
        Ok(Changed {
            changed: changed.unwrap_or_default(),
            error,
        })
    }

    fn reader_chapters(
        &mut self,
        context: &Context,
        _: ReaderChaptersArgs,
    ) -> Result<Chapters, String> {
        let (chapters, error) = split(self.lab(context).and_then(|lab| lab.reader_chapters()));
        Ok(Chapters {
            chapters: chapters
                .unwrap_or_default()
                .into_iter()
                .map(|c| ChapterInfo {
                    file: c.file,
                    title: c.title,
                    words: number(c.words),
                })
                .collect(),
            error,
        })
    }

    fn reader_chapter(
        &mut self,
        context: &Context,
        args: ReaderChapterArgs,
    ) -> Result<ChapterFound, String> {
        let (chapter, error) = split(
            self.lab(context)
                .and_then(|lab| lab.reader_chapter(whole(args.index)?)),
        );
        Ok(ChapterFound {
            chapter: chapter.map(|c| Chapter {
                title: c.title,
                text: c.text,
            }),
            error,
        })
    }

    fn reader_series(&mut self, context: &Context, _: ReaderSeriesArgs) -> Result<Series, String> {
        let (points, error) = split(self.lab(context).and_then(|lab| lab.reader_series()));
        let points = points.unwrap_or_default();
        let values = || points.iter().map(|p| p.value);
        Ok(Series {
            low: values().reduce(f64::min).unwrap_or_default(),
            high: values().reduce(f64::max).unwrap_or_default(),
            points: points
                .into_iter()
                .map(|p| SeriesPoint {
                    date: p.date,
                    value: p.value,
                })
                .collect(),
            error,
        })
    }

    fn reader_document(
        &mut self,
        context: &Context,
        _: ReaderDocumentArgs,
    ) -> Result<ReaderDocument, String> {
        let (sections, error) = split(self.lab(context).and_then(|lab| {
            lab.reader_document()
                .map(|s| s.iter().map(section_of).collect())
        }));
        Ok(ReaderDocument {
            sections: sections.unwrap_or_default(),
            error,
        })
    }

    fn reader_find(
        &mut self,
        context: &Context,
        args: ReaderFindArgs,
    ) -> Result<ReaderFound, String> {
        let (found, error) = split(
            self.lab(context)
                .and_then(|lab| lab.reader_find(&args.query, whole(args.index)?)),
        );
        Ok(ReaderFound {
            count: found.map_or(0.0, |f| number(f.count)),
            index: found.map_or(0.0, |f| number(f.index)),
            hit: found.and_then(|f| f.hit).map(|h| ReaderHit {
                section: number(h.section),
                block: number(h.block),
                piece: number(h.piece),
                start: number(h.start),
                end: number(h.end),
            }),
            error,
        })
    }

    fn theme_sets(&mut self, _: &Context, _: ThemeSetsArgs) -> Result<ThemeSets, String> {
        let (sets, error) = split(exact_lab::sets());
        Ok(ThemeSets {
            sets: sets.unwrap_or_default().into_iter().map(set_of).collect(),
            error,
        })
    }

    fn accent_presets(
        &mut self,
        _: &Context,
        _: AccentPresetsArgs,
    ) -> Result<AccentPresets, String> {
        let (accents, error) = split(exact_lab::accents());
        Ok(AccentPresets {
            accents: accents
                .unwrap_or_default()
                .into_iter()
                .map(|a| AccentPreset {
                    id: a.id,
                    sets: a
                        .sets
                        .into_iter()
                        .map(|s| AccentSet {
                            set: s.set,
                            roles: s.roles.into_iter().map(role_of).collect(),
                        })
                        .collect(),
                })
                .collect(),
            error,
        })
    }
}
