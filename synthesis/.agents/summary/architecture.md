# Architecture

`[tags: architecture, design, progression, layering]`

## Big picture

The project is an **offline generator**: a Python script drives the Maude interpreter to explore how an LTL formula evolves under every possible event, and emits a Maude object module implementing a finite-state monitor. The generated monitor has the same shape as hand-written Linoleum monitors and is validated against a stand-in reconstruction of the hand-written monitor from the paper. Nothing here executes at runtime; the output module is what a Linoleum deployment would load.

```mermaid
graph TB
    subgraph inputs["Inputs (given by the user)"]
        F["LTL formula<br/>e.g. [] (mention -> Fb(rage, turnEnd, 5))"]
        A["Atoms: (atom, start|end, Maude predicate)"]
    end
    subgraph theory["Formula theory"]
        LP["ltlprog.maude<br/>LTL-PROG: prog, eot, verdict, unfold"]
    end
    subgraph generator["Generator"]
        SY["synth.py<br/>BFS over residuals + decision trees"]
    end
    subgraph output["Output"]
        GM["examples/bombadil_synth.maude<br/>BOMBADIL-SYNTH + BOMBADIL-SYNTH-PROPS"]
    end
    subgraph validation["Validation (checks/)"]
        ST["stubs.maude<br/>BOMBADIL-ATOMS / BOMBADIL-HAND"]
        EQ["equivcheck.py"]
        DT["difftest.py"]
        FB["fbcheck.py"]
    end
    PROOF["doc/synth_correctness.tex<br/>correctness proof"]
    F --> SY
    A --> SY
    LP -->|reductions via Maude bindings| SY
    SY -->|writes| GM
    GM --> EQ
    GM --> DT
    ST --> EQ
    ST --> DT
    LP --> FB
    PROOF -.->|states and proves the guarantees| SY
    PROOF -.->|records check results| EQ
    PROOF -.->|records check results| DT
    PROOF -.->|records check results| FB
```

## Module layering

```mermaid
graph TB
    MC["model-checker.maude<br/>(from the maude bindings)"] --> SAT["SATISFACTION (Prop, State, _|=_)"]
    NAT["NAT, STRING (Maude prelude)"]
    LP2["LTL-PROG (fmod)<br/>prog / eot / verdict / unfold"]
    BA["BOMBADIL-ATOMS (omod)<br/>Span class, spanStart/spanEnd, predicates"]
    BH["BOMBADIL-HAND (omod)<br/>hand-written monitor"]
    BHP["BOMBADIL-HAND-PROPS (omod)"]
    BS["BOMBADIL-SYNTH (omod)<br/>generated monitor"]
    BSP["BOMBADIL-SYNTH-PROPS (omod)"]
    NAT --> LP2
    NAT --> BA
    LP2 -.->|reduced by synth.py only, not imported| BS
    BA --> BH
    BA --> BS
    BH --> BHP
    SAT --> BHP
    BS --> BSP
    SAT --> BSP
```

Two independent stacks share the atom stand-ins `BOMBADIL-ATOMS`: the hand-written monitor (`BOMBADIL-HAND`/`-PROPS`, written in `stubs.maude`) and the generated one (`BOMBADIL-SYNTH`/`-PROPS`, produced by `synth.py`). `LTL-PROG` is used only by the Python scripts through term reduction; the generated modules do not import it — its effect is compiled away into explicit rules.

## Design and principles

`[tags: design-patterns, decisions]`

- **Progression (formula derivative)**. The monitor state *is* the current residual formula. `prog(formula, event)` advances a formula one event; `eot` and `verdict` turn a residual into a three-valued answer. This is the classical progression technique for runtime verification, implemented as Maude equations.
- **Explicit-state synthesis.** The generator performs breadth-first exploration of the residuals reachable under all events, numbering them `q0, q1, ...`, and emits a deterministic state machine (`state : Nat`) instead of leaving formula rewriting in the runtime. Consequence (per the proof): each event costs one rule application plus at most one evaluation per atom — constant work per event.
- **Decision trees by Shannon expansion.** For each (state, message kind), the transition table over all atom valuations is compiled to nested Maude `if_then_else_fi` over the atom predicates, skipping tests whose both branches agree. Predicates that cannot change the target are never evaluated at runtime.
- **Finite-trace LTL with presumptive (RV-LTL) reading.** A pending obligation at the end of the trace does not satisfy the formula: strong next `O` and strong until `U` fail at the end, while `[]`, `W`, `R` hold vacuously. `False` verdicts are final (absorbing); `True`/`Undecided` are not.
- **Bounded response `Fb(q, t, n)` as an abbreviation, not a new operator.** It abbreviates nested untils (`unfold`), but the monitor uses a derived progression rule that keeps one counter, plus a subsumption equation `Fb(q,t,n) /\\ Fb(q,t,m) = Fb(q,t,min(n,m))`. This is what keeps the synthesized Bombadil monitor at 7 states, matching the hand-written one, instead of the 33 states obtained by progressing the unfolded formula.
- **Three-layer correctness story** (stated and proved in `doc/synth_correctness.tex`):
  1. progression is correct with respect to both infinite and finite semantics of formulas (Lemmas `prog-inf`, `prog-fin`);
  2. the verdict read from a residual has the intended meaning (Theorem `verdicts`): `False` = informative bad prefix and final; `True` iff the finite trace so far satisfies the formula; `Undecided` otherwise;
  3. the generated module computes exactly the progression (Theorem `module`), under the assumption that atom predicates are terminating, confluent and deterministic (no LLM hooks).
- **Stand-in validation.** Equivalence and differential testing run against simplified stand-ins for the OTel modules and lotrbot predicates; the real-repository integration is explicitly listed as pending work.

## Architecture constraints and caveats

- The correctness theorem requires **deterministic** atom predicates; a predicate consulting an LLM voids the guarantee.
- Generator **termination is not guaranteed in general**: the exploration terminates when the reachable residuals are finite modulo the simplification equations; the proof notes a canonical Boolean normal form (e.g. DNF with absorption) would settle it in general.
- The generator explores all combinations of atoms of each message kind; atoms must be declared by hand in `ltlprog.maude`.

See `components.md` for the parts, `workflows.md` for the flows, `data_models.md` for the residual/verdict model.
