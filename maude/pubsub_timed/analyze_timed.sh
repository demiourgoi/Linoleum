#!/bin/sh
# LTL analysis of the timed actor model of Pub/Sub + Relé with umaudemc
# (pip install umaudemc).
#
#   ./analyze_timed.sh [MODULE...]     by default, REDUCED-MIN REDUCED-MINMAX
#
# Modules: RULES-MIN and RULES-MINMAX have everything as rules, REDUCED-MIN and
# REDUCED-MINMAX are the equational reduction. MIN takes the shortest time
# of each interval; with MINMAX each message takes the shortest or the longest.
# REDUCED-LATE-MIN and REDUCED-LATE-MINMAX (optional) choose each delay on
# arrival: fewer states, only for LTL.
# With -AT-ONCE at the end of any of them, a message comes to all the
# subscriptions of its topic at once. There are fewer states and fewer runs: what
# is false is also false without it, but what is true may not be.
# With -RENEW at the end of RULES-MIN, RULES-MINMAX, REDUCED-MIN or
# REDUCED-MINMAX, a client waits until it extends the leases again for 10 % or
# for 90 % of the extension. Without it, always for 90 %.
# RULES-MINMAX needs a lot of time and memory in several checks.
cd "$(dirname "$0")"
ulimit -s unlimited 2>/dev/null || true
check() {
  echo "-- $1   |   $2"
  umaudemc check -m "$MODULE" pubsub_timed_reduced.maude "$1" "$2" 2>/dev/null | head -1
}

for MODULE in ${@:-REDUCED-MIN REDUCED-MINMAX}; do
echo "==== $MODULE"
echo "== Without faults every message ends up handled as expected (true), only once (true)"
check init '<> [] everythingHandled'
check init '[] ~ someDuplicate'
echo "== The backend filter of subscription(1) hides origin = api (true)"
check init '[] backendFilterHides'
echo "== Message c is handled within 200 ms if it comes to all the subscriptions at once (true only with MIN-AT-ONCE), but never within 150 ms (false)"
check 'within(200, init)' 'inTime(cHandled)'
check 'within(150, init)' 'inTime(cHandled)'
echo "== With two faults delivery is still guaranteed (true, three times)"
check 'small(1, 1, acks extensions)' '<> [] smallHandled'
check 'small(2, 0, nothing)' '<> [] smallHandled'
check 'small(0, 2, acks extensions)' '<> [] smallHandled'
echo "== ...but a message whose handler failed may take more than max_lease_duration (false)"
check 'within(3600000, small(1, 0, nothing))' 'inTime(smallHandled)'
echo "== A lost ack causes no duplicate within a minute (false)"
check 'within(60000, small(0, 1, acks))' '[] (someDuplicate -> timeUp)'
echo "== A lost lease extension causes no duplicate if the handler is faster than the ack deadline (true); if it is slower (false)"
check 'small(0, 1, extensions)' '[] ~ someDuplicate'
check 'slow(1, extensions, 0, nil)' '[] ~ someDuplicate'
echo "== A failed message is processed within a minute: older application (false), newer one, with NACK (true)"
check 'within(60000, small(1, 0, nothing))' aRetriedInTime
check 'within(60000, smallNewApp(1, 0, nothing))' aRetriedInTime
echo "== A stop loses no message if the process starts again (true), and causes no duplicates (false)"
check 'stopped(1)' '<> [] smallHandled'
check 'stopped(1)' '[] ~ someDuplicate'
echo "== ...because Pub/Sub does not get the acks of the running handlers (false)"
check 'stopped(0)' aAckedIfProcessed
echo "== A handler slower than the grace period is not interrupted by a stop (false)"
check slowStopped aNeverInterrupted
echo "== A stop while the process is ending because of an exception ends it at once (true), and interrupts the running handler (false)"
check 'within(4000, crashStopped(0))' 'inTime(processDown)'
check 'crashStopped(0)' aNeverInterrupted
echo "== A stop causes no duplicate within 9 s: the messages were extended for 10 s a moment ago (true)"
check 'within(9000, stopped(1))' '[] (someDuplicate -> timeUp)'
echo "== With a handler of 70 s and its ack lost, no duplicate within 145 s (false: the last extension was 7 s before the end)"
check 'within(145000, slow(1, acks, 0, nil))' '[] (someDuplicate -> timeUp)'
echo "== A kill loses no message if the process starts again (true)"
check 'killed(1)' '<> [] smallHandled'
echo "== A message that is not UTF-8 ends the process (true; some minutes with REDUCED-MINMAX)"
check 'poison(0)' '<> [] processDown'
echo "== ...the handlers of the same subscription still get their acks through (false); those of others do if the message came to all the subscriptions at once (true only with -AT-ONCE)"
check 'poison(0)' '<> [] aDone'
check 'poisonOther(0)' '<> [] aDone'
echo "== With unlimited restarts the process ends again and again (true), but the others go on (true)"
check 'poisonOther(inf)' downAgain
check 'poisonOther(inf)' '<> [] aDone'
echo "== ...and message a, of the same subscription, always ends up acknowledged (false)"
check 'poison(inf)' '<> aDone'
echo "== Two workers: every message is handled (true), by only one of them (true), but not always by the same one (false)"
check 'twoWorkers(0, 0, nil)' '<> [] workersDone'
check 'twoWorkers(0, 0, nil)' '[] ~ byBothWorkers(a)'
check 'twoWorkers(0, 0, nil)' '<> log(client(0), processed(a))'
echo "== If a worker is killed the other one does its work (true); if it is stopped, both may handle the same message (false)"
check 'twoWorkers(1, 0, to process(0) from system : sigkill)' '<> [] workersDone'
check 'twoWorkers(0, 0, to process(0) from system : sigterm)' '[] ~ byBothWorkers(a)'
echo "== A message that always fails ends up in the dead letter topic, and is handled there (true). With 3, before the fifth delivery"
check 'deadLetters(5, 5, noRetryPolicy)' '<> [] deadLetterHandled'
check 'deadLetters(5, 7, retryPolicy(10000, 600000))' '<> [] deadLetterHandled'
check 'deadLetters(3, 7, retryPolicy(10000, 600000))' '<> [] deadLetterHandled'
check 'deadLetters(3, 7, noRetryPolicy)' '<> [] deadLetterHandled'
echo "== Without that topic the subscription is never empty (false), unless the retention is over (true), and then the message is lost (false)"
check 'onlyRetention(inf, retryPolicy(10000, 600000))' '<> [] drained(subscription(0))'
check 'onlyRetention(600000, retryPolicy(10000, 600000))' '<> [] drained(subscription(0))'
check 'onlyRetention(600000, retryPolicy(10000, 600000))' '<> log(client(0), processed(b))'
echo "== A lost call to publish is repeated (true) without duplicates (true); if its answer is lost, there are two copies (false)"
check 'onePub(false, 1, requests responses)' "<> handled(client(0), 'a)"
check 'onePub(false, 1, requests)' "[] ~ twoCopies(client(0), 'a)"
check 'onePub(false, 1, responses)' "[] ~ twoCopies(client(0), 'a)"
echo "== After 10 minutes without an answer the message is lost (false)"
check 'onePub(true, 20, requests)' "<> handled(client(0), 'a)"
echo "== ...and the client may give up before, if the next wait would end after them (true with MIN, false with MINMAX)"
check 'within(599999, onePub(true, 20, requests))' '[] (log(google(0), givenUp(a)) -> timeUp)'
echo "== A blocking publisher without faults gets no exception (true). With a lost call it gets TimeoutError, but the message is published and handled (false)"
check 'onePub(true, 0, nothing)' '[] ~ log(publisher(0), raisedToApp(a))'
check 'onePub(true, 1, requests)' '[] ~ toldButPublished'
echo "== If the topic does not exist, the application knows it if it blocks (true), and otherwise it does not (false)"
check 'noTopic(true)' '<> log(publisher(0), raisedToApp(a))'
check 'noTopic(false)' '<> log(publisher(0), raisedToApp(a))'
echo "== An exception in pre_publish: that message is not published (false), the next one is (true)"
check 'middlewares(smallPubs, noMiddleware, hookRaises(prePublish), 0)' "<> handled(client(0), 'a)"
check 'middlewares(smallPubs, noMiddleware, hookRaises(prePublish), 0)' "<> handled(client(0), 'c)"
echo "== An exception in post_publish_success: the application gets it, but the message is published (false)"
check 'middlewares(smallPubs, noMiddleware, hookRaises(postPublishSuccess), 0)' '[] ~ toldButPublished'
echo "== An exception in post_process_message_success ends the worker (true), but the message was already acked (true)"
check 'middlewares(smallPubs, hookRaises(postSuccess), noMiddleware, 0)' '<> [] processDown'
check 'middlewares(smallPubs, hookRaises(postSuccess), noMiddleware, 1)' '<> [] aDone'
echo "== An exception in pre_process_message: the message is never handled (false)"
check 'middlewares(smallPubs, hookRaises(preProcess), noMiddleware, 1)' '<> aDone'
echo "== UnrecoverableMiddleWare before a middleware that fails: the worker does not end again and again (false); after it, it does (true)"
check 'middlewares(onlyB, unrecoverableMiddleware >> raisesIn(postFailure, noFilter), noMiddleware, inf)' downAgain
check 'middlewares(onlyB, raisesIn(postFailure, noFilter) >> unrecoverableMiddleware, noMiddleware, inf)' downAgain
echo "== New topic and subscription: the message published before is lost (false), and so is the next one, 50 ms later, because creating them takes three calls (false)"
check 'firstStart(false)' "<> handled(client(0), 'a)"
check 'firstStart(false)' "<> handled(client(0), 'c)"
echo "== Subscription that already existed: a is handled (true), c does not come because the filter is the old one (false)"
check 'firstStart(true)' "<> handled(client(0), 'a)"
check 'firstStart(true)' "<> handled(client(0), 'c)"
echo "== After a slow message the leases are extended for longer (true), and a lost ack still ends well (true)"
check 'slow(0, nothing, 0, nil)' '<> extendsFor(client(2), 70000)'
check 'slowTwice(1, acks)' '<> [] drained(subscription(0))'
echo "== If Relé finds no connection the process ends, and nothing is lost if it starts again (true)"
check 'disconnected(1)' '<> [] smallHandled'
echo "== With only one credit every message is handled (true), but the second one waits: it is not handled within 180 ms (false); with 1000 it is if the messages come at once (true only with MIN-AT-ONCE)"
check 'limited(1, 0)' '<> [] limitedHandled'
check 'within(180, limited(1, 0))' 'inTime(log(client(0), processed(c)))'
check 'within(180, limited(1000, 0))' 'inTime(log(client(0), processed(c)))'
echo "== A message whose handler failed keeps the only credit and blocks the next one for more than a minute (false); with 1000 it does not (true)"
check 'within(60000, limited(1, 1))' cNotBlocked
check 'within(60000, limited(1000, 1))' cNotBlocked
echo "== ...but in the end every message is handled (true)"
check 'limited(1, 1)' '<> [] limitedHandled'
echo "== A worker that finds no connection when it starts: before its first client nothing is handled (false), and between two of them it handles what it has if it has time to (true with MIN, false with MINMAX)"
check 'starting(5101, offline, 0)' '<> log(client(0), processed(a))'
check 'starting(5102, offline, 0)' '<> log(client(0), processed(a))'
echo "== If it cannot create its subscriptions the process ends, and nothing is handled (true, false), unless it starts again (true)"
check 'starting(5060, setupFailed, 0)' '<> [] processDown'
check 'starting(5060, setupFailed, 0)' '<> log(client(0), processed(a))'
check 'starting(5060, setupFailed, 1)' '<> log(client(0), processed(a))'
echo "== Two workers create the same topic at once: one of them ends (false), unless it starts again (true) or comes later (true); the message is handled (true)"
check 'newTopic(1, 0)' '<> bothUp'
check 'newTopic(1, 1)' '<> bothUp'
check 'newTopic(2000, 0)' '<> bothUp'
check 'newTopic(1, 0)' "<> (handled(client(0), 'a) \/ handled(client(3), 'a))"
done
