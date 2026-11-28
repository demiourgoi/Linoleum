#!/bin/sh
# Analysis of the Pub/Sub + Relé model with umaudemc (pip install umaudemc).
set -e
cd "$(dirname "$0")"
M=pubsub_props.maude

echo "== Without faults every message ends up handled as expected (true)"
umaudemc check $M 'init(0)' '<> [] everythingHandled'
echo "== ...and exactly once (true)"
umaudemc check $M 'init(0)' '[] ~ someDuplicate'
echo "== The backend filter of subscription(1) hides origin = api (true)"
umaudemc check $M 'init(0)' '[] backendFilterHides'
echo "== With up to two faults delivery is still guaranteed (true)"
umaudemc check $M 'small(2)' '<> [] smallHandled'
echo "== With one fault duplicates are possible (false, counterexample)"
umaudemc check $M 'small(1)' '[] ~ someDuplicate' || true
echo "== Probability of a duplicate with the weights in the scenario"
umaudemc scheck $M 'small(100)' pubsub_dups.quatex --assign metadata -a 0.05 -d 0.02 -s 1
