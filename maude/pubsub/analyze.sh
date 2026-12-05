#!/bin/sh
# Analysis of the Pub/Sub + Relé model with umaudemc (pip install umaudemc).
# LTL model checking uses the `fixed` seed (lower bound of every duration);
# statistical model checking samples durations, through smc.py so that each
# simulation gets a fresh Maude random seed.
set -e
cd "$(dirname "$0")"
M=pubsub_props.maude
PYTHON=${PYTHON:-python3}

echo "== Without faults every message ends up handled as expected (true)"
umaudemc check $M 'init(0)' '<> [] everythingHandled'
echo "== ...and exactly once (true)"
umaudemc check $M 'init(0)' '[] ~ someDuplicate'
echo "== The backend filter of subscription(1) hides origin = api (true)"
umaudemc check $M 'init(0)' '[] backendFilterHides'
echo "== Without faults, message c is handled by both handlers within 200 ms (true)"
umaudemc check $M 'init(0)' 'cHandledWithin(200)'
echo "== ...but not within 150 ms (false)"
umaudemc check $M 'init(0)' 'cHandledWithin(150)' 2>/dev/null | head -1
echo "== With up to two faults delivery is still guaranteed (true)"
umaudemc check $M 'small(2)' '<> [] smallHandled'
echo "== ...but a failed or unacked message is only redelivered after max_lease_duration (false)"
umaudemc check $M 'small(1)' '[] before(3600000)' 2>/dev/null | head -1
echo "== With one fault (a lost ack) duplicates are possible (false)"
umaudemc check $M 'small(1)' '[] ~ someDuplicate' 2>/dev/null | head -1
echo "== With handlers faster than the ack deadline, no duplicate appears within the first hour (true)"
umaudemc check $M 'small(1)' '[] (before(3600000) -> ~ someDuplicate)' 2>/dev/null | head -1
echo "== A handler slower than the ack deadline is duplicated within the hour if its lease extensions are lost (false)"
umaudemc check $M 'slow(1)' '[] (before(3600000) -> ~ someDuplicate)' 2>/dev/null | head -1
echo "== An older application (Relé alone) does not process a failed message again within a minute (false)"
umaudemc check $M 'small(1)' 'aRetriedWithin(60000)' 2>/dev/null | head -1
echo "== A newer application, which NACKs the errors that retrying can fix, does (true)"
umaudemc check $M 'smallNewApp(1)' 'aRetriedWithin(60000)' 2>/dev/null | head -1
echo "== Probability of a duplicate with the weights in the scenario"
$PYTHON smc.py scheck $M 'smallSim(100, 0)' pubsub_dups.quatex --assign metadata -a 0.05 -d 0.02 -s 1
echo "== Expected time to drain and probability of finishing within 2 s (no faults)"
$PYTHON smc.py scheck $M 'initSim(0, 0)' pubsub_time.quatex --assign metadata -a 0.05 -d 0.05 -s 1
