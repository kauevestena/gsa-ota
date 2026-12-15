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
