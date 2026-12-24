# Coherent reduction of the timed model

An informal argument for each equation of `pubsub_timed_reduced.maude`, plus
state by state checks. It is not a proof yet.

Criterion: a rule of `TIMED-NETWORK` or `TIMED-INTERNAL` becomes an equation
only if properties cannot see it and it is coherent with all the rules that
remain.

## Features of the rules that the argument uses

1. **Extensions one by one.** The timer of a lease is never `inf`: each
   `extend` sets it to ED, for all the deliveries that it names. See section 5
   of `design_decisions.md`.
   - A NACK sets the timer to 0. The three outcomes of the end of a lease
     (`backoff`, `no-backoff`, `forward`) are triggered by the timer at 0.
2. **After an exception**, the other clients stay connected until the process
   ends: they get messages and extend their leases, but do not run them
   (`hold-only`). All the clients do the same after `offline`.
3. **closeStream cannot overtake openStream.** The process opens its clients
   one by one, and it is in the state `opening` while one of them opens, for an
   instant. Signals wait until it is over. There is one closeStream for each
   openStream. Between two clients it is in `checking`, which takes a time.

4. **A SIGTERM while the process is ending** ends it at once (`stop-draining`).
   `late-sigterm` is only for a process that is
   already down.

5. **Creating a topic and a subscription, call by call.** See section 11 of
   `design_decisions.md`.
6. **Giving up when a call fails**, not after the next wait. See section 10 of
   `design_decisions.md`.

## Rules that become equations

| Rule | Why it is coherent |
|---|---|
| `publish`, `publish-blocking`, `published-all` | Only one thing can happen to a publisher at a time: it has one timer `nextPub`, or it waits |
| `nobody-waits-*` | Each message is published once, so a result that nobody waits for is never waited for again |
| `send`, `call`, `total-timeout` | Only one thing can happen to a call at a time; for the total time, `0` and `inf` both count as over. Needs H2 |
| `call-timeout`, if all the waits end before the total time | Then `give-up-timeout` cannot be applied. What is left of the total time is the same until time advances |
| `accepted`, `late-accepted`, `late-refused` | The first answer removes the call, and the others find none, in any order |
| `setup`, `ready`, `no-topic-yet`, `topic-created`, `setup-raises` | The client only passes the message on |
| `topic-found`, `topic-exists`, `already-exists` | A topic or a subscription that exists never disappears, whatever the other workers do. `topic-found` only passes the message on |
| `update-nothing` | It changes nothing, whatever the other workers do |
| `late-credit` | The stream is gone, and a new openStream comes at least a restart later |
| `late-ack`, `late-nack`, if `onlyOnce` | The delivery is identified by its count, which does not come back |
| `extend`, if `inAnyOrder`: `onlyOnce` for all its deliveries, and none of their leases ends in this instant | It only changes timers above 0. An ack, a NACK or the end of the retention removes them, before or after |
| `done-late`, `late-renew`, before the seventh delivery | As above |
| `nack`, if `onlyOnce` | It only sets the timer to 0. An ack of the same delivery cannot come: the client sends one of the two. No extension of it comes later (H4) |
| Sending, with one possible delay | There is nothing to choose |
| Arrival of what cannot be lost | Nothing competes with it: without the loss, there is only one thing to do |

`onlyOnce`: the count is below 7, or there is a dead letter topic (then it is
not cut at 8), or the message is not in the backlog.

## What stays as rules, and why

| Rule | What competes with it in the same instant |
|---|---|
| `open-stream`, `close-stream`, `credit`, `deliver`, `nothing-to-deliver` | Each other, and a new publication |
| `fanout`, `no-topic`, `attach` | Each other: a message and a new subscription |
| `create` | Two workers can create the subscription with different settings |
| `topic-missing`, `create-topic` | Each other: another worker can create the topic in the same instant |
| `next-setup`, `late-ready`, `next-step`, `late-next-step` | A signal |
| `call-timeout`, if some wait ends in time and some does not | `give-up-timeout` |
| `backoff`, `no-backoff`, `forward` | An ack or an extension of the same delivery, and each other: near the last delivery, `forward` or one of the other two |
| `extend`, if the lease of one of its deliveries ends in this instant | `backoff`, `no-backoff`, `forward` |
| `extend`, `nack`, `late-*`, `done-late`, if not `onlyOnce` | A later delivery with the same count |
| `renew`, `renew-nothing` | `done` or a delivery of the same instant: they change what the client holds. Besides, `extendsFor` sees them |

A delayed message that will have no effect does not disappear before its time.
That would change the ticks, so it would not be coherent.

## Hypotheses

- **H1.** Well-formed scenarios: one object `net`; topics only list
  subscriptions, without repetition; each message is published once.
- **H2.** Longest publish delay plus longest answer delay is less than
  `callTimeout` (60 s), so an answer never comes at the instant of the timeout.
- **H3.** openStream, closeStream, open and opened take 0 ms, and a restart
  takes more than 0 ms.
- **H4.** `extend` takes 0 ms, and `ack` and `nack` more than 0. So an extension
  never comes after the ack or the NACK that its client sent later. `nack` needs
  it, in the rules too: an extension that came after a NACK in the same instant
  would set the timer again, and the NACK would be lost. Checked state by state
  in six scenarios where the NACK comes when it is time to extend. If extensions
  take a time some day, `extendAll` must not change a timer that is at 0.
- **H5.** `connected` takes less than a restart, so one of a previous start never
  comes while the process checks its connection again.

## To do in the proof

- Invariants: one stream at most for each client; one closeStream for each
  openStream; what is known of the calls of the Google publisher.
- Termination: weights for the messages of the publishers and of the creation
  of subscriptions.
- Local coherence, case by case, for the rows of the first table.

## Checks

`tools/coherence_check.py` takes each state `s` of the model with rules and each
successor `s'`, and checks that the normal form of `s'` is that of `s`, or one
of its successors in the reduction. `coincidences.maude` has scenarios where
several things happen in the same instant.

The results are in `results.txt`: no violation. A scenario marked `partial` was
not explored completely, so there it is only evidence.
