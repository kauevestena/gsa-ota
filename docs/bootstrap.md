# GSA OTA development handoff

Start `kauevestena/gsa-ota` as the standalone Godot implementation of GSA. The first playable slice is an MMS facade mapping job. The player accepts the job, equips a mobile camera, surveys from several viewpoints, processes the observations, inspects QC, recollects gaps and delivers the product for payment. Portable GNSS/RTK is supporting training. Keep the title and gameplay focused on Mobile Mapping Systems.

## Pin the development baseline

At the beginning of each increment, fetch the current default branches, check open PRs and read CI on the relevant commits. Record the exact comparison SHA for MTA and the fixture SHA for the shared spec in the OTA PR.

| Reference | Verified starting point on 2026-12-03 |
| --- | --- |
| Shared requirements and fixtures | `gsa-spec` at `562519754a7126bbcb2d2af2b3d9575e4627abc4`. Includes control 0.1.0, camera kernel 0.2.0 and facade replay 0.3.0. [Requirements](https://github.com/kauevestena/gsa-spec/blob/562519754a7126bbcb2d2af2b3d9575e4627abc4/specs/mms.md) · [CI](https://github.com/kauevestena/gsa-spec/actions/runs/47122062739) |
| MTA behavior | `gsa-mta` at `593a5df12ead4aefbd185886e2d6d9227d8f16e1`. Includes the facade training HUD, recollection, switching lenses, and full vehicle attitude. [README and playtest procedures](https://github.com/kauevestena/gsa-mta/blob/593a5df12ead4aefbd185886e2d6d9227d8f16e1/README.md) · [CI](https://github.com/kauevestena/gsa-mta/actions/runs/47109692905) |
| Original GSA | Use the existing Three Facades training as a reference for the player workflow and scientific conventions. [Implementation](https://github.com/kauevestena/gsa/tree/ab7a620b5b3b36f842cc22016d9abe2a8a838aad) |
| OTA | Repository seeded with a README. This handoff defines the first implementation increment. [Repository](https://github.com/kauevestena/gsa-ota) |

The shared fixture governs expected results. When a merged MTA change alters shared semantics, agree on the behavior in `gsa-spec` and pin the corresponding fixture revision in both adapters. MTA-specific keybindings, world geometry, multiplayer transport, account storage and advisory GTA visibility stay engine-specific. The pinned MTA CI covers Lua and simulated engine interactions. Actual MTA client playtesting remains pending.

## Review the Open Theft Auto candidate

Evaluate `mehulkapadia5/open-theft-auto` at `b37e7f3070501dd90353c250e9ad90dffdf4c8b2` as a candidate, consistent with decision D-04 in the shared spec. The pinned candidate declares Godot 4.7 and Forward+. Confirm the intended upstream before adopting it. In a disposable checkout, identify the actual Godot version and dependencies, run a headless import, boot the project, and verify that a minimal driving scene can run without a GTA installation. Record the exact revision, version, commands and results. Inventory any code and asset considered for reuse, with its source, license, and attribution. The upstream lists an MIT project license and separate terms for individual assets. Use original placeholders wherever the needed material has unresolved provenance. Keep this review separate from the survey kernel so development can start while the candidate is being evaluated. [Candidate](https://github.com/mehulkapadia5/open-theft-auto/tree/b37e7f3070501dd90353c250e9ad90dffdf4c8b2) · [Upstream license](https://github.com/mehulkapadia5/open-theft-auto/blob/b37e7f3070501dd90353c250e9ad90dffdf4c8b2/LICENSE) · [Shared decision D-04](https://github.com/kauevestena/gsa-spec/blob/562519754a7126bbcb2d2af2b3d9575e4627abc4/specs/decisions.md)

## First implementation PR · Godot scaffold and camera conformance

1. Start a feature branch from the current default branch. Keep the first implementation PR scoped to the runnable scaffold and shared camera checks.
2. Create a plain Godot 4 project with a minimal original scene that boots. Pin the exact Godot build used locally and in CI. GDScript is the proposed default for the adapter. Keep the scientific code callable without any scene, renderer or input device.
3. Pin the shared spec in `SPEC_REVISION`. Implement datum/axis conversion and the Gate A operations `project`, `ray` and `triangulate`. Use right-handed east/north/up in metres and camera right/down/forward. Recommended boundary conversion to Godot is `(east, up, -north)` relative to the datum origin. Keep ENU and camera computations in binary64, for example using scalar floats or `PackedFloat64Array` in standard Godot builds. Subtract the datum origin before converting to engine vectors. Test large-coordinate recovery and sign conventions. [SCI-01/02](https://github.com/kauevestena/gsa-spec/blob/562519754a7126bbcb2d2af2b3d9575e4627abc4/specs/science.md)
4. Add a headless adapter that feeds the production camera code the 17 shared cases, emits the spec evidence envelope with `implementation: gsa-ota`, and invokes `python tools/check_camera.py --results` from the pinned spec checkout. Use the input digest required by the evaluator. CI should boot the scaffold, verify the pinned suite, run the adapter and retain its JSON results. Keep expected answers out of game and adapter code. [Gate A protocol](https://github.com/kauevestena/gsa-spec/blob/562519754a7126bbcb2d2af2b3d9575e4627abc4/specs/camera-conformance.md)

**First PR acceptance** requires a clean checkout that boots, all 17 Gate A cases passing on the pinned inputs in local headless execution and CI, and README commands that reproduce both checks. State the Open Theft Auto review status and the version of Godot used. A scene boot and numerical conformance are separate checks from a player completing a survey.

## Build up to the MTA baseline

| Increment | Deliverable | Acceptance |
| --- | --- | --- |
| Facade contract service | Synthetic capture, observation IDs and calibration, triangulation, independent QC, coverage union, and versioned save and settlement. Use production services in the replay and the game. | All nine probes in the 13-step Gate B replay pass. Close views yield 6/12 m², duplicate input and blur add nothing, recollection yields 12/12 m², and the ledger stays at 400 Coords after reload and repeat delivery. Check references stay in the evaluator. [Gate B protocol](https://github.com/kauevestena/gsa-spec/blob/562519754a7126bbcb2d2af2b3d9575e4627abc4/specs/facade-conformance.md) |
| First playable block | Title or normal entry point into a small standalone training area. Provide an affordable mobile platform, manual camera capture, processing/QC, four-cell coverage diagrams, recollection and delivery. Use original panels and simple scene geometry. | Run the actual Godot build. Accept the job, capture from multiple viewpoints, identify and fill a gap, deliver, restart, restore, and verify a single payment. Record the result and usability issues. |
| MTA feature catch-up | Bring over the standard and wide calibrated lenses, handheld/bicycle/car teaching mounts, distance-triggered capture (2 m handheld/bicycle and 3 m car at the pinned baseline), and pitch/roll/yaw for vehicle cameras. Preserve each image's calibration and capture pose. | Verify mixed-lens reconstruction, distance trigger resets after a discontinuity, and coverage/QC after a banked or sloped pass. Compare equivalent outcomes with MTA. Record which checks exercised actual driving. |
| Shared acceptance follow-up | Run ordinary and calm variants with equivalent targets, science and settlement. Add the 0.1.0 control-survey adapter as separate supporting training work. | Record paired gameplay evidence for ordinary and calm. Track integrated navigation, calibration and LiDAR against their own shared requirements. |

Persist raw accepted observations, contract progress and the settlement ledger consistently. Reconstruction consumes measured pixels, estimated poses and calibration. Acquisition may use scene geometry to generate observations. Unknown or old metadata should stay unknown or use only a declared compatibility rule. Start with explicitly labelled ideal poses and synthetic imagery. Use full attitude in the catch-up increment and keep it distinct from future navigation estimates.

## Keep parity visible in every PR

Maintain a short table in the repository README or a linked parity page with shared requirement, MTA baseline SHA/PR, OTA status, automated evidence, and gameplay evidence. Update it when an MMS change lands in either engine. Flag fixture updates and behavior mismatches explicitly. Give each functional PR a requirement ID, a reproduced check, and a short field procedure where applicable.

For gameplay evidence record the commit, Godot build, platform, route, inputs, observed coverage and QC, and save/reload outcome. Write “pending” where an actual engine run or human playtest is still due. Keep all three test classes visible when applicable: shared numerical conformance, engine integration smoke, and interactive playtest.
