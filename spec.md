# crap4dart Specification

## 1. Purpose

`crap4dart` is a CRAP metric analyzer and quality-gate tool for Dart and
Flutter projects. It is a Dart port of the Java tool `crap4java`.

It shall:

- locate Dart source files to analyze
- parse Dart methods and compute cyclomatic complexity
- read LCOV coverage data and attribute it to methods
- combine complexity and coverage into CRAP scores
- print console or JSON reports sorted by worst score first
- run configurable quality gates over the project sources
- install a pre-commit hook and a CI workflow template
- fail when the maximum CRAP score exceeds the configured threshold or a
  quality gate fails

`crap4dart` is intended as a project-quality gate rather than a mutation
tool.

## 2. Scope

This specification defines:

- the command-line contract
- source file selection rules
- coverage handling
- method parsing behavior
- CRAP score computation
- report formats, ordering and exit codes
- the configuration file contract
- the quality gates and their semantics
- CPU profiling (`profile` command)
- hook and CI installation behavior

This specification does not define:

- semantic (resolved-AST) analysis
- automatic fixing of violations
- watch mode

## 3. Terminology

- `project root`
  The working directory from which `crap4dart` is invoked.

- `method metric`
  A single report row consisting of method identity, cyclomatic
  complexity, coverage, branch coverage and CRAP score.

- `coverage N/A`
  The state where no coverage data could be attributed to a method.

- `gate`
  A named quality check over the project sources, producing pass, fail or
  skip.

- `managed block`
  The region of an installed git hook delimited by the markers
  `# >>> crap4dart >>>` and `# <<< crap4dart <<<`.

## 4. Command-Line Interface

### 4.1 Commands

The tool shall support these commands:

- `crap4dart` (equivalent to `crap4dart analyze`)
- `crap4dart analyze [paths...]`
- `crap4dart check`
- `crap4dart init`
- `crap4dart install`
- `crap4dart profile`
- `crap4dart similarity [dirs...]`
- `crap4dart --help` / `crap4dart --version`

### 4.2 analyze Options

- `[paths...]`
  Files are analyzed directly; directories are expanded recursively to
  `.dart` files. Without paths, all `.dart` files under `lib/` and `bin/`
  are analyzed.

- `--changed`
  Analyze changed `.dart` files from `git status --porcelain`.

- `--threshold <value>`
  Override the configured CRAP threshold.

- `--lcov <path>`
  Override the configured LCOV file path.

- `--run-tests`
  Run the test suite with coverage before analyzing.

- `--config <path>`
  Use a non-default config file.

- `--format console|json`
  Select the report format (default: `console`).

- `--diff` / `--diff-base <ref>`
  Restrict the analysis to methods touched by `git diff` (see §9.3).
  `--diff` uses base `HEAD`; `--diff-base` implies `--diff` with the given
  ref. Shall not be combined with `--changed` or explicit paths.

- `--badge <path>`
  Write an SVG badge with the max CRAP score to `<path>` (see §9.4).

### 4.3 check Options

- `--all` (default), `--changed`, `--staged`
  Select target files: all files under `lib/` and `bin/`, changed files
  from `git status --porcelain`, or staged files from
  `git diff --cached --name-only --diff-filter=ACM`. `--changed` and
  `--staged` shall be mutually exclusive.

- `--only <ids>` / `--skip <ids>`
  Comma-separated gate id filters. Unknown gate ids shall be a usage
  error.

- `--diff` / `--diff-base <ref>`
  Restrict violations to added/changed lines (see §9.3). Shall not be
  combined with `--changed`/`--staged`.

- `--config <path>`, `--run-tests`, `--format console|json|sarif`
  As for `analyze`; `sarif` writes a SARIF 2.1.0 log (see §9.2.1).

### 4.4 init

Creates a fully commented default `crap4dart.yaml` in the current
directory. An existing file shall not be overwritten unless `--force` is
given; without `--force` the tool shall print an error to stderr and exit
with usage-error status.

### 4.5 install

- Installs a git hook (default `pre-commit`, overridable with `--hook`)
  that runs `crap4dart check --staged`.
- `--ci` additionally installs `.github/workflows/quality.yml`.
- `--force` allows merging into an existing foreign hook or overwriting
  an existing workflow file.
- `--config <path>` selects a non-default config file.

### 4.6 profile Options

- `[paths...]`
  Explicit test file or directory paths forwarded to the test runner.
  Without paths, the full test suite is run.

- `--name <pattern>`
  Run only tests whose name matches the given substring or regex.

- `--tags <t1,t2>`
  Run only tests with the given tags (comma-separated).

- `--exclude-tags <t1,t2>`
  Exclude tests with the given tags (comma-separated).

- `--threshold <ms>`
  Override the configured total-time threshold in milliseconds. Methods
  whose total time exceeds this value fail the run.

- `--top <N>`
  Limit the report to the `N` slowest methods (by total time). Defaults to
  the configured `top` (default 20).

- `--config <path>`
  Use a non-default config file.

- `--format console|json`
  Select the report format (default: `console`).

- `--diff` / `--diff-base <ref>`
  Restrict the report to methods touched by `git diff` (see §9.3). `--diff`
  uses base `HEAD`; `--diff-base` implies `--diff` with the given ref.

### 4.7 memory Options

- `[paths...]`
  Explicit test paths forwarded to the engine's test runner (`dart
  test` on the Dart engine; `flutter test` on the Flutter engine).
  When the working directory is not itself a Dart/Flutter package
  (workspace root), the package root is inferred by walking up from
  the first path; missing paths exit with a usage error naming them.

- `--top <n>` (default 20)
  How many entries each leaderboard prints.

- `--format console|json` (default console)
  Output format; `json` keeps stdout JSON-only (progress goes to
  stderr).

- `--badge <path>`
  Write a shields-style SVG badge (`memory churn | <N> MB`); green at
  or below, yellow at most twice, red over `--badge-threshold` MB
  (default 500).

- `--engine auto|dart|flutter` (default auto)
  Which test engine to measure; `auto` picks `flutter` when
  `pubspec.yaml` declares a `flutter:` dependency, else `dart`.

The `memory` command shall run `dart --verbose_gc test
--concurrency=1 -r json`, parse both output streams, and attribute GC
events to suites and tests:

- GC rows count their `start` column from ISOLATE start, not VM start;
  a suite's `suite` event `time` marks the same zero point in reporter
  ms, so each test's window in isolate-clock ms is
  (testStartMs − suiteEventMs … testDoneMs − suiteEventMs);
- the VM truncates isolate names in the GC table (`test_suite:fi…`) —
  rows are associated with the nearest preceding full-name spawn
  announcement (`…test.dart_N.dill`, N maps onto the N-th suite event),
  with a GC-number-continuation guard returning stragglers to the
  previous isolate; because announcements may lag or lead their rows,
  ONLY rows inside a suite's test windows are trusted: rows before the
  first window (isolate loading) or after the last (teardown), and
  rows of unmatched isolates, go to a separate UNATTRIBUTED bucket
  that never pollutes file totals;
- reported metrics per test/file: GC count (diagnostics only),
  reclaimed new-gen MB (churn — deterministic across runs), and signed
  old-gen growth MB (positive growth is a leak suspect only — much of
  it is reclaimed on teardown; judge by post-teardown steady state); the
  report also carries the unattributed GC list and its churn.

On Flutter projects (`--engine flutter`, or auto-detected), the
command shall run `flutter test --verbose --no-pub -j1 -r json` and
measure every traced `flutter_tester` spawn alongside it:

- `flutter test` passes no VM flags through and the engine's
  `--dart-flags` whitelist rejects `--verbose_gc`, so each traced
  spawn is re-run with the VM Service enabled instead
  (`--vm-service-port=0` replacing `--disable-vm-service`), pointed at
  a local WebSocket server, and DRIVEN over package:test's remote
  protocol (`initial` -> `success` -> `run`/`close` per test);
- the tool deletes each file's temp dill when the file finishes, and
  at `-j1` it outruns the measured copy — the dill is snapshotted the
  moment its spawn line is traced, and the snapshot is measured;
- per-test metrics come from the VM Service of the measured copy:
  ALLOCATED bytes (`getAllocationProfile` reset before each test,
  read after it — exact), GC events (the `GC` stream, attributed by
  arrival to the running test), old-gen growth (chained across
  consecutive service events); suite-load allocations are read once
  before the first reset;
- every file executes twice (the tool's run plus the measured copy) —
  the documented cost; spawn trace paths must not contain commas (the
  tool's plain `List.toString()` trace limitation).

Reclaimed-new-gen churn exists only on the Dart engine (`--verbose_gc`
table); the VM Service GC stream has no reclaimed counters, so on the
Flutter engine `churnNewMb` (per entry) and `totalChurnMb` are JSON
`null`, the top-level `churnAvailable` flag is `false`, and the console
says "new-gen churn unavailable" — never a fake `0.0`. Use
`allocatedMb` / `totalAllocatedMb` as the allocation-volume metric on
both engines; the `--badge` value follows the same rule (churn on Dart,
allocated volume on Flutter).

The command is informational: it exits 0 after a successful run and 1
on usage errors (no Dart or Flutter test suite found, no tests
executed).

### 4.7 Invalid Usage

The tool shall exit with usage-error status when argument parsing fails
and shall print usage information on CLI usage failure.

## 5. File Selection Rules

### 5.1 Default Source Discovery

In default mode the tool shall analyze all `.dart` files under the
directories listed in the `sources` config key (default `lib/` and, when
present, `bin/`), excluding files matching `**.g.dart`, `**.freezed.dart`,
`**.mocks.dart` and anything under `.dart_tool/`. Configured directories
that do not exist shall be silently skipped.

### 5.2 Changed-File Discovery

In `--changed` mode the tool shall invoke `git status --porcelain`, keep
modified, added, untracked and renamed entries (for renames, the new
path), retain only `.dart` files and sort them in path order.

In `--staged` mode the tool shall invoke
`git diff --cached --name-only --diff-filter=ACM` with the same filtering.

### 5.3 Explicit Paths

Explicit paths shall be expanded per §4.2, de-duplicated and sorted.

### 5.4 Empty Selection

If no Dart files are selected, the tool shall print
`No Dart files to analyze.` (or `No Dart files to check.`) and exit
successfully.

## 6. Coverage Pipeline

### 6.1 LCOV Input

Coverage shall be read from the LCOV file at the configured `lcov_path`
(default `coverage/lcov.info`). Only `SF`, `DA` and `BRDA` records shall
be interpreted. Absolute `SF` paths shall be relativized against the
project root.

### 6.2 Test Execution

When `coverage.run_tests` (or `crap.run_tests`) is true in the config, or
`--run-tests` is given, the tool shall run the test suite before reading
coverage:

- Flutter projects (pubspec depends on `flutter`):
  `flutter test --coverage`
- pure Dart projects: `dart test --coverage=coverage`, followed by
  `coverage:format_coverage` when `coverage/lcov.info` was not produced

In `check`, a test run that produces no coverage file shall fail with an
error and exit with usage-error status. In `analyze`, it shall degrade to
coverage N/A with a warning.

### 6.3 Missing Coverage Data

If no LCOV file exists:

- `analyze` shall print a warning to stderr and report coverage and CRAP
  as N/A; the threshold shall not be considered exceeded.
- the `test_coverage` gate shall fail when `coverage.required` is true
  and skip otherwise.

### 6.4 Coverage Attribution

Coverage shall be attributed to methods by line range: the `DA` records
within the method's start/end lines form the denominator, records with
hits > 0 the numerator. Branch coverage shall analogously use `BRDA`
records taken at least once. When no records fall inside a method's
range, coverage shall be N/A.

LCOV entries whose path is not project-relative (absolute, or escaping
the root via `..`) shall be ignored during attribution, so dependency
records (e.g. from the pub cache) are never matched to project files.

## 7. Dart Method Parsing

The tool shall parse Dart sources using `package:analyzer` unresolved
ASTs; full semantic resolution shall not be required.

### 7.1 Exclusions

The parser shall ignore constructors (except for parameter counting in
the `method_size` gate), abstract and bodyless methods, and nested
function declarations.

### 7.2 Complexity Counting

Cyclomatic complexity shall be computed from method bodies with base
value 1 and +1 for each: `if`, `for` (any form), `while`, `do`,
`catch` clause, `switch` case (including `default`), conditional
expression (`?:`), and each `&&`/`||` operator. Branches inside lambda
bodies count towards the enclosing method; nested named function
declarations do not.

## 8. CRAP Formula

For methods with known coverage, CRAP shall be computed as:

`CRAP = CC^2 * (1 - coverage)^3 + CC`

where `CC` is cyclomatic complexity and `coverage` the line coverage
fraction in `0.0..1.0`. Methods with coverage N/A shall have CRAP N/A.

## 9. Reports

### 9.1 Console Report

The analyze console report shall contain CRAP, COV%, BR%, CC, METHOD and
FILE:LINE columns, sorted by numeric CRAP descending with N/A entries
last, followed by a summary line with the maximum CRAP and the threshold
verdict.

The check console report shall print one `[PASS]`/`[FAIL]`/`[SKIP]` line
per gate with an optional summary, up to 20 violations per failed gate
(summarizing the remainder), and a final aggregate line.

### 9.2 JSON Report

With `--format json`, stdout shall contain only a single valid JSON
document:

- analyze: `command`, `threshold`, `maxCrap`, `passed`, and `methods`
  (same order as the console report; missing values are JSON `null`).
- check: `command`, `passed`, and `gates` with `id`, `status`
  (`passed`/`failed`/`skipped`), optional `summary` or `reason`, and
  `violations` (`file`, `line`, `message`).

Warnings shall go to stderr. Exit codes shall be identical to the console
format.

#### 9.2.1 SARIF Report

With `check --format sarif`, stdout shall contain a single SARIF 2.1.0
log: one run whose `tool.driver` is `crap4dart` with one `rules` entry
per gate that reported a violation (`id`, `shortDescription`,
`fullDescription` from the gate summary), and one `results` entry per
violation with `ruleId`, `level` (`error`, or `warning` for a
`severity: warning` gate), `message.text`, and `locations` carrying the
file URI and, when known, `region.startLine`. Secondary locations of a
violation (a clone group's other occurrences, a similar-file cluster's
other members) shall be emitted as `relatedLocations` with 1-based ids.

### 9.3 Diff Mode

With `--diff` or `--diff-base <ref>`, the tool shall run
`git diff --unified=0 <base> -- '*.dart'` and build a map of
project-relative new file paths to their added/changed line numbers.
Deleted files shall be absent from the map; files with only deletions
shall map to an empty set; new files shall have all their lines.
Untracked files are not part of `git diff`; staged new files are. A
failed git invocation shall be an error printed to stderr with
usage-error status.

In diff mode:

- The analyzed files shall be the diff files existing on disk (subject to
  the global `exclude`, independent of `sources`).
- `analyze` shall report only methods whose line range intersects the
  added lines. The report header (console) or the JSON fields
  `diffMode`/`diffBase` shall mark the mode.
- `check` shall run the gates on the diff files and then filter
  violations: a violation with a line number survives only when the line
  was added/changed; a file-level violation (no line) survives only for
  files with at least one added/changed line. A violation may carry
  secondary locations (`related`) — a clone group's other occurrences, a
  similar-file cluster's other members, a file's duplicated lines — and
  survives when any of them satisfies the same rule, so new code
  duplicating untouched code is still reported. Gate summaries shall be
  kept as computed, and rendered gate lines shall be marked
  `(diff mode)`.
- The `test_coverage` aggregate is not meaningful in diff mode; the
  file-level rule above applies to it unchanged.

### 9.4 Badge

With `--badge <path>`, `analyze` shall write a self-contained
shields.io-style SVG badge to `<path>` after the analysis, creating parent
directories as needed. The badge shall show the label `CRAP` and the
maximum numeric CRAP score with two decimals, or `N/A` when no numeric
scores exist. The color shall be green when the maximum is at or below the
effective threshold, yellow when above it but at most twice the threshold,
red beyond that, and light grey for N/A.

The badge shall be written even when the threshold is exceeded (exit code
2). Write failures shall produce a stderr warning without changing the
exit code. A confirmation and a Markdown snippet shall be printed to
stderr, keeping stdout unchanged (including under `--format json`).

### 9.5 Profile Report

The `profile` command shall use **source instrumentation**: it creates a
temporary copy of the project's `lib/` directory with every method body
wrapped in a `try/finally` block reporting method entry/exit to a
collector (which owns per-call Stopwatches on a call stack), runs the test
suite against the instrumented copy, and collects deterministic per-method
timing data. The temporary directory (`.crap_profile_temp/`) shall be
cleaned up automatically after the run.

Collector flush protocol: each isolate writes its own shard file
(`<output>.<shardId>.json`) holding that isolate's cumulative per-method
stats, replaced atomically (temp file + rename) on every flush. Shards
never read other isolates' data — the runner merges all shards at the end
(summing calls and totals, minimizing minimums, maximizing maximums), so
concurrent isolates cannot lose each other's updates. Nested method
exits never touch the filesystem; the outermost exit of a call tree is
the only flush point (it always flushes by default — an isolate that
dies after its last instrumented call has no other chance to report),
plus a backstop flush every 100000 calls that bounds the loss when the
call stack is stuck non-empty (a leaked frame) or the process dies
mid-tree. No timers are used (`flutter_test` forbids pending timers).
`CRAP_PROFILE_FLUSH_MS` (default 0) optionally throttles outermost
flushes to one per interval — opt-in, with the documented cost that the
tail after the last throttled exit is lost unless an explicit `flush()`
runs. A `#flushes` diagnostic key in each shard counts shard writes.

For pure-Dart projects the test runner shall use
`dart test --compiler source` (bypassing the kernel cache that would load
the original uninstrumented sources). For Flutter projects it shall use
`flutter test`.

For each profiled method, the tool shall report:

- **total time** — total execution time across all calls (microseconds),
  inclusive of nested instrumented calls
- **self time** — total time minus the time spent in nested instrumented
  calls (flamegraph self-time semantics)
- **calls** — number of invocations
- **mean time** — average time per call (microseconds)
- **max time** — slowest single call (microseconds)
- **@60fps** — estimated per-frame cost at 60 fps (mean × 60, in
  milliseconds), highlighting methods that are cheap per-call but costly
  when called every frame

Method attribution: timing data shall be matched to project methods by
`ClassName.methodName` using the same method parsing as `analyze` (§7).
Timing entries that do not match a project method shall be ignored.

The console report shall list `TOTAL`, `SELF`, `%`, `CALLS`, `MEAN(µs)`,
`MAX(µs)`, `@60fps(ms)`, `METHOD` and `FILE:LINE` columns sorted by total
time descending, limited to the configured `top` count, followed by a
summary line stating whether the threshold was exceeded and how many
methods violated it. The `TOTAL` and `SELF` columns and the summary line
shall render time with adaptive units (`ms`, `s`, `m`, `h`) so the columns
stay compact at extreme call counts (tens of billions).

With `--format json`, stdout shall contain a single JSON document with:
`command`, `totalMicros`, `thresholdMs` (when set), `passed`, and `methods`
(each with `file`, `line`, `class`, `method`, `calls`, `totalMicros`,
`totalSelfMicros`, `minMicros`, `maxMicros`, `meanMicros`). The report
shall mark diff mode with `diffMode`/`diffBase` fields as in §9.2.

The run shall fail with threshold-failure status when at least one
method's total time exceeds the configured (or `--threshold`) value in
milliseconds.

## 10. Configuration

### 10.1 File Location and Defaults

The tool shall read `crap4dart.yaml` from the project root, or the file
given by `--config`. A missing default file shall not be an error and
shall yield the built-in defaults. A partial config shall be merged with
defaults per key.

### 10.2 Strict Validation

Unknown top-level keys, unknown gate ids, unknown keys inside a gate and
wrongly typed values shall raise a configuration error naming the
offending key; the CLI shall print it to stderr and exit with
usage-error status. The `sources` key shall be a list of non-empty
strings. The `exclude` key shall be a list of glob patterns applied to
every file selection mode. The `count_lambdas` keys (under `crap` and
`gates.complexity`) shall be booleans controlling whether lambda branches
count towards the enclosing method's complexity. The `profile` key shall
configure the `profile` command (§4.6, §9.5) with `enabled` (bool,
default true), `threshold_ms` (double, optional — omit to disable the
threshold check) and `top` (int, default 20).

### 10.3 Gate Identifiers

Known gate ids: `loc`, `test_coverage`, `golden`, `hardcoded_strings`,
`accessibility`, `complexity`, `method_size`, `nesting`, `class_size`,
`weight_of_class`, `unused_code`, `unused_files`, `banned_imports`,
`public_docs`, `duplication`, `file_naming`, `magic_constants`,
`broken_goldens`, `test_assertions`, `folder_structure`, `external`,
`mutation`, `similarity`, `string_hazards`, `identical_branches`,
`enum_name_contract`, `collapsible_flow`, `non_null_assertion`,
`implicit_state`, `record_named_fields`, `inline_record_types`,
`record_size`, `scattered_constants`.

## 11. Quality Gates

Gates shall run in the fixed order: `loc`, `test_coverage`,
`complexity`, `method_size`, `nesting`, `record_named_fields`,
`inline_record_types`, `record_size`, `class_size`, `duplication`,
`scattered_constants`,
`file_naming`, `magic_constants`, `broken_goldens`, `test_assertions`,
`folder_structure`, `external`, `unused_code`, `unused_files`,
`banned_imports`,
`public_docs`, `hardcoded_strings`, `accessibility`, `golden`,
`weight_of_class`, `mutation`, `similarity`, `string_hazards`,
`identical_branches`, `enum_name_contract`, `collapsible_flow`,
`non_null_assertion`. A gate
disabled in the
config shall
produce a skipped result. The run shall fail when at least one gate fails;
skipped gates shall not fail the run.

### 11.0 Framework

Every gate accepts `enabled` (bool), `severity` (`error` | `warning`,
default `error`) and `ignorable` (bool, default `false`). A `warning`
gate's violations shall be reported (marked `[WARN]` in the console
output) but shall not fail the run. `// crap:ignore` on the violation
line or the line above, and `// crap:ignore-file` within the first 5
lines of a file, shall suppress violations of a gate only when that
gate sets `ignorable: true`; by default suppression comments have no
effect.

Gate-specific markers narrow the suppression to a single gate:
`// ignore:<id>` on the violation line (trailing) or above it, and
`// ignore-file:<id>` within the first 5 lines, where `<id>` is a
gate id (`loc`, `magic_constants`, ...). Dart lint style: one rule
per marker — multiple rules stack as several markers (`// ignore:
a` / `// ignore: b` lines directly above the code all apply to it;
markers may also trail the code line). Markers whose id is empty
(`// ignore:`) suppress every ignorable gate, matching the legacy
marker's scope; an id never matches a rule (unknown ids and
comma-lists are silently inert). The `ignorable: true` opt-in
requirement applies unchanged.

The `loc`, `complexity` and `method_size` gates accept `entries`: a
list of `{threshold(s), paths}` overrides where the first entry whose
`paths` glob matches the file replaces the default threshold(s) for
that file. Unset `method_size` entry thresholds keep the gate defaults.
Entries must set at least one threshold; `paths` must be a non-empty
glob list.

### 11.1 loc

Fails files longer than `max_lines` (default 800), honoring the
configured `exclude` globs.

With `is_aggregate_parts: true` (default `false`), a library and its `part`
files are measured as one unit: Dart's compilation and privacy unit is
the library, so a `part` group must not be able to hide its size behind
the file boundary. The parent is summed with its non-excluded part files
(edges from the parent's `part` directives and from every file's `part
of`, transitively, including enhanced-parts chains) and the aggregate is
checked against `max_lines` / `entries` resolved for the parent's path.
The violation is reported at the parent's first `part` directive line.
Excluded parts never count toward the aggregate; a cluster without any
member declaring `part` directives (an orphan `part of` file whose
parent is outside the source set) stays a standalone unit. Aggregate
enforcement is only as complete as the scanned set: a `--diff` /
`--staged` selection that touches only part files leaves the parent
outside the set, the family cannot form, and those parts are checked
standalone.

### 11.2 test_coverage

Fails when the total line coverage of the LCOV entries under the
configured `dirs` (default `lib/`) is below `min_percent` (default 80.0).
An entry counts when its path equals a listed directory or starts with it
followed by `/`; entries outside the project root shall never count. With
`per_file: true`, each file below the minimum shall additionally be
reported.

### 11.3 complexity

Fails methods whose complexity exceeds `max_complexity` (default 10).
`metric` selects the metric: `cyclomatic` (default) or `cognitive`
(SonarSource-style, nesting-weighted; flat `else if` chains stay cheap).
Cyclomatic complexity shall count: `if` (an `if-case` clause and its
`when` guard add one each), `for`, `while`, `do`, `catch`, every switch
member of statements and switch expressions (`when` guards included),
ternary conditionals, `&&`/`||` operators, and `||`/`&&` patterns.
Cognitive complexity shall follow the SonarSource definition: +1 per
flow break, +depth nesting increments, one increment per same-operator
logical sequence. When `count_lambdas` is false (default true), branches
inside lambdas shall not count towards the enclosing method. The CRAP
score of the `analyze` command shall always use cyclomatic complexity
regardless of this setting.

### 11.4 method_size

Fails methods longer than `max_lines` (default 60) or with more than
`max_params` parameters (default 6). Constructors shall be checked only
for parameter count.

### 11.5 nesting

Fails methods whose maximum block nesting level exceeds `max_nesting`
(default 5). The method body block counts as level 1; every nested
block or control-flow statement (`if`, `for`, `while`, `do`, `switch`,
`try`/`catch`) adds one. An `else if` chain shall stay flat: every
chained `if` lives at the nesting level of its originating `if`, while
an `if` inside an `else` block keeps adding a level.

### 11.5.1 record_named_fields

Flags record type annotations that carry unnamed fields — fields
readable only via `.$N` — in any scanned signature, and any positional
field access (`.$1`, `.$2`, ...) anywhere in scanned code. A positional
field with a name (`(int x, int y)`) is named and not flagged; the
`{...}` group is named by construction. Record values (literals,
locals, destructuring patterns) are not type annotations and stay
legal. Record type aliases are the blessed declaration form: their
internals are not scanned. Config keys: `enabled` (default true),
`severity` (default `warning`), `ignorable`.

### 11.5.2 inline_record_types

Flags an inline record type annotation in a signature (return type or
parameter type, including nested in type arguments such as
`Future<...>`). The fix is one named declaration: declare the shape as
a `typedef` (or a class when nominal identity is needed) and reference
it by name. Record type aliases are not scanned; a function-type alias
(`typedef F = int Function((int, int));`) blesses nothing — the inline
record inside it is flagged. Config keys: `enabled` (default true),
`severity` (default `warning`), `ignorable`.

### 11.5.3 record_size

Caps record arity at `max_fields` (default 5): a record type with more
positional plus named fields than the cap is flagged with the advice
to transform the record into a class. Both inline signature
annotations and record type alias declarations are counted; records
nested inside other types are counted at their own arity. Config
keys: `enabled` (default true), `severity` (default `warning`),
`ignorable`, `max_fields` (int, default 5).

### 11.6 class_size

Fails classes with more than `max_methods` (default 25) concrete
methods or a weighted-methods-per-class sum (total cyclomatic
complexity over all methods) above `max_wmc` (default 80). Top-level
functions are not attributed to any class.

### 11.7 weight_of_class

Skipped unless enabled (default disabled). Fails public classes whose
ratio of public instance fields to public instance members exceeds
`max_weight` (default 0.33). Static members are not counted; classes
without public fields are never flagged. Honors `exclude` globs.

### 11.8 unused_code

Flags private declarations never referenced by any simple identifier in
the analyzed sources: top-level `_functions`, `_classes`, and private
members (`_fields`, `_methods`) of public classes. References are
counted lexically on unresolved ASTs. Files matching the gate's
`exclude` list (default generated files and `bin/**`) are ignored
entirely — both their declarations and their references.

### 11.9 unused_files

Flags files under `dirs` (default `lib`) that are never imported by any
analyzed file. A file containing a top-level `main` function and
`part of` files are never reported. Imports resolve to project-relative
paths: relative URIs against the importing file's directory,
`package:<self>/...` against `lib/`; external packages never count.
Files matching the gate's `exclude` list (default generated files) are
skipped.

### 11.10 banned_imports

Enforces architectural rules `{from, forbid, message}`. For every file
matching the rule's `from` glob, each import whose URI — or, for
relative and `package:<self>` imports, its resolved project-relative
path — matches any `forbid` glob is a violation. The optional
`message` is appended to the violation. With no rules the gate passes.

### 11.11 duplication

Detects exact copy-paste duplicates across Dart source files. Each file is
tokenized with `package:analyzer` (comments and synthetic tokens are
ignored). A duplicated block is a sequence of tokens that appears at least
twice, is at least `min_tokens` long (default 50) and spans at least
`min_lines` source lines (default 5). Matched windows shall be verified
by actual token equality before reporting (Rabin-Karp fingerprints may
collide) and extended to the maximal extent the occurrences share;
accepted clone groups shall be non-overlapping, longest first (PMD CPD
Match semantics).

`report` selects the violation style: `percentage` (default) reports each
file whose percentage of duplicated lines exceeds `threshold` (default
1.0); `clones` reports one violation per accepted clone group with every
occurrence location in the message.

Optional normalizations: `ignore_locals` renames function-local
identifiers consistently (Type-2 renamed clones), `ignore_literals`
replaces string and numeric literals with placeholders,
`ignore_identifiers` replaces every identifier (built-in and pseudo
keywords included) with a placeholder (CPD `--ignore-identifiers`),
`ignore_imports` excludes `import`/`export`/`part` directives from
tokenization, and `skip_duplicate_files` excludes files whose token
stream equals an earlier file's (CPD `--skip-duplicate-files`).
`ignore_gaps` (default `0`, exact blocks only) is the Type-3,
edit-tolerant knob: an alignment may skip up to that many tokens on one
side to resume a match, so a copy with a block inserted or deleted
inside it is reported as one clone instead of two halves. Every resume
is confirmed by a run of matching tokens, so a skip never swallows
unrelated code. Files matching the gate's `exclude` list (default
generated files and `test/**`) are skipped.

Detection is cross-file: every file in the scan is indexed together, so a
block copied between files (including files in different modules) is
marked in both. The gate's `sources` key lists additional file/directory
paths (resolved against the project root) that are unioned into the scan
beyond the analyzed source set.

Two opt-in normalizations extend detection to renamed clones
("Type-2"):

- `ignore_locals` (default `false`): identifiers declared inside a
  function — parameters (except `this.x` field formals, which reference
  API state), local variables, loop and catch variables, type
  parameters, local functions, and pattern variables — are renamed to
  placeholders in first-use order before hashing. Renamed clones hash
  identically, while locals swapped against each other keep different
  placeholders and never match. The API surface — called method names,
  type names, field references — keeps its lexeme. Interpolated string
  literals become opaque placeholders in this mode, because their raw
  lexeme embeds local identifiers. Detection is a union of two passes:
  the raw-lexeme pass always runs alongside the masked one, so exact
  copies are never lost when enclosing scopes shift placeholder
  numbering.
- `ignore_literals` (default `false`): string and numeric literal
  tokens are replaced with `$STR`/`$NUM` placeholders before hashing.

With both keys left off the gate reports exact copy-paste only.
### 11.12 file_naming

Flags Dart files whose names indicate a mechanical split instead of a
domain boundary. A file is flagged when its stem (name without the `.dart`
extension), lower-cased, either ends in digits preceded by a letter or
underscore (`jira_batch1`, `report2`, `day_1`, `configv3`) or equals a
generic dumping-ground stem (`common`, `core`, `general`, `helper`,
`helpers`, `misc`, `shared`, `stuff`, `temp`, `tmp`, `types`, `util`,
`utils`, `utilities`, `utility`, `various`). Whole technical stems ending
in digits (`base64`, `sha256`, `utf8`, `oauth2`, ...) are accepted by
default; additional stems may be allowlisted via `allow` (matched
case-insensitively against the whole stem). Files matching the gate's
`exclude` list (default generated files and `test/**`) are skipped.

### 11.13 magic_constants

Flags magic literals in Dart files. Two checks: (a) hex color integer
literals (`0xRRGGBB` / `0xAARRGGBB`) outside named constant
declarations — lines that initialize a `const` variable (including
constructor/method call arguments in the initializer) are exempt;
(b) numeric or string literals (including adjacent strings) whose value
repeats at least `min_duplicates` (default 3) times in one file — every
occurrence is reported. String literals shorter than `min_length`
(default 4) are ignored. `flag_hex_colors: false` disables check (a).
Files matching the gate's `exclude` list (default generated files and
`test/**`) are skipped.

### 11.13.1 scattered_constants

Cross-file aggregation over literal values (the wave-7 gap: a literal
used once per file in K files is invisible to every per-file gate).
The gate scans the whole corpus, counts distinct files per literal
value, and — when the count reaches `min_files` (default 3) — flags
one violation per occurrence (file plus line, so diff mode, baseline
and ignore markers work unchanged). Values compare semantically:
string literals by value, numbers by value (digit separators do not
split a fact).

Literals never counted: strings shorter than `min_length` (default 4),
numbers with magnitude at or below `min_value` (default 100 — 0, 1,
10, 100 happen everywhere), map keys, index expressions and case
labels (protocol identifiers), import/export/part/part-of URIs, and
literals inside constant declarations (already extracted). Files
matching `exclude` (default: `**.g.dart`, `**.freezed.dart`,
`**.mocks.dart`, `test/**`) are left out of the count entirely.

The gate distinguishes two findings. *Constant regression*: the
corpus already declares a named `const` with the value — every
hardcoded re-introduction (bare literal or duplicate local const,
any occurrence count, including the declaring file) is flagged
immediately, naming the constant and its `file:line` to reference;
no `min_files` wait. The first declaration wins when several share a
value. *Scattered literal*: no constant exists and the value reached
`min_files` distinct files. Both messages name the scope (files and
occurrences) and the fix shape; the scattered message ends with the
verification clause — all occurrences must mean the same thing.

Values listed in `ignore` are never flagged: whole-literal hits by
value, prefix hits by head, numbers by their decimal form —
repositories in fast development can exempt generic vocabulary
(`test`, `dart`, `flutter`) whose extraction adds churn without
benefit. Entries containing a `/` are file-path globs instead: files
matching them are exempt entirely (`'src/crypto/**'` for a crypto
package, `'test/**'` for a fast-moving test tree).

The message asks to extract a shared constant and verify all
occurrences mean the same thing — the gate highlights, intent stays
human (the same value is sometimes coincidence).

*Pure alias*: a private `const` whose initializer is another
constant's identifier — `const _appName = kName;` — is flagged as
adding a name without information; the message says to reference the
shared constant directly. Public declarations are exempt (re-export
shims are a deliberate API shape), and the rule is switchable with
`aliases` (default true).

Config keys: `enabled` (default true), `severity` (default
`warning`), `ignorable`, `min_files` (int), `min_length` (int),
`min_value` (int), `deep_search` (bool), `ignore` (list of strings
and integers), `exclude` (globs), `aliases` (bool). Unknown keys are
config errors, as for every gate.

### 11.14 broken_goldens

Scans golden PNG files under `dirs` (default `test`, recursively) for
rendered Flutter error artifacts. Six detectors: (a) overflow stripes —
a run of at least `min_stripe_run` (default 8) yellow-or-black stripe
pixels in a row or column whose yellow/black segment lengths match the
overflow checkerboard's equal-length signature (glyph bars such as
amber digits on dark cards alternate too, but with unequal lengths, and
pass); (b) build-error screens — at least 15% of the image being the
dark-red ErrorWidget background; (c) tofu icon placeholders — a bordered
square with a diagonal cross (>= 20 px wide), confirmed by its side
walls and diagonals that originate at the box corners, converge, merge
into one central band and then diverge again (a checkmark V converges
to its vertex and never re-diverges; the inset letter strokes of a
filled control never anchor at the walls); (d) hollow icon boxes — a
square-ish bordered box (20-64 px) with continuous walls, an empty
interior, an isolated background ring and square corners (what an
unloaded icon font draws, with no diagonal; rounded unchecked
checkboxes and icon panels pass); (e) solid glyph runs — at least two
distinct solid square-cornered rectangles of the same vertical extent
side by side with a small gap (Ahem fallback text, a font that failed
to load); (f) blank scenes — at least `blank_ratio` (default 0.92,
must be within 0–1) of the sampled pixels sharing one 12-bit-quantized
color bucket, so antialiased shades of one surface still count as
blank: the scene has no concrete visible content (lost scopes, empty
fixtures, a stub build). Non-PNG files are
ignored; files matching `exclude` (default none) are skipped. Golden
tests themselves do not fail on these errors — the snapshot silently
records the broken frame.

### 11.15 test_assertions

Fails `test()`/`testWidgets()` bodies containing fewer than
`min_assertions` (default 1) assertion calls. Counted invocations:
`expect`, `expectLater`, `expectIdentical`, `expectInOrder`, `fail`,
`throwsA`, `verify`, `matchesGoldenFile`. Tests inside nested `group()`
bodies are checked individually. Files matching `exclude` (default
none) are skipped.

### 11.16 folder_structure

Flags directories containing more than their cap of logical `.dart`
units directly — a flat-file sprawl that should be organized into
feature packages. Two configuration shapes:

- **Classic** (default `dirs: lib`, `max_loose_files: 0`): every
  `dirs` entry — a literal path or a glob pattern (`lib/src/*`,
  `packages/**`) expanding to every matching directory — shares one
  cap.
- **`config`** (optional map): each key is a pattern and each value
  its own cap — `config: {lib/src: 3, 'lib/src/**': 30}` — a
  registry folder may hold more than a hot core directory. When
  present, `config` takes precedence and `dirs`/`max_loose_files`
  are not consulted. A directory matched by several patterns uses
  the first pattern's cap.

Counting rules: only a directory's OWN contents count — files in
subdirectories are the organized form and never reach the parent's
budget. Generated siblings of one source file collapse into a single
logical unit — `magic.dart`, `magic.g.dart`, `magic.freezed.dart`
share the stem `magic` and count once. Files matching `exclude`
(default none) don't count.

### 11.17 external

Wraps external static-analysis tools. Each rule `{id, executable,
arguments, report?}` runs `executable arguments...` in the project
root; `{report}` in the arguments is replaced with the report path
(a temp file when `report` is unset, appended to the arguments if no
argument references it). After the run the Checkstyle XML report is
parsed: each `<file><error line message source>` becomes a violation
(file paths are made project-relative when possible). A tool that
exits non-zero without producing a report is itself a violation.
With no rules the gate passes.

### 11.18 public_docs

Fails public declarations without dartdoc: classes, mixins, enums,
extension types, named extensions, top-level functions and variables, and
public methods and fields. `@override` members, members of private
containers, constructors and files under `exclude` (default `test/**`)
shall be exempt.

### 11.19 hardcoded_strings

Skipped for non-Flutter projects. Flags string literals containing Latin
or Cyrillic letters passed to `Text(...)` or to the parameters in
`check_params`, including interpolated strings with literal letter
segments. Lines marked with the configured ignore marker (on the same or
the previous line) and files containing `// l10n:ignore-file` within the
first 5 lines shall be exempt. When ARB files exist under `lib/`,
`l10n.<key>` references missing from `app_en.arb` shall be flagged.

### 11.20 accessibility

Skipped for non-Flutter projects. Requires `tooltip` on `IconButton`,
`semanticLabel` on `Image`, and `semanticsLabel` or a wrapping
`Semantics` widget on `GestureDetector`/`InkWell`, for the widget types
in `require_label_for`.

### 11.21 golden

Skipped for non-Flutter projects and for projects without widgets.
Widgets are public classes in `widget_dirs` extending `StatelessWidget`,
`StatefulWidget`, `ConsumerWidget` or `ConsumerStatefulWidget`, excluding
`exclude_widgets`. A widget is covered when a test under `test_dirs` both
invokes `matchesGoldenFile` and references the widget by type or imports
the widget's file. The gate fails when coverage is below
`min_widget_coverage` (default 80.0).

With `require_viewport_matrix` (default false) every golden test file
— any test under `test_dirs` invoking `matchesGoldenFile` — must vary
both the theme axis (an identifier matching theme/brightness/dark/light)
and the viewport axis (an identifier matching surface/viewport/phone/
desktop/device/orientation/narrow/wide). A golden test that always pumps
one surface records one quadrant of the visual-regression matrix and
silently misses regressions in the others — e.g. a theme scope lost on
pushed routes. Matching is lexical over the file's identifiers, so
app-specific helpers (`pumpGolden(tester, theme: ..., surfaceSize: ...)`)
satisfy it. Each missing axis is one violation on the test file. Scene
harnesses generated by `crap4dart goldens scaffold` satisfy the matrix
by construction.

### 11.21.1 goldens --scaffold

`crap4dart goldens --scaffold [--dir <path>] [--force] [--dry-run]`
(Flutter projects) generates the visual-regression scene harness into
`test/golden/` (or `--dir`):

- `golden_scaffold_helper.dart` — `GoldenScaffoldApp` installs app
  scopes via `MaterialApp.builder`, ABOVE the Navigator (scopes wrapped
  only around `MaterialApp.home` are lost on pushed routes), plus a
  `GoldenVariant` enum (phone/desktop × light/dark) and
  `pumpGoldenScene` with an optional `scrolled` drag so glass headers
  show real rows underneath;
- `scenes/example_scene_golden_test.dart` — the scene template:
  `@TestOn('vm')`, one test per variant plus scrolled variants,
  in-memory-fixture TODOs and an explicit opt-in placeholder for
  app-specific fake modes (glass fake in setUp/tearDown);
- `update_goldens.sh` — regenerates ONE scene file only, then rebuilds
  the montage. Flutter's `--update-goldens` rewrites every golden a
  test file touches; one scene per file keeps unrelated baselines
  untouched;
- `montage.dart` — regenerates `montage.html`, a contact sheet of
  every golden grouped by scene for the pixel-review step;
- `goldens/README.md` — naming (`<scene>_<variant>.png`) and the
  review workflow (update → review montage → rerun without
  `--update-goldens`).

Existing files are refused unless `--force`; `--dry-run` lists what
would be written. The scaffold is a flag group on `goldens` (not a
subcommand) because a command that mixes its own flags with
subcommands cannot be invoked bare under package:args.

### 11.22 mutation

Mutation testing adapted from the unclebob/mutator research
conclusions. A declarative, category-tagged operator table is matched
on parsed (unresolved) ASTs; replacement offsets come from analyzer
token offsets, never regex:

- `arithmetic`: `+`↔`-`, `*`↔`/`, `/`→`~/`
- `boundary`: `>`↔`>=`, `<`↔`<=`, `>`↔`<`, `>=`↔`<=`
- `equality`: `==`↔`!=`
- `logical`: `&&`↔`||`
- `boolean`: `true`↔`false`
- `constant`: integer `0`↔`1`, `-1`→`0`
- `unary`: delete a `!` prefix (`PrefixExpression` → operand)

Binary rows match `BinaryExpression.operator` tokens; literal rows
match boolean/integer literal tokens. Each match is a mutation site
`{file, line, method, category, original, mutant}`.

A site whose containing method has LCOV hits == 0 — or whose line has
no positive hit when no method contains it — is `uncovered`: excluded
from the score denominator and never executed. Every covered site is
then mutated one at a time (one textual replacement at its exact token
span) and the project's test command re-runs against it (`dart test`,
or `flutter test` in Flutter projects) with a per-mutant timeout. A
non-zero exit kills the mutant; a compile-error mutant is killed the
same way because the test command refuses to run. A timeout counts as
survived: the suite did not kill the mutant deterministically. The
file is restored after every mutant.

The mutation score is `killed / (killed + survived)`; uncovered sites
are excluded. The gate fails when the score is below `min_score`
(default 0.8) or when more than `max_survivors` (default 0) mutants
survive, and reports one `GateViolation(file, line)` per survived
mutant, so diff mode and baseline mode apply unchanged. Without
coverage data or without a `test/` directory the gate skips itself.
`timeout_seconds` (default 60) bounds each mutant, `max_mutants`
(default 500) caps the executed sites deterministically (file order,
then offset), `operators` selects an enabled category subset, and
`exclude` (default generated files and `test/**`) skips files. The
gate is disabled by default.

Digest-incremental cache: when `cache` (default true) is enabled, the
gate persists per-method outcomes to
`<projectRoot>/.crap-mutation-cache.json` (versioned JSON envelope
`{version, meta, methods}`) keyed by method identity (file +
`className.methodName`) and a digest (FNV-1a 64-bit, zero dependencies)
of the method's exact AST source span. On later runs, a covered mutant
whose method digest and site identity (offset, category, original,
mutant) match a previously `killed` outcome is replayed — counted
killed, reported as `cached` in the summary — and never re-executed;
survivors are always re-executed, because the test suite may have
improved. Changed or new methods re-execute fully; coverage gating is
re-derived from the run's fresh LCOV and is never cached. The envelope
`meta` guard (tool version, enabled operator categories, `test_args`)
wipes the cache on any mismatch. Entries of deleted or excluded files
are pruned after each run.

`test_args` (default `['test']`) is the full per-mutant test
invocation argument list (`dart <args...>` / `flutter <args...>`), so
consumers can scope per-mutant runs to relevant test paths on large
repos; scoping is the consumer's responsibility — a mutant is killed
only if the scoped suite would kill it. Validation is strict: a
non-list, a non-string member or an empty list/string is a config
error.

Diff-scoped execution: when the run carries a diff (`--diff` /
`--diff-base`), the gate intersects the candidate sites with the
changed lines BEFORE executing, not merely filters reported violations
afterwards: a site runs only when its containing method intersects the
diff (falling back to the site's own line when no method contains
it). Sites outside the diff are neither executed nor counted, so a
per-PR run pays only for the mutants of the changed methods; post-hoc
violation filtering stays in place and remains a subset of the
executed sites.

Per-mutant test scoping: `scope_tests` (default false) narrows each
mutant's invocation to the derived test file(s) of the mutated file —
`lib/…` mirrored under `test/` with and without a `src/` segment
(`lib/src/foo/bar.dart` → `test/src/foo/bar_test.dart` and
`test/foo/bar_test.dart`) — falling back to `test_args` when no
candidate test file exists. A scoped invocation is a SUBSET of the
full suite, so a scoped kill is monotone (the full suite kills that
mutant too) and is cached as a regular kill; a scoped survivor — a
timeout included — is NOT monotone, so it is re-confirmed once against
the full invocation, and only the confirmed outcome is reported and
cached. `scope_tests` is deliberately not part of the cache meta
guard. The summary counts scoped sites and re-confirmed kills.


### 11.23 similarity

File-level near-duplicate detection over any text corpus (markdown,
source code of any language, raw text). Each scanned file is
normalized per its profile — markdown drops fenced code blocks, code
drops comments/import-family lines and maps literals to placeholders,
raw is compared as-is — tokenized (markdown/raw: 2+ letter words,
lowercased; code: identifiers and literal placeholders), and
represented as the set of its 8-token shingles.

Two files are *similar* when Jaccard(A,B) >= `jaccard` (default 0.8)
OR containment(A,B) >= `containment` (default 0.95; intersection over
the smaller set — catches a small file largely copied into a big one).
Similar pairs merge into clusters according to `cluster_mode`: `chain`
(default, transitive — `A~B` and `B~C` put A and C together even when
they differ) or `star` (every member matches the cluster's
representative, so no cluster lists a member that only resembles another
member). Each cluster names its representative: in star mode the file
every member matches, in chain mode the member with the most crossing
pairs (ties broken by path). Files with fewer than `min_shingles`
shingles (default 50) are skipped. Shingles are stored as 64-bit hashes
(not the token strings) so the scan's memory stays proportional to the
corpus. Candidate pairs come from exact prefix filtering: shingles are
ordered rarest-first, each file indexes only the prefix a matching
partner cannot fully miss (its length derived from the thresholds), and
a file probes its whole set against the prefixes of the smaller files —
boilerplate shingles sink into the suffixes and generate nothing, and no
pair that could cross a threshold is lost. Surviving pairs are verified
exactly by counting shared shingles with an early exit. A scan whose
scope matches more than 20000 files fails the gate with an actionable
message instead of exhausting memory.

Config keys: `enabled` (default false — opt-in), `severity`,
`ignorable`, `dirs` (default `['.']`), `include` (default
`['**/*.md']`), `exclude` (default `.git/**`, `.dart_tool/**`,
`build/**`, `coverage/**`, `node_modules/**`), `min_shingles`,
`jaccard`, `containment`, `cluster_mode` (`chain` or `star`). Unknown
keys are config errors, as for every gate.

Violations: one per clustered file, no line number (similarity is a
file-level property; the other cluster members are carried as secondary
locations, so diff mode keeps the violation when *any* member changed —
a new copy of an untouched file still fails). The message names up to two counterparts
and the strongest pair metrics. Summary: `N files in M similar-file
clusters (K scanned)` / `K files scanned, no similar files`.

The `similarity` command runs the same analysis ad hoc over explicit
directories or the config's `dirs`, with `--jaccard`, `--containment`,
`--min-shingles`, `--include`, `--exclude` overrides and
`--format console|json`; it is informational and always exits 0.

### 11.24 The `reorder` command

`reorder [paths]` shall rewrite each listed Dart file (default: `lib`)
so that class, mixin and extension members appear in the canonical
order: constants (`static const`), static fields, instance fields,
constructors, static methods, getters and setters, public methods,
private methods. Members within one category shall keep their original
relative order (a stable partition — the command never sorts
alphabetically). Doc comments, metadata annotations and whole-line
`//` comment blocks above a member shall move with it — including a
block separated from the member by a single blank line; two or more
blank lines detach the block. Enum constant order shall never be
reordered (enum value order is semantics — `values`, `.index` and
ordinal persistence depend on it); the enum member section after the
constants shall be reordered into the canonical order exactly like a
class body. A file's line-ending style (LF or
CRLF) shall be preserved.

The transform shall be deterministic and idempotent: the same input
shall produce the same output, already-canonical files shall be left
byte-identical (whatever their member layout — single-line bodies and
members sharing the header line are preserved as written), and
reordering an already-reordered file shall not change it. With `--dry-run` the command shall write nothing, list the
files that would change, and exit 2 when at least one would (0
otherwise); without it, files are written and the command exits 0.
Files that fail to parse shall be skipped with a note and shall not
fail the run.

### 11.25 string_hazards

The `string_hazards` gate shall flag string literal hazards from the
parsed-unresolved AST. It shall produce three finding kinds:

1. **Escaped interpolation** — inside a non-raw string literal, a `\$`
   followed by an identifier (optionally brace-enclosed: `\${name}`)
   renders the literal text `$name`. The gate shall flag such an
   occurrence only when the same identifier is genuinely interpolated
   elsewhere in the same file (sibling-interpolation evidence);
   otherwise the escape is presumed deliberate (shell text, prices).
2. **Raw regex with an escaped anchor** — a raw string literal passed
   as the `source` argument of a `RegExp(...)` instance creation that
   ends with `\$` or starts with `\^`. In a raw string the backslash
   survives, so the pattern matches a literal dollar/caret where the
   end/start anchor was almost certainly intended.
3. **Regex anchors in literal String patterns** — a `String` literal
   passed as the pattern argument of `replaceFirst`, `replaceFirstMapped`,
   `replaceAll`, `replaceAllMapped` or `split` (the pattern is matched
   literally) whose text starts with `^` or ends with an unescaped `$`.
   For adjacent-string arguments the first part shall be checked for
   the leading `^` and the last part for the trailing `$`.

Default severity: warning. Default enabled: true. Configurable keys:
`enabled`, `severity`, `ignorable`. Every violation shall carry the
file and line of the offending literal.

### 11.26 identical_branches

The `identical_branches` gate shall flag the copy-paste-edit family —
syntactically identical pieces inside one construct — comparing by
canonical form: whitespace-, comment- and parenthesis-independent,
operands of commutative operators (`==`, `!=`, `&&`, `||`, `+`, `*`,
`&`, `|`, `^`) sorted, same-operator nests of associative operators
flattened. Six finding kinds:

1. **Duplicate conditions** — two links of one `if`/`else if` chain
   whose conditions compare equal; every later branch is unreachable.
   A link with a `case` clause shall be excluded. `switch` shall be
   excluded (the analyzer already flags duplicate cases).
2. **Duplicate branch bodies** — two bodies in one chain whose
   statements compare equal by token text; a single-statement block
   shall compare equal to the naked statement. The violation shall
   point at the unwrapped statement's line.
3. **Duplicate operands and absorbed operands** — one boolean chain
   (`&&`/`||`) whose flattened operand list contains a repeated
   canonical operand, or an operand that also appears standalone as
   another top-level operand's conjunct (for `||`) or disjunct (for
   `&&`) — the absorption law (`a || b && a` collapses to `a`). Only
   the outermost link of a same-operator chain shall be checked.
4. **Identical ternary branches** — a conditional expression whose then
   and else expressions compare equal.
5. **Duplicate positional arguments** — one call whose positional
   argument list contains a repeated canonical argument. Named
   arguments shall be exempt (the name documents the slot), all-literal
   argument lists shall be exempt, and literal arguments shall never be
   reported as the repeat.
6. **Duplicate catch bodies** — two catch clauses of one `try` whose
   bodies compare equal.

Only pieces of the *same* construct shall be compared. Default
severity: warning. Default enabled: true. Configurable keys:
`enabled`, `severity`, `ignorable`. Every violation shall carry the
file and line of the repeated occurrence.

## 12. Baseline

`check --save-baseline` shall run all enabled gates and write every
current violation to `.crap-baseline.json` keyed by gate id, file,
line and message; the command exits 0. `check --baseline` shall strip
violations covered by the baseline file before deciding the run
outcome: a gate fails only when it has at least one violation not in
the baseline. A missing baseline file is not an error and leaves the
run unchanged.

### 11.27 enum_name_contract

The `enum_name_contract` gate shall flag usages of the built-in
`.name`/`.index` members inside enum declaration bodies, resolved from
the parsed-unresolved AST only. A receiver is provably enum-typed when
it is: `this`; a bare `name`/`index` identifier read inside an instance
member body with no local shadowing of that name (implicit `this`);
one of the enum's own constants, qualified (`Color.red`) or bare
(`red`); a loop variable introduced by iterating the implicit or
qualified `values` list; an index access over that list (`values[i]`);
or a parameter explicitly typed with the enclosing enum's name.

Names the enum body declares itself (`name`/`index` fields, getters,
setters or methods) shadow the built-ins and shall not be flagged.
Identifiers in property-name position (`x.name`'s `name`), invocation
position (`x.name()`), assignment-target position, and static member
bodies shall not be treated as implicit-`this` reads. Usages outside
enum bodies are out of scope.

Default severity: warning. Default enabled: true. Configurable keys:
`enabled`, `severity`, `ignorable`. Every violation shall carry the
file and line of the offending access, and the message shall state the
rename-drift hazard and the `final String value` fix.

### 11.28 collapsible_flow

The `collapsible_flow` gate shall flag control-flow nesting that a
semantics-preserving mechanical rewrite can flatten, resolved from the
parsed-unresolved AST only. Three checks:

1. **Collapsible if** — an `if` without `else` and without a pattern
   condition (`case` clause) whose then-branch contains only one
   statement that is itself an `if` without `else` and without a
   pattern condition. The two conditions merge into a single `&&`
   condition; short-circuit evaluation preserves order, so the merge
   is always equivalent.
2. **Redundant else** — an `if`/`else` whose then-branch always exits:
   ends with `return`, `break`, `continue`, `throw`, `rethrow`, a
   block whose last statement exits, an `if`/`else` pair whose both
   branches exit, or a `try` whose body exits and whose finally is
   absent, empty, or exits. The `else` is redundant and its body
   dedents. An inner `if` without an `else` shall never count as
   exiting (control falls through when its condition is false);
   `switch` bodies shall not be analyzed (case fall-through).
3. **Chain after terminal then** — an `else if` following an
   always-exiting then-branch, flagged as a flattening hint (guard
   sequence or dispatch table); the rewrite is not mechanical, so the
   message shall not promise a specific fix.

Default severity: warning. Default enabled: true. Configurable keys:
`enabled`, `severity`, `ignorable`. Every violation shall carry the
file and line of the offending construct.

### 11.29 non_null_assertion

The `non_null_assertion` gate shall flag every non-null assertion,
resolved from the parsed-unresolved AST only. Two shapes:

1. **Postfix `!` expression** — `x!`, `map['k']!`, chains (`a!.b!`).
   The comparison `!=`, the logical-not prefix `!x`, other postfix
   operators (`++`, `--`), null-aware access (`?.`), and the `??`
   operator shall not be flagged.
2. **Null-assert pattern** — `case var x!:`. The null-check pattern
   (`case var x?:`) shall not be flagged.

The gate shall apply zero thresholds: any occurrence is a finding, and
every violation shall carry the file and line of the `!` token. The
message shall point at the null-safe alternative (`?.`/`??` or a null
check on a local variable for expressions; a null-check pattern for
matches).

Default severity: warning. Default enabled: true. Configurable keys:
`enabled`, `severity`, `ignorable`.

## 13. Threshold

The default CRAP threshold shall be `8.0`, overridable in the config and
via `--threshold`. When the maximum numeric CRAP value exceeds the
threshold, the tool shall print
`CRAP threshold exceeded: <max> > <threshold>` to stderr and exit with
threshold-failure status. When no numeric CRAP values exist, the maximum
shall be treated as `0.0`.

## 13. Exit Codes

- `0` — success, including empty selections and runs where nothing
  failed.
- `1` — CLI usage error, configuration error, hook/CI installation error,
  or a failed test run in `check --run-tests`.
- `2` — CRAP threshold exceeded, at least one quality gate failed, or the
  profile threshold was exceeded.

## 14. Hook and CI Installation

### 14.1 Git Hook

The hook shall be a POSIX sh script with a managed block. The block shall
prefer a `crap4dart` binary from `PATH`, fall back to
`dart run bin/crap4dart.dart` when present, and exit 0 with a warning
when neither is available. When `coverage.run_tests` is true, the test
suite with coverage shall run before the check.

An existing hook containing a managed block shall have the block
replaced. An existing foreign hook shall cause an error unless `--force`
is given, in which case the block shall be appended and the existing
content preserved. A project without `.git` shall be an error.

### 14.2 CI Workflow

`install --ci` shall create `.github/workflows/quality.yml` running
format check, static analysis, tests with coverage, `crap4dart check
--all` and `crap4dart analyze` on push and pull request. Flutter projects
shall get a Flutter-based workflow; pure Dart projects a Dart-based one.
An existing file shall not be overwritten without `--force`.

## 15. Error Handling

The tool shall fail fast on invalid command-line usage, invalid
configuration, unreadable source files and parser failures. Warnings
about missing coverage data shall not by themselves fail an `analyze`
run.

## 16. Non-Goals

The current implementation is not required to support:

- semantic (resolved-AST) analysis of Flutter widgets
- automatic fixing of violations
- watch mode
- machine mutation of source code

## 17. Conformance

An implementation conforms to this specification if it satisfies the CLI,
file selection, coverage, parsing, CRAP computation, reporting,
configuration, gating, installation and exit-code rules above for Dart
and Flutter projects.
### 11.30 implicit_state

The `implicit_state` gate shall surface *implicit finite state
machines* — lifecycle logic spread over boolean flag clusters,
multi-mutator status fields and conditions that branch on flag
combinations — using name-shape heuristics on parsed (unresolved)
sources.

Detections:

- *boolean-cluster FSM*: a class declaring at least `min_flags`
  (default 3) mutable non-static `bool` instance fields whose names
  match the lifecycle-flag shape (`is/has/was/will/should/can` +
  `Capital`, or a lifecycle keyword suffix like `Loaded`, `Ready`,
  `Failed`), where at least one of them is mutated from at least
  `min_mutators` (default 2) distinct methods; one class-level
  violation.
- *scattered lifecycle flag*: a single matching bool field mutated
  from at least `min_mutators` distinct methods; per-field violation.
- *scattered status field*: an instance field named `status`, `state`,
  `phase`, `stage`, `mode` or `lifecycle` assigned from at least
  `min_mutators` distinct methods; per-field violation.
- *flag-combination condition*: an `if` condition reading two or more
  declared lifecycle flags of the same class as bare identifiers
  (property accesses like `x.isReady` do not count); per-condition
  violation.

Final, const and static fields are never counted; local variables and
parameters never count as flags; detection is deliberately syntactic
and cannot prove reachability, dead states, races or cross-layer
inconsistency — it marks candidates for an explicit enum/sealed-state
refactor. Config keys: `enabled`, `severity` (default `warning`),
`ignorable` (default false), `min_flags`, `min_mutators`. Unknown keys
are config errors.



## `map` command

`crap4dart map [--output DIR] [paths...]` — deterministic AST-first FSM
extraction (informational, exit 0). Detects `Bloc<E,S>`/`Cubit<S>`
subclasses and enum-typed class fields with switch/direct-assignment
transitions. Writes `map.md`, `map.json`, `map.html` (default
`build/fsm_map`). Known limits: unresolved AST (uppercase constructor
heuristic for emit targets), no switch-expression transitions, no
cross-file setter resolution (marked dynamic instead).


## `import_cycles` gate

Reports strongly connected import groups above `max_cycle_size`
(default 5) files: cyclic facade libraries hide real module size behind
per-file limits. `severity: warning` by default; violations carry the
first file (sorted) and the group size with the first 3 members.
