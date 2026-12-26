# Agent instructions

This file follows [process 1.3](standards/process/PROCESS-STANDARDS.md#13-agent-instructions). It defines how to work; the rules themselves are in the linked sections.

## Sources

- Read [PROJECT-PROFILE.md](PROJECT-PROFILE.md) and the standards it lists before changing code. The profile holds this repository's paths, tools, limits, release checklists and commit vocabulary.
- Never edit a file under `standards/`. A standard is changed in its own repository.
- Feature and protocol documents elsewhere in `docs/` describe behavior, not structure or style.

## Before starting

- Name the responsibility and its source area before writing code ([Flutter 5.1](standards/flutter/FLUTTER-STANDARDS.md#51-applying-the-standard)).
- For a defect, explain the cause from the code, or reproduce or instrument it to separate the candidate causes, before changing behavior ([process 2](standards/process/PROCESS-STANDARDS.md#2-applying-a-change)). If an attempt does not confirm the cause, revert it before trying the next.

## Triggers

| When you… | Apply | Leave as evidence |
| --- | --- | --- |
| add, extract, or move a component or helper | [Flutter 2.8](standards/flutter/FLUTTER-STANDARDS.md#28-independent-components-and-private-component-trees) | Check its call sites. Independently composed pieces have their own modules. Private implementation details stay with their owner. |
| rely on how a framework, library or platform API behaves | [Flutter 1.4](standards/flutter/FLUTTER-STANDARDS.md#14-verify-dont-assume), [Rust 1.4](standards/rust/RUST-STANDARDS.md#14-verify-consequential-api-behavior) | A comment stating the confirmed fact, where the decision depends on it |
| are about to write an encoder, parser, retry, queue, limiter, buffer or generation counter | [Flutter 3.6](standards/flutter/FLUTTER-STANDARDS.md#36-readable-operations), [Rust 3.1](standards/rust/RUST-STANDARDS.md#31-files-and-operations) | The existing owner used, or the reason none fits, in the commit body |
| derive one state from another | [Flutter 3.6](standards/flutter/FLUTTER-STANDARDS.md#36-readable-operations) | Separate named values where the two can disagree |
| add or change a preference remembered on the device | [Flutter 2.9](standards/flutter/FLUTTER-STANDARDS.md#29-runtime-and-resource-ownership) | Trace both the startup read and the update write through the preferences owner. Identify the feature that applies the value and what happens if applying or saving fails. |
| handle account identity, credentials, or session changes | [Flutter 2.9](standards/flutter/FLUTTER-STANDARDS.md#29-runtime-and-resource-ownership) | Trace identity and credential writes to the session owner, stale results to a revision check, and authenticated requests to their transport. |
| start a worker, isolate, request, stream, timer, subscription or native handle | [Flutter 2.9](standards/flutter/FLUTTER-STANDARDS.md#29-runtime-and-resource-ownership), [Flutter 3.9](standards/flutter/FLUTTER-STANDARDS.md#39-async-work-errors-and-resource-lifetime) | Code showing who stops it, its time bound, how waiters fail when it dies, and isolated cleanup |
| add a timeout or wait on I/O | [Flutter 3.9](standards/flutter/FLUTTER-STANDARDS.md#39-async-work-errors-and-resource-lifetime) | The underlying work is aborted on timeout, not just the wait |
| catch an error, or return an empty or default value after an operation | [Flutter 3.9](standards/flutter/FLUTTER-STANDARDS.md#39-async-work-errors-and-resource-lifetime) | A rethrow, a log through the logging owner, or a comment on why the failure does not matter |
| delete, reset or prune stored data, files or credentials | [Flutter 3.12](standards/flutter/FLUTTER-STANDARDS.md#312-durable-data) | Code distinguishing confirmed absence from unavailable or transient failure |
| write a file or database that must survive a crash | [Flutter 3.12](standards/flutter/FLUTTER-STANDARDS.md#312-durable-data) | Atomic write or transaction |
| change a stored key, value form, file extension, location or format | [Flutter 3.12](standards/flutter/FLUTTER-STANDARDS.md#312-durable-data), [Rust 3.6](standards/rust/RUST-STANDARDS.md#36-durable-data-paths-and-text) | The test that opens the old form, or the agreement in the commit body |
| count, truncate, compare or format text, dates or numbers | [Flutter 3.11](standards/flutter/FLUTTER-STANDARDS.md#311-text-locale-and-identity) | Grapheme-aware, Unicode-aware and locale-aware handling |
| cross a native, channel or process boundary | [Flutter 2.10](standards/flutter/FLUTTER-STANDARDS.md#210-cross-language-boundaries) | Failures converted at the boundary, return sentinels checked, owner re-checked in handlers |
| build or change an interactive control, modal or route | [Flutter 3.8](standards/flutter/FLUTTER-STANDARDS.md#38-ui-pieces-and-final-assembly) | Shared control layer used; focus, semantics, label, reduced motion and text scaling covered |
| add or change a platform host capability | [Flutter 2.12](standards/flutter/FLUTTER-STANDARDS.md#212-host-release-readiness) | The host's checklist in the profile updated |
| use an API listed as a trap | [Dart](standards/flutter/DART.md#known-traps), [Rust 4.3](standards/rust/RUST-STANDARDS.md#43-known-traps) | The listed alternative, or a comment on why it does not apply |
| fix a defect | [process 2](standards/process/PROCESS-STANDARDS.md#2-applying-a-change), [process 3](standards/process/PROCESS-STANDARDS.md#3-verification) | In the commit body: the mistake, the search for other occurrences and the regression test that fails without the fix |
| change behavior for performance | [process 2](standards/process/PROCESS-STANDARDS.md#2-applying-a-change) | Measurements before and after, and the hardware, in the commit body |
| write a test | [process 3](standards/process/PROCESS-STANDARDS.md#3-verification) | A test of behavior, never of source text |
| add a dependency, component or toolchain change | [process 4.1](standards/process/PROCESS-STANDARDS.md#41-scope) | Lockfiles regenerated, build outputs ignored, toolchain minimums raised together |
| port code from another project | [Flutter 1.4](standards/flutter/FLUTTER-STANDARDS.md#14-verify-dont-assume), [process 5](standards/process/PROCESS-STANDARDS.md#5-binary-and-copied-files) | Its source, version and license beside it; the independent check of its output |
| provide a value whose consumer compares it by identity | [Flutter 3.5](standards/flutter/FLUTTER-STANDARDS.md#35-encapsulation-data-and-equality) | The contract's statement; the test that reads it twice |
| are given a decision that outlasts the session | [process 1.3](standards/process/PROCESS-STANDARDS.md#13-agent-instructions) | Its entry in the repository, in the same change |

## Evidence

- Confirmed API facts go in a short comment beside the code that depends on them.
- Causes, searches for other occurrences, regression tests and measurements go in the commit body.
- Manual checks and anything not verified go in the final report.

## Self-review

Before reporting the work as finished:

1. Check the diff against every trigger above that applies, and confirm its evidence is present.
2. Apply the [Flutter review checklist](standards/flutter/FLUTTER-STANDARDS.md#52-review-checklist), and [Rust 5.1](standards/rust/RUST-STANDARDS.md#51-applying-and-reviewing-a-change) for Rust code.
3. If you find a rule broken in more than one place, say so and propose a mechanical check ([process 3](standards/process/PROCESS-STANDARDS.md#3-verification)).
4. If files changed on `main`, end the report with the commit offer described under [Commits and approval](#commits-and-approval).

## Verification limits

- Format and analyze affected files and run focused headless tests and the structural checks listed in the profile.
- Do not start the application, simulators, emulators, servers or background services.
- List the specific manual checks the developer should run for anything only the running app can show.

## Commits and approval

- Work and commit on the current branch, normally `main`. Do not create, switch, merge or delete branches, or use worktrees, unless the developer asks ([process 4.4](standards/process/PROCESS-STANDARDS.md#44-branches)).
- After any change to files on `main`, offer to commit: propose the message and list the files, then wait for explicit approval. Never commit, amend or rebase without it.
- Never push or force-push, and do not suggest pushing or give push commands. The developer decides when to push.
- Follow [process 4.2](standards/process/PROCESS-STANDARDS.md#42-message-structure) for the message, with `Changelog:` and `Platforms:` values from the [profile](PROJECT-PROFILE.md#commit-vocabulary).
- Commit only with the configured git identity. Do not pass `--author`, set `GIT_AUTHOR_*` or `GIT_COMMITTER_*`, or change `user.name` or `user.email`. If none is configured, ask the developer to set one.
- Never mention an agent, LLM or tool in commits: no `Co-Authored-By` trailers, tool or model names, or "Generated with" lines in messages, trailers or branch names.
- Do not skip hooks or bypass commit signing.
