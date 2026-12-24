# Design decisions of the timed model

Decisions about the model in `pubsub_timed.maude` that the code alone does not
explain. When a section says that something was run, it was with Relé 1.17.2 and
google-cloud-pubsub 2.44.1 against a simulated Pub/Sub, never with Google Cloud.

## 1. Messages that an object sends to itself

**Decision.** Six messages go from an object to itself. They are all the ones
in the model:

| Message | From and to | Sent by | Triggers | Delay |
|---|---|---|---|---|
| `nextCall` | Google publisher | `send`, `call-timeout` | `call` | none for the first call; then the wait before trying again: 0, or up to 100 ms before the second call, 400 ms before the third, and so on up to 60 s |
| `more` | Subscription | `arrives`, `arrives-retained`, `open-stream`, `credit`, `deliver`, `no-backoff`, `backoff-expired` | `deliver` or `nothing-to-deliver` | none |
| `done` | Client | `run`, `done-next` (through `runs`) | `done`, `done-next`, `done-last` or `done-late` | how long the handler takes; 1 or 5 ms if the handler is not called |
| `renew` | Client | `run`, `enqueue`, `hold-only` (through `renewIf`), `renew` | `renew`, `renew-nothing` or `late-renew` | wait until the next extension: 90 % of the last one; with `-RENEW`, 10 % or 90 % |
| `connected` | Process | `consume`, `client-opened` | `connected` or `late-connected` | how long the check of the connection takes: 1 or 100 ms |
| `started` | Process | `exit`, `grace-expired`, `killed`, `stop-draining`, `stop-starting`, `no-connection-starting` (through `startIf`, if there are restarts left) | `restart` | how long the process takes to start again: 5 or 20 s |

**Why.** The model follows the input format of the timed P transformation
(Meseguer and Ölveczky, WRLA 2026), where a rule is triggered only by the
arrival of a message or by the expiry of a timer. When an object has to do
something later, or in another step, and no other object is going to tell it, it
needs one of the two. The criterion is that of the header of
`pubsub_timed.maude`: a fixed limit is a timer; what takes a variable time is a
message with a delay.

### 1.1. `nextCall`: it is time to call Pub/Sub

Google's publisher repeats a call that gets no answer. `send` accepts a message
and sends `nextCall` for the first call. `call-timeout` sends it again when a
call has had no answer for 60 s. When it arrives, `call` makes the call.
Giving up is decided when a call fails, not when `nextCall` arrives: section 10.

**Why not a timer.** The wait between two calls varies: Google's client chooses
it at random, up to a maximum that grows with each call. The two fixed limits,
one call and all of them, are timers.

**Why the first call uses it too.** It has no delay, so `send` could make that
call itself. Then the call to Pub/Sub would be written in two rules, and `send`
would set two timers, the total time and that of the call.

### 1.2. `more`: there may be something to deliver

It is sent when something may have made a delivery possible. `deliver` delivers
the oldest available message and sends another `more`; `nothing-to-deliver`
ends the round. Each rule that sends it has its reason:

- `arrives` and `arrives-retained`: there is a new message. Arriving and
  delivering are two steps of the same instant, so the
  delivery is written only once.
- `open-stream`: a client connects, and there may be messages waiting.
- `credit`: a client accepts one more message. Example: it accepts one at a time
  and holds m1, while m2 waits. When m1 is done its credit arrives, and
  something has to trigger the delivery of m2.
- `deliver`: there may be more messages and more credit.
- `no-backoff`: the lease of a message is over and there is no wait, so it is
  available again at once.
- `backoff-expired`: the same, when the wait of the retry policy ends.

`backoff` does not send it: it sets the timer of the wait, and
`backoff-expired` sends it afterwards.

**Why not a timer.** There is nothing to wait for: it has no delay.

**Discarded alternatives.**

- A `deliver` rule with no trigger, enabled whenever there is credit and an
  available message. It is the most natural one in Maude, but the format does
  not allow it.
- Delivering inside each rule that makes a delivery possible. All the rules
  above would repeat the delivery, and each one would be split in two,
  depending on whether there is something to deliver.

### 1.3. The end of a lease needs no message

A lease ends for one of two reasons: a NACK (`nack`), or its time is over. Then
one of three things happens to the message: it waits for its backoff
(`backoff`), it is available at once (`no-backoff`), or it goes to the dead
letter topic (`forward`). `nack` sets the timer of the lease to 0, and the three
outcomes are triggered by that timer, so that no outcome is written twice.

**Before.** There was one more message to itself, `leaseOver`, that both reasons
sent (the rules `nack` and `deadline`), and `already-over` ignored it if it came
late. Without it there is one rule less, the verdicts are the same in all the
checks that finish, and the reduction is still coherent in all the scenarios.

**What it needs.** An extension must not come after a NACK of the same delivery
in the same instant: see H4 in `coherence_notes.md`.

### 1.4. `done`: the handler has finished

It is sent when a message takes a thread, because one was free (`run`) or
because it was the next one in the queue (`done-next`). Its boolean says whether
the handler is called, since its delay depends on it: a message that is filtered
or that cannot be decoded takes much less.

**Why not a timer.** The duration of a handler varies. Besides, a rule sets one
timer at most, and `run` already sets that of the maximum lease time.

**Consequence.** A message on its way cannot be cancelled. If the process is
killed while the handler runs, `done` still arrives, and `done-late` ignores it.

### 1.5. `started`: the process has started again

It is sent when the process goes down, if it can still be started. It stands for
whoever starts it again, which is not in the model. In a scenario where the
worker is not running at the beginning, it is one of the initial messages.

**Why not a timer.** The time that it takes varies. The timer of the process,
the grace period, is a fixed limit.

### 1.6. `renew`: it is time to extend the leases again

See section 5.

**Why not a timer.** Google's client chooses each wait at random.

### 1.7. `connected`: there is connection

Relé opens a connection to port 80 of a server before it opens each client. If
it works, `connected` arrives, and the next client opens. If it fails, what
arrives is `offline`, which a scenario sends.

**Why not a timer.** The time that the check takes varies.

### 1.8. Consequence of the six

None of them is sent through Pub/Sub, so they should not be expected as messages
in the traces of the real system. A new call to Pub/Sub, the end of a handler
and the start of the process are real events, and so is the end of a lease,
inside Pub/Sub. `more` is not an event: it comes only from the format.

## 2. A hierarchy of abstractions

**Decision.** The model is as faithful as possible, and nothing is added to it
only to make the reduction smaller. The levels are:

1. **The faithful model.** Its reduction turns a rule into an equation only if
   the rule, as it is, is coherent with all the others. This is the one in use.
2. **With `fixed`**, only if level 1 is not enough. It is an improvement written
   down for later; it is not implemented.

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

**Decision.** `deliver` gives the oldest available message to any client that
accepts it. With several of them, the rule applies once for each one, and all
the choices are explored.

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
From then on, `renew` arrives now and then, and the client extends the leases of
all that it holds in one call. Each extension sets the timer of the lease.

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

**It starts with the first delivery.** Google's client also looks for something
to extend when it holds nothing. In the model it stops then, and it starts again
with the next delivery. It is the same: the first wait can be any part of a
wait. `leaser` keeps the delivery that started it, so that a `renew` of a client
that has been closed in the meantime is ignored.

## 6. The connection is checked before opening each client

**Decision.** When all the subscriptions are ready, the process opens its clients
one by one, and before each one it checks its connection. If a check fails, or
SIGTERM comes, the clients that are open finish or close, and the others never
open. With no client open the process ends at once.

**What Relé does** (run). The same. An
exception that escapes from the first client while the others open is not seen
until all of them are open: `failed` keeps it.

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

## 8. Planned: the order of delivery

A subscription delivers in order of arrival. Pub/Sub does not promise any order
without ordering keys. It has to be changed **before comparing the traces** of
the model with those of the real system: otherwise a correct trace of the real
system, with two messages in another order, would not be one of the model.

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

`nextCall` carries the waits that are allowed, and the network takes one of them.
In the library, a wait that ends exactly at the limit is allowed. Here it is not:
ten calls of 60 s are exactly 600 s in the model, but in a real system they take
a little longer.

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
  answers. Not a NACK, a delivery, a credit or the calls when a worker starts.
- **Two calls in one.** Relé tries to create a subscription and then updates it.
  In the model, `update` is part of the first one.
- **Other signals and hooks.** Relé also stops with SIGINT and SIGTSTP, and it has
  hooks when a worker starts and stops.
- **The credit after `max_lease_duration`.** It comes back in the model. Google
  only speaks of ACKs and NACKs.
- **The time of the signals.** `offline` and `setupFailed` come when the scenario
  says; Relé checks its connection every 50 s.
