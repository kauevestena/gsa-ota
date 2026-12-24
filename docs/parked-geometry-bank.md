# Parked vehicle CPU geometry banks

The ordinary Depot Quarter uses two immutable data-only surface packets for the service pickup and parked panel van. The original procedural author scripts remain available on a cache miss, and ordinary custom/stock comparison builders still run them directly. The factory constructs fresh scene nodes, meshes, materials and collision shapes from exactly the existing arrays; it does not share mutable render or physics instances between entries. Pickup Compatibility UV2 padding, atlas bytes, wheel/contact geometry and all transforms are unchanged.

A source build checks the author, shared vehicle art and glass source SHA-256 before using the bank. The exported tokenized package checks the bank length, SHA-256, decompressed length, array types and exact vertex/index counts before decoding data. The producer and packet must also pass byte-for-byte regeneration in CI. Missing, stale or corrupt input falls back to procedural geometry, never a replacement model.

When changing any of the parked author geometry or shared vehicle/glass dependencies, regenerate the two banks with Godot 4.7.2:

```sh
godot --headless --path game --script "$PWD/tools/generate_parked_geometry.gd" -- \
  "$PWD/game/street/parked_pickup_samples.zst" "$PWD/game/street/parked_panelvan_samples.zst"
```

Update the source digests in `parked_sample_bank.gd` and author digests in `street_parked_factory.gd` using SHA-256 of the exact files. Update the matching packet size, digest, vertex/index counts in the factory from the generator output. Re-run the generator with `--verify-producer` into temporary files and compare both bytes to the checked-in banks. The normal keyboard-entry regression, native Compatibility comparison, and exact exported-package lazy-author guard must all pass. Visual art changes must independently verify ordinary gameplay views; updating the bank must not conceal a geometry change.

This reduces **cold scene construction**, not per-frame rendering work. Headless software measurements do not establish hardware FPS or human playability.
