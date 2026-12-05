# Components

`[tags: components, responsibilities, inventory]`

The project has eight components: one Maude theory, one generator, one generated artifact, one stand-in file, three check scripts, and one proof document.

```mermaid
graph LR
    LP["LTL-PROG<br/>ltlprog.maude"] -- reduced by --> SY["Generator<br/>synth.py"]
    SY -- writes --> GM["Generated monitor<br/>examples/bombadil_synth.maude"]
    ST["Stand-ins<br/>checks/stubs.maude"] -- supplies hand monitor --> EQ["equivcheck.py"]
    GM -- generated side --> EQ
    ST -- supplies hand monitor --> DT["difftest.py"]
    GM -- generated side --> DT
    LP -- both sides --> FB["fbcheck.py"]
    DOC["Proof<br/>doc/synth_correctness.tex"] -.-> SY
    DOC -.-> EQ
    DOC -.-> DT
    DOC -.-> FB
```

## 1. `LTL-PROG` — formula theory (`ltlprog.maude`)

`[tags: ltl-prog, maude, formulas]`

Functional module (`fmod`) protecting `NAT`. Sorts `Atom`, `AtomSet`, `Form`, `Verdict`, with `Atom < AtomSet` and `Atom < Form`. Responsibilities:

- **Formula syntax**: LTL in negation normal form with the syntax of Maude's `LTL` module (`tt`, `ff`, atoms, `~ a`, `/\`, `\/`, `a -> P`, `O` strong next, `[]` always, `<>` eventually, `U`, `W`, `R`, and `Fb(q, t, n)`). The three Bombadil atoms (`mention`, `rage`, `turnEnd`) are declared here by hand.
- **`unfold`**: expands `Fb(q, t, n)` into nested untils — the definition of the abbreviation.
- **Subsumption equation**: `Fb(Q', T, N) /\\ Fb(Q', T, N') = Fb(Q', T, min(N, N'))` — an earlier deadline subsumes a later one.
- **Simplification equations**: `tt`/`ff` as units and zeros of `/\` and `\/`, idempotency.
- **`prog : Form AtomSet -> Form`**: the progression (derivative), including the derived rule for `Fb` that decrements the counter on `t` and fails on the `n`-th `t` without a `q`.
- **`eot : Form -> Bool`**: end-of-trace evaluation (operators that require something to happen fail; operators that only forbid hold vacuously).
- **`verdict : Form -> Verdict`**: `verdict(ff) = False`; otherwise `True` if `eot`, `Undecided` if not.

Consumed only through Maude term reduction by `synth.py` and `fbcheck.py`.

## 2. Generator (`synth.py`)

`[tags: generator, python, synthesis]`

Python module with one public function and a `__main__` demo. `synthesize(formula, atoms, module, prop, monitor_class='Monitor', imports=())` explores, by breadth-first search, every residual of the formula under every valuation of every message kind (`'start'`, `'end'`), reducing `prog(state, event)` through the Maude bindings. It then emits, as text:

- `omod <MODULE>`: a `Monitor` class with `state : Nat`, an `initConfig` equation, and one labelled rule per (state, message kind) whose right-hand side is a nested `if ... then ... else ... fi` decision tree over the atom predicates (Shannon expansion, skipping don't-care tests);
- `omod <MODULE>-PROPS`: the `Prop` named `prop` plus one `_|=_` equation per state whose verdict is `True` or `False`; states without an equation mean `Undecided`.

Returns `(module_source, states, verdicts)`. The `__main__` block synthesizes the Bombadil example, writes `examples/bombadil_synth.maude`, and prints it. Full signature and usage: `interfaces.md`; exploration algorithm: `workflows.md`.

## 3. Generated monitor (`examples/bombadil_synth.maude`)

`[tags: generated, bombadil, example]`

Committed output of `synth.py` for `[] (mention -> Fb(rage, turnEnd, 5))`: `BOMBADIL-SYNTH` with seven states (0 = the formula itself, `True`; 1–5 = pending obligation with decreasing counter, `Undecided`; 6 = `ff`, `False`) and `BOMBADIL-SYNTH-PROPS` with the `bombadilSynthSatisfied` property. Each state carries a `--- state i: <residual>  [verdict]` comment. This file is an example and a build artifact; rerunning `synth.py` regenerates it.

## 4. Stand-ins (`checks/stubs.maude`)

`[tags: stubs, hand-written-monitor, atoms]`

Three object modules, minimal stand-ins for the OTel modules and lotrbot predicates:

- `BOMBADIL-ATOMS`: a `Span` class with `name : String`, messages `spanStart`/`spanEnd : Oid Object -> Msg`, and the three predicates (`isBombadilSpan`, `isBotRageSpan`, `isRootSpan`) defined as substring tests on the name.
- `BOMBADIL-HAND`: the hand-written monitor of the paper (there called `BOMBADIL-BOUNDED-RESPONSE`), with the rules the paper elides spelled out; it has `isRagePending : Bool` and `turnsToRage : Nat`, timeout constant 5, and five rules.
- `BOMBADIL-HAND-PROPS`: `bombadilSafeSatisfied` — `true` when not pending, `false` when pending with counter at 0; no equation otherwise (`Undecided`).

## 5. Exhaustive equivalence check (`checks/equivcheck.py`)

`[tags: verification, equivalence]`

Explores the entire reachable product of the hand-written and synthesized monitors, feeding every message kind with every combination of atoms (six representative messages). Both state spaces are finite, so it terminates and proves that the verdicts coincide after every message of every trace. Expected output: 11 reachable product states, 66 transitions, 0 verdict mismatches; also prints the product states aligned side by side.

## 6. Random differential testing (`checks/difftest.py`)

`[tags: verification, differential-testing]`

Generates 200 random traces (fixed seed 7) of 1–15 spans, names drawn from six alternatives, each span contributing a `spanStart` and a `spanEnd`, then applies random adjacent swaps that keep each span's start before its end. Runs both monitors over each message sequence and compares the full verdict sequences. Expected output: 200 traces, 3170 messages, 0 mismatches; prints at most two mismatching traces.

## 7. `Fb` rule check (`checks/fbcheck.py`)

`[tags: verification, fb, unfolding]`

Checks that the derived progression rule for `Fb` gives the same verdicts as its LTL unfolding, on every trace: for `n = 1..5` and the two shapes `Fb(rage, turnEnd, n)` and `[] (mention -> Fb(rage, turnEnd, n))`, explores the reachable pairs of residuals (derived-rule side, unfolded side) under every event until a fixpoint, comparing `verdict` at each pair. Expected output: 97 reachable pairs, 0 verdict mismatches. Caches reductions for speed; loads only `ltlprog.maude`.

## 8. Correctness proof (`doc/synth_correctness.tex`, `.pdf`)

`[tags: proof, latex, theory]`

LaTeX working note proving the generator correct in three layers — progression vs. semantics, meaning of verdicts, generated module computes exactly the progression — plus the meaning of `Fb`, soundness of the simplifications, an end-to-end corollary combining the module theorem with the paper's windowing proposition, the Bombadil running example, and a section on termination and per-event cost. Ends with a list of the mechanical checks performed (the three scripts, plus an end-to-end equivalence against the unfolded formula). The `.pdf` is the compiled form of the `.tex`; both are committed.

## Component-to-file quick reference

| Component | File | Kind |
| --- | --- | --- |
| Formula theory | `ltlprog.maude` | Maude `fmod` |
| Generator | `synth.py` | Python module + CLI |
| Generated monitor | `examples/bombadil_synth.maude` | Maude `omod` (generated) |
| Stand-ins / hand-written monitor | `checks/stubs.maude` | Maude `omod` |
| Equivalence check | `checks/equivcheck.py` | Python script |
| Differential test | `checks/difftest.py` | Python script |
| Fb rule check | `checks/fbcheck.py` | Python script |
| Correctness proof | `doc/synth_correctness.tex` (+ `.pdf`) | LaTeX |

Interactions and call chains: `workflows.md`. Data shapes passed between them: `data_models.md`.
