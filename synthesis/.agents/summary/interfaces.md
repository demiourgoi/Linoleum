# Interfaces

`[tags: interfaces, api, cli, maude-modules]`

The project exposes four kinds of interfaces: the Python `synthesize` function, the command-line scripts, the Maude-level API of `LTL-PROG`, and the shape of the generated modules (the contract with Linoleum).

## 1. `synthesize` — the generator API (`synth.py`)

`[tags: python-api, synthesize]`

```python
synthesize(formula, atoms, module, prop, monitor_class='Monitor', imports=())
```

| Parameter | Type | Meaning |
| --- | --- | --- |
| `formula` | `str` | A term of sort `Form` in `LTL-PROG`, e.g. `'[] (mention -> Fb(rage, turnEnd, 5))'` |
| `atoms` | `list[tuple[str, str, str]]` | One triple `(atom, 'start' | 'end', predicate)` per atom: the atom name, the message kind it is evaluated on (`'start'` for `spanStart`, `'end'` for `spanEnd`), and the name of the Maude predicate `Object -> Bool` that decides it |
| `module` | `str` | Name of the generated object module (a `-PROPS` module is also emitted) |
| `prop` | `str` | Name of the generated `Prop` constant |
| `monitor_class` | `str` | Class name of the monitor (default `'Monitor'`) |
| `imports` | `iterable[str]` | Modules to import, typically the one defining the predicates (e.g. `['BOMBADIL-ATOMS']`) |

Returns `(module_source, states, verdicts)`: the Maude source text, the list of residual formulas (one per state index), and the list of verdicts per state. Preconditions: the atoms must be declared in `LTL-PROG`; the predicate names must exist in an imported module; each atom has exactly one kind.

## 2. Command-line scripts

`[tags: cli, scripts]`

All scripts take **no arguments**, locate their files relative to their own location (runnable from any directory), initialize Maude with `maude.init(advise=False)`, and print a summary line.

| Script | Loads | Expected output |
| --- | --- | --- |
| `python3 synth.py` | `model-checker`, `ltlprog.maude` | Writes `examples/bombadil_synth.maude`, prints the module |
| `python3 checks/equivcheck.py` | `model-checker`, `checks/stubs.maude`, `examples/bombadil_synth.maude` | `reachable product states: 11, transitions: 66, verdict mismatches: 0` plus the aligned product states |
| `python3 checks/difftest.py` | same as above | `traces 200, messages 3170, mismatches 0` (takes a few seconds; prints at most two mismatching traces) |
| `python3 checks/fbcheck.py` | `ltlprog.maude` only | `reachable pairs (Fb rule, LTL unfolding): 97, verdict mismatches: 0` |

Requires: Python 3 with the `maude` pip package installed (see `dependencies.md`).

## 3. Maude-level API of `LTL-PROG`

`[tags: ltl-prog, operations]`

Operations used by the Python scripts (all applied by parsing a term string and reducing):

| Operation | Signature | Meaning |
| --- | --- | --- |
| `prog` | `Form AtomSet -> Form` | Progression: advance the formula one event (the atoms in the set) |
| `eot` | `Form -> Bool` | Would the residual hold if the trace ended now? |
| `verdict` | `Form -> Verdict` | `False` for `ff`; otherwise `True` if `eot`, `Undecided` if not |
| `unfold` | `Form -> Form` | Expand `Fb(q, t, n)` into nested untils |

## 4. Generated-module contract (the Linoleum integration surface)

`[tags: generated-module, linoleum, contract]`

For `synthesize(f, atoms, NAME, propName, imports=[...])`, the output is two modules:

- `omod NAME`: `pr` each import; `class Monitor | state : Nat`; `op initConfig : Oid -> Configuration` with `eq initConfig(M) = < M : Monitor | state : 0 >`; one rule `[start-i]` per state (matching `spanStart(M, S)` plus the monitor in state `i`) and one `[end-i]` per state, each rewriting to the successor state via an `if-then-else` decision tree over the atom predicates.
- `omod NAME-PROPS`: `pr NAME`; `inc SATISFACTION`; `subsort Configuration < State`; `op propName : -> Prop [ctor]`; one equation `< M : Monitor | state : i > C |= propName = true/false .` exactly for the states with a decided verdict; states without an equation are `Undecided` in Linoleum (a `|=` term that reduces to neither `true` nor `false`).

To use it in a Linoleum configuration like a hand-written monitor: module `<NAME>-PROPS`; initial soup `initConfig(<monitor id>)`; property the `Prop`.

## 5. Message and predicate interface (atom bindings)

`[tags: atoms, predicates, messages]`

- Messages: `spanStart : Oid Object -> Msg`, `spanEnd : Oid Object -> Msg` (message to the monitor object, carrying a span object).
- Each atom is bound to a Maude predicate `op p : Object -> Bool` that must be deterministic and defined by terminating, confluent equations reducing to `true` or `false` for every span — this assumption is required by the correctness theorem (no LLM hooks).
- In the stand-ins the predicates are substring tests over `Span | name : String`; with the real Linoleum modules they are predicates over the `Span` class of `TRACE-CLASS-DECLS`.

## 6. Manual interaction in Maude

`[tags: manual, maude-session]`

From the README, to try the generated monitor directly: load `model-checker.maude`, `checks/stubs.maude`, and `examples/bombadil_synth.maude`, then work in `BOMBADIL-SYNTH-PROPS`:

```maude
rew spanStart(mon, < span(1) : Span | name : "mention" >) initConfig(mon) .
red < mon : Monitor | state : 1 > |= bombadilSynthSatisfied .
```

Adding a new property (declare atoms, define predicates, call `synthesize`, wire into the configuration) is a workflow: see `workflows.md`. The data shapes behind these interfaces: `data_models.md`.
