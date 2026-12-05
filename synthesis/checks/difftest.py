import os, maude, random
maude.init(advise=False)
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
maude.load('model-checker'); maude.load(os.path.join(HERE, 'stubs.maude'))
maude.load(os.path.join(ROOT, 'examples', 'bombadil_synth.maude'))
H = maude.getModule('BOMBADIL-HAND-PROPS'); G = maude.getModule('BOMBADIL-SYNTH-PROPS')
def run(mod, prop, msgs):
    conf = mod.parseTerm('initConfig(mon)'); conf.reduce(); out = []
    for msg in msgs:
        t = mod.parseTerm(f'{msg} {conf}'); t.rewrite(); conf = t
        v = mod.parseTerm(f'{conf} |= {prop}'); v.reduce(); v = str(v)
        out.append(v if v in ('true', 'false') else 'Undecided')
    return out
random.seed(7)
names = ['mention', 'rage', 'root', 'other', 'rage root', 'mention root']
mism = total = 0
for k in range(200):
    msgs = []
    for i in range(random.randint(1, 15)):
        n = random.choice(names)
        sp = f'< span({i}) : Span | name : "{n}" >'
        msgs.append(f'spanStart(mon, {sp})')
        msgs.append(f'spanEnd(mon, {sp})')
    # interleave a bit: random adjacent swaps that keep start before end of the same span
    for _ in range(len(msgs)):
        j = random.randrange(len(msgs) - 1)
        a, b = msgs[j], msgs[j+1]
        if not (a.startswith('spanStart') and b.startswith('spanEnd') and a[10:] == b[8:]):
            msgs[j], msgs[j+1] = b, a
    h = run(H, 'bombadilSafeSatisfied', msgs); g = run(G, 'bombadilSynthSatisfied', msgs)
    total += len(msgs)
    if h != g:
        mism += 1
        if mism <= 2: print('MISMATCH\n', msgs, '\n', h, '\n', g)
print(f'traces 200, messages {total}, mismatches {mism}')
