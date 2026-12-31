# GSA OTA

Standalone Godot implementation of GSA, an educational game about Mobile Mapping Systems.

The original 2001 PlayStation 2 release of GTA III is the primary reference for the look and feel of GSA OTA, and achieving that presentation is the project's highest development priority. See the [look and feel spec](docs/look-and-feel.md) for what the first playable São Datum block must demonstrate and the [development handoff](docs/bootstrap.md) for the implementation order and shared MMS checks.

The original projection-card claim and Geopédia recovery rules have a [shared prepared fixture](https://github.com/kauevestena/gsa-spec/blob/b5646714c0afbfa241f876b4a36e8feec60708fd/specs/projection-card-unlocks.md). The Story catalog remains read-only; the engine applies these rules only in conformance tests until live pickups and persistence are independently validated.

The Geopédia privacy article includes the prepared shared selected-record examples (Spec #275): 20/26 usable with an unmasked rejected photo, explicitly pruned 20/20, unmasked retained 20/20, and all-rejected 0/26. The educational reference checks exactly the shared metadata fixture in both languages; it does not review real pixels, authorize masks or certify an Office delivery.


The [original Gimbalina recovery fixture](https://github.com/kauevestena/gsa-spec/blob/ae459228f2c90344ae68d5d858d4612293832c7d/specs/gimbalina-recovery.md) checks 21 prepared stress, corn, safe retreat, and Office recovery cases. It does not change live Scout behavior, Park Sprint, inventory, or camera motion.

The [original Blooper Album fixture](https://github.com/kauevestena/gsa-spec/blob/33e3fdad2a1bc8e9ef3c85b55e04f721f4246d74/specs/blooper-album.md) compares eleven prepared membership and replacement cases. It uses only IDs of already-masked thumbnails and does not capture, save or export images.

In **Story briefing**, choose **Commerce Street dialogue** for the [original City Hall commission](https://github.com/kauevestena/gsa-spec/blob/27203b7909239229b739f7b14f62b4d6f57eaa9e/fixtures/hist-01-original-voices/0.1.0/catalog.json). The [original title and contract summary](https://github.com/kauevestena/gsa-spec/blob/1ecbfd174659fb0dcddfa92ddd6108073e1217df/fixtures/hist-01-original-briefing/0.1.0/card.json) appear above the dialogue. Three lines in English and Portuguese cover the job, handcart setup and independent checks. This archive does not report inspection or delivery outcomes, write saves or change the Scout exercise. Choose **Original tutorial steps** for the [four bilingual instructions](https://github.com/kauevestena/gsa-spec/blob/8b59399b71592bf644f859052533a265806a4441/fixtures/hist-01-original-tutorial-labels/0.1.0/steps.json). They are guidance, not an actual review or delivery receipt.

## First runnable build

When you switch between two recently viewed protected photo copies, the Office can reuse successful PNG decode results for unchanged bytes. Each copy is still read and checked, the displayed original is decoded again, and the two entries share a 4 MiB limit. This never changes the photographs, masks, or review status.

**Full-city expansion (third playable increment):** Choose **Explore São Datum · Old Center** from the title (five Tabs after the focused Depot button). The separate 1,000 × 1,000 m Old Center preview follows the [original GSA avenue layout](https://github.com/kauevestena/gsa/blob/babe171a62490d7e338d924fbfa574ca68148340/src/Gsa.Engine/Visuals/GsaCityLandmarksBuilder.cs): correct 120 m avenue spacing, 13.5 m road width, seventeen clipped road strips, and metrical ENU origin. Its 303 provisional building envelopes stream in canonical 100 m sectors within 380 m; a 430 m unload margin avoids churn. Roads and ground collision stay resident. A cached pending list retains the original closest-sector selection and tie order, while five immutable wall colors are reused across streamed buildings. Provisional street art includes 64 intersection zebra-mark groups (2,816 individual stripes), visual curb trim and flank/rear windows batched with existing facade materials (52 initial buildings, 364 instead of 520 MeshInstances; all triangle attributes retained). No new collision or survey features are implied. City Hall's source anchor, plaza and columned portico join Central Park. The original sole Hall collider is preserved and the decorative plaza edge is clipped at the avenue curb so the E480 north/south route is actually driveable. A separate dense road-spawn check exercises 65 wanted and 58 populated sectors (216 initially loaded buildings) with a 1.18 km controlled return loop; CPU timing is diagnostic, not a hardware FPS promise. Explore on foot or board the same car with E; WASD, Space, R, and Esc retain their regular controls. No survey or career credit, traffic network, full landmark/collision parity, or city save is claimed yet. The existing Depot job remains unchanged. The layout records the original expanded 4 × 2 km reference envelope, four canonical region IDs, western districts and 50 source-derived physical road envelopes (not a validated traffic graph). Automated keyboard traversal retains the first 220 m drive, crosses into the northern half, returns by a parallel avenue, observes sector eviction and rebuild, then drives beyond the former eastern boundary before exiting and walking, and checks that previous user-data contents remain unchanged. The original viaduct site is reserved from provisional buildings pending genuine elevated road contact. This is a 1 km² Old Center exploration preview, not the completed 8 km² city.

The title opens onto a walkable and drivable São Datum block with a vehicle-mounted facade survey. The separate Depot practice yard teaches the same capture and quality-control loop with a camera cart. No GTA installation or external assets are needed. The Open Theft Auto candidate has not been adopted or evaluated in this increment.

For a standalone Linux x86_64 playtest, open an Actions run of **Linux playtest package**,
download `gsa-ota-linux-playtest`, and extract the inner `gsa-ota-linux-x86_64.tar.gz`.
From the extracted folder run `./gsa-ota.x86_64`. The bundle includes its revision,
Godot notices, and a checksum alongside the tarball. Maintainers can run the packaging
workflow manually to build a newer revision. CI boots the extracted title and street,
but this is not a substitute for playing the route.

Use the official **standard**, non-.NET Godot 4.7.2 build. To open the title, run `godot --path game`. Select **Practice yard · Ordinary** or **Practice yard · Calm** to accept or resume the same fixed-camera training job in separate save slots. The practice yard has no hazards in either profile. Select **Explore the Depot Quarter** for the original São Datum block. Use **WASD** to walk or drive, **E** to enter the survey car or exit at a stop, **Space** to brake, hold **R** to look behind the car, and **Esc** to return. Pedestrians use the sidewalks and ambient cars follow an outside lane around the block. In the car, press **F** to start or resume the street facade job, **C** to capture, **Q** for QC, and **Enter** to deliver. The route display shows the car heading, amber near marks and blue overview point. Stop at the amber near marks and then at the blue overview mark. The synthetic exposure uses the roof mount’s actual position with a declared ideal east-facing orientation. The street contract has its own save slot.

In the occupied Depot survey car, press **J** to cycle Radio Off → Geodesy FM → Multipath Radio → Carrier Wave → Off (the original three stations). **[** / **]** change independent music volume in 5% steps, initially 45%. An on-screen notice shows the station and whether a local track exists. The radio starts off, stops on exit and does not write survey or campaign saves. The parked/on-foot and other scenes have no radio controls. The original project-authored recordings Sunline Traverse, Echo Grid, and Blue Meridian ship with the game. To use your own appropriately licensed Ogg Vorbis recordings, place `geodesia.ogg`, `multicaminho.ogg` and/or `onda.ogg` (up to 32 MiB each) in the game's `user://radio/` directory (usually `~/.local/share/godot/app_userdata/GSA OTA/radio/` on Linux). A local file overrides the corresponding packaged recording. If no local file is supplied, use the packaged track; an unreadable or missing selected recording is silent. The personal files stay local and must be licensed for your use. Before distributing any recording, document its stable track ID, original station key, relative path, title, creator, rights basis, provenance, SHA-256, and measured duration in the shared soundtrack manifest; the three released recordings and their provenance are in `game/radio/manifest.json`, with original synthesis in `tools/compose_radio.py`. This does not turn the Orla Trópica archive into a station and does not change dialogue or vehicle effects.

In the Depot Quarter, open **Display settings** with **F8**. Use **Tab** and **Space** to toggle the **Daguerreotype Sepia Filter** and **Retro dithering** independently, and **F8** again to close. Both start off on each Street visit. These are [display-only effects](https://github.com/kauevestena/gsa-spec/blob/7c696d236c479a38f8a9e1a25c1d5d97cef1aef0/specs/daguerreotype.md): they leave the HUD, survey observations and rewards unchanged. Office photos and the postgame city point view are separate.

- Use **WASD** to roll the camera cart, **Space** for an image exposure and **Q** for quality control. The viewfinder marks the fixed north-facing sensor image.
- Stop and capture from each orange pad on the near line. Check which cells remain empty, then roll south to the blue overview pad and capture again.
- Press **Enter** to deliver after QC approves. **Esc** returns to the title; the slot restores saved observations and settlement, and the cart returns to the near line.

To reproduce the headless boot, both conformance gates and the input-driven Depot smoke:

```sh
git clone https://github.com/kauevestena/gsa-spec.git ../gsa-spec
git -C ../gsa-spec checkout --detach "$(cat SPEC_REVISION)"
python3 -m pip install -r ../gsa-spec/requirements.txt
bash tools/verify.sh ../gsa-spec
```

Set `GODOT` to the executable path if it is not on PATH. The evaluator reads the adapter's `evidence/camera-results.json` and checks all 17 shared cases; the game code and adapter do not read the expected answers. The runner also checks the origin-relative ENU-to-Godot conversion at large map coordinates.
The facade replay reads a separate reference file only for QC, writes `evidence/facade-results.json`, and checks 13 actions at nine probes. Its serialization check is a JSON round trip. The separate Depot smoke uses the title, keyboard mappings and actual save files under a disposable user-data directory. A second Godot process checks the restored settlement in each profile. A separate street test drives to all six survey viewpoints with keyboard input, checks that delivery is refused at 6/12 m², recollects to 12/12 m², and verifies after a process restart that the 400-Coords payment cannot be collected again. The GitHub Actions evidence includes on-foot and chase-camera stills, plus `street/review-route.mp4`: an uncut, sound-on run through the title, four street corners, and the survey through delivery. `street/review-route.log` identifies the build and timestamps. This is a scripted visual reference, not an interactive playtest; human handling and visual acceptance remain pending.

For a rendered performance diagnostic, use `GODOT=/path/to/godot bash tools/benchmark_native_depot.sh` from an X11 session (or wrap with `LIBGL_ALWAYS_SOFTWARE=1 xvfb-run -a` for a software-rendered comparison). It runs the keyboard-delivery route with isolated temporary saves, 960×540, fixed 60 Hz simulation and VSync disabled. The JSON profile reports sampled wall-clock rendered frame intervals (median/p95), excluding the first six intervals of each drive segment, and elapsed three-physics-frame key taps. The cold-entry section separately records Enter dispatch to Street attachment and first completed Street draw, E dispatch to first observed occupation and first occupied draw, plus simulated boarding ticks and whether the first Street draw overlaps the E tap. The first six adjacent intervals for each drive segment now have their own bounded maximum, including intervals crossing phase changes; the warm median/p95 is unchanged. A synthetic 140 ms cross-phase witness validates the meter without changing the game. These are viewport-completion and timing observations, not input-to-display latency. CI records the software-rendered baseline, not device FPS or a human playtest.

The Depot survey HUD reuses shaped lines when QC or delivery changes only the message. Its tests compare the card with a single native label at several sizes, including the original layout fallback for right-to-left or longer text. This reduces status-update work; it does not change the survey or target steady driving frame rate.

| Scope | MTA reference | OTA evidence |
| --- | --- | --- |
| HIST-07 Viaduct height form | [Original shared rules](https://github.com/kauevestena/gsa-spec/blob/0492d3ef14d2e65929db11041db465bb2602fb88/specs/progression.md#hist-07--viaduct-inspection--height-form-handoff) and [MTA briefing #154](https://github.com/kauevestena/gsa-mta/pull/154) | Story briefing → Regional landmarks → Viaduct height form. Enter both h and H using the original three controls; swapped heights call for form correction, not another drive. Nine shared checks, standalone exercise only, with no campaign save or reward. |
| HIST-07 Viaduct underside panels | [Shared panel cases](https://github.com/kauevestena/gsa-spec/blob/8d4143da01477474e1c6716236296cac812b3f41/specs/hist-07-underside-cloud.md#prepared-panel-probes) | Story briefing → Regional landmarks → Compare the viaduct underside panels. Compare absolute panel heights with adjacent differences for three playable prepared cases. Separate from the height form and live field inspection. |
| HIST-07 Viaduct underside coverage | [Original shared grid cases](https://github.com/kauevestena/gsa-spec/blob/8d4143da01477474e1c6716236296cac812b3f41/specs/hist-07-underside-cloud.md#prepared-grid-probes) and [MTA #156](https://github.com/kauevestena/gsa-mta/pull/156) | From the underside panels, choose **Next: compare underside coverage**. Compare equal totals with different coverage, and sufficient coverage with mean density just below 5 returns/m². Four prepared grid cases and eight edge checks; the exercise does not capture, grade or deliver a live cloud. |
| HIST-09 Serra repeatability | [MTA #110](https://github.com/kauevestena/gsa-mta/pull/110), main `406104eeb68dbf85550b0a6be7f14d3037c49bef` | Story briefing → Regional notes → Serra practice. Both pairs show the same 2 m shift; only one passes the 3D repeat test. Six shared numerical cases and scripted keyboard checks; standalone exercise only. |
| MMS-02 / camera Gate A: projection, rays and triangulation | `5902c76aacb48dd28774aa9d3c078663ad6262f7` tracks the shared camera fixture, with Lua 5.1/5.4 verification. | Same Gate A inputs and external evaluator, with a headless title boot. |
| Facade acquisition, QC, recollection and settlement (Gate B) | MTA uses real Lua services with simulated engine boundaries. | The headless shared replay reaches 6/12 m², rejects a blurred pass, recollects to 12/12 m² and preserves one 400-Coords payout across reload. |
| Actual play | Requires an interactive MTA client. | Depot survey is keyboard-playable; an automated Godot route exercises both profiles and game restart. Human playtest pending. |

### Old Center landmark occupation drill

From **Story briefing → Regional landmarks**, choose **Landmark drill**. Use Tab and Enter to predict which prepared attempts qualify, then compare the distance, hold and repeat-visit outcomes in English or Portuguese. It uses the [original shared occupation cases](https://github.com/kauevestena/gsa-spec/tree/3ec96dc625d52d1d200b89d0eb7a32114886d7b8/fixtures/survey-landmark-occupation/0.1.0). The drill does not mark a place on the map, collect or occupy a landmark, unlock a history entry, credit Coords, or change progress. MTA's prepared command is `/gsalandmarkdrill` on `72adb42f2142dd62f3279142a5dfd3f6cb2361c1`.

### Projection cards

From **Story briefing**, choose **Browse projection cards**. Previous and Next cycle through six original cards. Choose **Português** or **English** to change the language without changing cards. This [pinned shared reference](https://github.com/kauevestena/gsa-spec/blob/0561d28a1e606d7502e9708f30594ed0f656ab50/fixtures/projection-card-catalog/0.1.0/catalog.json) does not award a collectible, change any survey coordinate, or advance the campaign.


### Gimbalina recovery practice

In **Story briefing**, choose **Gimbalina recovery**. The corn, safe retreat, and Office examples use the original prepared rules. Select **Read original subtitle** to read [Gimbalina’s original reaction after a corn treat](https://github.com/kauevestena/gsa-spec/blob/9ef41b30436ba28278b02d07e44d73d0a7bff18a/fixtures/gimbalina-voice/0.1.0/cue.json). Switch to **Português** to read it in Portuguese. The Attitude and Bank tabs use eight original prepared Park Sprint cases: independent 5° head residuals, 45° compensation, stress, wrapped heading, bank recovery and bounded steering tilt. Nothing is saved and the practice does not change Scout or Park Sprint.

### Gimbalina’s Park Sprint preview

Open **Gimbalina’s Park Sprint** from Title for a separate bicycle practice.
Use **W/S** to pedal or reverse, **A/D** to steer, **Space** to brake,
**R** to retry and **Esc** to return to Title. Cross all five gates in
order. A finish requires Gimbalina’s head to stay within five degrees on
both axes on at least 95% of the timed samples.

The preview keeps your fastest qualifying bicycle time locally, separate
from campaign saves. It has no ambient traffic, contracts or Coords rewards.

The **Original fleet catalog** entry lists the original nine fleet paints, stickers and horns in English and Portuguese. Prices are for reference only; the catalog does not buy or equip items.

The City events and detours page directly before the fleet catalog replays four prepared route or expiry examples. It does not start events or close streets.

The **São Datum News** page presents the three original [São Datum News bulletins](https://github.com/kauevestena/gsa-spec/blob/d27e09708bda5f2af702ddaa523ad6a558cb6f38/specs/sao-datum-news.md) in English and Portuguese. It is a transcript, not a live broadcast or mission trigger.

In **Story → Read Geopédia**, click **Glossary (G)** or press G to read the [original 31 bilingual terminology entries](https://github.com/kauevestena/gsa-spec/blob/417a876f4224809d1b6415c5a541221f485927ae/fixtures/original-bilingual-glossary/0.1.0/glossary.csv). Navigate Previous/Next, switch language, and return to the current topic. The original Portuguese usage notes remain labelled in English. This is read-only terminology, not article unlocks or a new scientific gate.

The reusable [original territory score model](https://github.com/kauevestena/gsa-spec/blob/0e3e7653825d908e499fe9e9bad83d1b790ae6ea/fixtures/original-territory-score/0.1.0/trace.json) now exists as a detached Godot service. It matches all 17 semantic timing samples and validates invalid inputs without changing state. It is not connected to live territory placement, encounters or mission credit.

The detached [original territory zone catalog](https://github.com/kauevestena/gsa-spec/blob/0e3e7653825d908e499fe9e9bad83d1b790ae6ea/fixtures/original-territory-zones/0.1.0/catalog.json) preserves all 13 region-filtered inclusive bounds, 17 original probes and 104 boundary cases using double-precision ENU scalars. It does not infer a mapping into the Godot street or alter permissions, encounters, scores or missions.

The [original territory survey context](https://github.com/kauevestena/gsa-spec/blob/c6360775db49e81038dd83a814f2f2fe457f5853/fixtures/original-territory-survey-context/0.1.0/catalog.json) is a separate detached metadata lookup for 13 zones, 14 source benchmark references, and three nonzero fictional coordinate-offset vectors. This reference cannot modify observations or position, activate a disturbance, grant access, or approve survey quality.

The detached [original F16 countermeasure cases](https://github.com/kauevestena/gsa-spec/blob/0e7170f442f18c8e74a212d258672802d82e0bb4/fixtures/original-f16-countermeasures/0.1.0/cases.json) and [joined score trace](https://github.com/kauevestena/gsa-spec/blob/0e7170f442f18c8e74a212d258672802d82e0bb4/fixtures/original-territory-countermeasure-score/0.1.0/trace.json) compose the existing score tracker with fictional community and nonviolent attention rules. They are prepared reference cases only, not live encounters, access grants, purchases or changes to survey quality.

In **Story → Read Geopédia → Fictional factions**, choose **Read original Calm City protection** for the [original two-flag coordinator](https://github.com/kauevestena/gsa-spec/blob/f59dff84ebde3d58c23e66984b0ffe46a86c2837/specs/original-calm-policy.md). The bilingual prepared example computes independent protection flags, retained elapsed time and the cleared queue. It never changes live protection or a survey result.

In **Story → Read Geopédia**, choose **Previous** from the first page for the [original city LiDAR preview diagnostic](https://github.com/kauevestena/gsa-spec/blob/cd0e28f260317f8e15251ac35e2f8927906320d6/specs/original-lidar-preview-diagnostic.md). It separates scheduled primary rays from retained display points in English and Portuguese. No scanner runs, and no survey or save state changes.

In Geopédia, cycle to page 16 to read the [original historical survey marks article](https://github.com/kauevestena/gsa-spec/blob/108dfc07cf90380d946938ae8b6670bd6fa4e185/specs/geopedia-survey-reference.md#survey-marks-and-historical-geodesy--marcos-e-geodésia-histórica). It distinguishes the catalogue from a mark’s physical position, without recording an occupation or validating control.

In Geopédia, cycle to page 15 to read DJ Sol’s three [Orla Trópica FM transcripts](https://github.com/kauevestena/gsa-spec/blob/d55e69a762606776a8aab8288791c716dc52a6f5/specs/orla-tropica-radio.md). This is a fictional archive, not audio playback or a live forecast.

In **Story → Read Geopédia**, open **Geodesy FM** and choose **Read original broadcast** for [Professor Helena’s three original bilingual lines](https://github.com/kauevestena/gsa-spec/blob/831a809340c84a49c95b30358409a8b34c492c62/specs/gameplay.md#geodesy-fm--geodésia-fm). **Show field notes** brings back the existing explanations. This is text only and does not supply navigation observations.

The **Time synchronization** page in **Story → Read Geopédia** now has **Read original article**, separate from the existing two-speed example. It preserves the [original bilingual article](https://github.com/kauevestena/gsa-spec/blob/a44aa26e330d5090b0a3e291a6d861ad05a7655a/specs/geopedia-survey-reference.md#time-synchronization--sincronização-temporal) and does not calibrate equipment or change survey or campaign state.

From **Time synchronization**, open **Read trajectory drift article → Read original navigation map** for the [original city display reference](https://github.com/kauevestena/gsa-spec/blob/4e79cf1122fc8cfb3922fbbf661b3880f99adb97/specs/original-navigation-overlay.md). This explains the estimate, uncertainty axes and temporary trail but does not add a live overlay, start a sensor, change a save or certify a survey.

The **Camera mount history** page follows **Time synchronization**. It shows [the original rack move](https://github.com/kauevestena/gsa-spec/blob/c26dfd37a378e07adbd4a8c69e06caa20196fc5f/specs/mount-revision-reference.md) without opening a workshop or changing a live estimate. The 12-second capture keeps its original revision and the later 0.60 m mount discrepancy is not a survey RMSE.

For the original Accessible sidewalk dialogue, cycle to Geopédia page 20, **HIST-03 · Accessible sidewalk**. The English and Portuguese [shared briefing](https://github.com/kauevestena/gsa-spec/blob/e732f4a384a8160c3b67a8519e2f4e164f04f797/fixtures/hist-03-original-voices/0.1.0/catalog.json) gives Bia, Dona Clara and Arnaldo their original lines; this is not a playable mission, and its earned delivery dialogue and checkpoint coordinates are not shown. The optional University offer board is separate. Choose **Original contract summary** to read the [original bilingual title and summary](https://github.com/kauevestena/gsa-spec/blob/f1c7d67b4b9235498ff4aacc979e3c57bfb5b811/fixtures/hist-03-original-briefing/0.1.0/card.json) without accepting or advancing the contract.

In **Story → Read Geopédia**, cycle to page 14 to read [the original campaign voices](https://github.com/kauevestena/gsa-spec/blob/aae5800592fcef0e177ef2c4913d257b55d716ca/specs/gameplay.md#campaign-voices). Dona Clara, Arnaldo and Inspector Bia’s three bilingual lines are read-only.

In **Story → Avenue Traffic Signs**, choose **Read original dialogue** to read the [four original briefing lines](https://github.com/kauevestena/gsa-spec/blob/72038632c26c6b6d6deb0ebe5654f9cadc57287a/fixtures/hist-04-original-voices/0.1.0/catalog.json) in English or Portuguese. The existing field briefing is unchanged. The archive does not show the earned delivery line, change spacing checks, or grant vehicle ownership or campaign progress.

From **Story briefing → Read Geopédia → Camera mount history**, choose **Read DMI and zero-velocity article**. The [original bilingual reference](https://github.com/kauevestena/gsa-spec/blob/8c360b327918d65c30bf0da68dbd4a8d31b2cb48/fixtures/geopedia-dmi-zupt/0.1.0/catalog.json) distinguishes wheel-speed observation from a sensor-confirmed stop. Reading it never records a stop, changes tunnel rules, or approves a survey.

From **Rain and Camera Exposure**, **Read the original briefing** shows three [original bilingual storm-drain cues](https://github.com/kauevestena/gsa-spec/blob/ce6029dbe6cf89b38a48686592e7a643f8b880b0/fixtures/hist-02-original-voices/0.1.0/catalog.json). The gated Office correction and delivery are not previews, and the example clock resumes at the same step.

In the original navigation map reading, **Read how the estimate starts** opens the [shared original startup example](https://github.com/kauevestena/gsa-spec/blob/d1ced6a5fb94e9698e5e394b20a51bccc763395d/specs/original-navigation-initialization.md). It shows why the estimate needs a current heading and two observed GNSS positions, including the 1.00/1.01 s boundary. Reading it starts no sensors and changes no saves or RTK timing.

The Bus Corridor briefing under **Story → Regional landmark names** now uses the [original localized title and summary](https://github.com/kauevestena/gsa-spec/blob/718e6318e978d3dcec702bd02c8cf3fc760e6379/fixtures/hist-05-original-briefing/0.1.0/card.json). Switch between English and Portuguese without changing a save or unlocking the Kombi. The original lane layout remains a separate read-only view. The **Compare range and angle** worksheet follows the [shared synthetic three-view comparison](https://github.com/kauevestena/gsa-spec/blob/beb096d0e7163810bf01b3eee4f1dcf394ab038a/fixtures/hist-05-pair-range-lesson/0.1.0/cases.json). Predict which pair is closest to a held-out target, then reveal the errors. All pairs satisfy existing geometric bounds; a larger acute angle or zero ray separation does not guarantee lower position error. No mission gate changes.


From **Story → Geopédia**, choose **Previous** from the first page to read the [original bilingual boresight article](https://github.com/kauevestena/gsa-spec/blob/a67496d45a1c7f2421d1fb7e9790a15d34ca9869/fixtures/geopedia-boresight/0.1.0/catalog.json). This read-only reference does not run the workshop or apply a calibration.

On the **Camera mount history** page, open **Read DMI and zero-velocity article** and then **Read IMU and inertial navigation** for the [original bilingual reference](https://github.com/kauevestena/gsa-spec/blob/f1c7d67b4b9235498ff4aacc979e3c57bfb5b811/fixtures/geopedia-imu-ins/0.1.0/catalog.json). It explains the teaching filter without changing the game's calibration or result.

On **Sidewalk Width & Curb Height**, choose **Read RMSE and independent checks** for the [original bilingual reference](https://github.com/kauevestena/gsa-spec/blob/f1c7d67b4b9235498ff4aacc979e3c57bfb5b811/fixtures/geopedia-rmse/0.1.0/catalog.json). This reference does not run quality control; closing it returns to the example you were using.


From Story → Regional notes → **Practise the Ghost Construction review**, open **Read the original bilingual briefing** for the [English and Brazilian Portuguese source text](https://github.com/kauevestena/gsa-spec/blob/c7fc19c2e775f79f38b8b6d2b4f3fdfcd32ce7db/fixtures/hist-10-original-briefing/0.1.0/card.json). Reading does not start the job or unlock the van.

Open **The Great Survey** under Story → Regional notes to read the [original English and Brazilian Portuguese briefing](https://github.com/kauevestena/gsa-spec/blob/c58f4057e4431675cf60493db046200618d7de5a/fixtures/hist-11-original-briefing/0.1.0/card.json). The reference and practice panels do not start or complete the finale.

The optional Story → Regional notes → Coordinates archive shows the same original fictional landmark, projection-card and daily egg coordinate reference in English and Portuguese. It is not a world map, GPS/UTM coordinate list, pickup or campaign reward.

On the Story briefing, open **Original campaign backstory / História** for the original bilingual premise: Elias’s cartographic-engineering degree, inheritance, MMS van goal, outdated maps in São Datum, and surveying rather than combat. The page does not accept missions or change a save.

The Geopédia city-events article includes the original [detached lifecycle trace](https://github.com/kauevestena/gsa-spec/blob/586060edf34ca37eb4d28d535f8ca1f773dbf8cd/fixtures/original-city-event-lifecycle/0.1.0/trace.json): Calm City does not rearm threats in an already-calmed event when disabled, and stored pigeon clutter is not a measured error rate. The exercise does not start events, close streets or affect survey acceptance.
