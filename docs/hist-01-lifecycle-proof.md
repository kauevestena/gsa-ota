# HIST-01 ordered lifecycle proof

This isolated proof is independent of the [assignment start, capture and
custody witnesses](hist-01-assignment-start.md). It is not a live save format,
actor, user interface, image custody receipt or campaign acceptance path. It
uses only an explicit trusted disposable directory; it does not read or
change any Scout, practice, user-data or existing assignment slot.

- A first start writes one opaque generation ID and variant. Suspend freezes
  the proof without discarding that ID; reopen and resume do not emit another
  acceptance. An explicitly confirmed abandon writes an inactive transition.
  A later explicit start creates a new ID. Old events remain immutable but
  are not current evidence.
- Every transition uses the same ordered frontier. The exclusive next-directory
  creator checks and publishes one checksum-linked event by same-directory
  rename. An uncommitted stage never advances the state. The proof does not
  recover, delete or bypass a reserved frontier. It rejects stale intent and
  malformed, linked, variant-mismatched or noncontiguous histories.
- The synthetic protection witness is at most 64 UTF-8 bytes. It lets a fixture
  publication contend with suspend or abandon on the exact same revision.
  Its owner/revision/ID lease cannot be reused after a transition; no image or
  quality claim can be published. The 32-revision bound is likewise proof-only,
  not a gameplay cap.
- This models atomic publication for cooperating processes on a local
  filesystem. It is not hostile-writer authentication, power-loss or fsync
  durability, abandoned-reservation recovery, or a multi-batch/player-save
  specification. Live use still needs explicit recovery/ownership, real
  multi-batch custody and a separately verified playable path.

See the original [dispatch](https://github.com/kauevestena/gsa/blob/bb4b6fc15fde66c893e6b1059a47b3425388e0f4/src/Gsa.Engine/World/CityStreetInteractions.cs#L735-L740)
and [abandon/save behavior](https://github.com/kauevestena/gsa/blob/bb4b6fc15fde66c893e6b1059a47b3425388e0f4/src/Gsa.Engine/World/CityHazardControls.cs#L136-L155).
Suspend and the journal structure are technical adaptations for the isolated
proof. The shared [progression replay](https://github.com/kauevestena/gsa-spec/blob/99dc5020fab9f083a6dac724eed64a0e3e1c8ad1/specs/hist-01-conformance.md)
still distinguishes a new acceptance, reload, training and a real accepted
delivery; these results do not extend or change that replay.

```sh
godot --headless --path game --script res://tests/hist_01_lifecycle_proof_smoke.gd
```

The checked-in test exercises the portable Godot API and recorded fault
states. OS-level writer, interruption and rename-denial observations require
separate platform-specific verification.

## Authorization of a fresh shutter (isolated bridge)

The journal can issue a typed grant for **one exact active frontier**. The
grant belongs to that journal owner and root, revision and predecessor
digest, assignment ID and variant. The capture adapter accepts this grant
without a separate start slot. It checks it before arming, at readback and
again around assembling a pending selection. Suspend, abandon, or another
committed revision invalidates the grant, even if an explicit resume keeps
the same assignment ID. A new current grant can issue a new shutter, not
renew the old one. The caller still owns the fresh viewport request and
readback; these checks do not authenticate pixels or hostile scripts.

A lifecycle selection remains **pending and unprotected**. Its type is a
sibling of, not a subtype of, the older start-slot selection. The existing
single-artifact proof can consume only the old typed selection from its
own start-slot issuer; a lifecycle selection, copied metadata or old
Scout PNG cannot be converted to one. No lifecycle-custody writer, live
route or new storage path is included.

```sh
godot --headless --path game --script res://tests/hist_01_lifecycle_capture_smoke.gd
```

The checked-in test uses synthetic image fixtures and disposable journal
transitions. Local process-timing interventions and the prior real
native shutter/custody witness are separate evidence.

## Two assigned batches on one frontier (isolated proof)

A typed lifecycle selection may publish only under the same still-current
grant that issued and sealed it. The assigning journal remains its only
authority. The older start-slot PendingBatch and the lifecycle selection
remain separate types; this proof never invokes the fixed #435 custody writer
or reads old Scout data.

A real-payload revision has one exclusively reserved directory and a
single binary terminal. Its canonical checksum-chained header binds the
exact codec-approved payload, assignment and ordered observation IDs,
and the same-directory rename publishes the record. The owning writer
verifies its predecessor prefix and staged bytes before rename. Other
readers never recognize a reserved stage. The registration is derived from
the verified event, not from an index or separate write. Abandon and
publication contend for the same frontier. A previous generation's bytes
are preserved but its receipts are no longer current after abandonment.
Exact-byte lookup is read-only and never reauthorizes a prior grant.

The portable test uses two disjoint issued batches of synthetic frames
with the real assigned envelope, across suspend/reopen/resume. It checks
one terminal per real revision, exact stored bodies, identity and ordered
receipts, no repeated/overlapping IDs, preserved archived bytes and
fail-closed malformed/interrupted revisions. At most two real events in
the entire disposable journal, with at most 2 MiB of encoded payload each,
keeps replay bounded to one decoded payload at a time. These are
engineering bounds for the proof, not a player capacity or live save plan.
There is no live user path, recovery, Office, QC, privacy, delivery or
payout. Cooperating local process atomicity is not an fsync/power-loss or
hostile-writer guarantee.

```sh
godot --headless --path game --script res://tests/hist_01_lifecycle_two_batch_smoke.gd
```

Actual native readbacks and operating-system writer/kill/denial
interventions are separate local evidence, not part of this headless test.
