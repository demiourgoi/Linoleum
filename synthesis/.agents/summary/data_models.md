# Data Models

`[tags: data-models, sorts, states, verdicts]`

Two data worlds meet: Maude sorts/terms (the formula theory and the monitor objects) and plain Python structures (the exploration bookkeeping). The bridge is string representation: states are compared and keyed by the reduced term printed by Maude.

## 1. Formula data (`LTL-PROG` sorts)

`[tags: ltl-prog, sorts, formula-grammar]`

```mermaid
graph TB
    FORM["Form — LTL in negation normal form<br/>tt | ff | a | ¬a | φ ∧ φ | φ ∨ φ | a → φ<br/>O φ (strong next) | [] φ | <> φ<br/>φ U φ | φ W φ | φ R φ | Fb(q, t, n)"]
    ATOM["Atom — declared by hand: mention, rage, turnEnd"]
    SET["AtomSet — none | __ (assoc, comm, id: none)<br/>_in_ : Atom AtomSet → Bool"]
    VERD["Verdict — True | False | Undecided"]
    ATOM -->|subsort| SET
    ATOM -->|subsort| FORM
    FORM -->|verdict(Form)| VERD
```

- LTL in negation normal form: negation appears only on atoms; `a -> P` abbreviates `~ a \/ P`.
- `Fb(q, t, n)` is an abbreviation, not a new operator: `unfold(Fb(q,t,1)) = (~ t) U q` and `unfold(Fb(q,t,s N)) = (~ t) U (q \/ (t /\ O unfold(Fb(q,t,N))))`, read "q holds before the n-th occurrence of t".
- Subsumption: `Fb(Q', T, N) /\\ Fb(Q', T, N') = Fb(Q', T, min(N, N'))` — the earlier deadline subsumes the later one.
- Simplifications: `tt`/`ff` are units and zeros of `/\` and `\/`; both are idempotent.

## 2. Verdict semantics

`[tags: verdicts, eot, semantics]`

| Verdict | Condition | Meaning (proved as Theorem `verdicts`) |
| --- | --- | --- |
| `False` | residual is `ff` | The events so far are an informative bad prefix: no continuation can satisfy the formula; verdict is final (absorbing) |
| `True` | residual is not `ff` and `eot` holds | The finite trace so far satisfies the formula |
| `Undecided` | residual is not `ff` and `eot` fails | Neither: an obligation is pending |

`eot` (end of trace): atoms, negated atoms, `O`, `<>`, `U`, `Fb` fail; `[]`, `W`, `R` hold vacuously; `tt`/`ff`/`/\`/`\/` behave as expected. This is finite-trace LTL with strong next and strong until — the presumptive reading of RV-LTL.

## 3. Monitor object models (Maude)

`[tags: monitor, classes, maude-objects]`

Two shapes of monitor object appear; they are behaviorally equivalent for Bombadil:

| Monitor | Class attributes | Decided states |
| --- | --- | --- |
| Generated (`BOMBADIL-SYNTH`) | `state : Nat` (index into the explored residuals) | `0` → true, `6` → false; `1–5` → no equation (`Undecided`) |
| Hand-written stand-in (`BOMBADIL-HAND`) | `isRagePending : Bool`, `turnsToRage : Nat` (timeout constant `turnsToRageTimeout = 5`, helper `countDown`) | not pending → true; pending with counter `0` → false; otherwise `Undecided` |

Shared event vocabulary (`BOMBADIL-ATOMS`): `class Span | name : String`; messages `spanStart`, `spanEnd : Oid Object -> Msg`; predicates `isBombadilSpan`, `isBotRageSpan`, `isRootSpan : Object -> Bool` (substring tests in the stand-ins).

State correspondence for the Bombadil property `[] (mention -> Fb(rage, turnEnd, 5))`:

```mermaid
stateDiagram-v2
    [*] --> s0
    s0 : state 0 — always(mention implies Fb(rage, turnEnd, 5)) — True
    s1 : state 1 — formula AND Fb(rage, turnEnd, 5) — Undecided
    s2 : state 2 — formula AND Fb(rage, turnEnd, 4) — Undecided
    s3 : state 3 — formula AND Fb(rage, turnEnd, 3) — Undecided
    s4 : state 4 — formula AND Fb(rage, turnEnd, 2) — Undecided
    s5 : state 5 — formula AND Fb(rage, turnEnd, 1) — Undecided
    s6 : state 6 — ff — False (final)
    s0 --> s1 : spanStart with mention
    s0 --> s0 : other messages
    s1 --> s1 : spanStart
    s1 --> s0 : spanEnd with rage
    s1 --> s2 : spanEnd with turnEnd
    s2 --> s0 : spanEnd with rage
    s2 --> s3 : spanEnd with turnEnd
    s3 --> s0 : spanEnd with rage
    s3 --> s4 : spanEnd with turnEnd
    s4 --> s0 : spanEnd with rage
    s4 --> s5 : spanEnd with turnEnd
    s5 --> s0 : spanEnd with rage
    s5 --> s6 : spanEnd with turnEnd
    s6 --> s6 : any message
```

Self-loops omitted above for readability, from `examples/bombadil_synth.maude`: state 0 loops on `spanStart` unless the span is a mention (and always on `spanEnd`); states 1–5 loop on `spanStart` and on `spanEnd` when the span is neither rage nor turnEnd; state 6 loops on both kinds. A span that is both rage and turnEnd takes the rage branch (`prog(Fb_k, {rage, turnEnd}) = tt`: an impolite root span counts as an answer in time).

Mapping to the hand-written monitor: state 0 = `isRagePending = false`; states 1–5 = pending with `turnsToRage = 6 - k`; state 6 = the timeout (`turnsToRage = 0`).

## 4. Python-side structures (generator and checks)

`[tags: python, exploration, bookkeeping]`

| Structure | Where | Shape | Purpose |
| --- | --- | --- | --- |
| `states` | `synth.py` | `list[str]` | Reduced residual formulas, index = state number; `states[0]` is the input formula |
| `index` | `synth.py` | `dict[str, int]` | Residual string → state number (cycle detection) |
| `trans` | `synth.py` | `dict[(int, str), dict[tuple[bool,...], int]]` | (state, `'start'`/`'end'`) → {valuation of that kind's atoms → target state} |
| `verdict` | `synth.py` | `list[str]` | `verdict(state)` per state, one of `True`/`False`/`Undecided` |
| decision trees | `synth.py` `tree()` | nested `str` | `if pred(S) then A else B fi` built by Shannon expansion; a test is skipped when both branches agree |
| `MSGS` | `equivcheck.py` | `list[str]` | Six messages covering each kind and every atom combination of the stubs |
| `names` | `difftest.py` | `list[str]` | Six span names; traces are start/end pairs per span, randomly swapped |
| `EVS` | `fbcheck.py` | `list[str]` | Events `none` plus every combination of `mention`, `rage`, `turnEnd`; `cache` memoizes reductions |
| product states | `equivcheck.py` | `set[(str, str)]` | Pairs (hand monitor configuration, synth monitor configuration); BFS frontier `todo` |
| verdict sequences | `difftest.py` | `list[str]` per run | Per-message verdicts of both monitors, compared for equality |

Verdict extraction convention (shared by `equivcheck.py` and `difftest.py`): reduce `conf |= prop`; the result is `true`, `false`, or anything else — mapped to `Undecided`.

Related: how these structures are produced step by step: `workflows.md`; the interfaces they flow through: `interfaces.md`.
