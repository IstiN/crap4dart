# Changelog

## 0.34.0 — 2026-01-02

Duplication and similarity improvements, modelled on what
[fastscan](https://github.com/crimeacs/fastscan) does for near-duplicate
search — its exact candidate filtering, its star clustering, its
token-level verification and its recall benchmarking:

- **Type-3 (edit-tolerant) clones in the `duplication` gate**: the new
  `ignore_gaps` knob (default `0`, exact blocks only) lets an alignment
  skip up to N tokens on one side to resume a match, so a copy with an
  inserted or deleted block is reported as one clone instead of two
  halves. Every resume needs a run of matching tokens, so a skip never
  swallows unrelated code. Clone extents are now the span *all*
  occurrences agree on (each occurrence keeps its own aligned range), so
  a clone no longer marks tokens its partner does not duplicate.
- **Diff mode keeps multi-location findings**: a violation may carry
  secondary locations (`GateViolation.related`) — a clone group's other
  occurrences, a similar-file cluster's other members, a file's
  duplicated lines — and survives filtering when *any* of them changed.
  Previously new code duplicating untouched code was silently dropped,
  because the reported line was the untouched occurrence.
- **Exact prefix filtering in the `similarity` gate**: candidate pairs
  now come from rarest-first prefix indexing (the PPJoin idea) instead of
  an inverted index capped at 100 postings, which discarded every
  high-frequency shingle and lost pairs on boilerplate-heavy corpora (120
  near-identical files produced no pairs at all). Candidates are verified
  by counting shared shingles with an early exit, and the count serves
  both thresholds. No pair that could cross a threshold is lost.
- **`cluster_mode` for the `similarity` gate**: `chain` (default,
  transitive merge) or `star`, where a cluster only takes a member
  through its representative, so no cluster lists a file that merely
  resembles another member. Clusters now name their `representative`
  (the member every member matches in star mode, the highest-degree
  member in chain mode); the `similarity` command prints it.
- **`check --format sarif`**: a SARIF 2.1.0 log for GitHub code scanning
  and other SARIF viewers — one rule per failing gate, one result per
  violation, secondary locations as `relatedLocations`.
- Recall-contract tests for the duplication knobs (exact copy, renamed
  locals, changed literal, inserted statement, renamed identifiers) and a
  brute-force equivalence test for the similarity pruning.

## 0.33.2 — 2026-12-16

- Updated dependencies to latest: analyzer 14.8.0, image 4.15.1, xml 7.4.0,
  test 1.34.0 (plus 24 transitive packages).
## 0.33.1 — 2026-12-16

- Fix: `map.json`'s `structure.cycles` section was not valid JSON (files
  were emitted via `List.toString()` without quotes). The structure
  section is now built through the JSON encoder, and a test parses the
  generated map.json with a standard JSON parser (reported by the Fa
  agent doing machine consumption of the cycles data).
## 0.33.0 — 2026-12-16

- New informational command `map`: deterministic AST-first code
  cartography, no LLM calls:
  - **FSM machines** — BLoC/Cubit emit graphs and enum-backed FSMs with
    `state is X` and `field == Enum.constant` guards, switch-case and
    direct/closure assignments (block + arrow), initial states, dead
    ends, no-constant-target insights, deduplicated transitions.
  - **Whole-code import map** — every file of every scanned repo with
    repo-root-relative anchors (`<pubspec-name>:lib/...`, basename
    fallback on collisions), entry/exit points and Tarjan SCC cycle
    groups (`structure.cycles` in map.json).
  - **Interactive cytoscape viewer** — Code map / FSM tabs, Dart-precomputed
    layered layout (no browser layout freezes), wheel pan / ctrl-wheel
    zoom, scope zoom, search, uncovered highlighting, hover tooltips
    with anchors and coverage.
  - **LCOV overlay** — red uncovered states/files, partial yellow,
    per-repo `coverage/lcov.info` auto-discovery, absolute `SF:` paths.
  - **LLM exports** — compact Mermaid + JSON graphs and adjacency lists
    (~6K tokens mermaid for a full FSM map).
- New gate `import_cycles` (34th): SCC-based import cycle groups above
  `max_cycle_size` (default 5) — cyclic facade libraries that hide real
  module size behind per-file limits. Warning severity by default,
  strict config validation, baseline/severity support. Already flags a
  7-file cycle in this repo itself (warning).
## 0.32.0 — 2026-11-30

Beta-grade breaking change, shipped opt-in: a new config key appears
and the loc report ordering changes, but defaults are untouched — an
upgrade is behavior-identical until a repo sets the new flag.

- **loc: `is_aggregate_parts`** (opt-in, default `false`): measure a
  library and its `part` files as one unit — the gate sums the parent
  with its non-excluded parts and checks the aggregate against
  `max_lines` / `entries` resolved for the parent, reporting at the
  parent's first `part` directive. Dart's compilation and privacy unit
  is the library, so a `part` group can no longer hide a big library
  behind the per-file boundary. Edges come from both directions (the
  parent's `part` directives and every file's `part of`, union-find,
  transitive — enhanced-parts chains group even when a part file fails
  classic parsing); orphan/dangling `part of` clusters with no
  declaring member stay standalone; excluded parts (`*.g.dart`,
  `*.freezed.dart`, `*.mocks.dart` by default) never count toward the
  aggregate and an excluded parent skips the whole family. Enforcement
  is only as complete as the scanned set: a `--diff`/`--staged`
  selection touching only part files checks them standalone (spec
  §11.1). Motivation and measurements (#37): fa harness
  `agent_cli.dart` = 36,999 lines across 81 files against a 2,800
  limit; dmtools-dart 13/13 part-groups over the 800 limit; pub-cache
  corpus 53 bypass cases; Flutter framework removed hand-written parts
  entirely (style guide: avoid `part of` — spaghetti, not lasagna).
- **loc: violations are ranked most-over-limit first** (ties by path).
  With aggregate mode the spread is huge (fa: 36,999 vs 2,880 lines
  over), and the biggest offender now leads the report instead of the
  alphabetically first file. Ordering change only — the same units are
  flagged either way; JSON output order follows the same ranking.
- New config key `gates.loc.is_aggregate_parts` (bool, default
  `false`): strict loader validation as usual — `is_aggregate_partz`
  stays an unknown-key error; template, README and spec §11.1 updated.

## 0.31.0 — 2026-11-17

- **New gate `implicit_state`** (33rd): surfaces implicit finite state
  machines — boolean-cluster FSMs (>= `min_flags` lifecycle bool flags
  mutated across methods), lifecycle flags or `status`-like fields
  mutated from >= `min_mutators` places, and `if` conditions branching
  on 2+ declared lifecycle flags of the same class. Syntactic
  name-shape detection on parsed sources: it marks candidates for an
  explicit enum/sealed-state refactor, it cannot prove reachability or
  races. Warning severity by default; `min_flags: 3`,
  `min_mutators: 2` defaults; unknown config keys are errors.
  Self-check runs clean on this repo (0 findings at default
  thresholds).
- **Mutation gate: integrity violations now fail the verdict** (found
  by the implicit-FSM audit): a run whose working tree did not restore
  cleanly was previously reported in the summary/stderr but could
  still pass on a perfect outcome table; it now fails with one
  violation per re-restored file ("treat the run as suspect").
- **Mutation cache: discard reasons are reported** — a cache thrown
  away for corrupt JSON, a non-object payload, a version mismatch or a
  meta mismatch now prints a one-line reason (stderr) instead of
  silently degenerating into a full re-run that looks identical to a
  warm one.
## 0.30.1 — 2026-11-06

- Profiler observer-effect fix (reported from flutter_js_widget_runtime:
  ~1 ms/vertex overhead made a THREE skinning profile useless): the
  collector flushed (read + decode + merge + encode + write + rename) on
  every 5th method exit. The flush now happens only at the outermost
  exit of a call tree (plus a bounded backstop), never in the nested
  hot path, and writes are per-isolate cumulative shards (`<output>.
  <shardId>.json`) replaced atomically — O(#methods) per flush, not
  O(#calls), and cross-isolate lost updates (the old shared-file
  read-merge-write race) are gone by design; the runner merges shards.
  Benchmark on a 450k-call nested hot loop: wall 23.3s -> 6.8s (sys
  15.2s -> 1.0s), per-call means no longer inflated (skinVertex min
  289µs -> ~0.2µs), call counts exact. `CRAP_PROFILE_FLUSH_MS` opts
  into interval throttling for outermost-heavy loops (bounded tail
  loss, documented).
- Memory and scale fixes for large trees (IstiN/crap4dart#34):
  - `GateContext` AST and line caches are now LRU-bounded (32 MB source
    bytes each, `cacheBudgetBytes` override) instead of retaining every
    touched file for the whole run.
  - The `similarity` gate stores shingle hashes (64-bit FNV-1a) instead
    of the full shingle token strings — scan memory drops by an order
    of magnitude on large corpora.
  - Exact similarity runs only on candidate pairs sharing at least one
    shingle hash (inverted index) instead of all file pairs — the
    pairwise pass is no longer quadratic in the file count.
  - A scan matching more than 20000 files fails the gate with an
    actionable message (narrow `include`/`dirs`, extend `exclude`)
    instead of exhausting heap; the standalone `similarity` command
    reports the same to stderr and exits 1.
  - Default similarity excludes gain `.worktrees/**` (parallel-agent
    scratch checkouts).

## 0.30.0 — 2026-10-30

- Visual-regression guard (IstiN/crap4dart#32):
  - `golden` gate option `require_viewport_matrix` (default false):
    every golden test file (anything invoking `matchesGoldenFile`)
    must vary the theme axis (light/dark) and the viewport axis
    (phone/desktop) — a single-surface golden silently misses
    regressions on the other surface, e.g. a theme scope lost on
    pushed routes. Matching is lexical over the file's identifiers,
    so app-specific helpers (`pumpGolden(tester, theme: ...,
    surfaceSize: ...)`) satisfy it; each missing axis is a violation
    on the test file.
  - `broken_goldens` opt-in sixth detector (`detect_blank: true`):
    blank scenes — at least `blank_ratio` (default 0.92, must be
    within 0–1) of the sampled pixels sharing one 12-bit-quantized
    color bucket (antialiased shades of one surface still count as
    blank). Catches goldens with no concrete visible content: lost
    scopes, empty fixtures, stub builds. Off by default: near-uniform
    goldens are legitimate for sparse scenes (a dark TUI with short
    lines of text is ~99% one color) — enable it for dirs holding
    full-screen UI scenes.
  - New `crap4dart goldens --scaffold` flag group (Flutter projects)
    generating the scene harness into `test/golden/`:
    `GoldenScaffoldApp` installs scopes via `MaterialApp.builder`
    ABOVE the Navigator (the exact class of bug that lost
    FahThemeScope on pushed Settings routes), `GoldenVariant`
    phone/desktop × light/dark matrix, `pumpGoldenScene(scrolled:)`
    drags past glass headers, `update_goldens.sh <scene>` regenerates
    ONE scene only (never unrelated baselines) and `montage.dart`
    rebuilds a `montage.html` contact sheet for the pixel-review
    step. `--dir`, `--force`, `--dry-run` flags.


## 0.29.0 — 2026-10-30

- New `non_null_assertion` gate (warning severity by default): flags
  every non-null assertion — the postfix `!` operator (`x!`,
  `map['k']!`, chains `a!.b!`) and the null-assert pattern
  (`case var x!`). A bang crashes on unexpected null where the
  null-safe alternatives carry the same intent with a readable check:
  `?.`/`??` (the check-then-bang ternary `E != null ? E!.m() : f`
  collapses to `E?.m() ?? f`; getters and record fields do not
  promote, so the collapse is the only bang-free form) and the
  null-check pattern (`case var x?`). `!=`, logical-not `!x`,
  `++`/`--`, `?.` and `??` are not flagged. Zero thresholds; every
  violation carries the file and line of the `!` token. Existing
  codebases adopt via baseline ratchet (`check --save-baseline`) or
  warning severity. Independently validated by DCM's
  `avoid-non-null-assertion`.

## 0.28.0 — 2026-10-29

- New `collapsible_flow` gate (warning severity by default): flags
  control-flow nesting that a semantics-preserving mechanical rewrite
  can flatten. Three checks: collapsible `if (a) { if (b) X }` merges
  into `if (a && b) X` (short-circuit preserves order — always
  equivalent, pattern `case` conditions never merge); redundant
  `else` after an always-exiting then-branch dedents (an inner `if`
  without `else` never counts as exiting — control falls through;
  `switch` bodies are not analyzed for case fall-through); and an
  `else if` after an always-exiting then is a chain-flattening hint
  (guard sequence or dispatch table — report-only). Independently
  validated by DCM's `avoid-collapsible-if`/`avoid-redundant-else`.
  Dogfooded: the gate's first self-scan found a collapsible if inside
  the `identical_branches` gate's own canonicalizer — fixed here.
- Config model: the post-0.25 gates (`string_hazards`,
  `identical_branches`, `enum_name_contract`, `collapsible_flow`) are
  grouped into a `QualityGatesConfig` subgroup to keep the
  `GatesConfig` constructor under the `method_size` parameter cap.
  YAML keys are unchanged (still top-level `gates.string_hazards` etc.
  — no `quality` nesting in the file).

## 0.27.0 — 2026-10-29

- `reorder` now covers enum member sections: the constants block (enum
  value order — `values`, `.index`, ordinal persistence) is never
  touched, while fields, constructors, getters and methods after the
  constants are reordered into the canonical order exactly like a class
  body. Previously the entire enum body was skipped, so a constructor
  above its field survived in enhanced enums. Byte-identical for
  enums without a member section; constants are copied verbatim
  (spacing included), so `.index`/`values` semantics cannot drift.

## 0.26.0 — 2026-10-29

- New `enum_name_contract` gate (warning severity by default): flags
  usages of the built-in `.name`/`.index` members inside enum
  declaration bodies — the persisted YAML/JSON value changes when a
  Dart identifier is renamed (`Color.red.name` is `"red"` until the
  constant is renamed). Provable receivers only: `this`, implicit
  `this` (bare `name`/`index` in instance members without local
  shadowing), the enum's own constants, `values` loop variables and
  index accesses, and parameters explicitly typed with the enum.
  Self-shadowing (`name`/`index` members declared by the enum) is
  respected; usages outside enum bodies are out of scope. Fix hint:
  declare a `final String value` field and contract on `.value`.
  Dogfooded: the gate found and this release fixes the two shipped
  violations (`ComplexityMetric.tryParse`, `DuplicationReport.tryParse`
  — both now contract on an explicit `value` field).

## 0.25.0 — 2026-10-28

- `memory` accepts positional test paths on the Flutter engine:
  `crap4dart memory test/foo_test.dart` measures that subset only
  (paths forward into both `flutter test` runs — targeted A/B without
  the whole-package cost). From a workspace root, the package root is
  inferred by walking up from the first path. Missing paths exit with
  a usage error naming them. Dart-engine behavior unchanged (paths
  already worked).

- Adopt four additional lints on top of `lints/recommended` and fix all
  findings: `prefer_const_constructors` (55 sites, via `dart fix`),
  `unnecessary_ignore` (3 stale `// ignore:` comments removed — a stale
  ignore silently eats the next occurrence of the real diagnostic),
  `unnecessary_lambdas` and `use_string_buffers` (zero findings today;
  adopted for the shapes they prevent — callback over-wrapping and
  O(n²) string concatenation in loops).

## 0.24.0 — 2026-10-27

- New `identical_branches` gate (warning severity by default): the
  copy-paste-edit bug family, compared by canonical form
  (formatting-, parenthesis- and comment-independent; commutative
  operands sorted; same-operator nests flattened) — (1) duplicate
  conditions in one if/else-if chain, (2) duplicate branch bodies in
  one chain (including `else` equal to its `then`; a single-statement
  block equals the naked statement), (3) duplicate or absorbed
  operands in one boolean chain (`a || a` collapses to `a`;
  `a || b && a` collapses to `a` by absorption — the extra terms are
  dead), (4) identical ternary
  branches (`c ? x : x`), (5) duplicate positional arguments in one
  call (`f(w, h, w)`; named arguments exempt — the name documents the
  slot — and all-literal argument lists exempt, so uniform-value APIs
  like `EdgeInsets.fromLTRB(8, 8, 8, 8)` stay quiet), and (6) duplicate
  catch bodies in one try. Only pieces of the same construct are
  compared; identical conditions in separate `if` statements are legal.
  Config keys: `enabled`, `severity`, `ignorable`.
- `ConfigException` file-level failures no longer render the path in
  the key slot (`Invalid config "x": x: config file not found` →
  `Invalid config "x": config file not found`); the duplicate-argument
  finding that surfaced it came from the new gate's first dogfood run.

## 0.23.0 — 2026-10-27

- New `string_hazards` gate (warning severity by default): flags string
  literals whose escaping or pattern usage contradicts the author's
  almost-certain intent — (1) escaped interpolations (`\$name` /
  `\${name}` in non-raw strings render literally) flagged only when the
  same identifier is interpolated elsewhere in the file, (2) raw
  `RegExp` patterns ending with `\$` (or starting with `\^`) where the
  end/start anchor was intended, and (3) regex anchors (`^` / unescaped
  trailing `$`) inside literal `String` patterns of
  `replaceFirst`/`replaceAll`/`replace*Mapped`/`split`, where they can
  only match that literal character. Config keys: `enabled`, `severity`,
  `ignorable`.

## 0.22.0 — 2026-10-27

- New `reorder` command: deterministically rewrites class members into
  the canonical Dart/Flutter order (constants, static fields, fields,
  constructors, static methods, getters/setters, public methods,
  private methods — same-kind members keep their relative order; a
  stable partition, never alphabetical). Doc comments, annotations and
  `//` comment blocks directly above a member (even separated by one
  blank line) move with it; enum bodies are untouched; CRLF files keep
  their line endings. Idempotent and byte-stable on canonical input —
  including single-line class bodies and members sharing the header
  line, which are preserved (and never corrupted) as-is.
  `--dry-run` lists would-change files and exits 2 for CI/pre-commit
  use.
- Ignore comments gain Dart-lint-style granularity alongside the
  legacy `// crap:ignore` / `// crap:ignore-file` (both unchanged):
  `// ignore:<gate-id>` suppresses that gate on the line (trailing
  or stacked above — several markers combine), `// ignore-file:<id>`
  that gate file-wide. One rule per marker; `// ignore:` with no id
  means every ignorable gate; unknown ids are inert. The
  `ignorable: true` opt-in still applies per gate.
- `scattered_constants` — new `aliases` rule (default on): a private
  pure value alias (`const _x = kY;`) is flagged as adding a name
  without information; the message says to reference the shared
  constant directly. Public declarations (re-export shims) are
  exempt; `aliases: false` switches the rule off.
- `folder_structure` — `dirs` entries accept glob patterns
  (`lib/src/*`, `packages/**`) expanding to every matching directory,
  and generated siblings of one source file (`magic.dart` +
  `magic.g.dart` + `magic.freezed.dart`) count as one logical unit;
  only a directory's own files count (nested directories are the
  organized form). New optional `config` map with per-pattern caps —
  `config: {lib/src: 3, 'lib/src/**': 30}` — taking precedence over
  `dirs`/`max_loose_files`, which stay fully backward compatible.

## 0.21.0 — 2026-10-23

- `scattered_constants` v2: new constant-regression rule — when a
  named `const` for a value already exists in the corpus, every
  hardcoded re-introduction flags immediately (any occurrence count),
  naming the constant and its `file:line`; scattered literals (no
  constant, `min_files`+ files) keep the extract-and-verify message.
- `scattered_fragments` gate removed — too noisy in practice; parked
  on the `feature/scattered-constants-gate` branch (0.20.0) should we
  return to it.

## 0.19.0 — 2026-10-24

- Flutter memory reports no longer show a misleading `0.0` for
  reclaimed-new-gen churn: the VM Service GC stream has no reclaimed
  counters, so `churnNewMb` (per test/suite) and `totalChurnMb` are
  JSON `null` there, a top-level `churnAvailable` flag says so, and
  the console prints "new-gen churn unavailable". Use `allocatedMb` /
  `totalAllocatedMb` (exact allocated bytes) as the churn metric on
  both engines; `--badge` follows the same rule. Dart-engine output
  is unchanged (numeric churn, `churnAvailable: true`).

## 0.18.0 — 2026-10-23

- New `record_named_fields` gate: record type annotations with unnamed
  fields and `.$N` positional accesses are flagged.
- New `inline_record_types` gate: inline record types in signatures
  must move behind one named `typedef` declaration.
- New `record_size` gate: records over `max_fields` (default 5,
  positional plus named) should be transformed into classes.
- `PreparedRun` (CLI run preparation) converted from a six-field
  record typedef to a class — the first `record_size` dogfooding fix.

All notable changes to this project will be documented in this file.

## Unreleased

### Added

- `identical_branches` gate (24th): fails `if`/`else if` chains that
  test the same condition twice — every later branch is unreachable,
  the copy-paste-edit bug family. Conditions compare by canonical form:
  whitespace-, parenthesis- and comment-independent, with operands of
  commutative operators sorted (`a == b` matches `b == a`) and
  `&&`/`||` nests flattened. Only conditions of one chain are compared
  (state may change between separate statements); `if case` links and
  `switch` are excluded. Enabled by default with `severity: warning`
  (reordering is only equivalent for side-effect-free operands).

### Fixed

- `gate_runner` ran `broken_goldens`, `test_assertions`,
  `folder_structure` and `external` twice per `check` (leftover from
  the external-gate commit); duplicate results are gone.

## 0.17.0 — 2026-10-23

### Added

- `memory --engine auto|dart|flutter` (default `auto`): Flutter test
  suites are now measurable. `auto` picks `flutter` when pubspec.yaml
  declares a `flutter:` dependency, else `dart`.
  - `flutter test` passes no VM flags through and the engine's
    `--dart-flags` whitelist rejects `--verbose_gc`; the Flutter mode
    instead re-runs every `flutter_tester` spawn traced by
    `flutter test --verbose --no-pub -j1 -r json` with the VM Service
    enabled, drives the suite over package:test's remote protocol
    (initial -> success -> run/close per test) and measures through
    the VM Service:
    - per-test ALLOCATED bytes — the allocation profile is reset
      before each test and read after it (exact, more precise than
      the Dart engine's reclaimed-new-gen proxy);
    - GC events from the `GC` stream, attributed by arrival;
    - old-gen growth chained across consecutive service events;
    - suite-load allocations read once before the first reset.
  - The tool deletes each file's temp dill when the file finishes and
    at -j1 outruns the measured copy: dills are snapshotted at trace
    time and the snapshots measured (and cleaned up after).
  - Every file executes twice (the tool's run plus the measured copy);
    trace paths must not contain commas (the tool prints its argv via
    plain `List.toString()`).
- Reports (both engines) gained `totalAllocatedMb` (JSON) and an
  `allocated` headline/column; the churn leaderboard sorts by
  allocation volume (Dart engine: reclaimed new-gen proxy; Flutter
  engine: profile-allocated bytes).

## 0.16.0 — 2026-10-22

### Added

- `memory` command (phase 1 of the memory-profiling plan): runs
  `dart --verbose_gc test --concurrency=1 -r json` and attributes GC
  events to tests — allocation churn (reclaimed new-gen MB,
  deterministic across runs) and old-gen growth (leak suspects).
  Per-test windows use each isolate's own clock (GC rows count from
  isolate start; the suite event time is the same zero); loading and
  teardown GCs land in an unattributed bucket. `--badge` writes a
  shields-style churn SVG (see `badges/memory.svg`).
- Dogfooding across three repos (file-level numbers stable across
  runs): crap4dart 497 tests / 245 MB (no heavy files — the earlier
  "30 MB" hotspots were detector artifacts, fixed by the
  window-only attribution); dmtools-dart 4254 tests / 1.5 GB (top:
  AiSyncTools transport test 35 MB, justified); flutter_agent 12387
  tests / 84 GB (top: `AC3 — status without id stays bounded` 2.5 GB
  churn + 14.7 MB retained — reported upstream).

## 0.15.0 — 2026-10-15

### Added

- **`similarity` gate + `crap4dart similarity` command**: file-level
  near-duplicate detection over any text corpus — markdown docs,
  source files of any language, raw text. Copied docs that drifted
  apart, twin templates differing by a heading, stale snapshot copies,
  generated files duplicating their sources: each clustered file gets
  a violation naming its counterparts and the strongest pair metrics.
  8-token shingles, Jaccard + containment thresholds, transitive
  clusters; markdown/code/raw normalization profiles (code fences,
  comments, import-family lines and literal values are normalized
  away). Opt-in (`enabled: false` by default) — explore with the
  informational `similarity` command, tune, then enforce, typically
  with a baseline so only new near-duplicates fail.
- **Native binary releases**: every `v*` tag now builds self-contained
  Linux x64/arm64 executables (`dart compile exe`, no Dart SDK needed
  at runtime) with SHA256 checksums attached to the GitHub release.

## 0.14.2 — 2026-10-15

### Fixed

- `broken_goldens` false positives against real-world goldens (measured
  on 187 current flutter_agent_harness goldens: 40 flagged before the
  fix, 1 documented residual after):
  - the tofu X must anchor its diagonals AT the box walls — the letter
    strokes inside a filled control (a white "S" on a Save button) also
    run a converge-merge-diverge cycle, but they start well inside the
    run and are now rejected;
  - hollow icon boxes must be RING-ISOLATED (the 2px ring around the
    box is pure background) — a copy icon's front panel has the rest of
    the glyph crossing it;
  - hollow icon boxes must have SQUARE corners and be 20-64 px —
    unchecked Material checkboxes are rounded 16-18 px squares;
  - solid glyph rectangles must have square corners — rows of rounded
    white dock/pagination tiles no longer read as Ahem text.
- `broken_goldens` measured on the 40 broken pre-font goldens from the
  flutter_agent_harness regression fixture: 30/40 detected (0/40
  before 0.14.1); the residual 10 carry only sub-20 px boxes and the
  fa_mark logo (a real image).

## 0.14.1 — 2026-10-15

### Added

- `broken_goldens`: two new broken-golden shape classes (fixes blind
  spots from issue #3):
  - hollow icon boxes — a square-ish bordered box (14-64 px) with
    continuous walls and an empty interior, what an unloaded icon font
    actually draws (no diagonal cross needed);
  - solid glyph runs — at least two distinct solid rectangles of the
    same vertical extent side by side with a small gap (Ahem fallback
    text, a font that failed to load in the test environment).
- `gates.duplication` `report: clones`: the summary now also carries
  the project-wide duplicated-line percentage, so a number is always
  present regardless of the report mode.

### Fixed

- `broken_goldens` false positives (issue #4):
  - the tofu X now requires the full life cycle — diagonals converge,
    MERGE into one central band and then DIVERGE again. A checkmark V
    (green Habit-Tracker-style tiles) converges to its vertex and
    never re-diverges, so those tiles pass;
  - overflow stripes require the checkerboard's equal-length yellow/
    black segments; amber digits on dark cards (4 px strokes on 7 px
    gaps) alternate but with unequal lengths and pass.

## 0.14.0 — 2026-10-12

### Added

- `gates.duplication`: PMD CPD parity, implemented natively (CPD itself
  has no Dart support):
  - `report: clones` — one violation per non-overlapping clone group
    (longest first), every occurrence location in the message;
    `percentage` stays the default.
  - `ignore_identifiers` — replace all identifiers with a placeholder
    before hashing (structure-only matching, CPD
    `--ignore-identifiers`); built-in/pseudo keywords included.
  - `ignore_imports` — exclude `import`/`export`/`part` directives
    from tokenization.
  - `skip_duplicate_files` — a file whose token stream equals an
    earlier file's is analyzed once (CPD `--skip-duplicate-files`).

### Fixed

- Duplication windows are now verified by actual token equality before
  reporting (Rabin-Karp fingerprint collisions no longer count as
  clones) and extended to the maximal extent the occurrences share.

## 0.13.0 — 2026-10-12

### Added

- `gates.complexity.metric`: `cyclomatic` (default) or `cognitive` —
  SonarSource-style cognitive complexity (flow breaks weighted by nesting
  depth; flat `else if` chains stay cheap, `&&`/`||` sequences count once
  per run). The CRAP score always uses cyclomatic complexity.

### Fixed

- Cyclomatic complexity now counts switch **expressions**
  (`return switch (x) { ... }`), their `when` guards, `if-case` guards,
  and `||`/`&&` patterns — previously all uncounted.
- The `nesting` gate no longer counts `else if` chains as nesting: a
  chained `if` keeps its originating `if`'s level, while an `if` inside
  an `else` block still adds one.

## 0.12.2 — 2026-10-11

### Added

- `mutation` gate: diff-scoped execution — under `--diff` / `--diff-base`
  only sites whose containing method intersects the changed lines are
  executed at all (sites outside the diff are neither executed nor
  counted), so a per-PR run pays only for the mutants of the changed
  methods.
- `mutation` gate: `scope_tests` (default false) — per-mutant test
  scoping to the derived test file(s) of the mutated file
  (`lib/src/foo/bar.dart` → `test/src/foo/bar_test.dart`,
  `test/foo/bar_test.dart`), falling back to `test_args` when no
  candidate exists. A scoped kill is monotone (the scoped invocation is
  a subset of the full suite) and is cached as a regular kill; a scoped
  survivor — a timeout included — is re-confirmed once against the full
  invocation, and only the confirmed outcome is reported and cached.

## 0.12.1 — 2026-10-11

### Fixed

- `mutation` gate integrity: a real run on a downstream project once
  ended with a leftover mutant on disk even though the per-site
  restore is `finally`-guarded (out-of-process defeat: external write
  or a killed VM between apply and restore). The engine now snapshots
  every file it will mutate before the loop and re-verifies the whole
  tree in an outer `finally`: any mismatch is re-restored and reported
  as `INTEGRITY: re-restored after run` in the summary plus a stderr
  warning, so silent tree corruption becomes a loud, self-healing
  error.

## 0.12.0 — 2026-10-11

### Added

- `mutation` gate hardening: digest-incremental killed-stays-killed
  cache. Per-method outcomes persist to
  `<projectRoot>/.crap-mutation-cache.json` (versioned envelope
  `{version, meta, methods}`) keyed by method identity (file +
  `className.methodName`) and an FNV-1a 64-bit digest of the method's
  exact AST source span (zero new dependencies). On later runs,
  covered mutants of unchanged methods with a matching site identity
  that were previously `killed` are replayed, not re-executed, and
  reported as `cached` in the summary; survivors always re-execute;
  changed/new methods re-execute fully; coverage gating is re-derived
  from fresh LCOV every run. The `meta` guard (tool version, operators,
  `test_args`) wipes the cache on mismatch; entries of vanished methods
  are pruned. New `gates.mutation` keys: `cache` (default true) and
  `test_args` (default `['test']` — full per-mutant test invocation
  args; strict validation: non-empty list of non-empty strings).
- `mutation` gate (22nd gate, disabled by default): mutation testing
  adapted from the unclebob/mutator research conclusions. A
  declarative category-tagged operator table (`arithmetic`, `boundary`,
  `equality`, `logical`, `boolean`, `constant`, `unary`) is matched on
  parsed ASTs (token offsets, never regex); covered sites are mutated
  one at a time and the test suite re-runs per mutant (non-zero exit
  kills — compile errors included; timeout counts as survived).
  Uncovered sites are excluded from the score. New `gates.mutation`
  keys: `min_score` (0.8), `max_survivors` (0), `timeout_seconds`
  (60), `max_mutants` (500), `operators` (all), `exclude` (generated +
  `test/**`), plus the standard `enabled`/`severity`/`ignorable`. One
  `GateViolation(file, line)` is reported per survived mutant, so diff
  mode and baselines work unchanged.

## 0.10.0 - 2026-09-28

### Added

- `duplication` gate: new `sources` key — additional file/directory paths
  (resolved against the project root) unioned into the duplication scan,
  enabling cross-module duplicate detection in monorepos without widening
  the CRAP analysis scope.

### Changed

- Dependencies refreshed: `analyzer` 7.3 -> 14.4 (new "parts" AST —
  `ClassDeclaration.namePart.typeName`, `NamedType.name`,
  `NamedArgument`/`Argument` model, `body.members`, `isComplete`),
  `xml` 7.1, `test` 1.32, `lints` 6.1.

