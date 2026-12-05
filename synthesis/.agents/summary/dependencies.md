# Dependencies

`[tags: dependencies, requirements, tooling]`

The project has one external runtime dependency (the Maude Python bindings) plus the languages' standard libraries. There is no `requirements.txt`, `pyproject.toml`, or lockfile; the requirements live in `README.md`.

## Runtime dependencies

| Dependency | Version | Why | Used by |
| --- | --- | --- | --- |
| `maude` (pip: Maude Python bindings) | tested with 1.6.0 | Ships the Maude interpreter and `model-checker.maude`; provides `maude.init`, `maude.load`, `getModule`, `parseTerm`, `reduce`, `rewrite` | `synth.py`, all three check scripts |
| Python 3 | any modern | Language runtime | all scripts |
| Maude prelude `NAT`, `STRING` | bundled | Natural numbers (`Fb` bound, `sd`, `min`), string `find` for the stub predicates | `ltlprog.maude`, `checks/stubs.maude` |
| `model-checker.maude` | bundled with the bindings | `SATISFACTION` module (sorts `Prop`, `State`, operator `_|=_`) needed by every `-PROPS` module | `synth.py`, `equivcheck.py`, `difftest.py`, manual Maude sessions |

Install: `pip install maude`. The bindings must match a working Maude; `synth.py` and two checks call `maude.load('model-checker')`, i.e. they rely on the bindings' bundled `model-checker.maude` being on the Maude path.

## Python standard-library usage

`[tags: python, stdlib]`

| Module | Where | Purpose |
| --- | --- | --- |
| `os` | all scripts | Locate input files relative to the script's own location (`__file__`), so scripts run from any directory |
| `itertools` | `synth.py` (`product`), `fbcheck.py` (imported) | Enumerate all atom valuations per message kind |
| `sys` | `synth.py` (imported) | Script utility import |
| `random` | `difftest.py` | Random traces; `random.seed(7)` makes runs reproducible |

## Document build dependencies

`[tags: latex, doc]`

`doc/synth_correctness.tex` compiles with a standard LaTeX installation: `article` class, packages `geometry`, `amsmath`, `amssymb`, `amsthm`, `fontenc`, `lmodern`. The compiled `doc/synth_correctness.pdf` is committed, so building is optional.

## Relationship to the wider Linoleum repository

`[tags: monorepo, integration, out-of-scope]`

This subproject is self-contained — no sibling directory is imported or loaded — but it deliberately targets them:

- The generated monitors have "the same shape as hand-written Linoleum monitors" (`linoleum/`); integration means dropping the generated module into the Linoleum configuration.
- With the real modules, atom predicates are predicates over the `Span` class of `TRACE-CLASS-DECLS`, not the `name : String` substring stand-ins.
- The example property (Bombadil bounded response) and its atoms come from `lotrbot/`; the hand-written monitor compared against is the one published in the STARS 2026 paper.
- The checks run against simplified stand-ins (`checks/stubs.maude`); repeating them against the real Linoleum modules and real lotrbot traces is listed as pending work in `README.md` and the proof.

Known expressiveness limits (from `README.md`, inherited from this design): no aggregates (e.g. summing durations), no real-time deadlines, no relations between data of different events; predicates must be deterministic (no LLM hooks) for the correctness theorem to apply.
