"""Synthesize a Linoleum monitor (class, initial object, rules, Prop and |= equations)
from an LTL formula, by exploring the progression of the formula (ltlprog.maude)."""
import os, maude, itertools, sys

def synthesize(formula, atoms, module, prop, monitor_class='Monitor', imports=()):
    """formula: term of sort Form in LTL-PROG. atoms: list of (atom, 'start'|'end', predicate op)."""
    m = maude.getModule('LTL-PROG')
    def red(s):
        t = m.parseTerm(s); t.reduce(); return str(t)
    start = [a for a in atoms if a[1] == 'start']
    end = [a for a in atoms if a[1] == 'end']
    init = red(formula)
    states, index, todo = [init], {init: 0}, [init]
    trans = {}   # (state, kind) -> {valuation tuple: target index}
    while todo:
        q = todo.pop(0)
        for kind, group in (('start', start), ('end', end)):
            table = {}
            for val in itertools.product([False, True], repeat=len(group)):
                ev = ' '.join(a for (a, _, _), b in zip(group, val) if b) or 'none'
                r = red(f'prog({q}, {ev})')
                if r not in index:
                    index[r] = len(states); states.append(r); todo.append(r)
                table[val] = index[r]
            trans[(index[q], kind)] = table
    verdict = [red(f'verdict({q})') for q in states]

    def tree(table, group, i, val):
        """if-then-else decision tree; skips atoms the target does not depend on."""
        if i == len(group):
            return str(table[val])
        a = tree(table, group, i + 1, val + (True,))
        b = tree(table, group, i + 1, val + (False,))
        if a == b:
            return a
        return f'(if {group[i][2]}(S) then {a} else {b} fi)'

    L = [f'--- generated from: {formula}', f'omod {module} is']
    L += [f'  pr {i} .' for i in imports]
    L += [f'  class {monitor_class} | state : Nat .',
          '  op initConfig : Oid -> Configuration .',
          f'  eq initConfig(M) = < M : {monitor_class} | state : 0 > .',
          '  var M : Oid . var S : Object .']
    for qi, q in enumerate(states):
        L.append(f'  --- state {qi}: {q}  [{verdict[qi]}]')
        for kind, group in (('start', start), ('end', end)):
            msg = 'spanStart' if kind == 'start' else 'spanEnd'
            rhs = tree(trans[(qi, kind)], group, 0, ())
            L.append(f'  rl [{kind}-{qi}] : {msg}(M, S) < M : {monitor_class} | state : {qi} >')
            L.append(f'    => < M : {monitor_class} | state : {rhs} > .')
    L.append('endom')
    L += ['', f'omod {module}-PROPS is', f'  pr {module} .', '  inc SATISFACTION .',
          '  subsort Configuration < State .', f'  op {prop} : -> Prop [ctor] .',
          '  var M : Oid . var C : Configuration .']
    for qi, v in enumerate(verdict):
        if v in ('True', 'False'):
            L.append(f'  eq < M : {monitor_class} | state : {qi} > C |= {prop} = {v.lower()} .')
    L.append(f'  --- states without equation: Undecided')
    L.append('endom')
    return '\n'.join(L), states, verdict

if __name__ == '__main__':
    here = os.path.dirname(os.path.abspath(__file__))
    maude.init(advise=False)
    maude.load('model-checker')
    maude.load(os.path.join(here, 'ltlprog.maude'))
    src, states, verdict = synthesize(
        '[] (mention -> Fb(rage, turnEnd, 5))',
        [('mention', 'start', 'isBombadilSpan'),
         ('rage', 'end', 'isBotRageSpan'),
         ('turnEnd', 'end', 'isRootSpan')],
        'BOMBADIL-SYNTH', 'bombadilSynthSatisfied', imports=['BOMBADIL-ATOMS'])
    open(os.path.join(here, 'examples', 'bombadil_synth.maude'), 'w').write(src + '\n')
    print(src)
