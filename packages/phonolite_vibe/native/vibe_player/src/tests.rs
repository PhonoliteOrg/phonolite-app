//! The C interface as the app uses it: songs go in by position, and every answer names songs by position.

use std::collections::HashSet;

use super::*;

/// A deterministic source of test vectors.
struct Noise(u64);

impl Noise {
    fn byte(&mut self) -> i8 {
        self.0 = self
            .0
            .wrapping_mul(6_364_136_223_846_793_005)
            .wrapping_add(1_442_695_040_888_963_407);
        ((self.0 >> 56) as u8) as i8
    }
}

struct Song {
    id: String,
    artists: Vec<String>,
    seconds: f64,
}

fn songs(count: usize) -> Vec<Song> {
    (0..count)
        .map(|number| Song {
            id: format!("song-{number}"),
            artists: vec![format!("artist-{number}")],
            seconds: 200.0,
        })
        .collect()
}

/// A catalogue holding `songs` in order, with made-up vectors.
fn catalogue(songs: &[Song]) -> *mut CatalogueBuilder {
    let builder = phonolite_vibe_catalogue_new();
    let mut noise = Noise(7);
    for (position, song) in songs.iter().enumerate() {
        let vectors = (0..VECTOR_BYTES).map(|_| noise.byte()).collect::<Vec<_>>();
        let added = unsafe {
            phonolite_vibe_catalogue_add(
                builder,
                song.id.as_ptr(),
                song.id.len(),
                vectors.as_ptr(),
                song.seconds,
            )
        };
        assert_eq!(added, position as i64);
        for artist in &song.artists {
            assert_eq!(
                unsafe {
                    phonolite_vibe_catalogue_add_artist(builder, artist.as_ptr(), artist.len())
                },
                1
            );
        }
    }

    builder
}

/// Starts a player over `songs` from the song at `start`, if any.
fn start(songs: &[Song], start: Option<usize>, seed: u64) -> *mut Player {
    let builder = catalogue(songs);
    let player = match start {
        Some(start) => {
            let id = &songs[start].id;
            unsafe { phonolite_vibe_player_start(builder, id.as_ptr(), id.len(), seed) }
        }
        None => unsafe { phonolite_vibe_player_start(builder, ptr::null(), 0, seed) },
    };
    unsafe { phonolite_vibe_catalogue_free(builder) };

    player
}

fn current(player: *mut Player) -> usize {
    let position = unsafe { phonolite_vibe_player_current(player) };
    assert!(position >= 0);

    position as usize
}

fn after_finish(player: *mut Player) -> Option<usize> {
    usize::try_from(unsafe { phonolite_vibe_player_after_finish(player) }).ok()
}

#[test]
fn a_finished_song_is_followed_by_the_song_offered_after_it() {
    let songs = songs(40);
    let player = start(&songs, Some(3), 1);

    for _ in 0..10 {
        let offered = after_finish(player).expect("a song after the current one");
        assert_eq!(
            unsafe { phonolite_vibe_player_next(player, OUTCOME_FINISHED, 0, 0) },
            1
        );
        assert_eq!(current(player), offered);
    }

    unsafe { phonolite_vibe_player_free(player) };
}

#[test]
fn no_song_plays_twice_whatever_the_listener_does() {
    let songs = songs(40);
    let player = start(&songs, Some(0), 2);
    let mut played = HashSet::from([0, current(player)]);

    for step in 0..30 {
        let outcome = [OUTCOME_FINISHED, OUTCOME_SKIPPED, OUTCOME_REPEATED][step % 3];
        assert_eq!(
            unsafe { phonolite_vibe_player_next(player, outcome, 4_000, i32::from(step % 5 == 0)) },
            1
        );
        assert!(
            played.insert(current(player)),
            "{} played twice",
            songs[current(player)].id
        );
    }

    unsafe { phonolite_vibe_player_free(player) };
}

#[test]
fn a_tapped_song_plays_now_and_the_next_pick_follows_it() {
    let songs = songs(40);
    let player = start(&songs, None, 3);
    let first = current(player);
    let tapped = &songs[(first + 1) % songs.len()].id;

    assert_eq!(
        unsafe { phonolite_vibe_player_restart(player, tapped.as_ptr(), tapped.len()) },
        1
    );
    let next = current(player);
    assert_ne!(songs[next].id, *tapped);
    assert_ne!(next, first);
    assert!(after_finish(player).is_some());

    unsafe { phonolite_vibe_player_free(player) };
}

#[test]
fn songs_by_one_artist_are_kept_apart() {
    // Four artists with ten songs each.
    let mut songs = songs(40);
    for (number, song) in songs.iter_mut().enumerate() {
        song.artists = vec![format!("artist-{}", number % 4), format!("guest-{number}")];
    }
    let player = start(&songs, Some(0), 4);
    let mut order = vec![0, current(player)];
    for _ in 0..12 {
        assert_eq!(
            unsafe { phonolite_vibe_player_next(player, OUTCOME_FINISHED, 0, 0) },
            1
        );
        order.push(current(player));
    }

    // With four artists, the gap of five songs cannot hold, but two neighbours never share one.
    for pair in order.windows(2) {
        assert_ne!(
            pair[0] % 4,
            pair[1] % 4,
            "{} follows {}",
            songs[pair[1]].id,
            songs[pair[0]].id
        );
    }

    unsafe { phonolite_vibe_player_free(player) };
}

#[test]
fn songs_shorter_than_a_minute_are_never_served() {
    let mut songs = songs(40);
    for song in songs.iter_mut().skip(1) {
        song.seconds = 30.0;
    }
    let player = start(&songs, None, 5);

    // With one servable song, it is served again rather than a short one.
    assert_eq!(current(player), 0);
    assert_eq!(after_finish(player), Some(0));
    assert_eq!(
        unsafe { phonolite_vibe_player_next(player, OUTCOME_SKIPPED, 1_000, 0) },
        1
    );
    assert_eq!(current(player), 0);

    unsafe { phonolite_vibe_player_free(player) };
}

#[test]
fn a_catalogue_with_nothing_servable_starts_no_player() {
    let mut songs = songs(5);
    for song in &mut songs {
        song.seconds = 900.0;
    }

    assert!(start(&songs, None, 6).is_null());
}

#[test]
fn invalid_arguments_fail_without_harm() {
    let builder = phonolite_vibe_catalogue_new();
    let vectors = [0_i8; VECTOR_BYTES];
    let id = "song";
    let artist = "artist";

    unsafe {
        assert_eq!(
            phonolite_vibe_catalogue_add_artist(builder, artist.as_ptr(), artist.len()),
            0,
            "no song yet"
        );
        assert_eq!(
            phonolite_vibe_catalogue_add(builder, id.as_ptr(), id.len(), vectors.as_ptr(), 200.0),
            0
        );
        assert_eq!(
            phonolite_vibe_catalogue_add(builder, id.as_ptr(), id.len(), vectors.as_ptr(), 200.0),
            -1,
            "a repeated ID"
        );
        assert_eq!(
            phonolite_vibe_catalogue_add(builder, [0xff_u8].as_ptr(), 1, vectors.as_ptr(), 200.0),
            -1,
            "not UTF-8"
        );
        assert_eq!(
            phonolite_vibe_catalogue_add(builder, id.as_ptr(), id.len(), ptr::null(), 200.0),
            -1
        );
        assert_eq!(
            phonolite_vibe_catalogue_add(
                ptr::null_mut(),
                id.as_ptr(),
                id.len(),
                vectors.as_ptr(),
                200.0
            ),
            -1
        );
        assert!(phonolite_vibe_player_start(ptr::null_mut(), ptr::null(), 0, 1).is_null());

        let player = phonolite_vibe_player_start(builder, ptr::null(), 0, 1);
        assert!(!player.is_null());
        assert_eq!(
            phonolite_vibe_player_next(player, 9, 0, 0),
            -1,
            "an unknown outcome"
        );
        assert_eq!(
            phonolite_vibe_player_next(ptr::null_mut(), OUTCOME_FINISHED, 0, 0),
            -1
        );
        assert_eq!(phonolite_vibe_player_current(ptr::null()), -1);
        assert_eq!(phonolite_vibe_player_restart(player, ptr::null(), 0), -1);

        phonolite_vibe_player_free(player);
        phonolite_vibe_player_free(ptr::null_mut());
        phonolite_vibe_catalogue_free(builder);
        phonolite_vibe_catalogue_free(ptr::null_mut());
    }
}
