"""umaudemc with a fresh Maude random seed for every simulation.

The model draws durations with Maude's random(N) (see sample in
pubsub.maude). The metadata simulators of umaudemc do not reseed Maude
between simulations, so every simulation would get the same sequence of
durations. This wrapper reseeds Maude from Python's random generator
(which umaudemc seeds with --seed, so runs stay reproducible) and then
behaves exactly like umaudemc:

    python smc.py scheck pubsub_props.maude 'smallSim(100, 0)' QUERY.quatex --assign metadata
"""

import random
import sys

import maude
from umaudemc import simulators
from umaudemc.__main__ import main


def reseed():
    maude.setRandomSeed(random.getrandbits(31))
    # Maude caches the random sequence and only restarts it (with the
    # current seed) when an earlier position is requested
    module = maude.getModule('RANDOM')
    if module is not None:
        module.parseTerm('random(0)').reduce()


def with_reseed(restart):
    def wrapped(self):
        restart(self)
        reseed()
    return wrapped


for name in ('GeneralizedMetadataSimulator', 'StrategyMetadataSimulator',
             'UmaudemcSimulator'):
    cls = getattr(simulators, name, None)
    if cls is not None:
        cls.restart = with_reseed(cls.restart)

if __name__ == '__main__':
    sys.exit(main())
