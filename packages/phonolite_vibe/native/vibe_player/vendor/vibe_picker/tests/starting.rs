use std::collections::HashSet;
use std::sync::Arc;

use vibe_picker::{Catalogue, Outcome, Session};

use crate::support::{catalogue, cluster, listener, play, track, CLUSTERS};

/// How many of the next `count` picks come from each cluster, when nothing is said about them.
fn next_clusters(session: &mut Session, catalogue: &Catalogue, count: usize) -> [usize; CLUSTERS] {
    let mut clusters = [0; CLUSTERS];
    for _ in 0..count {
        clusters[cluster(session.pick().unwrap(), catalogue)] += 1;
    }

    clusters
}

#[test]
fn a_chosen_song_draws_the_first_picks_near_it() {
    let catalogue = catalogue();
    let mut near = 0;
    let mut total = 0;
    for seed in 0..10 {
        let mut session = Session::new(Arc::clone(&catalogue), Some(track(&catalogue, 2, 0)), seed);
        for _ in 0..3 {
            let pick = session.pick().unwrap();
            near += usize::from(cluster(pick, &catalogue) == 2);
            total += 1;
        }
    }

    assert!(near * 10 >= total * 8, "{near} of {total} first picks were near the chosen song");
}

#[test]
fn without_a_chosen_song_the_first_picks_spread_out() {
    let catalogue = catalogue();
    for seed in 0..10 {
        let mut session = Session::new(Arc::clone(&catalogue), None, seed);
        let clusters = (0..CLUSTERS)
            .map(|_| cluster(session.pick().unwrap(), &catalogue))
            .collect::<HashSet<_>>();
        assert!(clusters.len() >= 3, "seed {seed} explored only {clusters:?}");
    }
}

#[test]
fn moving_on_from_the_chosen_song_is_not_a_skip_against_it() {
    let catalogue = catalogue();
    let start = track(&catalogue, 1, 0);
    let mut skipped = Session::new(Arc::clone(&catalogue), Some(start), 3);
    let mut untouched = skipped.clone();

    skipped.record(start, Outcome::Skipped { heard_seconds: 1.0 });

    let liked = listener(1);
    assert_eq!(play(&mut skipped, &catalogue, 10, &liked), play(&mut untouched, &catalogue, 10, &liked));
}

#[test]
fn restarting_from_a_tapped_song_follows_it_and_keeps_played_songs_out() {
    let catalogue = catalogue();
    let mut session = Session::new(Arc::clone(&catalogue), Some(track(&catalogue, 0, 0)), 5);
    let before = (0..8).map(|_| session.pick().unwrap()).collect::<HashSet<_>>();

    let tapped = track(&catalogue, 3, 29);
    session.restart_from(tapped);
    let after = (0..20).map(|_| session.pick().unwrap()).collect::<Vec<_>>();

    assert!(
        after.iter().all(|pick| !before.contains(pick) && *pick != tapped),
        "a played song came back"
    );
    let near = after[..3].iter().filter(|pick| cluster(**pick, &catalogue) == 3).count();
    assert!(near >= 2, "only {near} of the first three picks after the tap were near it");
}

#[test]
fn a_tapped_song_keeps_leading_after_other_music_is_finished() {
    let catalogue = catalogue();
    let mut led = 0;
    for seed in 0..10 {
        let mut session = Session::new(Arc::clone(&catalogue), Some(track(&catalogue, 0, 0)), seed);
        session.restart_from(track(&catalogue, 2, 0));
        for number in 1..4 {
            session.record(track(&catalogue, 1, number), Outcome::Finished);
        }

        led += next_clusters(&mut session, &catalogue, 5)[2];
    }

    assert!(led >= 35, "{led} of 50 picks followed the tapped song after three songs of other music");
}

#[test]
fn songs_tapped_in_a_row_lead_together() {
    let catalogue = catalogue();
    let mut led = [0; CLUSTERS];
    for seed in 0..10 {
        let mut session = Session::new(Arc::clone(&catalogue), Some(track(&catalogue, 0, 0)), seed);
        session.restart_from(track(&catalogue, 1, 0));
        session.pick();
        session.restart_from(track(&catalogue, 3, 0));

        let next = next_clusters(&mut session, &catalogue, 10);
        led.iter_mut().zip(next).for_each(|(led, next)| *led += next);
    }

    assert!(
        led[1] >= 25 && led[3] >= 25,
        "picks by cluster were {led:?} after tapping songs from 1 and 3"
    );
}

#[test]
fn a_tap_after_listening_replaces_the_tap_before() {
    let catalogue = catalogue();
    let mut led = [0; CLUSTERS];
    for seed in 0..10 {
        let mut session = Session::new(Arc::clone(&catalogue), None, seed);
        session.restart_from(track(&catalogue, 1, 0));
        play(&mut session, &catalogue, 4, &listener(1));
        session.restart_from(track(&catalogue, 3, 0));

        let next = next_clusters(&mut session, &catalogue, 10);
        led.iter_mut().zip(next).for_each(|(led, next)| *led += next);
    }

    assert!(led[3] >= 80, "picks by cluster were {led:?} after moving from 1 to a song from 3");
}
