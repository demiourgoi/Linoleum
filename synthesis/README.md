# Linoleum monitor synthesis from LTL (prototype)

Generates a Linoleum monitor (class, initial object, rules, `Prop` and `_|=_` equations) from an LTL formula, and checks it against the hand-written Bombadil monitor.

This is the generator and proof referenced in Section 3.6 (*Synthesizing monitors from LTL*) of the paper *Scalable runtime verification of OpenTelemetry traces with Maude monitors and stream processing* (STARS 2026).

## Status

Prototype. The generated module has the same shape as hand-written Linoleum monitors, but the checks run against simplified stand-ins for the OTel modules and lotrbot predicates (`checks/stubs.maude`), not yet against the Maude modules of this repository or real lotrbot traces.

## Requirements

- Python 3
- Maude Python bindings, which include the Maude interpreter and `model-checker.maude`:

```bash
pip install maude
```

Tested with version 1.6.0 of the bindings.

## Files

| File | Contents |
| --- | --- |
| `ltlprog.maude` | `LTL-PROG`: formula syntax, progression `prog`, end-of-trace evaluation `eot`, `verdict` |
| `synth.py` | Generator: explores the states of a formula and writes the Maude module of the monitor |
| `examples/bombadil_synth.maude` | Generated monitor for Bombadil (`BOMBADIL-SYNTH`, `BOMBADIL-SYNTH-PROPS`) |
| `checks/stubs.maude` | Minimal stand-ins for the OTel modules and lotrbot predicates, plus the hand-written monitor of the paper |
| `checks/equivcheck.py` | Exhaustive equivalence check between the generated and the hand-written monitor |
| `checks/difftest.py` | Random differential testing between both monitors |
| `checks/fbcheck.py` | Checks that the derived rule for `Fb` agrees with its LTL unfolding |
| `doc/synth_correctness.tex` / `.pdf` | Correctness proof |

## Quick start

The scripts find their files relative to their own location, so they can be run from any directory, e.g. from `synthesis/`:

```bash
python3 synth.py               # writes examples/bombadil_synth.maude and prints it
python3 checks/equivcheck.py   # reachable product states: 11, transitions: 66, verdict mismatches: 0
python3 checks/difftest.py     # traces 200, messages 3170, mismatches 0
python3 checks/fbcheck.py      # reachable pairs (Fb rule, LTL unfolding): 97, verdict mismatches: 0
```

`difftest.py` may take a few seconds.

To try the generated monitor directly in Maude, load `model-checker.maude`, `checks/stubs.maude` and `examples/bombadil_synth.maude`, and work in `BOMBADIL-SYNTH-PROPS`:

```maude
rew spanStart(mon, < span(1) : Span | name : "mention" >) initConfig(mon) .
red < mon : Monitor | state : 1 > |= bombadilSynthSatisfied .
```

A `|=` term that reduces to neither `true` nor `false` is `Undecided` in Linoleum.

## Formula syntax

LTL in negation normal form, with the syntax of Maude's `LTL` module:

| Syntax | Meaning |
| --- | --- |
| `tt`, `ff` | true, false |
| `a`, `~ a` | atom, negated atom (negation only on atoms) |
| `P /\ Q`, `P \/ Q` | and, or |
| `a -> P` | abbreviates `~ a \/ P` |
| `O P` | (strong) next |
| `[] P` | always |
| `<> P` | eventually |
| `P U Q`, `P W Q`, `P R Q` | until, weak until, release |
| `Fb(q, t, n)` | `q` before the `n`-th `t`; abbreviates nested untils (see `unfold` in `ltlprog.maude`) |

Example (Bombadil):

```
[] (mention -> Fb(rage, turnEnd, 5))
```

Verdicts: `ff` gives `False` (final); otherwise `True` if `eot` holds (no pending obligation) and `Undecided` if not.

## Synthesizing another property

1. Declare any new atoms in `ltlprog.maude`:

    ```maude
    ops mention rage turnEnd : -> Atom [ctor] .
    ```

2. Define a Maude predicate `Object -> Bool` for each atom, as `isBombadilSpan` in `checks/stubs.maude`. With the real Linoleum modules, these are predicates over the `Span` class of `TRACE-CLASS-DECLS`.

3. Call `synthesize`, as in the `main` of `synth.py`:

    ```python
    src, states, verdicts = synthesize(
        '[] (mention -> Fb(rage, turnEnd, 5))',   # formula
        [('mention', 'start', 'isBombadilSpan'),   # (atom, message kind, predicate)
         ('rage', 'end', 'isBotRageSpan'),
         ('turnEnd', 'end', 'isRootSpan')],
        'BOMBADIL-SYNTH',                          # module name
        'bombadilSynthSatisfied',                  # Prop name
        imports=['BOMBADIL-ATOMS'])                # module with the predicates
    ```

    The message kind is `'start'` for `spanStart` or `'end'` for `spanEnd`.

4. Use the generated module in the Linoleum configuration as a hand-written one:
    - module: `<NAME>-PROPS`
    - initial soup: `initConfig(<monitor id>)`
    - property: the `Prop`

## Limitations

- **Stand-ins.** The checks use simplified stand-ins (`checks/stubs.maude`). They must be repeated with the modules of the Linoleum repository and real lotrbot traces.
- **Expressiveness.** No aggregates (e.g. the image-generation property, which sums durations), no real-time deadlines, and no relations between data of different events.
- **Deterministic predicates.** Predicates must be deterministic for the correctness theorem to apply (e.g. no LLM hooks).
- **Termination.** The generator explores all combinations of atoms of each message kind; it terminates for the formulas tried, but general termination needs a canonical Boolean normal form (see `doc/synth_correctness.pdf`).
- **Atom declarations.** Atoms are declared by hand in `ltlprog.maude`.
