#!/bin/sh
# The checks of analyze_timed.sh that do not finish with REDUCED-MINMAX, on the
# smaller scenarios of smaller_scenarios.maude. All of them are true.
#
#   ./analyze_smaller.sh [MODULE]     by default, SMALLER-MINMAX; or SMALLER-MIN
#
# 40 minutes and 5 GB with SMALLER-MINMAX. It needs umaudemc (pip install umaudemc).
cd "$(dirname "$0")"
ulimit -s unlimited 2>/dev/null || true
MODULE=${1:-SMALLER-MINMAX}
check() {
  echo "-- $1   |   $2"
  umaudemc check -m "$MODULE" smaller_scenarios.maude "$1" "$2" 2>/dev/null | head -1
}

echo "==== $MODULE"
RETENTION='withoutRenewals(onlyRetention(600000, retryPolicy(10000, 600000)))'
echo "== The conditions: no lease ends by itself, and the process does nothing"
for SCENARIO in "$RETENTION" 'withoutRenewals(init0)' 'withoutRenewals(init1)'; do
  check "$SCENARIO" '[] ~ (leaseOver \/ processUsed)'
done
echo "== Without a dead letter topic, the subscription is empty when the retention is over"
check "$RETENTION" '<> [] drained(subscription(0))'
echo "== Without faults every message ends up handled as expected, only once"
check 'withoutRenewals(init0)' '<> [] handled0'
check 'withoutRenewals(init1)' '<> [] handled1'
check 'withoutRenewals(init0)' '[] ~ someDuplicate'
check 'withoutRenewals(init1)' '[] ~ someDuplicate'
echo "== The backend filter of subscription(1) hides origin = api"
check 'withoutRenewals(init1)' '[] backendFilterHides'
echo "== A message that is not UTF-8 ends the process, and before 9 s. All the times at which the messages can come"
for A in 5 50 605 650; do
  for P in '55, 55' '55, 655' '655, 55' '655, 655' '100, 100' '100, 700' '700, 100' '700, 700'; do
    check "within(9000, withoutRenewals(poisonAt($A, $P)))" '<> (processDown /\ ~ timeUp)'
  done
done
