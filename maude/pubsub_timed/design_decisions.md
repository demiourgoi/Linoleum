# Design decisions of the timed model

Decisions about the model in `pubsub_timed.maude` that the code alone does not
explain. When a section says that something was run, it was with Relé 1.17.2 and
google-cloud-pubsub 2.44.1 against a simulated Pub/Sub. What was seen with the
real one says "Google Cloud": sections 8, 14, 15 and 16.

## 1. No object sends a message to itself

**Decision.** When an object has to do something later, or in another step, it
sets one of its own timers. A message always comes from another object, or from
the scenario (`system`).

| Timer | Object | What it waits for | Set by | Triggers |
|---|---|---|---|---|
| `nextCall(PM)` | Google publisher | the wait before repeating a call: 0, or up to 100 ms before the second call, 400 ms before the third, and so on up to 60 s | `call-timeout` | `call` |
| `delivering` | Subscription | nothing: 0 if there is something to deliver, off if not | every rule that changes the backlog or the streams | `deliver` |
| `handling(D)` | Client | the end of a handler; 1 or 5 ms if the handler is not called | `run`, `done-next` | `done`, `done-next`, `done-last` |
| `renewing` | Client | the next extension of the leases: 90 % of the last one; with `-RENEW`, 10 % or 90 % | `open`, `renew` | `renew` |
| `checkingNet` | Process | the check of the connection: 1 or 100 ms | `consume`, `client-opened` | `connected` |
| `looking` | Process | until it looks at its clients: 0 or 1 s | `escaped`, `all-opened` | `crash` |
| `restarting` | Process | until somebody starts it again: 5 or 20 s | the rules that end the process, if there are restarts left | `restart` |

**Why.** A message to itself is not in the real system: nothing is sent, and it
would not be in its traces. A wait and a job in course are of the object, so they
belong in its state. When the process or the client ends they are deleted with it,
as in Relé, and no rule is needed to ignore what comes too late.

**Before.** There were six such messages: `nextCall`, `more`, `done`, `renew`,
`connected` and `started`. The rules `nothing-to-deliver`, `late-renew`,
`renew-nothing`, `done-late` and `late-connected` are not needed any more.

**When a wait can take several times,** the rule that sets the timer chooses one of
them.

**What it changes.** No verdict changes. With the timer of the handlers, a killed
process leaves nothing on its way. The states are 13 % fewer in the median of the
checks, and more in those with a long wait, because `renewing` never stops
(section 5).

**What it means for the timed P transformation:** section 17.

### 1.1. `delivering`

`deliver` delivers one available message. After it, and after every rule that can
make a delivery possible or impossible, `nextDelivery` sets the timer: 0 if some
stream has credit and some message is available, off if not. So several messages
are delivered in several steps of the same instant, and the delivery is written
only once.

**Checked.** The timer is at 0 exactly when a message can be delivered, in the
241,121 states explored of 67 scenarios.

**Discarded alternatives.**

- A `deliver` rule with no trigger, enabled whenever there is credit and an
  available message. It is the most natural one in Maude, but the format of the
  timed P transformation does not allow it.
- Delivering inside each rule that makes a delivery possible. `open-stream` can
  give credit for several messages at once, and almost every rule of the
  subscription would be split in two.

### 1.2. `handling(D)`

There is one for each message that is running, because a client has several
threads. When a client is closed (`close`) these timers stay: Python waits for the
running handlers. When it is killed (`kill`) they are deleted.

### 1.3. The end of a lease

A lease ends for one of two reasons: a NACK (`nack`), or its time is over. Then
one of three things happens to the message: it waits for its backoff
(`backoff`), it is available at once (`no-backoff`), or it goes to the dead
letter topic (`forward`). `nack` sets the timer of the lease to 0, and the three
outcomes are triggered by that timer, so that no outcome is written twice.

**What it needs.** An extension must not come after a NACK of the same delivery
in the same instant: see H4 in `coherence_notes.md`.

### 1.4. The process has one timer at a time

`grace`, `checkingNet`, `looking` or `restarting`, depending on its state.

## 2. A hierarchy of abstractions

**Decision.** The model is as faithful as possible, and nothing is added to it
only to make the reduction smaller. The levels are:

1. **The faithful model.** A subscription delivers in any order. Its reduction turns a rule into an equation only if
   the rule, as it is, is coherent with all the others. This is the one in use.
2. **With less detail**, only if level 1 is not enough. There are two candidates
   written down for later, and none is in the model: `fixed`, and extending the
   leases only while the client holds messages (section 5).

**A restriction, not a level.** With the modules `-AT-ONCE`, a message comes to all
its subscriptions at once (section 8). That takes runs away, while an abstraction
adds them, so what can be transferred is the opposite:

| Property | From the faithful model to `-AT-ONCE` | From `-AT-ONCE` to the faithful model |
|---|---|---|
| True in every run | Yes | **No** |
| False, with a counterexample | No | Yes |

It is only good for finding errors faster.

**What `fixed` was.** An attribute of the topic, set in each scenario: no
subscription will be attached to this topic. If a message and a new subscription
reach the topic in the same instant, their order decides whether the
subscription gets the message, so `fanout` is not coherent as an equation. With
`fixed : true` that cannot happen, and `fanout` and `no-topic` can be equations.

**Why not now.** It is not part of Pub/Sub. It repeated two rules
(`fanout-new`, `no-topic-yet`), and it relied on each scenario setting it
correctly.

**What it costs not to have it.** Very little. In the 206 checks with the
reduced modules, no verdict changes and all of them finish. The states grow
by about 1 % in the typical check with minimum and maximum delays, 3 % with only
the minimum ones, and 20 % at most, in the smallest scenario (from 5 to 6
states). The time is
the same.

## 3. One rule to deliver a message

**Decision.** `deliver` gives any available message to any client that accepts one
more. The rule applies once for each message and client, and all the choices are
explored.

**Why.** Before, there were two rules with the same result: `deliver`, if only
one client could get the message, and `deliver-choice`, if there were several.
Both were rules in the reduction too, so there was no reason to split them. The
states are the same with one rule.

## 4. The first publication is triggered by a timer

A publisher starts with its timer `nextPub` running, so that no rule is needed
only to start it. A scenario can choose the time of the first publication with
`publFrom`.

## 5. The extensions of the leases, one by one

**Decision.** The client extends the lease of a delivery as soon as it gets it.
Besides, from when it opens until it is closed, its timer `renewing` ends now and
then, and the client extends the leases of all that it holds in one call. Each
extension sets the timer of the lease.

**Before.** One `extend` stood for all the extensions of a lease: its timer went
to `inf` until the client stopped, and if that message was lost there was no
other one until the ack deadline of 60 s.

**What Relé does** (run with a simulated Pub/Sub that keeps the leases).
The handler takes 75 s:

| What is lost | What happens |
|---|---|
| Only the first extension | No duplicate: the lease is still that of the ack deadline, 60 s, and the next extension comes before 9 s |
| One in the middle | It depends on when the next one comes: 4 duplicates in 14 deliveries |
| All, from some moment on | The lease ends at most 10 s after the last one that arrived, and there are more duplicates while it goes on |
| All of them | The lease ends after 60 s |
| One, answered with UNAVAILABLE | The client repeats the call at once: no effect |
| One, without any answer | The client waits for it for 60 s, and meanwhile it extends nothing else: several duplicates |
| All, answered with UNAVAILABLE for 60 s | Google's client gives up, and the process ends |

So the old model was wrong in both directions: the first extension lost alone
gave a duplicate, and one in the middle could not be lost. The last two rows are
not in the model.

**How long the client waits.** At random, from 10 ms to 90 % of the extension
(read in the code). The model takes the longest wait by default, and with it any
extension that is lost, except the first one, leads to a duplicate. With the
modules `-RENEW` it is 10 % or 90 %, and then the message can also be saved, as
in the real system. A wait of 10 ms would give a step every 10 ms.

**It never stops while the client is open,** also if it holds nothing, as the
thread of Google's client. Then nothing is sent. Before, it started with the first
delivery and stopped when nothing was held.

**What it costs.** The model goes through all those instants. In the worst check,
with the minimum and maximum delays, there are 336 times more states. With the
timer running only while the client holds messages, 75 of the 80 checks end
instead of 73, and there are never more states. It is not what the real client
does, so it is only a candidate for a level of abstraction (section 2).

**Two extensions at once.** A delivery can come in the same instant as `renewing`
ends. Its first extension and the common one can be for different times, and the
last one that comes to the subscription counts. Both orders are possible, so
`extend` is always a rule (`twoSlow` in `coincidences.maude`).

## 6. The connection is checked before opening each client

**Decision.** When all the subscriptions are ready, the process opens its clients
one by one, and before each one it checks its connection. If a check fails, or
SIGTERM comes, the clients that are open finish or close, and the others never
open. With no client open the process ends at once.

`no-connection-opening` and `stop-opening` are for the middle of it: some clients
are open, `CL OS`, and at least one is not. Their pattern says so,
`waitingFor : X OS'`, although in `checking` there is always one left to open.

**What Relé does** (run). The same. An
exception that escapes from the first client while the others open is not seen
until all of them are open: `failed` keeps it. Then the process looks at its
clients at once (section 18).

In `starting` Relé does not make this check, so `offline` is ignored there.

### 6.1. `setupFailed`: the subscriptions cannot be created

**Decision**. While it is in `starting`, the process may
get `setupFailed`. No client is open yet, so it ends at once. In any other state
it is ignored.

**What Relé does** (run). Relé asks Pub/Sub to
create each subscription, also if it exists already, and then it updates it if
there is a retry policy. Without connection, Google's client repeats each of
these calls. If the connection comes back in time, the start goes on. If not, it
gives up when the next try would come after 60 s, an exception reaches the main
thread and the process ends: after 38 to 54 s in the four runs. SIGTERM in
the meantime ends it at once.

**What the model leaves out.** How long it takes to give up: `setupFailed` comes
when the scenario says.

`setupFailed` also comes from a client, if what it creates exists already: see
section 11.

## 7. A retry policy is always sent

**Decision**. `update` applies whenever the worker asks for
a retry policy, even if the subscription already has the same one, because Relé
calls Pub/Sub anyway. `update-nothing` is only for a worker without it.

## 8. The order of delivery

**Decision.** There is none, as in Pub/Sub without ordering keys. Two things make
it possible:

- `deliver` takes any available message, not the oldest one.
- Each message takes 0 or 600 ms from the topic to each subscription
  (`fanoutDelay`), so a message can come before another one that was published
  earlier.

**Before.** A subscription delivered in order of arrival, and a message came to it
at once. A correct trace of the real system, with two messages in another order,
was not one of the model.

**What Google Cloud does** (run, one day). Of 40 messages published one after
another, 27 came after a later one; one every 50 ms, 19 of 40; one every second,
none. The longest delay was 637 ms.

**Why both.** The first change alone gives no disorder when there is credit: each
message is delivered as soon as it comes. The delay could be from the subscription
to the client instead, but then it would use up the lease, and the message
could be delivered to a process that is not there any more.

**Consequences.** Three properties are false now, also with the shortest delays,
and all because a message can come 600 ms later: "c" is handled within 200 ms in
`init`, "c" is handled within 180 ms in `limited(1000, 0)`, and in `poisonOther(0)`
"a" ends up acknowledged (it can come when the process has already ended). With
`-AT-ONCE` they are true.

## 9. The delivery count of a dead letter topic

**Decision**. `deadLetter(topic, J, K)` has a margin, not
one number: the message may be forwarded from delivery `J` on, and it is
forwarded at delivery `K` if it was not before. The scenarios use (5, 5), (5, 7)
and (3, 7).

**What Pub/Sub does** (documented, not run;
https://docs.cloud.google.com/pubsub/docs/handling-failures). The maximum number
of delivery attempts goes from 5 to 100, and it is 5 by default. It is
approximate: a message may be forwarded after fewer attempts, or after a few
more. The documentation gives no bounds, so 3 and 7 are our choice.

**What the model leaves out** (a simplification). Pub/Sub may set the count back
to zero, mainly in a pull subscription with inactive subscribers. In the model
the count only grows, so a message that always fails is forwarded after `K`
deliveries at most. In Pub/Sub it may be delivered more times than that. The
result `<> [] deadLetterHandled` depends on this simplification.

## 10. When Google's publisher gives up

**Decision**. When a call gets no answer, Google's client
chooses the wait before the next one. If that wait would end when the total time
of 600 s is over, or later, it gives up at once (`give-up-timeout`). If not, it
waits and calls again (`call-timeout`). With two possible waits, one shorter and
one longer than what is left, the two rules can be applied.

**Before.** It waited in any case, and gave up afterwards (`give-up-waiting`), up
to 60 s later than the real one.

**What the library does** (read in `google/api_core/retry`, and run with other
times). With 3 s in total and a
wait of 2 s, it calls at 0.0 and 2.0 s and gives up at 2.0 s.

`call-timeout` chooses one of the waits that are allowed, and sets `nextCall`.
In the library, a wait that ends exactly at the limit is allowed. Here it is not:
ten calls of 60 s are exactly 600 s in the model, but in a real system they take
a little longer.

**A late answer to publish.** Google's client ignores the answer to a call whose
60 s are over, and repeats the call (run, 10 of 10 with the answer during the wait
or during the second call). So `accepted` and `refused` are only for the call in
course (`answersCall`).

## 11. Creating a topic and a subscription, call by call

**Decision**. The model has the same calls as Relé: create
the subscription; if there is no topic (`noTopic`), create the topic; then create
the subscription again. `SetupStep` says which one it is.

| Call | What exists | What happens |
|---|---|---|
| Subscription, first time | No topic | Create the topic |
| | No subscription | It is created |
| | The subscription | It is updated, if there is a retry policy |
| Topic | The topic: another worker was faster | `alreadyExists`: the process ends |
| Subscription, second time | The subscription: the same | `alreadyExists`: the process ends |

**What Relé does** (run).
The same in the three cases tried: two workers at once with the same subscription
or with different ones, and one of them 0.3 s later. `AlreadyExists` is only
caught the first time that the subscription is created.

**Before.** `create` also created the topic, in one step, so both workers went on.

**A consequence.** A message published while a worker creates the topic is lost,
or refused. In `firstStart(false)`, "c" is published 50 ms after the worker starts
and is no longer handled, even with the shortest delays.

**How it is written.** To create a subscription, Pub/Sub needs to know whether
its topic exists. So the client sends `createSubscription` to the topic, and the
topic sends `updateOrCreate` to the subscription in the same instant. Between two
calls the client asks the process (`next`): if it has ended, nothing else is
created. The time of each call is that of `createSubscription` or `createTopic`.

## 12. How long the extensions last

**Decision**. Google's client learns from the time until each
ACK, but it only recalculates the extension when it has enough new ACKs: more than
twice those of the last time, or more than 100 new ones. So it does it after
the ACKs 1, 3, 7, 15 and so on. `acks` counts them and `counted` is how many there
were the last time. Both start again when the client opens.

**Before.** It was recalculated with any new ACK. From the second one on, the
leases could be longer than the real ones.

**What the library does** (run). With ACKs after 20, 30, 40,
50, 60, 70 and 80 s, the extensions are 20, 20, 40, 40, 40, 40 and 80 s.

`acks` has no limit. In the scenarios of the model it is finite, because each one
has a finite number of messages and each opening starts again.

## 13. SIGTERM closes the clients one by one

**Not changed.** The model closes all of them at once (`stop`). Relé closes one,
waits until Google's client has finished with it, and goes on to the next.

**What Relé does** (run). Two clients; the first one
has a handler running for 4 s and a message in the queue. Pub/Sub takes some time
to answer the calls of the first one:

| Each answer takes | The second client closes |
|---|---|
| 0 s | 0.01 s after the first one |
| 0.5 s | 0.51 s after |
| 3 s | 3.01 s after |

It does not wait for the running handler, only for the calls to Pub/Sub that are
on their way, such as the NACK of the queue. In the meantime the second client goes
on: it gets messages, runs them, and their ACKs arrive.

## 14. Other simplifications

Besides those in the header of `pubsub_timed.maude`, found when each rule was
compared with Relé and with the documentation of Google:

- **Duplicates with the lease alive.** Pub/Sub only promises to deliver at least
  once. In the model there is a duplicate only if a lease ends, so "without faults
  there are no duplicates" holds for the model, not for Pub/Sub.
- **A late ACK never works.** Google says that it may work.
- **A stream does not close by itself.** Pub/Sub may close it, and Google's client
  opens it again.
- **Only some messages can be lost:** ACKs, extensions, calls to publish and their
  answers. Not a NACK, a delivery or the calls when a worker starts.
- **Two calls in one.** Relé tries to create a subscription and then updates it.
  In the model, `update` is part of the first one.
- **Other signals and hooks.** Relé also stops with SIGINT and SIGTSTP, and it has
  hooks when a worker starts and stops.
- **An ACK that gets no answer.** In the model it is only lost. Google's client
  waits for the answer for up to 60 s, and in the meantime it sends no other ACK.
- **A lease that is never extended.** With the stream still open, it ends much
  later in Google Cloud, or not in 10 minutes. It makes no difference: Google's
  client asks for an extension as soon as it gets a message, and if that one is
  lost there is another one before the 60 s of the ack deadline.
- **Google Cloud takes a little longer** to deliver again: 0.43 to 0.5 s after a
  NACK, and 0.6 to 1 s after the end of a lease (5.8 s once). In the model it
  takes 0 s, plus the backoff.
- **The time of the signals.** `offline` and `setupFailed` come when the scenario
  says; Relé checks its connection every 50 s.

## 15. The wait of a retry policy

**Decision.** The wait is the minimum backoff or the maximum one, and both are
explored. There is no formula.

**Before.** It was twice the previous one, from the minimum to the maximum.

**What Google Cloud does** (run, one day, with three policies). The wait grows about
1.25 times for each rejection, and it varies between 0.7 and 1.2 times that value.
Google does not document it: it only says that the wait grows between the minimum
and the maximum, and that it is approximate.

**Why not the formula.** It could change at any time. Besides, the count of
deliveries would have to reach 21 instead of 8 to tell the waits apart. The two
bounds are how the other delays are treated too.

**A consequence.** The count of deliveries has no effect without a dead letter
topic, so `finiteBackoff` is not needed any more.

## 16. When a client can get one more message

**Decision.** The subscription gives the credit back by itself, when the lease of a
message is over or the message leaves the backlog (`giveBack`). For that,
`leased(CL)` says which client has the message. When a stream is closed, its leases
go on as `leased(noClient)`, so that their credit does not go to a new stream of
the same client.

**Before.** The client sent a message `credit` when it finished with a message or
dropped it. There is no such message in Pub/Sub. After `max_lease_duration`, or if
the ACK was lost, the credit came back too early.

**What Google Cloud does** (run). With one credit, the next message comes after the
ACK, after the NACK, or when the lease ends: 10.7 s after an extension of 10 s.

**Consequences.** The rules `credit` and `late-credit` are not needed any more. No
verdict changes.

## 17. The format of the timed P transformation

The model follows the input format of the timed P transformation (Meseguer and
Ölveczky, WRLA 2026), where a rule is triggered only by the arrival of a message
or by the expiry of a timer. That much holds for all the rules. Three things do not
fit the format as it is in the paper:

| What | In the paper | In the model |
|---|---|---|
| Timers set to 0 | Only if a message triggers the rule and the rule sends nothing | Also in rules triggered by a timer (`deliver`, `backoff`, `no-backoff`, `forward`, `backoff-expired`, `not-retained`, and `call-timeout` if the wait is 0) |
| Timers that a rule sets | One at most | Two in `send` (the call and the total time) and `run` (`max_lease_duration` and the handler); sometimes two, with that of the next delivery, in `arrives-retained`, `backoff` and `deliver` |
| Durations with a distribution | The delays of the messages | Those of handlers, restarts, extensions and the check of the connection are values of timers |

**Decision.** Faithfulness to the real system goes first. When it is not
compatible with the format of the paper, the transformation is extended and not the
model changed. For LTL model checking none of the three matters.

**Before.** Sending messages to itself (section 1) avoided most of them, but it
added to the model messages that do not exist.

## 18. What comes from a process that has ended

**Decision.**

- **Answers of Pub/Sub.** Each start of the process opens a connection, with a
  number, and Pub/Sub answers through it: `client(0) via 1`. The process only
  listens to its own (`connection`). If it ends with a call in course, the number
  goes to `closed`, and the answer is lost when it comes (`late-answer`). What the
  call has created in Pub/Sub stays.
- **Exceptions.** `escaped` comes at once, and what takes time is that the process
  looks at its clients: the timer `looking`, 0 or 1 s. If the process ends before,
  the timer is deleted, and nobody sees the exception.

**Before.** An answer could come to the next process. If creating a subscription
took longer than starting again, time could stop. And an exception of a process
could end the next one, if it started in less than 1 s.

**What Relé does** (read in `worker.py`; the second part, also run). `_wait_forever`
looks at its clients in order, once a second, and ends with the first one that has
failed (`firstOf`). It looks for the first time as soon as all are open.

**Numbers.** `firstFree` takes the smallest one that is not in `closed`, so that
there are finitely many states also with unlimited restarts.

**Two rules for one failure.** `setupFailed` can come from the system, when there is
no connection (`setup-failed`), or from a client, when something exists already
(`setup-conflict`). Only in the first case is a call still in course.

**Checked.** With creations of up to 20 s and restarts from 100 ms, time never stops
and no process ends because of the exception of another. With the usual delays no
verdict changes.
