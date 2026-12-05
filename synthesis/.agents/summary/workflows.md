# Workflows

`[tags: workflows, flows, recipes]`

Five workflows: synthesis (the main one), verification, the exploration algorithm inside the generator, verdict evaluation at "runtime", and the recipe for synthesizing another property.

## 1. Synthesis: from formula to generated module

`[tags: synthesis, generator-workflow]`

```mermaid
flowchart TB
    A["Declare atoms in ltlprog.maude<br/>ops mention rage turnEnd : -> Atom [ctor] ."] --> B["Define predicates Object -> Bool<br/>(stand-ins in checks/stubs.maude;<br/>real ones over the Span of TRACE-CLASS-DECLS)"]
    B --> C["Call synthesize(formula,<br/>[(atom, 'start'|'end', predicate), ...],<br/>MODULE, propName, imports=[ATOMS])"]
    C --> D["BFS over residuals with prog(...)"]
    D --> E["Emit omod MODULE:<br/>class Monitor | state : Nat,<br/>rules [start-i] / [end-i] with decision trees"]
    E --> F["Emit omod MODULE-PROPS:<br/>Prop + |= equations for decided states"]
    F --> G["Use in the Linoleum configuration:<br/>module MODULE-PROPS,<br/>initial soup initConfig(id),<br/>property the Prop"]
```

The `__main__` of `synth.py` runs this end to end for Bombadil and writes `examples/bombadil_synth.maude`.

## 2. Exploration algorithm (inside `synthesize`)

`[tags: exploration, algorithm, bfs]`

1. Reduce the input formula; make it state 0; push it on the worklist.
2. Pop a residual `q`. For each message kind in `('start', 'end')` with its atom group:
   - enumerate all `2^k` valuations of the group's atoms (`itertools.product([False, True], ...)`);
   - build the event as a space-separated atom list (`'none'` if empty);
   - reduce `prog(q, event)`; if the result is new, assign the next state number and enqueue it;
   - record target in the transition table keyed by the valuation tuple.
3. Repeat until the worklist is empty. Termination caveat: the reachable residuals must be finite modulo the simplification equations — true for the formulas tried; general termination needs a canonical Boolean normal form (see `doc/synth_correctness.pdf`).
4. Compute `verdict(q)` per state.
5. For each (state, kind), compile the transition table into a decision tree (`tree()`): Shannon expansion over the predicates in a fixed atom order, emitting `if p(S) then ... else ... fi`, skipping a test when both subtrees are equal — so predicates that cannot change the target are never evaluated at runtime.

## 3. Verification workflow

`[tags: verification, checks, equivalence, differential-testing]`

```mermaid
sequenceDiagram
    participant Dev as Developer
    participant S as synth.py
    participant E as equivcheck.py
    participant D as difftest.py
    participant Fb as fbcheck.py
    Dev->>S: python3 synth.py
    S->>S: explore LTL-PROG residuals, emit module
    S-->>Dev: writes examples/bombadil_synth.maude
    Dev->>E: python3 checks/equivcheck.py
    E->>E: BFS over product of BOMBADIL-HAND-PROPS × BOMBADIL-SYNTH-PROPS,<br/>6 messages (every kind × atom combination), compare verdicts per state
    E-->>Dev: 11 product states, 66 transitions, 0 mismatches
    Dev->>D: python3 checks/difftest.py
    D->>D: 200 random traces (seed 7), start/end per span,<br/>adjacent swaps keeping each span's start before its end,<br/>compare per-message verdict sequences
    D-->>Dev: 3170 messages, 0 mismatches
    Dev->>Fb: python3 checks/fbcheck.py
    Fb->>Fb: for n in 1..5 and both formula shapes:<br/>explore residual pairs (Fb rule, unfolding) to fixpoint,<br/>compare verdict per pair
    Fb-->>Dev: 97 pairs, 0 mismatches
```

The equivalence check proves verdict equality for all traces over the stub vocabulary (finite product, every message kind, every atom combination); the differential test is a randomized sanity net over longer traces; the Fb check ties the derived rule to the LTL definition. The proof document additionally records an end-to-end equivalence run against the module generated from the *unfolded* formula.

## 4. Verdict evaluation per event (what the generated monitor does)

`[tags: runtime, verdicts, monitor-step]`

For a message `m` addressed to monitor object in state `i`:

1. Exactly one rule matches: `[start-i]` or `[end-i]` (one per state and kind).
2. The rule consumes the message and evaluates the decision tree: at most one predicate evaluation per atom of the kind, in fixed order, only those that can change the target.
3. The new state is the index of `prog(residual_i, atoms(m))`.
4. The verdict is read from `MODULE-PROPS`: `conf |= prop` reduces to `true` (state with `True` verdict), `false` (`False`), or stays irreducible — which Linoleum reads as `Undecided`.

`False` states are absorbing (`prog(ff, ...) = ff`): once violated, always violated. Per-event cost: one rule application plus at most `|atoms|` predicate evaluations — constant work per event.

## 5. Worked example: the Bombadil run

`[tags: bombadil, example-run]`

Property: after each mention, an impolite (rage) answer must arrive before the fifth turn end.

| Step | Message | Atoms | State | Verdict |
| --- | --- | --- | --- | --- |
| — | — | — | 0 | True |
| 1 | spanStart of a mention | mention | 1 | Undecided |
| 2 | spanEnd of root span (turn end) | turnEnd | 2 | Undecided |
| 3 | spanStart of a second mention | mention | 2 | Undecided (subsumption: deadline not restarted) |
| 4 | spanEnd of impolite answer | rage | 0 | True |
| 5 | spanStart of a third mention | mention | 1 | Undecided |
| 6–9 | spanEnd of four root spans | turnEnd | 2,3,4,5 | Undecided |
| 10 | spanEnd of a fifth root span | turnEnd | 6 | False (final) |

Related data shapes: `data_models.md`; the exact expected numbers and commands: `interfaces.md`.
