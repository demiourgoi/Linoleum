"""Exhaustive equivalence check: explores the whole reachable product of the
hand-written monitor and the synthesized one, feeding every message kind with
every combination of atoms. Both state spaces are finite, so this terminates
and proves that the verdicts coincide after every message of every trace."""
import os
import maude
maude.init(advise=False)
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
maude.load('model-checker'); maude.load(os.path.join(HERE, 'stubs.maude'))
maude.load(os.path.join(ROOT, 'examples', 'bombadil_synth.maude'))
H = maude.getModule('BOMBADIL-HAND-PROPS'); G = maude.getModule('BOMBADIL-SYNTH-PROPS')
# one message per combination of the atoms its kind can carry
MSGS = ['spanStart(mon, < span(0) : Span | name : "mention" >)',
        'spanStart(mon, < span(0) : Span | name : "other" >)',
        'spanEnd(mon, < span(0) : Span | name : "other" >)',
        'spanEnd(mon, < span(0) : Span | name : "rage" >)',
        'spanEnd(mon, < span(0) : Span | name : "root" >)',
        'spanEnd(mon, < span(0) : Span | name : "rage root" >)']
def step(mod, conf, msg):
    t = mod.parseTerm(f'{msg} {conf}'); t.rewrite(); return str(t)
def verdict(mod, prop, conf):
    t = mod.parseTerm(f'{conf} |= {prop}'); t.reduce(); s = str(t)
    return s if s in ('true', 'false') else 'Undecided'
def init(mod):
    t = mod.parseTerm('initConfig(mon)'); t.reduce(); return str(t)
start = (init(H), init(G)); seen = {start}; todo = [start]; edges = 0; bad = []
while todo:
    h, g = todo.pop()
    vh, vg = verdict(H, 'bombadilSafeSatisfied', h), verdict(G, 'bombadilSynthSatisfied', g)
    if vh != vg: bad.append((h, g, vh, vg))
    for m in MSGS:
        n = (step(H, h, m), step(G, g, m)); edges += 1
        if n not in seen: seen.add(n); todo.append(n)
print(f'reachable product states: {len(seen)}, transitions: {edges}, verdict mismatches: {len(bad)}')
for h, g in sorted(seen, key=lambda p: p[1]): print(f'  {h:65} ~ {g}')
