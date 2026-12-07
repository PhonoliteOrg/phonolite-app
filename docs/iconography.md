# Phonolite icon design specification

Use a **24 × 24 unit artboard, a 2-unit centered stroke, and round caps and joins** for Phonolite’s monochrome interface icons. This is the default for editing the Flutter client, native media controls, server admin UI, and public website. The current artwork measurements below provide a baseline for comparing revisions.

## Vector construction

| Property | Editing standard |
| --- | --- |
| Artboard | `viewBox="0 0 24 24"`, square aspect ratio, center at `(12, 12)`. Use `width="24" height="24"` for standalone SVGs. |
| Outline | `fill="none"`, `stroke="currentColor"`, `stroke-width="2"`, `stroke-linecap="round"`, `stroke-linejoin="round"`. Center strokes on their paths. |
| Painted bounds | Start with a **20 × 20** painted square at `x=2…22`, `y=2…22`. Use roughly **20 × 16** for wide symbols and **16 × 20** for tall ones. Allow up to **22 units** on either axis when the silhouette needs it. Include stroke and caps in those dimensions. |
| Alignment | Start symmetric artwork on the integer grid. Align related horizontal and vertical segments to the same coordinates. Center asymmetrical shapes by eye against their neighbors in the actual control. Preserve the smaller silhouettes of chevrons, ellipses, checks, and close marks. |
| Detail | Aim for at least **2 units of clear space** between independent marks after applying their strokes. Follow the [small detail rule](#solid-small-details) for enclosed openings. Use the [bottom-right badge pattern](#bottom-right-badges) for variants that share a base icon. |
| Color and state | Inherit theme color from the shared Flutter control or web `currentColor`. Keep hover, focus, disabled, active, and destructive styling in the control. Use filled shapes for the state and silhouette exceptions below. |
| Export | Use simple paths and primitives. Keep the 24-unit viewBox when resizing. Preserve IDs only for needed resources such as a clip path, and keep those IDs unique when embedding inline. Use transparent negative space for cutouts. Avoid `vector-effect="non-scaling-stroke"` on icons so the artwork and its weight scale together. |

A 2-unit master stroke renders at `2 × rendered size / 24`. It is approximately **1.33 px at 16 px**, **1.50 px at 18 px**, **1.83 px at 22 px**, **2.00 px at 24 px**, **2.17 px at 26 px**, and **2.67 px at 32 px**. In Flutter, read the rendered size in logical pixels. In Android vectors, artwork uses viewport units and display dimensions use dp.

```svg
<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24"
     viewBox="0 0 24 24" fill="none" stroke="currentColor"
     stroke-width="2" stroke-linecap="round" stroke-linejoin="round">
  <path d="M12 5v14M5 12h14"/>
</svg>
```

### Solid small details

Fill a decorative enclosed opening when its clear width is **less than 1.5 px** at the icon’s smallest intended size at **1×**. Measure across the main opening after applying the stroke, using the inside width of a bar or the inside diameter of a circle. On the 24-unit artboard, multiply that clear width by `rendered icon size / 24` to get the rendered width. If the opening carries meaning, enlarge or simplify it until it reads clearly at that size.

Fill narrow chart bars and small dots with `currentColor` and preserve their outer painted shape. For example, leaving a 2.5-unit Stats bar hollow inside a 2-unit stroke would leave a 0.5-unit opening, about **0.42 px** in a 20 px icon. Use solid **3.75-unit-wide bars** on **6.75-unit centers** throughout the Stats family. Leave **3 units** of transparent space between adjacent bars and **2 units** of clearance between a base and its badge. At the 32 px sidebar size, the bars are **5 px** wide with **4 px** of space between them.

## Bottom-right badges

The **base** names the object. A single **badge** in its bottom-right corner specifies an action, a state, or a scope. A list with a plus reads as add to the list. The same list with a pencil reads as edit the list. A chart with a monitor reads as device-scoped statistics. Use the same base silhouette across those variants so the badge carries the difference.

### Composition grid

| Part | Specification on the 24-unit artboard |
| --- | --- |
| Base | Start with an **18 × 18 maximum painted box**, `x=2…20`, `y=2…20`. For 2-unit linework, fit centerlines into `x=3…19`, `y=3…19` and apply the 2-unit stroke after scaling. Move or trim the base around the badge while preserving its identifying features. Reuse the adapted base across the family. |
| Badge | Use an **11 × 11 maximum painted box**, `x=11.5…22.5`, `y=11.5…22.5`, centered at `(17, 17)`. This box takes up roughly one third of a typical 20 × 20 painted composite’s bounding area. Scale each symbol to its natural proportions and center it in the slot. Use the stroke weight below to fit its painted bounds. |
| Separation | Leave **2 units of clear space** between the nearest painted edges. Trim the base where it meets the badge, following the badge silhouette. For an overlap in a closed base outline, subtract the badge's painted shape expanded outward by 2 units from the base layer. Clear enclosed badge areas such as a monitor screen from the base layer so they stay transparent. |
| Alignment | Keep the badge slot fixed across the family and across text directions. Mirror the base independently where direction carries meaning. Judge the composite in its 24-unit box before exporting. |

Keep the base and badge as reusable source shapes. Reuse the same badge contours across bases and change only the base's cutout where the outlines overlap. Export the composition as one SVG in two groups, with the base first. Bake in coordinate scaling so both stroke weights stay consistent. Give the whole control one accessible name and expose the state in text or semantics when a badge conveys status.

### Badge stroke weights

Use the same **2-unit centered stroke** for the base and the badge, including plus, minus, cross, check, monitor, person, and sync. Fit the badge centerlines within `x=12.5…21.5`, `y=12.5…21.5` so the painted artwork stays in its 11-unit slot. Use round caps and joins. Simplify crowded badge shapes and retain meaningful openings. Use solid silhouettes for marks such as a small pencil, head, or state dot.

### Badge meanings

| Badge | Meaning in a composite | Example |
| --- | --- | --- |
| Plus | Add an item to the object, or create an object of that type when the label says so. | List + plus for **Add to playlist**. Image + plus for **Add artwork**. |
| Minus | Remove an item from the named collection. | List + minus for **Remove from playlist**. |
| Pencil | Edit the object or its contents. | List + pencil for **Edit tracks** in a playlist. |
| Cross | Clear the named set or cancel its operation. Use the label for the exact action. | List + cross for **Clear log** or **Clear all jobs and cache**. Use a trash symbol with an explicit label for deleting the object itself. |
| Check | Confirmed, ready, or complete. Give the state a consistent meaning within its family. | Cloud + check for **Listening history synced**. |
| Sync arrows | Synchronization in progress when used as a status. | Cloud + sync arrows for **Syncing listening history**. |
| Slashed circle | Unavailable or switched off. | Cloud + slashed circle for **offline** or **server sync disabled**. |
| Monitor or person | Scope. A monitor means this device. A person means the signed-in account. | Chart + monitor for **device stats**, chart + person for **account stats**. In a reset control, name the action and its scope in text. |
| Eighth note | Music content. | List + note for **Playlists**. |

### Worked example

This list and plus composite uses a shared list base. The bottom row stops short of the badge, leaving at least 2 units between the painted edges. A pencil or minus can reuse the same list and slot.

```svg
<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24"
     viewBox="0 0 24 24" fill="none" stroke="currentColor"
     stroke-linecap="round" stroke-linejoin="round">
  <g stroke-width="2">
    <path d="M3 3h16M3 8.25h16M3 13.5h5.5"/>
  </g>
  <g stroke-width="2">
    <path d="M12.5 17h9M17 12.5v9"/>
  </g>
</svg>
```

Use the playlist note, add, and edit icons as references for the shared list base, and use the Stats reset pair as references for transparent cutouts. Playlist add, Choose image, and server Add user use the same plus path. The playlist picker uses a standalone plus or minus because the row already names the playlist.

Check both parts at the smallest shipped size and against the plain base. At **16 px**, the badge fits within about **7.3 px**. The 2-unit stroke renders at **1.33 px** in both parts. If its meaning disappears at a small size, simplify it or use a labeled control with a standalone symbol.

## Control sizes and accessibility

Keep glyph size and target size independent. The Flutter playback HUD uses **22** logical pixels for compact icons, **24** for the command row and expanded touch controls, and **32** for expanded desktop icons, before applicable UI scaling. Touch targets are at least **48 × 48** and HUD buttons use **8** units of padding. `ObsidianNavIcon` defaults to a **32**-unit icon in a **52**-unit control before scaling and clamps the target to at least **48**. The Windows caption uses **14**-unit glyphs. Keep the existing control sizes when editing vectors.

Put the accessible name and toggle or selected state on the interactive control. In Flutter, `SvgAssetIcon` inherits icon theme color, size, opacity, and shadows and excludes the artwork from semantics. On the web, put the label on the button or link and use `aria-hidden="true"` and `focusable="false"` on its decorative inline SVG. Keep direction-aware back and forward navigation mirrored where the control already supports RTL. Playback skip icons represent time and retain their direction.

### Flutter stroke weight at display size

- Render stock UI glyphs through [PhonoliteIcon](../lib/ui/shared/design_system/icons/phonolite_icon.dart) and custom artwork through [SvgAssetIcon](../lib/ui/shared/design_system/icons/svg_asset_icon.dart). Both use the bundled SVGs. The `IconData` value identifies an icon for callers and the bundled font remains available for compatibility.
- Match the **glyph box size and layout scale** for peers in a row, action group, or state transition. At 24 logical pixels all ordinary outlines are 2 logical pixels thick. At 32 they are about 2.67. Give larger or smaller groups a shared size based on role. Keep tap target padding independent of the glyph box.
- Align the paint origin of untransformed Flutter SVGs to the nearest physical pixel. Apply the correction to the artwork and its shadow together so controls keep their layout and hit targets. Scaled and rotated icons follow their parent transform.
- Use the same base and badge weight in every outline family. The download progress ring uses the same `glyph size / 12` stroke as the surrounding status artwork. Filled playback symbols, solid details, and Windows caption glyphs use the geometry specified for their role.
- Verify straight strokes by comparing their alpha coverage across the stroke at the actual glyph size. Check 1×, 1.25×, and 2×. At fractional scales the coverage may land on different pixels, so use the total coverage across adjacent pixels to compare widths.

## Flutter icon families

| Family | Rule |
| --- | --- |
| Download status | Use the shared [DownloadStatusIcon](../lib/ui/shared/music/download_status_icon.dart) in track rows, Download Manager, and album and artist download summaries. Queued uses a clock, preparing and removing use an hourglass, downloading uses a progress ring, paused uses a circled pause, validating uses a magnifying glass, complete uses a circled check, failure or corruption uses a circled alert, and canceled uses a circled cross. |
| Download actions | Give the status and the action separate glyphs. Download uses the download arrow, Continue uses play, Retry uses reload, Remove uses the shared trash glyph, and Cancel uses a plain cross. A completed download keeps its check when a Remove action is available. |
| Destructive actions | Use `PhonoliteIcons.trash2` for deleting content. Use the shared danger foreground for enabled destructive controls in inline actions, button labels, and menus. Hover and focus preserve the danger color. Disabled controls use the muted foreground. |
| Playback toggles | Repeat-one adds a **1** inside the loop. Shuffle uses the same [Lucide crossing arrows](../assets/icons/lucide/shuffle.svg) in every mode. Active Shuffle uses the selected foreground and glow, and the control exposes the current mode in its accessible label. |
| Like | Use the same centered path for outline and filled hearts. The [LikeIcon](../lib/ui/shared/music/like_icon.dart) renders both states as SVGs so their painted center stays fixed during a toggle. |
| Cloud | Use the Tabler cloud for server controls. Listening history uses the bundled Lucide cloud for import and the original `cloud-check`, `cloud-sync`, and `cloud-off` vectors for status. |
| Windows caption | Use a dedicated **14 × 14** grid with a **1.5-unit** stroke and a common **10-unit painted width**. Keep at least one fully covered physical pixel across straight strokes at common Windows display scales. Maximize, Restore, and Close share a 10 × 10 footprint. Minimize centers a single horizontal line. |

## Flutter and native icon artwork

### Lucide

The app bundles **78 SVGs** and **72 font glyphs** from the local Lucide set. All SVGs use the 24-unit canvas and 2-unit outline. `heart-filled` uses the same vector as `heart` with a filled interior. `tag` has a filled dot.

The table gives the approximate **painted width × height** at a 24-unit SVG artboard or a 24-unit font em, including stroke and caps. The font widths are measured from the bundled outlines, whose bounds are centered on the square advance cell. An em dash indicates an SVG without a corresponding font glyph.

| Asset | SVG | Font |
| --- | ---: | ---: |
| `activity` | 22.0 × 22.0 | 22.0 × 22.0 |
| `antenna` | 22.0 × 22.0 | 22.0 × 22.0 |
| `arrow-left-right` | 18.0 × 20.0 | 18.0 × 20.0 |
| `audio-lines` | 22.0 × 20.0 | 22.0 × 20.0 |
| `bookmark` | 16.0 × 20.0 | 16.0 × 20.0 |
| `chart-no-axes-column` | 16.0 × 20.0 | 16.0 × 20.0 |
| `chart-pie` | 22.0 × 21.9 | 21.9 × 21.9 |
| `check` | 18.0 × 13.0 | 18.0 × 13.0 |
| `chevron-down` | 14.0 × 8.0 | 14.0 × 8.0 |
| `chevron-left` | 8.0 × 14.0 | 8.0 × 14.0 |
| `chevron-right` | 8.0 × 14.0 | 8.0 × 14.0 |
| `circle-alert` | 22.0 × 22.0 | 22.0 × 22.0 |
| `circle-arrow-down` | 22.0 × 22.0 | — |
| `circle-check` | 22.0 × 22.0 | 22.0 × 22.0 |
| `circle-dot` | 22.0 × 22.0 | 22.0 × 22.0 |
| `circle-pause` | 22.0 × 22.0 | 22.0 × 22.0 |
| `circle-x` | 22.0 × 22.0 | 22.0 × 22.0 |
| `circle` | 22.0 × 22.0 | 22.0 × 22.0 |
| `clock` | 22.0 × 22.0 | 22.0 × 22.0 |
| `cloud-check` | 22.0 × 19.5 | 22.0 × 19.5 |
| `cloud-off` | 22.0 × 22.0 | 22.0 × 22.0 |
| `cloud-sync` | 21.9 × 21.0 | 22.0 × 21.0 |
| `cloud` | 22.0 × 16.0 | 22.0 × 16.0 |
| `copy-check` | 22.0 × 22.0 | 22.0 × 22.0 |
| `copy` | 22.0 × 22.0 | 22.0 × 22.0 |
| `database` | 20.0 × 22.0 | 20.0 × 22.0 |
| `disc-3` | 22.0 × 22.0 | 22.0 × 22.0 |
| `download` | 20.0 × 20.0 | 20.0 × 20.0 |
| `ellipsis-vertical` | 4.0 × 18.0 | 4.0 × 18.0 |
| `ellipsis` | 18.0 × 4.0 | 18.0 × 4.0 |
| `folder` | 22.0 × 19.0 | 22.0 × 19.0 |
| `gauge` | 22.0 × 17.0 | 22.0 × 17.0 |
| `heart-filled` | 22.0 × 19.0 | — |
| `heart` | 22.0 × 19.0 | 22.0 × 19.0 |
| `hourglass` | 16.0 × 22.0 | 16.0 × 22.0 |
| `image-plus` | 21.0 × 21.0 | 21.0 × 21.0 |
| `inbox` | 22.0 × 18.0 | 22.0 × 18.0 |
| `layers-arrow-down` | 22.0 × 22.0 | — |
| `library-big` | 19.5 × 20.0 | — |
| `list-minus` | 20.0 × 16.0 | 20.0 × 16.0 |
| `list-music` | 20.0 × 16.0 | 20.0 × 16.0 |
| `list-plus` | 20.0 × 16.0 | 20.0 × 16.0 |
| `list-x` | 19.5 × 16.0 | 19.5 × 16.0 |
| `lock-keyhole` | 20.0 × 22.0 | 20.0 × 22.0 |
| `log-in` | 20.0 × 20.0 | 20.0 × 20.0 |
| `log-out` | 20.0 × 20.0 | 20.0 × 20.0 |
| `mic-vocal` | 18.2 × 22.0 | 18.2 × 22.0 |
| `music` | 20.0 × 20.0 | 20.0 × 19.9 |
| `notebook-pen` | 22.0 × 22.0 | 22.0 × 22.0 |
| `pause` | 16.0 × 20.0 | 16.0 × 20.0 |
| `pencil` | 22.0 × 22.0 | 22.0 × 22.0 |
| `play` | 18.0 × 20.0 | 18.0 × 20.0 |
| `plus` | 16.0 × 16.0 | 16.0 × 16.0 |
| `receipt-text` | 18.0 × 22.0 | 18.0 × 22.0 |
| `refresh-cw` | 20.0 × 20.0 | 20.0 × 20.0 |
| `repeat` | 20.0 × 22.0 | 20.0 × 22.0 |
| `rotate-ccw` | 20.0 × 20.0 | 20.0 × 20.0 |
| `rows-3` | 20.0 × 20.0 | 20.0 × 20.0 |
| `search` | 20.0 × 20.0 | 20.0 × 20.0 |
| `settings` | 19.9 × 22.0 | 19.9 × 22.0 |
| `shuffle` | 22.0 × 22.0 | 22.0 × 22.0 |
| `skip-back` | 20.0 × 18.0 | 20.0 × 18.0 |
| `skip-forward` | 20.0 × 18.0 | 20.0 × 18.0 |
| `speaker` | 18.0 × 22.0 | 18.0 × 22.0 |
| `square-check` | 20.0 × 20.0 | 20.0 × 20.0 |
| `square-power` | 20.0 × 20.0 | — |
| `square` | 20.0 × 20.0 | 20.0 × 20.0 |
| `star` | 22.0 × 21.1 | 22.0 × 21.1 |
| `tag` | 22.0 × 22.0 | 22.0 × 22.0 |
| `trash-2` | 20.0 × 22.0 | 20.0 × 22.0 |
| `trash` | 20.0 × 22.0 | 20.0 × 22.0 |
| `user-round` | 18.0 × 20.0 | 18.0 × 20.0 |
| `users-round` | 22.0 × 20.0 | 22.0 × 20.0 |
| `users` | 22.0 × 20.0 | 22.0 × 20.0 |
| `volume-2` | 22.0 × 18.0 | 22.0 × 18.0 |
| `volume-x` | 22.0 × 18.0 | — |
| `wifi-off` | 22.0 × 22.0 | 22.0 × 22.0 |
| `x` | 14.0 × 14.0 | 14.0 × 14.0 |

### Tabler and Phonolite variants

All nine assets are in [assets/icons/tabler](../assets/icons/tabler). The widths and heights below are painted extents in a 24-unit rendered box.

| Asset | Painted W × H | Stroke and construction |
| --- | ---: | --- |
| `brand-google-analytics` | 17.25 × 20.0 | Solid 3.75-unit Stats bars. The tallest bar stays in the middle. |
| `cloud` | 22.0 × 15.0 | Original 2-unit Tabler outline for Flutter server controls. |
| `edit` | 19.0 × 19.0 | 2-unit edit outline. |
| `playlist` | 19.1 × 20.2 | 2-unit list bars and a filled eighth note with a short flag. |
| `playlist-add` | 20.5 × 20.5 | 2-unit list bars and a 2-unit plus badge. |
| `playlist-edit` | 20.3 × 20.5 | 2-unit list bars and a solid pencil badge. |
| `reload` | 18.0 × 18.0 | 2-unit refresh outline. |
| `stats-reset-account` | 20.125 × 20.5 | Solid chart bars and a 2-unit person badge with a solid head. |
| `stats-reset-device` | 20.125 × 20.5 | Solid chart bars and a 2-unit monitor badge. |

The playlist and list-action SVGs share bars at `y=3, 8.25, 13.5`. Their 5.25-unit spacing renders as exactly **7 px** in a 32 px sidebar icon at 1×, so all three rows have the same antialiasing profile. The short bottom row leaves room for the badge. Compare playlist add beside the heart and speaker at 22 and 26. The reset icons share a chart, with a cutout following each badge. Compare them at 20 and 24. The reset control uses the plain chart when the action covers both device and account.

### Phonolite SVG assets

[The Phonolite SVG directory](../assets/icons/phonolite) contains the app’s local badge artwork. Flutter draws these SVGs alongside the stock Lucide SVGs. The font column above describes the bundled compatibility glyphs.

| Asset | Painted W × H | Use |
| --- | ---: | --- |
| `image-plus` | 20.5 × 20.5 | Choose a playlist image. The sun is a solid dot. |
| `list-minus` | 20.5 × 16.0 | Standalone design for removing an item from a list. |
| `list-x` | 19.5 × 19.5 | Clear logs or download jobs and cache. |
| `like` and `like-filled` | 22.0 × 19.0 | Centered outline and filled versions of the same heart. |
| `minus` | 16.0 × 2.0 | Remove a track from the named playlist row. |
| `repeat-one` | 20.0 × 22.0 | Repeat loop with a centered 1. |
| `window-minimize` | 10.0 × 1.5 | Windows caption line on a 14-unit grid. |
| `window-maximize`, `window-restore`, `window-close` | 10.0 × 10.0 | Windows caption outlines on a 14-unit grid. |

### Playback and operating-system exceptions

| Surface | Artwork and editing rule |
| --- | --- |
| Flutter primary playback | The mini bar and primary play/pause controls use filled Material `Icons.play_arrow` and `Icons.pause`. Preserve the filled pair and its center. The painted HUD ring is part of the button. |
| Flutter track row | The animated now-playing indicator paints three filled bars in **13 × 16** logical pixels, with **3**-unit bars, **2**-unit gaps, and **2**-unit corner radii. Edit the painter in [track_row_tile.dart](../lib/ui/shared/music/tracks/track_row_tile.dart). |
| Windows caption | Minimize, maximize, restore, and close use the dedicated caption SVGs in [windows_window_frame.dart](../lib/ui/shell/windows_window_frame.dart). |
| Android media notification | Seven generated `ic_lucide_*.xml` resources use **24 dp**, a **24 × 24** viewport, and a white **2-unit** stroke with round caps and joins. The sources are play, pause, skip back, skip forward, audio lines, and star, with a filled star for selected. See [Android drawables](../android/app/src/main/res/drawable). |
| iOS CarPlay | Ten template image sets inherit system tint. Five grid sets (disc, list music, filled heart, shuffle, ellipsis) have original light and dark colors. Both export **32, 64, 96 px** PNGs for **1×, 2×, 3×** from the SVGs. Use the same heart silhouette for outline and filled states. See [asset catalog](../ios/Runner/Assets.xcassets) and [renderer](../tools/render_lucide_native.cjs). |

## Server admin and public website

Use the common 24-unit canvas and 2-unit stroke for revised web interface outlines. Existing CSS determines the rendered size and can override SVG presentation attributes. Check both the markup and its selector when migrating an icon.

| Surface | Current artwork | Editing direction |
| --- | --- | --- |
| Server library | Six vendored Lucide SVGs in `web/static/icons/lucide/`. `user-round`, `disc-3`, and `music` mark result types. `chevron-left` and `chevron-right` handle navigation. `x` clears search. The paths match the app copies. | Carry shared path edits to both repositories. Keep their 2-unit outline and web accessibility attributes. |
| Server navigation and actions | `web/templates/partials/nav.html` contains menu, close, library, users, logs, performance, settings, power, sign-out, and restart. `layout.css` sets navigation SVGs to **18 px**, with **1.7-unit** strokes. `pages.css` sets server action symbols to **20/24 px**, with **1.7-unit** strokes. | Standardize the outline to **2 units** through the matching selectors in `web/static/css/`. Keep the current display sizes. |
| Server folders and sources | `partials/music_root_row.html` and `static/js/folder-browser.js` use **1.6-unit** outlines for folders at **22/24 px** and the browser chevron at **12 px**. Filled edit/delete paths appear in music-root and source rows. | Bring folders and the chevron to **2 units** with round caps and joins. Use matching outline edit and trash shapes in both row types. |
| Server users and dialogs | Add user in `templates/users.html` uses a 2-unit person outline and a 2-unit plus badge at **24 px**. Edit, delete, and revoke-sessions artwork uses filled paths. Modal close SVGs use **1.8 units at 20 px**. The user-sessions dialog uses a text multiplication sign. | Preserve the Add user badge. Use common outline edit/trash/sign-out icons and the shared `x` for close as those controls are revised. |
| Server library artwork fallback | The music-note fallback in `crates/server/src/admin/library/view/page.rs` declares **1.5 units**. `.artwork-placeholder svg` applies **1.4 units** and scales with the artwork tile. | Keep it a subdued illustration with its own width. Charts, spinners, and live status dots also have component-specific geometry. |
| Website download and external link | `web/templates/home.html` uses inline 24-unit SVGs. `web/static/styles.css` draws them at **16 px** with a **2.25-unit** round outline. | Use **2 units** when revising these arrows. Keep the **16 px** box and check legibility in the default, hover, and focus states. |
| Website mobile navigation | `web/static/styles.css` draws **18 × 2 px** CSS bars with outer centers at **±6 px** and rotates them into a close mark. | Preserve the bar geometry and transition unless migrating the control to a 24-unit SVG. |
| Website social links | GitHub is an inline filled mark in `web/templates/base.html`. Discord uses the filled `web/static/img/discord-icon.svg` as a mask. Both render at **20 px** and follow `currentColor`. | Preserve third-party silhouettes and the existing 20 px boxes. |

## Phonolite brand exports

Use the existing logo proportions, fills, and transparency for launchers, trays, splash screens, and favicons. The app ships a **2048 × 2048** square logo and a **1586 × 1570** transparent mark in [assets/images](../assets/images). Use the transparent mark’s proportions when exporting a new size and keep each platform’s existing crop and inset.

| Output | Source and current export |
| --- | --- |
| Android launcher and splash | `android/app/src/main/res/` contains **48, 72, 96, 144, 192 px** legacy launchers and **108, 162, 216, 324, 432 px** adaptive foregrounds. The adaptive foreground has a **28%** inset in its XML. The splash uses the **1586 × 1570** raster mark. |
| Apple launcher and splash | Preserve the slots in the iOS and macOS `Runner/Assets.xcassets/AppIcon.appiconset/Contents.json` manifests, including the **1024 px** export. The iOS launch image is in `LaunchImage.imageset`. |
| Windows and desktop tray | `phonolite-logo-windows.ico` and `phonolite-tray.ico` each contain **16, 24, 32, 48, 64, 72, 96, 128, 256 px** frames. Windows uses the tray ICO and the other desktop hosts use the transparent PNG for the tray. |
| Linux launcher | The desktop-entry generator wraps the transparent PNG in a **48 × 48** SVG with a **44 × 44** image area and **2-unit** inset, preserving aspect ratio. See [install_desktop_entry.py](../distribution_tools/linux/install_desktop_entry.py). |
| Server and website | Both use the transparent PNG brand mark and multi-size ICO favicons. The site also ships a **96 px** favicon, **180 px** Apple touch icon, and **192/512 px** maskable manifest icons. Its `favicon.svg` embeds the **1586 × 1570** PNG. |

## Editing and verification

1. Find the live renderer first. [PhonoliteIcon](../lib/ui/shared/design_system/icons/phonolite_icon.dart) routes stock icon identifiers to bundled SVGs. [SvgAssetIcon](../lib/ui/shared/design_system/icons/svg_asset_icon.dart) loads explicit variants. Edit the corresponding SVG and check it in its live control.
2. Keep the version and license notices with vendored artwork. [The Lucide manifest](../assets/icons/lucide/manifest.json) maps the font and platform exports. [The vendor script](../tools/vendor_lucide.py) copies the pinned upstream SVGs, subsets the upstream font, and generates the Dart identifiers and SVG lookup. Keep custom artwork outside the overwrite path or make the override explicit in the generator. The iOS renderer consumes the local SVG paths. Android XML comes from the vendor script, which sets stroke width and cap/join itself.
3. Compare at the actual control sizes before and after. Inspect **12–18** for dense web controls and window captions, **22/26** for the playback HUD, and **32** for navigation and CarPlay. Check the painted center, negative space, and clipping at **1× and 2×**. Compare same-role pairs and state variants side by side, including light/dark and disabled states where the surface supports them.
4. For implementation changes, run the focused Flutter widget tests below from the app repository. They cover glyph centering, theme tint and opacity, heart fill, playlist alignment, and accessible checkbox behavior. Inspect the server CSS cascade and any regenerated native assets for the same vector change.

```sh
flutter test --no-pub test/widgets/lucide_icon_alignment_test.dart test/widgets/lucide_icons_test.dart test/widgets/svg_asset_icons_test.dart
```
