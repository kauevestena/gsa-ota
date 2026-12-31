# HIST-01 assignment start invariant

An optional core transaction, currently called only by the headless invariant test.
The physical Office proposal and free reconnaissance still do **not** start the
campaign. No input, live save path, camera, protected evidence, grading, payout or
settlement is connected to this module.

- `hist_01_assignment_start.gd` takes a dedicated slot name under an existing
  trusted local directory. It uses a versioned directory slot with one published
  file, `start.json`. That record contains the exact mission `HIST-01`,
  contract `contract_hist_01`, variant, active state and 128-bit opaque random
  assignment ID. No timestamp, filesystem path or photo ordinal identifies an
  assignment.
- An exclusive non-recursive directory creation claims the namespace. Only its
  winner may write and flush a staged record and publish it by same-directory
  rename. Only that successful call returns the `contract_accepted` transition;
  inspecting or retrying a committed start returns the same ID without that event.
  This event is a first-call result, not a persistent event outbox.
- A directory without a committed file is reserved, not active. Failure or
  interruption can leave this reservation in place; there is no automatic
  takeover, cleanup or retry over it. A process that exits after publication may
  not return the event, but a later reader still sees the committed active
  record. This is a local atomic-publication invariant for cooperating writers,
  not a power-loss durability, cross-host storage or hostile-writer guarantee.
- Legacy v1 slots are read only to recognize and refuse them regardless of
  their state; no migration or retrospective assignment ID. Malformed,
  unreadable or mismatched records fail closed. The existing v1 replay is
  unchanged. Legacy scouting photos do not become assigned evidence.

Run the supported core witness (disposable temporary slots and four actual Godot
processes) from the repository root:

```sh
godot --headless --path game --script res://tests/hist_01_assignment_start_smoke.gd
```

See the shared [HIST-01 handoff](https://github.com/kauevestena/gsa-spec/blob/99dc5020fab9f083a6dac724eed64a0e3e1c8ad1/specs/progression.md#hist-01--commerce-street-facades--adaptation-handoff-proposed)
and the original [dispatch-to-acceptance flow](https://github.com/kauevestena/gsa/blob/bb4b6fc15fde66c893e6b1059a47b3425388e0f4/src/Gsa.Engine/World/SaoDatumTablet.cs#L387-L487).


## Field capture provenance (isolated)

`hist_01_assignment_capture.gd` opens only from a committed active start slot.
It issues at most one outstanding, single-use shutter lease before a draw.
The same acquisition context must finish that lease and must still see the
exact committed identity. Invalid frames, cancellation, another context and
an assignment change cannot reuse a lease. The adapter is not connected to
a scene. A future assigned route must own both the fresh viewport request
and readback and pass only that readback to the armed shutter. The adapter
cannot infer when an arbitrary image was produced from its pixels or hash.

The read-only snapshot has schema `gsa-ota-hist01-assignment-capture/1`,
`mission`, `contract`, `variant`, `assignment_id`, an opaque
`observation_id` (separate from the PNG digest), and the nested optical
`raw` snapshot. The optical format and existing free Scout and protected
album schemas stay unchanged. The enclosing receipt and the distinct
assigned capture ID keep it out of the existing free-scouting vault.
No snapshot, archive or old photo is imported or reclassified. A receipt
records acquisition provenance only, not protected custody, validity,
privacy, coverage, delivery or payout.

The isolated test uses synthetic image fixtures and disposable slots; it
does not constitute a rendered route or native gameplay certification:

```sh
godot --headless --path game --script res://tests/hist_01_assignment_capture_smoke.gd
```

## Pending batch (isolated, not yet protected)

The assignment acquisition scope can prepare a sealed, in-memory selection
from the observation objects it issued. It checks the still-committed exact
assignment identity, unique observations and intact optical metadata and PNG
bytes. Matching PNG digests alone do not establish ownership or duplicate
exposures. A different acquisition context, even after reopening the same
assignment, cannot supply earlier observation objects to this preparation.
No imported snapshots, Scout albums or previous assignments are accepted.
One failed member rejects the whole list without changing the source or an
outstanding shutter. Snapshot copies cannot modify the prepared batch.

This isolated issuer tracks at most 64 **live** receipts by weak reference
and discards released entries on the next arm. There is no retained copy of a
live roll inside the issuer. A prepared snapshot is limited to 64 observations
and 24 MiB of PNG data. These are defensive memory limits for this opt-in module,
not a live gameplay capacity, coverage/QC threshold or mission rule.
Preparation is `pending_unprotected` only: it writes nothing, creates no
reservation or manifest and does not register custody or grant credit.

```sh
godot --headless --path game --script res://tests/hist_01_pending_batch_smoke.gd
```

## One assigned custody publication (isolated engineering proof)

This proof accepts a typed pending batch linked to its still-active issuer
and the exact committed #429 assignment, with an explicit existing trusted
disposable storage directory separate from game project and user data.
It can publish **one** batch in that isolated assignment namespace. This is
not a gameplay batch limit, a live workflow, or a stable live-storage migration
plan. No Scout album, U/O flow, campaign slot, Office or camera format changes.

The exclusive directory creator writes a bounded staged file, verifies it
through the reopen decoder, rechecks the active assignment, then renames
within that directory. The terminal checksum covers the exact ordered payload,
including assignment identity and unique observation metadata and PNGs. A
reader derives the registration from that verified terminal, not a separate
index, unverified stage or saved flag. Exact same-order retry returns the same
receipt without a write; a different order or subset cannot replace it. Equal
PNG bytes from distinct issued exposures are allowed.

An interruption before rename, or write failure after reservation, never
registers; there is no takeover or cleanup. After successful rename, a new
reader verifies the same artifact independently. This tests local atomic
publication by cooperating processes on Linux, not fsync/power-loss durability,
concurrent transitions out of the immutable active-start state, hostile writers,
or authentication of imagery. No QC, privacy, delivery, payout or progression
is evaluated.

```sh
godot --headless --path game --script res://tests/hist_01_assigned_commit_smoke.gd
```

## Assigned payload codec (data only)

The bounded encode/decode helper shares the existing assignment observation
and pending-selection schemas and limits. It checks a supplied assignment
identity, ordered distinct observation IDs, exact optical metadata and PNG
integrity before accepting canonical bytes. Two distinct exposures that
happen to have the same PNG are still distinct. The helper does not use a
journal, a start slot, the filesystem or a shutter grant. Successful decode
does **not** establish issuance, authorization, registration, custody,
delivery, privacy or QC.

Both start-slot and lifecycle-issued shapes can be checked as data. Only
the existing start-slot custody service can operate its fixed proof
terminal, and its separately checked typed issuer, namespace, framing,
checksums, publish and retry behavior remain in that service. This change
does not define a lifecycle store or make a lifecycle selection usable by
the old writer.

```sh
godot --headless --path game --script res://tests/hist_01_assigned_codec_smoke.gd
```
