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
