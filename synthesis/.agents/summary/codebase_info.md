# Codebase Information

`[tags: overview, structure, languages, tech-stack]`

## Project identity

| Field | Value |
| --- | --- |
| Name | Linoleum monitor synthesis from LTL (prototype) |
| Location | `/home/juanrh/git/demiourgoi/Linoleum/synthesis` (subproject of the Linoleum monorepo) |
| Purpose | Generates a Linoleum monitor (class, initial object, rules, `Prop` and `_|=_` equations) from an LTL formula, and checks it against the hand-written Bombadil monitor |
| Status | Prototype; checks run against simplified stand-ins (`checks/stubs.maude`), not yet against the real Linoleum modules or real lotrbot traces |
| Provenance | Generator and proof referenced in Section 3.6 (*Synthesizing monitors from LTL*) of the paper *Scalable runtime verification of OpenTelemetry traces with Maude monitors and stream processing* (STARS 2026) |
| History | Added to the repository in a single commit, `a04ed47` "Monitor synthesis" |

## Monorepo context

The directory is one subproject of the Linoleum git repository (`/home/juanrh/git/demiourgoi/Linoleum`). Sibling subprojects — `linoleum/` (the runtime-verification engine), `maude/`, `lotrbot/`, `gatling-load-gen/`, `sim_file_replayer/`, `linoleum-ltlss-examples/` — are **out of scope** for this documentation; this project targets them but does not import them (see `dependencies.md`).

## Languages and technologies

| Language / technology | Role | Files |
| --- | --- | --- |
| Python 3 | Generator and check scripts; drives Maude through its Python bindings | `synth.py`, `checks/equivcheck.py`, `checks/difftest.py`, `checks/fbcheck.py` |
| Maude (rewriting logic) | LTL formula theory (`fmod`), generated monitor modules and stand-ins (`omod`) | `ltlprog.maude`, `examples/bombadil_synth.maude`, `checks/stubs.maude` |
| LaTeX | Correctness proof (compiled to PDF, also committed) | `doc/synth_correctness.tex`, `doc/synth_correctness.pdf` |
| Markdown | Hand-written project documentation | `README.md` |

No language used in the project is unsupported by this analysis; the PDF is binary but its LaTeX source is available and was used instead.

## File inventory

| File | Contents |
| --- | --- |
| `ltlprog.maude` | `LTL-PROG`: formula syntax, progression `prog`, end-of-trace evaluation `eot`, `verdict` |
| `synth.py` | Generator: explores the states of a formula and writes the Maude module of the monitor |
| `examples/bombadil_synth.maude` | Generated monitor for Bombadil (`BOMBADIL-SYNTH`, `BOMBADIL-SYNTH-PROPS`) — committed build artifact |
| `checks/stubs.maude` | Minimal stand-ins for the OTel modules and lotrbot predicates, plus the hand-written monitor of the paper |
| `checks/equivcheck.py` | Exhaustive equivalence check between the generated and the hand-written monitor |
| `checks/difftest.py` | Random differential testing between both monitors |
| `checks/fbcheck.py` | Checks that the derived rule for `Fb` agrees with its LTL unfolding |
| `doc/synth_correctness.tex` / `.pdf` | Correctness proof |
| `README.md` | Hand-written overview, formula syntax, usage, recipe for synthesizing another property, limitations |

## Directory map

```mermaid
graph TB
    ROOT["synthesis/"] --> GEN["synth.py<br/>generator (Python)"]
    ROOT --> THEORY["ltlprog.maude<br/>LTL-PROG theory"]
    ROOT --> EX["examples/"]
    EX --> EXGEN["bombadil_synth.maude<br/>generated monitor (committed)"]
    ROOT --> CHECKS["checks/"]
    CHECKS --> STUBS["stubs.maude<br/>stand-ins + hand-written monitor"]
    CHECKS --> EQ["equivcheck.py<br/>exhaustive equivalence"]
    CHECKS --> DT["difftest.py<br/>random differential testing"]
    CHECKS --> FB["fbcheck.py<br/>Fb rule vs unfolding"]
    ROOT --> DOC["doc/"]
    DOC --> TEX["synth_correctness.tex<br/>correctness proof (LaTeX)"]
    DOC --> PDF["synth_correctness.pdf<br/>compiled proof"]
    ROOT --> RD["README.md<br/>hand-written docs"]
```

## Technology stack and dependencies

- **Python 3** standard library only: `os`, `itertools`, `sys`, `random`.
- **`maude` pip package** (Maude Python bindings, tested with version 1.6.0): ships the Maude interpreter and `model-checker.maude` (source of the `SATISFACTION` module). Installed with `pip install maude`.
- **Maude prelude modules**: `NAT` (imported by `LTL-PROG`), `STRING` (imported by `BOMBADIL-ATOMS`).
- **LaTeX packages** (proof document only): `geometry`, `amsmath`, `amssymb`, `amsthm`, `fontenc`, `lmodern`.

No build system, package manifest, CI configuration, or linter configuration exists inside this directory. The three check scripts are the project's verification mechanism.

## Key entry points

| Entry point | Invocation | Effect |
| --- | --- | --- |
| Generator | `python3 synth.py` | Writes `examples/bombadil_synth.maude` and prints it |
| Equivalence check | `python3 checks/equivcheck.py` | Prints reachable product states, transitions, verdict mismatches |
| Differential test | `python3 checks/difftest.py` | Prints traces, messages, mismatches (may take a few seconds) |
| Fb rule check | `python3 checks/fbcheck.py` | Prints reachable pairs (Fb rule, LTL unfolding), verdict mismatches |

All scripts locate their input files relative to their own location, so they can be run from any directory.

## Code patterns

- **Python**: compact single-file scripts; no type annotations; short module-level docstrings; `maude.init(advise=False)` before loading; terms are built by parsing strings and reduced via `parseTerm` / `reduce` / `rewrite`; results compared as strings.
- **Maude**: `---` line comments; functional module (`fmod`) for the formula theory, object modules (`omod`) for monitors; monitors follow the Linoleum shape: a class, an `initConfig : Oid -> Configuration` equation, one rule per (state, message kind), and a separate `-PROPS` module importing `SATISFACTION` with `_|=_` equations.
- **Generated code is committed**: `examples/bombadil_synth.maude` is the checked-in output of `synth.py`, including `--- state i: <residual> [verdict]` comments that document each state's meaning.
- **Determinism in checks**: `difftest.py` seeds `random.seed(7)`; expected outputs of all checks are recorded in `README.md` and the proof.

Cross-references: components in `components.md`, module layering in `architecture.md`, callable interfaces in `interfaces.md`, sorts and states in `data_models.md`, step-by-step flows in `workflows.md`, external tooling in `dependencies.md`.
