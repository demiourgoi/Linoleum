"""Checks that the derived progression rule for Fb gives the same verdicts as its
LTL unfolding (nested untils), on every trace: explores the reachable pairs of residuals until a fixpoint,
so the result covers traces of any length."""
import os, maude, itertools
maude.init(advise=False)

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
maude.load(os.path.join(ROOT, 'ltlprog.maude'))
m = maude.getModule('LTL-PROG')
cache = {}
def red(s):
    if s not in cache:
        t = m.parseTerm(s); t.reduce(); cache[s] = str(t)
    return cache[s]
EVS = ['none', 'mention', 'rage', 'turnEnd', 'rage turnEnd', 'mention turnEnd']
total = bad = 0
for n in (1, 2, 3, 4, 5):
    for f in [f'[] (mention -> Fb(rage, turnEnd, {n}))', f'Fb(rage, turnEnd, {n})']:
        g = red(f'unfold({f})') if f.startswith('Fb') else f.replace(f'Fb(rage, turnEnd, {n})', red(f'unfold(Fb(rage, turnEnd, {n}))'))
        seen = {(f, g)}; todo = [(f, g)]
        while todo:
            a, b = todo.pop()
            total += 1
            if red(f'verdict({a})') != red(f'verdict({b})'): bad += 1
            for e in EVS:
                p = (red(f'prog({a}, {e})'), red(f'prog({b}, {e})'))
                if p not in seen: seen.add(p); todo.append(p)
print(f'reachable pairs (Fb rule, LTL unfolding): {total}, verdict mismatches: {bad}')
