# Phonolite project profile

This profile records Phonolite's concrete values for the [coding standards](standards/README.md). The standards hold the rules, and this file adds none. Its layout follows [process 1.2](standards/process/PROCESS-STANDARDS.md#12-project-profile) and [Flutter 2.11](standards/flutter/FLUTTER-STANDARDS.md#211-project-profile).

## Project

Phonolite is a Flutter application with native hosts for iOS, macOS, Android, Windows and Linux. The music server and command-line tools are separate Rust projects outside the scope of the standards.

Languages in use: Dart, Swift, Kotlin, C++, C and Rust in native packages.

Standards in use:

- [Process](standards/process/PROCESS-STANDARDS.md)
- [Flutter](standards/flutter/FLUTTER-STANDARDS.md), with its files for [Dart](standards/flutter/DART.md), [Swift](standards/flutter/SWIFT.md), [Kotlin](standards/flutter/KOTLIN.md), [C++](standards/flutter/CPP.md) and [C](standards/flutter/C.md)
- [Rust](standards/rust/RUST-STANDARDS.md), for the Rust code in native packages

## Source areas

Every Dart source file except `lib/main.dart` belongs to one of these area directories:

| Directory | Area |
| --- | --- |
| `lib/bootstrap/` | Bootstrap |
| `lib/pages/` | Pages |
| `lib/ui/` | UI |
| `lib/application/` | Application |
| `lib/data/` | Data |
| `lib/infrastructure/` | Infrastructure |

Additional application folders: `lib/application/presentation/` holds application-facing labels and helpers, and `lib/ui/shared/music/` holds shared music presentation.

## Native hosts

| Host | Location | Area folders in use |
| --- | --- | --- |
| iOS | `ios/Runner/` | PascalCase: `Bootstrap/`, `Data/`, `Application/`, `Infrastructure/`, `Pages/`, `UI/` |
| macOS | `macos/Runner/` | PascalCase: `Bootstrap/`, `Data/`, `Infrastructure/` |
| Shared Apple sources | `native/apple/` | PascalCase: `Data/`, `Infrastructure/`, compiled into both Apple targets |
| Android | `android/app/src/main/kotlin/com/phonoliteorg/phonolite_app/` | Lowercase subpackages: `bootstrap`, `data`, `application`, `infrastructure`, `ui` |
| Windows | `windows/runner/` (`.h`/`.cpp`) | `lower_snake_case`: `bootstrap/`, `data/`, `infrastructure/`, `ui/` |
| Linux | `linux/runner/` (`.h`/`.cc`) | `lower_snake_case`: `bootstrap/`, `data/`, `infrastructure/`, `ui/` |

Each host adds other areas, using the same naming, only when real work for them appears ([2.4](standards/flutter/FLUTTER-STANDARDS.md#24-platform-hosts)).

Native packages keep their own build integration and ABI:

| Package | Contents | Targets |
| --- | --- | --- |
| `packages/phonolite_opus/` | Opus decoding, built from the `third_party/opus` submodule | Android, iOS, macOS, Windows, Linux |
| `packages/phonolite_local_audio/` | Audio file decoding, in Rust | Android, iOS, macOS, Windows, Linux |
| `packages/phonolite_quic/` | QUIC streaming, in Rust | Android, iOS, macOS, Windows, Linux |
| `packages/phonolite_vibe/` | VIBE shuffle picker for downloaded songs, in Rust | Android, iOS, macOS, Windows, Linux |
| `packages/phonolite_native_build/` | Build hooks the native packages share | macOS |
| `packages/flutter_secure_storage_linux/` | Local copy of the plugin's Linux implementation | Linux |
| `packages/flutter_secure_storage_macos/` | Local copy of the plugin's macOS implementation | macOS |
| `packages/just_audio_windows/` | Local copy of the plugin's Windows implementation | Windows |

The renderer each class of device gets ([2.4](standards/flutter/FLUTTER-STANDARDS.md#renderer-selection)):

| Device | Renderer | Chosen by |
| --- | --- | --- |
| iOS | Impeller | The engine, which has no Skia option on iOS |
| Mac with Apple silicon | Impeller | The engine's default |
| Mac with an Intel processor | Skia | [`RendererSelectingDartProject`](macos/Runner/Bootstrap/RendererSelectingDartProject.swift). Frames took 57–75 ms on Impeller and under 10 ms on Skia |
| Android 9 and older | Skia | The engine |
| Android 10 and newer, Adreno 500 through 650 | Skia | [`RendererSelector`](android/app/src/main/kotlin/com/phonoliteorg/phonolite_app/bootstrap/RendererSelector.kt). The engine would use Impeller on OpenGL ES, which ran about 47 fps on a Pixel 3 XL where Skia ran 52 |
| Android 10 and newer, other GPUs | The engine's choice | The engine, normally Impeller on Vulkan. It uses Impeller on OpenGL ES for the Vulkan drivers it rejects, including some Huawei, Samsung Xclipse, PowerVR and MediaTek devices. That group has not been measured |
| Windows and Linux | Impeller | The engine's default. Skia has not been measured against it |

Flutter plans to remove the opt-out that both overrides use. The macOS override replaces the engine's internal `enableImpeller`, and Intel Macs return to Impeller without an error if the engine stops reading it. The Android override copies the engine's minimum API level and Adreno cutoff. Both were last compared with the engine source at Flutter 3.50.1.

## Tools and configuration

| Language | Tool | Configuration |
| --- | --- | --- |
| Dart | `dart format` and `flutter analyze` from the repository's Flutter SDK; `flutter_lints` plus `always_use_package_imports` and the async and error-handling [analyzer rules](standards/flutter/DART.md#known-traps) | `analysis_options.yaml` |
| Swift | `swift-format` | `ios/.swift-format`, `macos/.swift-format` |
| Kotlin | ktlint | `android/.editorconfig` |
| C++ | clang-format | `windows/.clang-format`, `linux/.clang-format` |
| C | clang-format | `macos/.clang-format` |
| Rust | `rustfmt` at 150 columns with four-space indentation | None yet. Pass `--config max_width=150` for new files, and keep formatting of existing files in its own commit |

The Android `.editorconfig` disables ktlint's `package-name` rule for the established `phonolite_app` package prefix; new package segments are still lowercase words.

Rust in native packages follows the [Rust standard](standards/rust/RUST-STANDARDS.md), which replaces Flutter Parts 3 and 4 for that code ([4.6](standards/flutter/FLUTTER-STANDARDS.md#46-other-languages)).

## Release readiness

Checklists for [2.12](standards/flutter/FLUTTER-STANDARDS.md#212-host-release-readiness). Check every item for a host before its release build.

| Host | Checklist |
| --- | --- |
| Android | Release builds sign with the key from `android/key.properties` and fail without it. `allowBackup` and `fullBackupContent` are off and `data_extraction_rules.xml` excludes every domain from cloud backup and device transfer. Only the components that must be exported are, and the media browse service limits callers. The media service returns `START_NOT_STICKY` and every foreground start reaches `startForeground`. Audio focus leaves ducking to the system and resumes after transient losses. The renderer override still matches the engine's minimum API level and Adreno cutoff |
| iOS | `ios/Runner/PrivacyInfo.xcprivacy` declares every required-reason API in use and is in the Runner target's resources. Launch sets the audio session category without activating it. Permission usage strings cover every requested permission |
| macOS | `macos/Runner/PrivacyInfo.xcprivacy` declares every required-reason API in use. Release builds are signed and notarized for distribution. On an Intel Mac, the startup log reports the Skia rendering backend |
| Windows | The installer and updater point at the published release artifacts, and release binaries are signed when a signing identity is available. Check the full-height sidebar and caption controls with a dialog open and at different display scales. Verify dragging, resizing, maximize/restore, minimize and both close-to-tray and quit behavior |
| Linux | Packages contain only the files listed for distribution, and secure storage errors are reported rather than crashing |

## Limits and enforcement

- Dart files under `lib/` must stay within 1,000 lines; structural tests enforce this ([Flutter 3.1](standards/flutter/FLUTTER-STANDARDS.md#31-files)).
- Structural checks live under `test/architecture/`. They cover dependency direction, documented source areas (parsed from the table above), private component trees and per-host layout. The [test index](test/README.md) lists all suites.
- [`AGENTS.md`](AGENTS.md) stays within 100 lines ([process 1.3](standards/process/PROCESS-STANDARDS.md#13-agent-instructions)).
- Starting the application, simulators, emulators, servers or background services for verification is not allowed ([process 3](standards/process/PROCESS-STANDARDS.md#3-verification)).
- No commit-message check is set up yet ([process 4.2](standards/process/PROCESS-STANDARDS.md#42-message-structure)). Check the trailers by hand.

## Binary and copied files

- `.gitattributes` uses `* text=auto` and lists `*.png` and `*.jpg` as binary. Other binary types rely on Git's own detection ([process 5](standards/process/PROCESS-STANDARDS.md#5-binary-and-copied-files)).
- `packages/phonolite_vibe` holds the server's `vibe_picker` crate, and changes to it start in the server repository. The [picker notes](packages/phonolite_vibe/native/vibe_player/vendor/README.md) record its origin.
- `packages/phonolite_local_audio` holds patched Symphonia decoders, two of which the server also carries. The [decoder notes](packages/phonolite_local_audio/native/local_audio/vendor/README.md) record their origins.
- No check compares the copies yet.

## Commit vocabulary

- `Changelog:` categories match the section headings of the release notes in `changelog/`: `Added`, `Changed`, `Fixed`, `Compatibility`, `Maintenance` or `None`.
- `Platforms:` values: `all`, `android`, `ios`, `macos`, `windows`, `linux`. Use `all` for shared Dart behavior.
- Integration branch: `main`. Contributors fork the repository; feature branches are optional, and every change merges into `main`.
