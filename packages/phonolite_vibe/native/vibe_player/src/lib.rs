//! C interface to the VIBE picker, for VIBE shuffle over the songs downloaded to a device.
//!
//! The app adds each downloaded song and its vectors to a catalogue, starts a player from that catalogue, and tells
//! the player how each song it served ended. Like a server's VIBE session, every answer names the song to play now and
//! the song after it if that one plays through, so the app prepares gapless playback the same way for both.
//!
//! Songs are named by the position at which the app added them, counting from 0. Every function catches panics and
//! reports them as a failed call, so a defect cannot unwind into the caller. A catalogue or player must not be used
//! from two threads at once.

#![deny(unsafe_op_in_unsafe_fn)]

use std::collections::HashMap;
use std::panic::{catch_unwind, AssertUnwindSafe};
use std::ptr;
use std::sync::Arc;

use vibe_picker::{Catalogue, Outcome, Session, TrackIndex, TrackInput, DIMENSIONS};

/// Bytes of one song's vectors: the opening vector and then the body vector, each number 127 times its value.
pub const VECTOR_BYTES: usize = 2 * DIMENSIONS;

/// The song played to its end by itself.
pub const OUTCOME_FINISHED: i32 = 0;
/// The song played to its end on repeat at least once more before playback moved on.
pub const OUTCOME_REPEATED: i32 = 1;
/// The listener moved on after the time heard.
pub const OUTCOME_SKIPPED: i32 = 2;

/// Songs gathered for a player, with the position each was added at.
#[derive(Default)]
pub struct CatalogueBuilder {
    tracks: Vec<TrackInput>,
    positions: HashMap<String, i64>,
}

/// One listening session: the song it serves now, and the session as it will be once that song plays through.
pub struct Player {
    session: Session,
    positions: HashMap<String, i64>,
    current: TrackIndex,
    preview: Option<(Session, TrackIndex)>,
}

impl Player {
    /// Takes every song from `builder` and serves the first pick after `start`, or `None` when nothing is servable.
    fn start(builder: &mut CatalogueBuilder, start: Option<&str>, seed: u64) -> Option<Self> {
        let CatalogueBuilder { tracks, positions } = std::mem::take(builder);
        let catalogue = Arc::new(Catalogue::new(tracks));
        let start = start.and_then(|id| catalogue.index_of(id));
        let mut session = Session::new(catalogue, start, seed);
        let current = session.pick()?;

        Some(Self {
            preview: preview(&session, current),
            session,
            positions,
            current,
        })
    }

    /// Hears how the current song ended and serves the next one. A finished song is followed by the song the preview
    /// picked, which a gapless player is already playing. Returns false when nothing is left to serve.
    fn next(&mut self, outcome: Outcome, liked: bool) -> bool {
        let current = self.current;
        let pick = match self.preview.take().filter(|_| outcome == Outcome::Finished) {
            Some((session, pick)) => {
                self.session = session;
                self.session.set_liked(current, liked);
                pick
            }
            None => {
                self.session.set_liked(current, liked);
                self.session.record(current, outcome);
                match self.session.pick() {
                    Some(pick) => pick,
                    None => return false,
                }
            }
        };
        self.serve(pick);

        true
    }

    /// Starts again from a song the listener tapped, which plays now; the next pick follows it. A tapped song the
    /// catalogue does not hold keeps the taste learned so far. Returns false when nothing is left to serve.
    fn restart(&mut self, tapped: &str) -> bool {
        if let Some(tapped) = self.session.catalogue().index_of(tapped) {
            self.session.restart_from(tapped);
        }

        self.preview = None;
        match self.session.pick() {
            Some(pick) => {
                self.serve(pick);
                true
            }
            None => false,
        }
    }

    fn serve(&mut self, pick: TrackIndex) {
        self.current = pick;
        self.preview = preview(&self.session, pick);
    }

    fn position(&self, track: TrackIndex) -> i64 {
        self.positions[self.session.catalogue().id(track)]
    }
}

/// The session as it will be once `current` plays through, and the song it picks then.
fn preview(session: &Session, current: TrackIndex) -> Option<(Session, TrackIndex)> {
    let mut preview = session.clone();
    preview.record(current, Outcome::Finished);
    let next = preview.pick()?;

    Some((preview, next))
}

/// Runs `call`, answering `failed` if it panics.
fn guarded<T>(failed: T, call: impl FnOnce() -> T) -> T {
    catch_unwind(AssertUnwindSafe(call)).unwrap_or(failed)
}

/// # Safety
///
/// `bytes` is null or points to `length` readable bytes.
unsafe fn text<'a>(bytes: *const u8, length: usize) -> Option<&'a str> {
    if bytes.is_null() {
        return None;
    }

    // SAFETY: the caller guarantees `length` readable bytes at the non-null `bytes`.
    std::str::from_utf8(unsafe { std::slice::from_raw_parts(bytes, length) }).ok()
}

/// A new, empty catalogue. Free it with [`phonolite_vibe_catalogue_free`], also after starting a player from it.
#[no_mangle]
pub extern "C" fn phonolite_vibe_catalogue_new() -> *mut CatalogueBuilder {
    guarded(ptr::null_mut(), || Box::into_raw(Box::default()))
}

/// Adds a song: its UTF-8 ID, its [`VECTOR_BYTES`] vector bytes and its length in seconds, where 0 or less means
/// unknown. Returns the song's position, or -1 for a null argument, an ID that is not UTF-8, or an ID already added.
///
/// # Safety
///
/// `builder` comes from [`phonolite_vibe_catalogue_new`] and is not freed. `id` points to `id_length` readable bytes
/// and `vectors` to [`VECTOR_BYTES`] readable bytes.
#[no_mangle]
pub unsafe extern "C" fn phonolite_vibe_catalogue_add(
    builder: *mut CatalogueBuilder,
    id: *const u8,
    id_length: usize,
    vectors: *const i8,
    seconds: f64,
) -> i64 {
    guarded(-1, || {
        // SAFETY: the caller guarantees a live builder used by no other thread, and readable `id` bytes.
        let (Some(builder), Some(id)) =
            (unsafe { builder.as_mut() }, unsafe { text(id, id_length) })
        else {
            return -1;
        };
        if vectors.is_null() || builder.positions.contains_key(id) {
            return -1;
        }

        // SAFETY: the caller guarantees VECTOR_BYTES readable bytes at the non-null `vectors`.
        let vectors = unsafe { std::slice::from_raw_parts(vectors, VECTOR_BYTES) };
        let mut opening = [0; DIMENSIONS];
        let mut body = [0; DIMENSIONS];
        opening.copy_from_slice(&vectors[..DIMENSIONS]);
        body.copy_from_slice(&vectors[DIMENSIONS..]);

        let position = builder.tracks.len() as i64;
        builder.positions.insert(id.to_owned(), position);
        builder.tracks.push(TrackInput {
            id: id.to_owned(),
            opening,
            body,
            artists: Vec::new(),
            seconds: (seconds.is_finite() && seconds > 0.0).then_some(seconds as f32),
        });

        position
    })
}

/// Credits an artist, by UTF-8 ID, on the song added last. Songs sharing a credited artist are spaced apart. Returns
/// 1, or 0 for a null argument, an ID that is not UTF-8, or a catalogue without songs.
///
/// # Safety
///
/// `builder` comes from [`phonolite_vibe_catalogue_new`] and is not freed. `artist` points to `artist_length` readable
/// bytes.
#[no_mangle]
pub unsafe extern "C" fn phonolite_vibe_catalogue_add_artist(
    builder: *mut CatalogueBuilder,
    artist: *const u8,
    artist_length: usize,
) -> i32 {
    guarded(0, || {
        // SAFETY: the caller guarantees a live builder used by no other thread, and readable `artist` bytes.
        let (Some(builder), Some(artist)) = (unsafe { builder.as_mut() }, unsafe {
            text(artist, artist_length)
        }) else {
            return 0;
        };
        let Some(track) = builder.tracks.last_mut() else {
            return 0;
        };
        track.artists.push(artist.to_owned());

        1
    })
}

/// Frees a catalogue. Null is ignored.
///
/// # Safety
///
/// `builder` is null or comes from [`phonolite_vibe_catalogue_new`] and is not used afterwards.
#[no_mangle]
pub unsafe extern "C" fn phonolite_vibe_catalogue_free(builder: *mut CatalogueBuilder) {
    if !builder.is_null() {
        // SAFETY: the caller hands over the builder [`phonolite_vibe_catalogue_new`] allocated.
        guarded((), || drop(unsafe { Box::from_raw(builder) }));
    }
}

/// Starts a player from every song in `builder`, which is left empty. `start` is the UTF-8 ID of the song playing
/// now, which seeds the taste, or null for none. Returns null when no song can be served or an argument is invalid.
/// Free the player with [`phonolite_vibe_player_free`].
///
/// # Safety
///
/// `builder` comes from [`phonolite_vibe_catalogue_new`] and is not freed. `start` is null or points to `start_length`
/// readable bytes.
#[no_mangle]
pub unsafe extern "C" fn phonolite_vibe_player_start(
    builder: *mut CatalogueBuilder,
    start: *const u8,
    start_length: usize,
    seed: u64,
) -> *mut Player {
    guarded(ptr::null_mut(), || {
        // SAFETY: the caller guarantees a live builder used by no other thread.
        let Some(builder) = (unsafe { builder.as_mut() }) else {
            return ptr::null_mut();
        };
        let start = if start.is_null() {
            None
        } else {
            // SAFETY: the caller guarantees `start_length` readable bytes at the non-null `start`.
            match unsafe { text(start, start_length) } {
                Some(start) => Some(start),
                None => return ptr::null_mut(),
            }
        };

        Player::start(builder, start, seed)
            .map_or(ptr::null_mut(), |player| Box::into_raw(Box::new(player)))
    })
}

/// The position of the song the player serves now, or -1 for a null player.
///
/// # Safety
///
/// `player` is null or comes from [`phonolite_vibe_player_start`] and is not freed.
#[no_mangle]
pub unsafe extern "C" fn phonolite_vibe_player_current(player: *const Player) -> i64 {
    // SAFETY: the caller guarantees a live player used by no other thread.
    guarded(-1, || {
        unsafe { player.as_ref() }.map_or(-1, |player| player.position(player.current))
    })
}

/// The position of the song that follows the current one if it plays through, or -1 for none or a null player.
///
/// # Safety
///
/// `player` is null or comes from [`phonolite_vibe_player_start`] and is not freed.
#[no_mangle]
pub unsafe extern "C" fn phonolite_vibe_player_after_finish(player: *const Player) -> i64 {
    guarded(-1, || {
        // SAFETY: the caller guarantees a live player used by no other thread.
        let Some(player) = (unsafe { player.as_ref() }) else {
            return -1;
        };

        player
            .preview
            .as_ref()
            .map_or(-1, |(_, next)| player.position(*next))
    })
}

/// Reports how the current song ended, as an `OUTCOME_` value, with the milliseconds heard for a skip and whether the
/// listener likes it, and serves the next song. Returns 1, 0 when no song is left to serve, or -1 for an invalid
/// argument.
///
/// # Safety
///
/// `player` is null or comes from [`phonolite_vibe_player_start`] and is not freed.
#[no_mangle]
pub unsafe extern "C" fn phonolite_vibe_player_next(
    player: *mut Player,
    outcome: i32,
    heard_ms: u64,
    liked: i32,
) -> i32 {
    guarded(-1, || {
        // SAFETY: the caller guarantees a live player used by no other thread.
        let Some(player) = (unsafe { player.as_mut() }) else {
            return -1;
        };
        let outcome = match outcome {
            OUTCOME_FINISHED => Outcome::Finished,
            OUTCOME_REPEATED => Outcome::Repeated,
            OUTCOME_SKIPPED => Outcome::Skipped {
                heard_seconds: heard_ms as f32 / 1000.0,
            },
            _ => return -1,
        };

        i32::from(player.next(outcome, liked != 0))
    })
}

/// Starts again from the song with UTF-8 ID `tapped`, which the listener tapped and which plays now, and serves the
/// song after it. Returns 1, 0 when no song is left to serve, or -1 for an invalid argument.
///
/// # Safety
///
/// `player` is null or comes from [`phonolite_vibe_player_start`] and is not freed. `tapped` points to `tapped_length`
/// readable bytes.
#[no_mangle]
pub unsafe extern "C" fn phonolite_vibe_player_restart(
    player: *mut Player,
    tapped: *const u8,
    tapped_length: usize,
) -> i32 {
    guarded(-1, || {
        // SAFETY: the caller guarantees a live player used by no other thread, and readable `tapped` bytes.
        let (Some(player), Some(tapped)) = (unsafe { player.as_mut() }, unsafe {
            text(tapped, tapped_length)
        }) else {
            return -1;
        };

        i32::from(player.restart(tapped))
    })
}

/// Frees a player. Null is ignored.
///
/// # Safety
///
/// `player` is null or comes from [`phonolite_vibe_player_start`] and is not used afterwards.
#[no_mangle]
pub unsafe extern "C" fn phonolite_vibe_player_free(player: *mut Player) {
    if !player.is_null() {
        // SAFETY: the caller hands over the player [`phonolite_vibe_player_start`] allocated.
        guarded((), || drop(unsafe { Box::from_raw(player) }));
    }
}

#[cfg(test)]
mod tests;
