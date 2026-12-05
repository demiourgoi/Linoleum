# Review Notes

`[tags: review, consistency, completeness, gaps]`

Findings of the consistency and completeness review of this documentation set (`.agents/summary/`), performed against the sources: `README.md`, `synth.py`, `ltlprog.maude`, `examples/bombadil_synth.maude`, `checks/*.py`, `checks/stubs.maude`, `doc/synth_correctness.tex`.

## Consistency check

`[tags: consistency]`

Verified consistent across sources and documents:

- **Check output numbers.** `README.md`, `doc/synth_correctness.tex` (Section "Mechanical checks"), and the scripts agree: `equivcheck.py` 11 reachable product states / 66 transitions / 0 mismatches; `difftest.py` 200 traces / 3170 messages / 0 mismatches (seed 7); `fbcheck.py` 97 pairs / 0 mismatches. The proof additionally records the unfolded-formula end-to-end run (33 generated states; 37 product states, no mismatch).
- **State model of the example.** `examples/bombadil_synth.maude` (7 states, `[start-i]`/`[end-i]` rules, decision trees), the proof's state table, and `checks/stubs.maude`'s hand-written monitor agree state by state (0 ↔ not pending, 1–5 ↔ pending with `turnsToRage = 6-k`, 6 ↔ timeout), including the rage-and-turnEnd case (`prog(Fb_k, {rage, turnEnd}) = tt`).
- **Verdict semantics.** `verdict`/`eot` equations in `ltlprog.maude`, the README verdict paragraph, and the proof's Theorem `verdicts` agree: `False` for `ff` (final), `True` iff `eot` holds, `Undecided` otherwise; no equation in `-PROPS` means `Undecided` in Linoleum.
- **`Fb` definition.** `unfold` equations, the derived `prog` rule, the subsumption equation, and Lemma `fb` in the proof describe the same abbreviation; `fbcheck.py` checks the derived rule against the unfolding.

One naming mismatch found in the sources themselves (documented, not an error of this set):

- **`BOMBADIL-BOUNDED-RESPONSE` vs `BOMBADIL-HAND`.** The proof refers to the paper's hand-written monitor as `BOMBADIL-BOUNDED-RESPONSE`, while the executable stand-in module in `checks/stubs.maude` is named `BOMBADIL-HAND` (the name in the paper cannot be checked from inside this directory). `components.md` and `architecture.md` use the actual module names and note the paper name. Recommendation: a one-line remark in the README would help readers connect the two names.

Minor code observations surfaced during the review (not fixed — no code changes are part of this documentation task):

- `sys` is imported but unused in `synth.py`; `itertools` is imported but unused in `checks/fbcheck.py`. `dependencies.md` marks both honestly as "(imported)".

## Completeness check

`[tags: completeness, gaps]`

Gaps and boundaries of this documentation set:

1. **Expected outputs are recorded, not re-executed.** The check numbers cited in `interfaces.md` and `workflows.md` come from `README.md` and the proof; no script was run while generating this documentation (no `maude` bindings execution was performed). After any code change, rerun `synth.py` and the three checks to refresh them.
2. **PDF handled via its source.** `doc/synth_correctness.pdf` is binary and was not parsed; all proof content was taken from `doc/synth_correctness.tex`. If the PDF and the TeX ever drift, this set describes the TeX.
3. **Sibling subprojects out of scope (user-selected scope: `synthesis/` only).** Statements about `linoleum/` (the `Span` class of `TRACE-CLASS-DECLS`, monitor shape, windowing), `lotrbot/`, and the STARS 2026 paper (Proposition 1, Section 3.6) are reported as the sources state them; the corresponding files were not read. `dependencies.md` marks this integration surface explicitly.
4. **No repository tooling inside the scope.** There is no CI, linter, build, or packaging configuration in `synthesis/`; nothing to document there. The repository root has a `.github/` directory, but it is outside the selected scope and was not examined.
5. **Language support.** No gaps: Python, Maude, and LaTeX all read as plain text; no diagram had to be approximated. All visual representations are Mermaid; the two diagrams that originally used fragile syntax (backslash escapes in unquoted state labels; a classDiagram with free-form operators) were rewritten to safe syntax.
6. **Project's own limitations carried over** (from `README.md`, not re-verified): stand-ins instead of real modules; no aggregates, real-time deadlines, or cross-event data relations; deterministic predicates required by the theorem; general termination of the generator unproven; atoms declared by hand.

## Recommendations

- Treat `examples/bombadil_synth.maude` as a build artifact: regenerate and diff it whenever `synth.py`, `ltlprog.maude`, or the atom declarations change.
- When repeating the checks against the real Linoleum modules (the README's pending work), extend `architecture.md` (module layering) and `dependencies.md` (integration section) rather than adding new documents.
- Keep `index.md` as the single entry point; update its table when a document is added or its purpose shifts.
