#ifndef PHONOLITE_VIBE_H
#define PHONOLITE_VIBE_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

/* Songs are named by the position at which they were added, counting from 0. */

#define PHONOLITE_VIBE_VECTOR_BYTES 144
#define PHONOLITE_VIBE_OUTCOME_FINISHED 0
#define PHONOLITE_VIBE_OUTCOME_REPEATED 1
#define PHONOLITE_VIBE_OUTCOME_SKIPPED 2

typedef struct PhonoliteVibeCatalogue PhonoliteVibeCatalogue;
typedef struct PhonoliteVibePlayer PhonoliteVibePlayer;

PhonoliteVibeCatalogue *phonolite_vibe_catalogue_new(void);
int64_t phonolite_vibe_catalogue_add(PhonoliteVibeCatalogue *catalogue, const uint8_t *id, size_t id_length,
                                     const int8_t *vectors, double seconds);
int32_t phonolite_vibe_catalogue_add_artist(PhonoliteVibeCatalogue *catalogue, const uint8_t *artist,
                                            size_t artist_length);
void phonolite_vibe_catalogue_free(PhonoliteVibeCatalogue *catalogue);

PhonoliteVibePlayer *phonolite_vibe_player_start(PhonoliteVibeCatalogue *catalogue, const uint8_t *start,
                                                 size_t start_length, uint64_t seed);
int64_t phonolite_vibe_player_current(const PhonoliteVibePlayer *player);
int64_t phonolite_vibe_player_after_finish(const PhonoliteVibePlayer *player);
int32_t phonolite_vibe_player_next(PhonoliteVibePlayer *player, int32_t outcome, uint64_t heard_ms, int32_t liked);
int32_t phonolite_vibe_player_restart(PhonoliteVibePlayer *player, const uint8_t *tapped, size_t tapped_length);
void phonolite_vibe_player_free(PhonoliteVibePlayer *player);

#ifdef __cplusplus
}
#endif

#endif
