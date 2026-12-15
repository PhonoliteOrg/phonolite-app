# phonolite_vibe

FFI bindings to the VIBE shuffle picker, for VIBE shuffle over the songs
downloaded to a device. The picker is the server's `vibe_picker` crate, vendored
under `native/vibe_player/vendor/` (see the README there).

## Build Requirements
1. Rust 1.85 or newer (`rustup`, `cargo`).
2. Android: `cargo-ndk` and the Android NDK.
3. iOS/macOS: Xcode command line tools (for `lipo`/`xcrun`).

## Notes
1. iOS CocoaPods runs `build_vibe_static.sh` to produce `libphonolite_vibe.a`.
   macOS uses a Flutter build hook to compile the same crate as a dynamic
   library and bundle `phonolite_vibe.framework`.
2. Android Gradle invokes `cargo ndk` to populate the plugin's `jniLibs`.
3. Windows/Linux CMake invokes `cargo build` and bundles the resulting library.

## Behaviour
A picker starts from the downloaded songs that have VIBE vectors and, like a
server's VIBE session, answers with the song to play now and the song after it
if that one plays through. Songs are named by their position in the list the
picker started from. Every call runs on a short-lived background isolate, one
at a time.

Tests that need the native library read its path from
`PHONOLITE_VIBE_LIBRARY` and are skipped without it.
