# AGENTS.md — Linoleum Monitor Synthesis (`synthesis/`)

Guidance for AI coding agents working in this subproject of the Linoleum repository. Concise on purpose; the detailed knowledge base lives in `.agents/summary/` (start at `.agents/summary/index.md`), and the hand-written `README.md` remains authoritative for usage and limitations.

**Contents**
1. [What this is](#1-what-this-is) — purpose, status, provenance
2. [Layout and components](#2-layout-and-components) — where everything lives
3. [Running and verifying](#3-running-and-verifying) — commands and expected outputs
4. [Conventions and gotchas](#4-conventions-and-gotchas) — patterns that deviate from the defaults
5. [Semantics you must not break](#5-semantics-you-must-not-break) — invariants behind the checks
6. [Monorepo context and integration surface](#6-monorepo-context-and-integration-surface)
7. [Deeper documentation](#7-deeper-documentation)

## 1. What this is

`[tags: project, status]`

A prototype generator that turns an LTL formula into a Linoleum monitor: a Maude object module (monitor class, initial object, one rule per state and message kind) plus a `-PROPS` module with the `Prop` and `_|=_` equations. The running example checks the synthesized Bombadil monitor against the hand-written one from the paper *Scalable runtime verification of OpenTelemetry traces with Maude monitors and stream processing* (STARS 2026, Section 3.6). Correctness is proved in `doc/synth_correctness.tex`.

Status: prototype. All checks run against simplified stand-ins (`checks/stubs.maude`), not against the real Linoleum/OTel modules or real lotrbot traces.

## 2. Layout and components

`[tags: layout, navigation]`

```
synthesis/
├── synth.py                      # generator: explores formula residuals, emits the Maude module
├── ltlprog.maude                 # LTL-PROG theory: formula syntax, prog, eot, verdict, unfold
├── examples/
│   └── bombadil_synth.maude      # GENERATED output (committed) — do not hand-edit
├── checks/
│   ├── stubs.maude               # stand-ins: atoms + predicates; hand-written monitor + its Props
│   ├── equivcheck.py             # exhaustive equivalence: generated vs hand-written monitor
│   ├── difftest.py               # random differential testing between both monitors
│   └── fbcheck.py                # Fb progression rule vs LTL unfolding
├── doc/
│   └── synth_correctness.tex     # correctness proof (.pdf compiled from it, also committed)
└── README.md                     # hand-written docs: syntax, quick start, recipe, limitations
```

Component responsibilities, interfaces, data shapes, and workflows are documented per file in `.agents/summary/components.md`, `interfaces.md`, `data_models.md`, and `workflows.md`.

## 3. Running and verifying

`[tags: commands, verification]`

Requires Python 3 with the `maude` pip package (`pip install maude`, tested with version 1.6.0) — the bindings ship the Maude interpreter and `model-checker.maude`. There is no build system, test framework, or CI configuration in this directory; the check scripts below are the verification mechanism.

All scripts take no arguments and locate their files relative to their own location, so they run from any working directory:

| Command | Effect and expected output |
| --- | --- |
| `python3 synth.py` | Regenerates `examples/bombadil_synth.maude` and prints it |
| `python3 checks/equivcheck.py` | Product states: 11, transitions: 66, verdict mismatches: 0 |
| `python3 checks/difftest.py` | Traces: 200, messages: 3170, mismatches: 0 (may take a few seconds) |
| `python3 checks/fbcheck.py` | Reachable pairs (Fb rule, LTL unfolding): 97, verdict mismatches: 0 |

These numbers are the recorded expected outputs (README and proof); rerun the checks after any change to `synth.py`, `ltlprog.maude`, `checks/stubs.maude`, or the atom declarations.

## 4. Conventions and gotchas

`[tags: conventions, gotchas]`

- **`examples/bombadil_synth.maude` is a committed build artifact.** Never hand-edit it; rerun `python3 synth.py` and diff the result.
- **Atoms are declared by hand** in `ltlprog.maude` (`ops mention rage turnEnd : -> Atom [ctor] .`). A new property needs: new atom declarations there, a predicate `Object -> Bool` per atom (stand-ins in `checks/stubs.maude`), and a `synthesize(...)` call — full recipe in `README.md` and `.agents/summary/workflows.md`.
- **Module naming is load-bearing**: the generator emits `omod <MODULE>` and `omod <MODULE>-PROPS`; check scripts hardcode `BOMBADIL-HAND-PROPS` and `BOMBADIL-SYNTH-PROPS`; `initConfig : Oid -> Configuration` is the convention for the initial soup.
- **`Undecided` is encoded as absence**: a monitor state without a `_|=_` equation means the property is undecided there. A `|=` term that reduces to neither `true` nor `false` is `Undecided` in Linoleum.
- **Maude style**: `---` line comments; functional module (`fmod`) for the formula theory; object modules (`omod`) for monitors; `SATISFACTION` comes from the bindings' `model-checker.maude` (`maude.load('model-checker')`).
- **Python style**: compact single-file scripts, no type annotations, one-line docstrings, `maude.init(advise=False)`, terms compared as reduced strings. Match this style; do not introduce packaging or type stubs.
- **Determinism**: `difftest.py` seeds `random.seed(7)`; keep check outputs reproducible.
- The proof's name for the hand-written monitor (`BOMBADIL-BOUNDED-RESPONSE`, the paper's) differs from the stub module name (`BOMBADIL-HAND`); they are the same monitor.

## 5. Semantics you must not break

`[tags: semantics, invariants]`

- **Verdicts**: `verdict(ff) = False` (final and absorbing); otherwise `True` if `eot` holds, `Undecided` if not. `eot` is finite-trace LTL with strong next and strong until (the presumptive reading of RV-LTL): `[]`/`W`/`R` hold vacuously at the end of the trace, atoms/`O`/`<>`/`U`/`Fb` fail.
- **`Fb(q, t, n)`** is an abbreviation of nested untils (`unfold` in `ltlprog.maude`), but the monitor uses the derived `prog` rule (one counter) plus the subsumption equation `Fb(q,t,N) /\\ Fb(q,t,N') = Fb(q,t,min(N,N'))`. This is what keeps the Bombadil monitor at 7 states; the unfolded formula would yield 33. If you touch these equations, `fbcheck.py` is the fast guard.
- **Theorem preconditions**: atom predicates must be deterministic and defined by terminating, confluent equations reducing to a Boolean (no LLM hooks) — the correctness proof relies on it.
- **Termination caveat**: the generator terminates when the reachable residuals are finite modulo the simplification equations — true for the formulas tried, not proven in general (a canonical Boolean normal form would settle it). Do not assume unbounded exploration always halts.
- **Cost invariant**: each event costs one rule application plus at most one predicate evaluation per atom of the message kind; decision trees skip predicates that cannot change the target.

## 6. Monorepo context and integration surface

`[tags: monorepo, integration]`

This directory sits inside the Linoleum git repository (`/home/juanrh/git/demiourgoi/Linoleum`); siblings `linoleum/`, `maude/`, `lotrbot/`, `gatling-load-gen/`, `sim_file_replayer/`, `linoleum-ltlss-examples/` are separate subprojects — nothing here imports or loads them. The generated modules target the Linoleum configuration: with the real modules, atom predicates are predicates over the `Span` class of `TRACE-CLASS-DECLS`, and `lotrbot/` supplies the example property. Running the checks against the real modules and real traces is the project's own recorded pending work (README "Limitations"); until then, `checks/stubs.maude` is a stand-in, not production code.

## 7. Deeper documentation

`[tags: docs]`

`.agents/summary/` holds the generated knowledge base: `index.md` (entry point with per-file metadata), `codebase_info.md`, `architecture.md`, `components.md`, `interfaces.md`, `data_models.md`, `workflows.md`, `dependencies.md`, `review_notes.md`. Consult `review_notes.md` for the confidence boundaries of that set.

## Custom Instructions

<!-- This section is maintained by developers and agents during day-to-day work.
     It is NOT auto-generated by codebase-summary and MUST be preserved during refreshes.
     Add project-specific conventions, gotchas, and workflow requirements here. -->
