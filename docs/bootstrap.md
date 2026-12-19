# GSA OTA development handoff

`kauevestena/gsa-ota` is the standalone Godot edition of GSA. Its highest development priority is to convey the look and feel of the original 2001 PlayStation 2 release of GTA III in the original setting of São Datum. The [look and feel spec](look-and-feel.md) defines the reference and mandatory interactive acceptance criteria. The first playable job is an MMS facade mapping contract. Portable GNSS/RTK is supporting training.

## Pin the development baseline

At the beginning of each increment, fetch the current default branches, check open PRs and read CI on the relevant commits. Record the exact comparison SHA for MTA and the fixture SHA for the shared spec in the OTA PR.

| Reference | Verified starting point on 2026-12-03 |
| --- | --- |
| Shared requirements and fixtures | `gsa-spec` at `562519754a7126bbcb2d2af2b3d9575e4627abc4`. Includes control 0.1.0, camera kernel 0.2.0 and facade replay 0.3.0. [Requirements](https://github.com/kauevestena/gsa-spec/blob/562519754a7126bbcb2d2af2b3d9575e4627abc4/specs/mms.md) · [CI](https://github.com/kauevestena/gsa-spec/actions/runs/47122062739) |
| MTA behavior | `gsa-mta` at `593a5df12ead4aefbd185886e2d6d9227d8f16e1`. Includes the facade training HUD, recollection, switching lenses, and full vehicle attitude. [README and playtest procedures](https://github.com/kauevestena/gsa-mta/blob/593a5df12ead4aefbd185886e2d6d9227d8f16e1/README.md) · [CI](https://github.com/kauevestena/gsa-mta/actions/runs/47109692905) |
| Original GSA | Use the existing Three Facades training as a reference for the player workflow and scientific conventions. [Implementation](https://github.com/kauevestena/gsa/tree/ab7a620b5b3b36f842cc22016d9abe2a8a838aad) |
| OTA | Godot title and headless camera and facade checks have landed. The first playable block comes next. [Repository](https://github.com/kauevestena/gsa-ota) |

The shared fixture governs expected results. When a merged MTA change alters shared semantics, agree on the behavior in `gsa-spec` and pin the corresponding fixture revision in both adapters. MTA-specific keybindings, world geometry, multiplayer transport, account storage and advisory GTA visibility stay engine-specific. The pinned MTA CI covers Lua and simulated engine interactions. Actual MTA client playtesting remains pending.

## Review the Open Theft Auto candidate

Evaluate `mehulkapadia5/open-theft-auto` at `b37e7f3070501dd90353c250e9ad90dffdf4c8b2` as a candidate, consistent with decision D-04 in the shared spec. The pinned candidate declares Godot 4.7 and Forward+. Confirm the intended upstream before adopting it. In a disposable checkout, identify the actual Godot version and dependencies, run a headless import, boot the project, and verify that a minimal driving scene can run without a GTA installation. Record the exact revision, version, commands and results. Inventory any code and asset considered for reuse, with its source, license, and attribution. The upstream lists an MIT project license and separate terms for individual assets. Use original placeholders wherever the needed material has unresolved provenance. Run this review alongside the first playable block. Reuse licensed standalone components that support the required street-level look and feel. Continue with the current Godot scaffold if the candidate is unsuitable or delays playable work. [Candidate](https://github.com/mehulkapadia5/open-theft-auto/tree/b37e7f3070501dd90353c250e9ad90dffdf4c8b2) · [Upstream license](https://github.com/mehulkapadia5/open-theft-auto/blob/b37e7f3070501dd90353c250e9ad90dffdf4c8b2/LICENSE) · [Shared decision D-04](https://github.com/kauevestena/gsa-spec/blob/562519754a7126bbcb2d2af2b3d9575e4627abc4/specs/decisions.md)

## Implementation order

| Increment | Deliverable | Acceptance |
| --- | --- | --- |
| Current foundation | Title boot, origin-relative ENU conversion, binary64 camera operations and the synthetic facade service. | Retain the [existing verification](../README.md#first-runnable-build) for shared camera Gate A and facade replay Gate B. |
| Next milestone · first playable block | Build a small original São Datum driving loop with third-person traversal. Integrate a mobile camera, manual capture, processing/QC, four-cell coverage diagrams, recollection and delivery in the same block. | Meet the [look and feel acceptance criteria](look-and-feel.md#acceptance-in-the-godot-build) in a normal launch and complete the playable facade contract through restart and one-time settlement. Both are required to accept the milestone. |
| MTA feature catch-up | Bring over the standard and wide calibrated lenses, handheld/bicycle/car teaching mounts, distance-triggered capture (2 m handheld/bicycle and 3 m car at the pinned baseline), and pitch/roll/yaw for vehicle cameras. Preserve each image's calibration and capture pose. | Verify mixed-lens reconstruction, distance trigger resets after a discontinuity, and coverage/QC after a banked or sloped pass. Compare equivalent outcomes with MTA. Record which checks exercised actual driving. |
| Shared acceptance follow-up | Run ordinary and calm variants with equivalent targets, science and settlement. Add the 0.1.0 control-survey adapter as separate supporting training work. | Record paired gameplay evidence for ordinary and calm. Track integrated navigation, calibration and LiDAR against their own shared requirements. |

Give the first playable block priority over broader map development and MTA feature catch-up. Protect the existing shared camera and facade checks as the build grows. Record the exact Godot version, comparison SHA for MTA and fixture revision in `SPEC_REVISION`.

Persist raw accepted observations, contract progress and the settlement ledger consistently. Reconstruction consumes measured pixels, estimated poses and calibration. Acquisition may use scene geometry to generate observations. Unknown or old metadata should stay unknown or use only a declared compatibility rule. Start with explicitly labelled ideal poses and synthetic imagery. Use full attitude in the catch-up increment and keep it distinct from future navigation estimates.

## Keep parity visible in every PR

Maintain a short table in the repository README or a linked parity page with shared requirement, MTA baseline SHA/PR, OTA status, automated evidence, and gameplay evidence. Update it when an MMS change lands in either engine. For OTA changes to world, camera, driving or presentation, link the visual review evidence as well. Flag fixture updates and behavior mismatches explicitly. Give each functional PR a requirement ID, a reproduced check, and a short field procedure where applicable.

For gameplay evidence record the commit, Godot build, platform, route, inputs, observed coverage and QC, and save/reload outcome. Write “pending” where an actual engine run or human playtest is still due. Keep all three test classes visible when applicable: shared numerical conformance, engine integration smoke, and interactive playtest.


## Regenerate the stock face shells

The checked-in `game/street/face_shells.zst` contains the exact procedural surface arrays for six stock cast appearances. With the pinned Godot build, run `godot --headless --path game --script ../tools/generate_face_shells.gd -- /absolute/path/to/face_shells.zst` from the repository root. If the procedural shape or pigments change, update the checked-in asset and the sizes and SHA-256 in `street_face.gd` together. The full verification regenerates the bank, checks its exact match and exercises custom and missing-bank fallback. The bank never replaces procedural generation for unlisted combinations.


The analogous stock lip-pose bank contains the neutral closed mouth and authored acknowledgment smiles for the depot cast. From the repository root, run `godot --headless --path game --script ../tools/generate_lip_poses.gd -- /absolute/path/to/lip_poses.zst` after changing the lip generator, preset cast or their colors. Update the bounds and SHA-256 in `street_human.gd` with the generated bank. The verifier compares regenerated data exactly and checks that missing, corrupt and unlisted samples still use the procedural path.


The six stock torso paint maps live in `game/street/torso_atlases.zst`. After changing torso painting or an authored palette, run `godot --headless --path game --script ../tools/generate_torso_atlases.gd -- /absolute/path/to/torso_atlases.zst` from the repository root and update the bank's sizes and SHA-256 in `street_wardrobe.gd`. Regeneration includes the complete mip chain. Unlisted palettes and unavailable bank data still use the procedural painter.


The stock traffic sedan, hatchback and delivery van, and the empty parked wagon, share the exact generated surface bank at `game/street/fleet_surfaces.zst`. After changing their bodywork or authored paint, run `godot --headless --path game --script ../tools/generate_fleet_surfaces.gd -- /absolute/path/to/fleet_surfaces.zst` from the repository root. Update the expected sizes and SHA-256 in `street_vehicle_art.gd` and the verifier's generation count. Each car still creates its own mesh and shader parameters; custom looks fall back to original procedural construction.


The stock blink and brow surfaces are stored at `game/street/brow_strokes.zst`. After changing the face shell geometry, eye spacing, or brow and blink paths, regenerate with `godot --headless --path game --script ../tools/generate_brow_strokes.gd -- /absolute/path/to/brow_strokes.zst` from the repository root. Update the sizes and SHA-256 in `street_human.gd` and the corresponding verifier receipt. The generator runs the procedural fitter, and the game only uses a saved row when its source triangles and fitting parameters match exactly. Unlisted or missing data still uses the procedural fitter.


The stock arm sample bank at `game/street/arm_samples.zst` stores five sleeve and six forearm surfaces. Regenerate after changing sleeves, hands, or skin weights: `godot --headless --path game --script ../tools/generate_arm_samples.gd -- /absolute/path/to/arm_samples.zst`. Update the sizes and SHA-256 in `street_human.gd` and the verifier receipt. Each actor still creates its own mesh, material, skin, and rig. Missing or corrupt data, custom inputs, and evicted samples use the original fitter.


The stock trousers bank at `game/street/trouser_samples.zst` stores two survey and five unmirrored civilian cuts. Regenerate after changing trouser fitting, cuffs or drape: `godot --headless --path game --script ../tools/generate_trouser_samples.gd -- /absolute/path/to/trouser_samples.zst`. Update the sizes and SHA-256 in `street_human.gd` and the verifier receipt. Civilian mirroring still uses the original UV path; custom, missing, corrupt or evicted data is rebuilt by the fitter.


The stock face probe index at `game/street/face_probe_index.zst` stores the original triangle bands and bounds for the six authored full heads. Regenerate after changing a face shell, its index width or its bounds guard: `godot --headless --path game --script ../tools/generate_face_probe_index.gd -- /absolute/path/to/face_probe_index.zst`. Update the packed and raw sizes, SHA-256 and verifier receipts. The bank requires exact ordered triangle bytes, keeps ray and column state per probe, shares the existing payload budget, and falls back to the original index builder for custom, changed or unavailable data.


The eye sample bank stores the original eyelid and iris pose arrays for six stock heads at `game/street/eye_samples.zst`. Regenerate after changing eye fitting, a stock face shell, its skin palette or the pupil travel positions: `godot --headless --path game --script ../tools/generate_eye_samples.gd -- /absolute/path/to/eye_samples.zst`. Update the sizes, SHA-256 in `street_human.gd`, and verifier receipts together. Only exact facial triangles, palette and fitting inputs may use a bank row; iris samples also require the original lid facets and pupil center. Each actor still creates independent meshes and shares no live pose state.


The stock street grain bank (`game/street/street_grain.zst`) stores the exact RGB8 texture and mip bytes for the existing 15 authored grain values. Regenerate it with `godot --headless --path game --script ../tools/generate_street_grain.gd -- /absolute/path/to/street_grain.zst` after changing the noise, palette, or authored grain levels. Update its checked size and digest alongside the asset. The verifier regenerates the bytes and the portable Linux smoke checks that the bank is present. Custom values and unavailable or corrupt assets keep the original procedural path.

## University sidewalk planning reference

From Story briefing, choose **Compare University sidewalk offers**. The fixed rows come from the shared [four original offer fixtures](https://github.com/kauevestena/gsa-spec/blob/3cd0d2c66d35892843be0c3cb24701ab06fde64e/fixtures/proc-calcadas-offers/0.1.0/offers.json) and their [source handoff](https://github.com/kauevestena/gsa-spec/blob/3cd0d2c66d35892843be0c3cb24701ab06fde64e/specs/proc-calcadas-offers.md). Loop A requires at least a bicycle; Loop B fits a handcart. Platform choices are hypothetical: the board checks the level in a teaching example, not fleet ownership, and it cannot accept a mission, write a save, issue a payment, or affect HIST-03. These source rows are pinned independently of the main conformance fixture revision.

The offline sidewalk camera-fit foundation uses the original streamed corridor and [pinned published controls and withheld checkpoints](https://github.com/kauevestena/gsa-spec/blob/e3566d37c54a8111849685f1282f4101468d86aa/fixtures/proc-calcadas-runtime-geometry/0.1.0/segments.json), independently of the general conformance pin. Three distinct known controls constrain a translation-only correction; withheld points do not affect the estimate. The Godot smoke covers all eight source rows and rejects weak, overlarge and inconsistent fits. It does not change Scout, enable a playable sidewalk contract, or settle triangulation-angle rules.

From that board, **Practise adjusting a handcart photo** opens an optional synthetic image of the original segment 05. With Tab and Space, choose the three published marks; Enter on **Adjust camera position** fits translation only. The independent curb point then reports image-space residual before and after the fit. This demonstration uses a fixed injected position offset and an ideal image; it is not a coordinate-accuracy estimate, a drivable route, or a University job. The existing MTA training grid remains separate (comparison baseline `5abb741dd2a0cc50de6bac65370643e9d1b27184`).

## Scout shutter presentation

The standalone windowed X11 Compatibility path can keep the last displayed Scout frame for one draw while the separate survey optic renders. It requires an unchanged view that has already drawn and restores the viewport's previous update policy immediately after the shutter. Other platforms, fullscreen, recently changed views and nonstandard viewport policies use the normal draw. The view retention does not replace or alter the raw capture, support receipt, optical pose, or preview.

## Ghost Construction Office practice

From **Story briefing → Regional landmarks**, open **Practise the Ghost Construction Office review**. Compare two surveys with the same aggregate coverage, then an Office-only batch with a protected field upload. The [original prepared-evidence reference](https://github.com/kauevestena/gsa-spec/blob/85da9f5dedb9186f243b72b9f3bd77125508299a/specs/hist-10-works-delivery-conformance.md) supplies the cases. The interface cannot start HIST-10, write campaign saves, issue payments or affect fleet eligibility.

The Ghost Construction numerical geometry in `game/science/port_works_geometry.gd`
uses the [original GSA worksite](https://github.com/kauevestena/gsa/blob/bb4b6fc15fde66c893e6b1059a47b3425388e0f4/src/Gsa.Core/World/PortWorksSurvey.cs)
and the [shared geometry fixtures](https://github.com/kauevestena/gsa-spec/tree/1c7573cab350d82a91e25497c2aaf70538a2f0d9/fixtures/hist-10-works-geometry/0.1.0)
without updating the main survey suite pin. Its tests cover directed station order,
first-wins ties, three-dimensional pad membership and lane limits. This reference
does not place a route, estimate a pose from ranges, or unlock a mission.

The companion `game/science/port_works_ranges.gd` replays the [original
range-only worksite positioning reference](https://github.com/kauevestena/gsa-spec/blob/1c7573cab350d82a91e25497c2aaf70538a2f0d9/specs/hist-10-works-range-reference.md).
Its test generates deterministic front and rear ranges separately from the Office
solve, which receives only the recorded station and ranges. This reference does
not georeference a live capture or place the worksite in OTA.

The isolated [Ghost Construction height panel reference](https://github.com/kauevestena/gsa-spec/blob/91223a37bd8d5b343373c1428c867d31c38420c1/specs/hist-10-works-office-panels-reference.md)
uses the original per-panel residuals and signed adjacent height differences.
The absolute review uses fully deduplicated points; the relative review needs
at least five distinct IDs in each panel before spatial deduplication. All six
shared numerical cases are exercised through the Godot test runner. The
calculator uses already eligible synthetic Office inputs. From the Office
practice choose **Compare height checks** to see why a common vertical shift
fails the absolute check, and why a panel with four returns leaves the
relative check unverified. This is not wired to live capture, acceptance, or progress. MTA comparison:
`7d21c8cf74e8b1591ecbb3019ef0e9fd83ddcb59` (Lua CI, not a client playtest).

## Geopédia survey notes

From **Story briefing → Read Geopédia**, use Previous/Next to read
the local coordinate frame, ellipsoidal versus orthometric heights, and
independent checkpoint notes in English or Portuguese. A fourth note compares
provisional field coverage and the separate Office area and facade gates, using
the unchanged prepared HIST-01 case (95% of cells, 19 of 20 facades). The [shared reference
and its pinned original sources](https://github.com/kauevestena/gsa-spec/blob/8b2135bd1b9e9e8f18b6c2bfccde8ae7e2c6e798/specs/geopedia-survey-reference.md)
supply the topics, two fictional points, and prepared coverage example. The teaching geoid is not an
input to live survey science. Comparison: MTA read-only Geopédia
[`fceba1a5`](https://github.com/kauevestena/gsa-mta/commit/fceba1a5c0fc3ec7d78454a7aeaf5ba6f63f8e5b);
the display order is shared ENU, not Godot's internal X/Y/Z. No mission,
reward, save, progression, or live control data changes.
