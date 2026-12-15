#import <Foundation/Foundation.h>
#include "../../src/phonolite_vibe.h"

__attribute__((used)) static void *phonolite_vibe_keep_symbols[] = {
  (void *)phonolite_vibe_catalogue_new,
  (void *)phonolite_vibe_catalogue_add,
  (void *)phonolite_vibe_catalogue_add_artist,
  (void *)phonolite_vibe_catalogue_free,
  (void *)phonolite_vibe_player_start,
  (void *)phonolite_vibe_player_current,
  (void *)phonolite_vibe_player_after_finish,
  (void *)phonolite_vibe_player_next,
  (void *)phonolite_vibe_player_restart,
  (void *)phonolite_vibe_player_free,
};
