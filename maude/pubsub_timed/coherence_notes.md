# Coherent reduction of the timed model

Why each equation of `pubsub_timed_reduced.maude` is correct, and what has been
checked. The critical pairs of the equations have been computed in Maude and all
of them close, with the hypotheses and invariants below. The invariants, and that
the equations terminate, are proved on paper. That proof and the program that
computes the critical pairs are not in this repository. A second check, with
another program, found no failure (see Checks).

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
7. **No order of delivery.** `deliver` takes any available message, and a message
   can take a time from the topic to each subscription. See section 8 of
   `design_decisions.md`.
8. **The subscription gives the credits back**, in rules that were already rules
   or that changed the backlog. See section 16 of `design_decisions.md`.
9. **No object sends a message to itself.** What waits, or is in course, is a
   timer. See section 1 of `design_decisions.md`.
10. **The answers to a process that has ended are lost** with its connection. See
    section 18 of `design_decisions.md`.

## Rules that become equations

| Rule | Why it is coherent |
|---|---|
| `publish`, `publish-blocking`, `published-all` | Only one thing can happen to a publisher at a time: it has one timer `nextPub`, or it waits |
| `nobody-waits-*` | Each message is published once, so a result that nobody waits for is never waited for again |
| `send`, `call`, `total-timeout` | Only one thing can happen to a call at a time; for the total time, `0` and `inf` both count as over. Needs H2 |
| `call-timeout`, if there is one possible wait and it ends before the total time | Then there is nothing to choose and `give-up-timeout` cannot be applied. What is left of the total time is the same until time advances |
| `accepted`, `late-accepted`, `late-refused` | Only the answer to the call in course counts (`answersCall`), and there is one at most. The others change nothing. Needs H2 |
| `setup`, `ready`, `no-topic-yet`, `topic-created`, `setup-raises` | The client only passes the message on, with the number of the connection |
| `topic-found`, `topic-exists`, `already-exists` | A topic or a subscription that exists never disappears, whatever the other workers do. `topic-found` only passes the message on |
| `update-nothing` | It changes nothing, whatever the other workers do |
| `late-ack`, `late-nack`, if `onlyOnce` | The delivery is identified by its count, which does not come back |
| `nack`, if `onlyOnce` | It only sets the timer to 0. An ack of the same delivery cannot come: the client sends one of the two. No extension of it comes later (H4) |
| Sending, with one possible delay | There is nothing to choose |
| Arrival of what cannot be lost | Nothing competes with it: without the loss, there is only one thing to do |

`onlyOnce`: the count is below 7, or there is a dead letter topic (then it is
not cut at 8), or the message is not in the backlog.

## What stays as rules, and why

| Rule | What competes with it in the same instant |
|---|---|
| `open-stream`, `close-stream`, `deliver` | Each other, a new publication, and whatever gives a credit back |
| `ack`, `not-retained` | `backoff`, `no-backoff` and `forward`; besides, they give a credit back or not, depending on whether the stream has been closed |
| Sending, with two possible delays, such as those from the topic to a subscription | Each delay |
| `fanout`, `no-topic`, `attach` | Each other: a message and a new subscription |
| `create` | Two workers can create the subscription with different settings |
| `topic-missing`, `create-topic` | Each other: another worker can create the topic in the same instant |
| `next-setup`, `next-step`, `late-answer` | A signal |
| `call-timeout`, otherwise | Each possible wait that ends in time, and `give-up-timeout` if some does not |
| `backoff`, `no-backoff`, `forward` | An ack or an extension of the same delivery, and each other: near the last delivery, `forward` or one of the other two |
| `extend` | Another `extend` of the same delivery, for a different time: the last one counts. Also `backoff`, `no-backoff` and `forward`, if the lease ends in this instant |
| `nack`, `late-ack`, `late-nack`, if not `onlyOnce` | A later delivery with the same count |
| `renew` | `done` or a delivery of the same instant: they change what the client holds. Besides, `extendsFor` sees it |

`extend` was an equation in a previous version, when nothing else happened to the
lease in that instant. That is not coherent: with two extensions at once,
`[] ~ someDuplicate` was true in the reduction and false with rules. The scenario
is `twoSlow` in `coincidences.maude`.

A delayed message that will have no effect does not disappear before its time.
That would change the ticks, so it would not be coherent.

## Hypotheses

They are read from the initial state and from the delays, without exploring any
state. The proof uses all of them.

- **H1.** The scenario is well formed. In its initial state:
  - different objects have different identifiers, and there is one object `net`.
    None is of the form `X via K`, which is only for messages;
  - each message is published once, to a topic, and no two have the same
    identifier, nor that of a copy;
  - the only messages are signals from `system` to a process: `sigterm`,
    `sigkill`, `offline` and `setupFailed`;
  - nothing is in course: Google's publishers have no calls, the backlogs are
    empty and the clients run nothing. The only timers are `nextPub`,
    `delivering`, `renewing` and that of each process;
  - a stream is of a client of that subscription, and each client has one stream at
    most. With two, `giveBack` could return a credit to either of them. No rule
    breaks this later; that uses H3;
  - each client is of one process only;
  - each subscription that exists is in the list of one topic at most, once. If it
    does not exist, it is in none;
  - a dead letter topic is a topic, and its subscriptions have no dead letter
    topic of their own.
- **H2.** The answer to a call to publish never comes in the same instant as the
  timeout of that call (`callTimeout`, 60 s). It may come before or after. It is
  enough that the longest publish delay plus the longest answer delay is less than
  60 s; with the usual delays it is 100 ms at most. It is necessary: with an answer
  after exactly 60 s, `<> twoCopies(client(0), 'a)` in `onePub(false, 0, nothing)`
  is false with rules and true in the reduction.
- **H3.** openStream, closeStream, open, opened and escaped take 0 ms, and a restart
  takes more than 0 ms.
- **H4.** `extend` takes 0 ms, and `ack` and `nack` more than 0. So an extension
  never comes after the ack or the NACK that its client sent later. `nack` needs
  it, in the rules too: an extension that came after a NACK in the same instant
  would set the timer again, and the NACK would be lost. If extensions take a time
  some day, `extendAll` must not change a timer that is at 0.
- **H5.** The set of possible values of each delay is finite and not empty. It is so in
  all the modules.

## Invariants

| Name | What it says |
|---|---|
| I1 | A subscription has at most one entry for each message, with one timer if it is leased or waiting and none if it is available |
| I5 | What is about a delivery comes after it, and the delivery is not repeated |
| I8 | A message does not enter a subscription twice |
| P1 | Google's publisher has at most one call for each message, with the timer of the call or that of the next one, not both |
| P2 | An answer comes after its copy is published, and there is only one |
| A1 | Of each delivery, the client sends an ACK or a NACK, not both |

I5, A1 and H4 are only needed, and only claimed, before the seventh delivery or
with a dead letter topic (`onlyOnce`).

## Limits

- The proof is on paper. The program that computes the critical pairs was written for
  this model, and it is not proved correct.
- That the equations that the model already had terminate and are confluent is
  assumed.
- `REDUCED-LATE-*` is not covered.

## Checks

`tools/coherence_check.py` takes each state `s` of the model with rules and each
successor `s'`, and checks that the normal form of `s'` is that of `s`, or one
of its successors in the reduction. `coincidences.maude` has scenarios where
several things happen in the same instant.

The results are in `results.txt`: no violation. A scenario marked `partial` was
not explored completely, so there it is only evidence. These checks did not find
that `extend` was not coherent; the critical pairs did.

**Critical pairs**, of the 27 rules, or cases of a rule, that become equations: 196
with each other and 309 with the rules that remain. All close: 342 by themselves,
34 because their conditions are incompatible, and 129 with the hypotheses and
invariants above. H1, except the two conditions below, was evaluated in 111
initial states of the scenarios, and the invariants in 40 scenarios (24 explored
completely): no failure. The other two conditions of H1, one stream at most and one
process for each client, were evaluated apart, in the 136
different initial states of the scenarios of `results.txt` and of
`../pubsub_timed_checks`: no failure.

**A second check**, with a program that does not use the one of the critical pairs. It
writes the 27 equations as rules again, and looks in each state that applying one of
them does not change the normal form, that any other step gives a successor in the
reduction, that time does not advance while one of them can be applied, and that the
invariants hold. In 476 random scenarios, with many things in the same instant, there
was no failure. 142 were explored completely; in the others it is only evidence. It
does not cover `REDUCED-LATE-*`, nor that the equations that the model already had
terminate and are confluent.
