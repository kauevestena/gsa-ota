# HIST-01: story-state groundwork

Explore the Depot Quarter remains the default title action, and both practice
routes remain separate. Choose **Story briefing** from the title to read the
campaign premise and the first City Hall commission. **Scout Commerce
Street** opens a dedicated reconnaissance route. Roll east or west with A/D
or the arrow keys. W/S approach the original camera line or back away from
the façades. Stop alongside a numbered frontage and press Space to inspect
it. Esc
returns to the briefing. Re-entering restarts the visit counter.

While stopped in Scout, press `M` for a north-up route map. The circles show
the twenty authored frontages; the strip shows where the cart can stop.
The arrow indicates the actual lens heading, not a heading for the cart.
Use the left/right arrows to choose a frontage, Enter to pin its stop along
the lane and Delete to clear the pin. Press `M` or Esc to close the map.
A Scout pin lasts only for the current visit to Scout. It is separate from
a protected-photo revisit and does not inspect, photograph or credit a
frontage. The original [Tablet map](https://github.com/kauevestena/gsa/blob/bb4b6fc15fde66c893e6b1059a47b3425388e0f4/src/Gsa.Engine/World/SaoDatumTablet.cs#L1018-L1059) is the north-up reference, not a dependency.

Recon stays inside the existing paved strip. The cart is constrained between
its original line and 6 m south of it; the asphalt continues to 8.7 m south.
Backing off changes the optical centre's actual northing, not the camera's
focal length or capture rules. It uses all twenty
facade centres and identifiers from the pinned [original Old Center region](https://github.com/kauevestena/gsa/blob/bb4b6fc15fde66c893e6b1059a47b3425388e0f4/content/regions/old-center.json),
translated from ENU into the local scene. The cart path, frontage visuals and
along-lane inspection window are OTA presentation, not scientific acceptance
criteria. Gimbalina perches on the early Scout cart, following the [original
cart presentation](https://github.com/kauevestena/gsa/blob/bb4b6fc15fde66c893e6b1059a47b3425388e0f4/src/Gsa.Engine/Visuals/GsaMeshBuilder.cs#L446-L471).
This is a visual companion only. Scout does not simulate her camera
stabilization, stress or recovery, and she is not in the survey images.
Recon visits are separate from images. This route does not save,
start a campaign, apply rewards or count practice toward story. The briefing follows the
[shared campaign premise](https://github.com/kauevestena/gsa-spec/blob/1e21a5f57071b81d783f5174d6fd3a98f7902bc6/specs/gameplay.md#campaign-premise).

The briefing attributes the coffee-and-contracts greeting to Dona Clara;
City Hall still commissions the job. The
[shared presentation handoff](https://github.com/kauevestena/gsa-spec/blob/d9a604bc8be9d4dd2ef8d8fb1e5e885e51b6ea2f/specs/progression.md#hist-01--commerce-street-facades--adaptation-handoff-proposed)
traces her proposal, preparation and delivery beats. This is a text excerpt
of her [original office greeting](https://github.com/kauevestena/gsa/blob/bb4b6fc15fde66c893e6b1059a47b3425388e0f4/src/Gsa.Missions/Campaign/Act1ClosureAndFullCampaignScripts.cs#L659-L662),
not a new scene or delivery interaction. The rack calibration reminder is
not shown because the current recon cart does not implement it.

`C` while stopped previews a simulated 640 × 360 image rendered from the
actual scene at the cart's 1.45 m mount. Press `T` to switch between level
and a +26° upward view of the upper frontage. This changes the optical
orientation, not the cart baseline, focal length or target. Press `Q`/`E`
while stopped to turn the lens west/east in 15° steps, from 15° west through
north to 15° east. The lens turns in place around the existing optical center,
including when pitched. The stored ENU axes describe the actual view; the
station, optics and intended frontage are unchanged. Turning toward a clipped
edge and taking a new shot can record more of the facade, but it does not
create a second camera station, parallax, calibration or quality credit.
This is a framing interaction for the existing simulation; the original
[camera geometry](https://github.com/kauevestena/gsa/blob/bb4b6fc15fde66c893e6b1059a47b3425388e0f4/src/Gsa.Core/Sensors/Camera/CameraMountEstimate.cs)
also treats the mounting transform separately from the body trajectory. The pose recorded
with each photo is also used to label it when reviewed. The sensor faces north
and keeps the chase HUD, cart and recon tags out of the image. Select `R` from the cart to
review the latest image, and Left/Right to browse older captures. In preview,
`C`, `R` or Esc returns to the cart without another shutter.

The session roll keeps up to 64 raw PNGs or 24 MiB of encoded pixels, whichever
limit is reached first. Every successful shutter, including a retake, appends a
distinct ordered capture ID. Full rolls refuse new shots without eviction or
replacing any previous observation. The roll disappears on leaving the route.
Scouting, taking photos and reading the cart roll do not write to disk.

The versioned record pairs the rendered PNG with pinhole intrinsics in pixels
(57° vertical FOV, no modeled distortion), the ideal ENU camera pose in metres,
camera axes, a monotonic session start and shutter time, a session-local capture
ID, SHA-256 of the image bytes, and the **intended** frontage ID. The pose is not a GNSS measurement and the ID is not feature detection.
For example, a cart at E500020 m, N7400000 m has an optic height U101.45 m;
frontage 01's source centre is 5 m forward and 0.45 m down, at about
pixel (320, 209.84) in the [shared camera convention](https://github.com/kauevestena/gsa-spec/blob/1e21a5f57071b81d783f5174d6fd3a98f7902bc6/specs/camera-conformance.md).
The pinned [original photo contract](https://github.com/kauevestena/gsa/blob/bb4b6fc15fde66c893e6b1059a47b3425388e0f4/content/contracts/facades.json)
requires 90% useful area on 2 m cells and all twenty specified features.
An upward view can include upper material clipped by a level frame; it does
not prove area coverage or create a second survey station. Valid-image
fraction, privacy, bundle format and coverage are not evaluated; a preview
cannot be delivered or paid. Canonical HIST-01 control/checkpoint coordinates
are not available in Old Center's target data; the neighboring sidewalk
contract's controls are not used here.

### Optional controls and independent check lesson

Choose **Try controls and an independent check** on the story briefing. This
standalone classroom example fits one East offset from two public controls,
then reveals a separate withheld check only when requested. The references
are the East components of the authored public
[`control_old_center_01` and `control_old_center_02`](https://github.com/kauevestena/gsa/blob/bb4b6fc15fde66c893e6b1059a47b3425388e0f4/game/world/tutorial-block.json#L1170-L1219),
not independent checkpoints. The measured values and both numbers for the
separate check are invented. The mean reference-minus-reading correction is
+1.00 m east. The held-out prediction remains 0.35 m west of its own reference
(predicted minus reference = −0.35 m); its numbers never enter the fit.

The [pinned shared classroom example](https://github.com/kauevestena/gsa-spec/blob/b93282fa7a9f3343c54a3dbfad35d8cb1b87eb40/specs/hist-01-control-lesson.md)
uses the same readings and distinguishes an alternate check reference from
the unchanged fit. The [shared handoff at 99dc502](https://github.com/kauevestena/gsa-spec/blob/99dc5020fab9f083a6dac724eed64a0e3e1c8ad1/specs/progression.md#hist-01--commerce-street-facades--adaptation-handoff-proposed)
keeps this teaching goal separate from the original live photo office. This
illustrates why a check must remain independent; it is not 3D adjustment,
a GNSS survey, a new live check mark, an accuracy gate, or a step the player
must pass to start recon or receive a payout. Nothing is saved.

### Provisional lower-façade framing

The [shared HIST-01 handoff at 99dc502](https://github.com/kauevestena/gsa-spec/blob/99dc5020fab9f083a6dac724eed64a0e3e1c8ad1/specs/progression.md#hist-01--commerce-street-facades--adaptation-handoff-proposed)
describes the original four 2 m cells on each 8 × 2 m south-facing strip.
OTA's 20 rendered walls are wider and vary in height. The versioned
`ota-commerce-south-strip-v1` reference puts an adapted 8 × 2 m strip
centrally on each actual drawn south wall (nominally N7400005.05 m), starting
at the *rendered sidewalk top* (nominally U100.12 m), not beneath the curb.
That makes 80 reference cells over 320 m². Wall-local trim belongs to its
surface; other opaque drawn boxes, including street lamps, can obstruct rays.

Each successful real shutter gets a temporary geometry receipt keyed to its
own raw capture ID. The ideal optical pose and calibration project the cell
centre and four corners; they must fit the frame. The centre and four inset
corner rays are tested against the actual opaque render-box bounds. The preview and cart's `R` review show framed candidates and their smallest
projected bounding-box side in pixels. This is the projection-size quantity
used by the [original capture grid](https://github.com/kauevestena/gsa/blob/bb4b6fc15fde66c893e6b1059a47b3425388e0f4/src/Gsa.Missions/Gameplay/CityPhotoCoverage.cs#L87-L105);
OTA does not adopt the original sensor's 16-pixel floor as a validity gate. For example,
recentering a clipped level shot can go from three to four candidates.
Backing off at the same off-centre stop can also recover a cell, but the
same cell spans fewer pixels in the farther view. A geometry-only reachability check found 60 candidate cells across all 20
IDs at legal stops 1.4 m west of centre, versus 80 at centred stops. That
check did not capture or qualify any photo. An upward photo can show real upper windows and report zero **lower strip**
candidates; it isn't a failed photograph.

The model does not detect features in pixels, estimate a navigation pose, or
evaluate image validity, exposure, privacy or bundle format. It grants no
quality-eligible cell or coverage credit. Visits and rejected shutters never
create a receipt. These separate receipts are not serialized in the original
raw PNG, the local protected copy, the practice saves or the campaign state.
They clear with the cart session.

Press `F` from the cart to inspect provisional lower-strip framing across the
current live roll, then `F` or Esc to go back. The summary takes the union of
whole candidate cells from successful shutters' temporary receipts. A retake
can add a newly framed cell but cannot add the same cell twice. The list shows
frontage groups with at least one candidate cell; it is not a list of
independently detected frontages or the intended targets of shutters. For the
[original area and frontage checks clarified by shared #26](https://github.com/kauevestena/gsa-spec/blob/6fbb5e2198336466813d4c9c09a2033d005ec730/specs/hist-01-image-coverage-conformance.md),
actual valid images are required and a center-only valid photo can document
a facade even without a complete cell. The framing summary does not apply
those gates or the distinct [shared #27 valid-photo fraction](https://github.com/kauevestena/gsa-spec/blob/b5b131043cde849015a3adbe936652ad8be3a462/specs/hist-01-review-image-conformance.md).
It neither reads protected copies nor saves a summary. Upper windows, visits
and intended target labels do not add cells.

### Simulated facade visibility

The live photo preview can show simulated facade IDs independently of the
intended frontage and the provisional lower-strip cells. Its source is
the labelled, actually rendered wall geometry, not recognition from RGB.
For each south-facing wall it projects the face center and four inset
points. The center must be in frame and at least three of the five rays must
be in frame and clear of other authored render boxes. Wall-local trim is
part of its wall. The distance limit is the existing 100 m forward projection
range. This adapts the original
[five-ray visibility evaluator](https://github.com/kauevestena/gsa/blob/bb4b6fc15fde66c893e6b1059a47b3425388e0f4/src/Gsa.Core/Sensors/Camera/CameraVisibilityEvaluator.cs).
It does not reproduce the original camera's projected-size cutoff or
rolling-shutter model. An upward image can show a facade without any complete
lower-strip cells, and a wide image can include a neighbor that wasn't intended.

These geometric IDs are temporary, tied to the individual live shutter and
not persisted with raw images or protected copies. The original
[capture scheduler and city flow](https://github.com/kauevestena/gsa/blob/bb4b6fc15fde66c893e6b1059a47b3425388e0f4/src/Gsa.Engine/World/SaoDatumCityScene.cs#L1763-L1785)
only credit features after the camera quality verdict. This preview does not
supply a verdict or approve an observed frontage, area, privacy or delivery.

### Compare two optical centers

In a live photo preview, press `P` to set that photo as a reference. Browse
to a different capture and press `P` to compare the two rendered images and
their optical-center separation. East, north and up are shown as the
compared photo's ideal ENU origin minus the reference origin. `P` or Esc
returns from the comparison; `P` on the reference clears it. Returning to
the cart clears the reference and the comparison never reads protected
batches.

Two photos with different framing can come from the exact same station.
A new station changes the ENU baseline; this alone proves neither matching
features nor useful parallax. The [original two-image exercise](https://github.com/kauevestena/gsa/blob/bb4b6fc15fde66c893e6b1059a47b3425388e0f4/specs/features/F04-cameras/spec.md#L41-L48)
distinguishes displaced and degenerate pairs. The [shared ray contract](https://github.com/kauevestena/gsa-spec/blob/1e21a5f57071b81d783f5174d6fd3a98f7902bc6/specs/camera-conformance.md)
needs corresponding forward rays as well as the two origins for
triangulation. This display uses existing simulated origins, not GNSS,
does not triangulate and adds no new requirement to the original image job.
Nothing is written or scored.

### Stop at the Office curb

Continue east on the already paved Commerce Street runout to the marked
Office entrance, then stop and press Space. If you have a verified protected
copy, this opens the existing gallery and its `K` input tray. If none is
readable, the curb tells you how to protect the live roll first with `U`.
You can still use `O` elsewhere to browse all copies, including unreadable
ones. The curb does not offload automatically, accept a contract, record a
visit or start processing or delivery.

The entrance marker is placed at the
[original public Office entrance](https://github.com/kauevestena/gsa/blob/bb4b6fc15fde66c893e6b1059a47b3425388e0f4/game/world/tutorial-block.json#L1120-L1143)
(E500232 m, N7400005 m, U101.5 m); it does not enter the raw survey view.
The [live original curb condition](https://github.com/kauevestena/gsa/blob/bb4b6fc15fde66c893e6b1059a47b3425388e0f4/src/Gsa.Engine/World/CityStreetInteractions.cs#L617-L618)
uses a horizontal 5.5 m radius about E500232 m, N7400003.5 m. The cart's
existing lane reaches local x=232 m at this entrance; there is no change to
the setback or west limit. The [original live Office handler](https://github.com/kauevestena/gsa/blob/bb4b6fc15fde66c893e6b1059a47b3425388e0f4/src/Gsa.Engine/World/CityStreetInteractions.cs#L686-L719)
distinguishes entry from offload and some later processing actions; this
adapts only the protected review entrance.

On a fresh cart route, before inspecting, capturing or creating local
custody, the same stopped Space interaction opens Dona Clara’s read-only
City Hall proposal. Enter or Esc returns to the same curb without accepting
a contract, requiring practice, saving or creating a review. The original
[HIST-01 proposal](https://github.com/kauevestena/gsa/blob/bb4b6fc15fde66c893e6b1059a47b3425388e0f4/content/missions/HIST-01.json#L19-L28)
is tied to opening the board; in the original live city an inactive visit to
the [Office door](https://github.com/kauevestena/gsa/blob/bb4b6fc15fde66c893e6b1059a47b3425388e0f4/src/Gsa.Engine/World/CityStreetInteractions.cs#L711-L719)
opens the [Contracts tab](https://github.com/kauevestena/gsa/blob/bb4b6fc15fde66c893e6b1059a47b3425388e0f4/src/Gsa.Engine/World/SaoDatumTablet.cs#L109-L115).
The [shared presentation](https://github.com/kauevestena/gsa-spec/blob/d9a604bc8be9d4dd2ef8d8fb1e5e885e51b6ea2f/specs/progression.md#hist-01--commerce-street-facades--adaptation-handoff-proposed)
names Dona Clara as speaker and City Hall as client. An existing unreadable
vault is not a fresh visit and cannot summon the proposal or validate a copy.

### Verified local copies

Press `U` at a stop to protect a snapshot of the current roll. Press `O` to
review verified copies; Up/Down selects a batch and Left/Right browses its
photos. A new cart session starts with an empty roll; the independent local
evidence view can still reopen protected copies. Viewing does not move or
modify evidence. Capturing a retake leaves the original record intact.

This is an OTA adaptation of the original
[batch custody boundary](https://github.com/kauevestena/gsa/blob/bb4b6fc15fde66c893e6b1059a47b3425388e0f4/src/Gsa.Missions/Persistence/BatchCustodyStore.cs)
and the shared separation between raw observations, processing and delivery.
A copy includes the original PNG bytes, capture IDs, calibration and metadata
in a versioned checksummed payload. It is staged and read back in a dedicated
local directory before publication by rename. The same whole roll is
idempotent; a changed roll needs a new slot. No copy is overwritten or
evicted. The vault holds eight copies of at most 25 MiB each, plus at most one
staging copy of that size. The volatile roll is unchanged on failure. An
interrupted staging area is not a protected copy; earlier verified copies
remain available even if new writes are blocked.

“Protected” means a checksum-verified local copy, not encryption, remote
backup, QC approval, a shared delivery bundle or completion. The store never
writes a Depot practice save or the campaign settlement slot. As with other
local files, simultaneous storage failure or deletion can lose the copies.

#### Temporary review list

The protected desk starts with all verified photos in the review list. In
the photo view, press `S` to exclude or re-include the photo you are looking
at. Each protected copy has its own temporary list, keyed by verified copy
digest and capture ID; switching copies does not carry choices over. Closing
the desk clears choices, and reopening starts with all included. Unreadable
copies cannot be selected. Switching to the RGB diagnostic does not make or
change a review decision.

As in the original [Office input selection](https://github.com/kauevestena/gsa/blob/bb4b6fc15fde66c893e6b1059a47b3425388e0f4/src/Gsa.Engine/World/CityContractDelivery.cs#L282-L301),
the list is derived from protected records and does not edit them. Here,
included/excluded are manual review choices, not valid/rejected verdicts.
The [shared reviewed-image fraction fixture](https://github.com/kauevestena/gsa-spec/blob/b5b131043cde849015a3adbe936652ad8be3a462/specs/hist-01-review-image-conformance.md)
uses unique selected IDs and an 80% threshold only *after* trusted capture
verdicts exist. OTA does not infer those verdicts, compute the fraction,
prune by RGB or promote a list to coverage, privacy approval or delivery.

#### Optional pixel readout

Press `I` while reviewing a protected photo to measure that verified PNG's
encoded RGB8 values. The readout shows each channel's minimum and maximum,
counts exact black and white triplets, and counts pixels with any channel at
code 255. “Identical RGB triplets” describes encoded bytes only. The panel
is off by default; moving to another photo or copy discards it rather than
scanning in the background. Unavailable or non-opaque data produces no
readout. Viewing these values never alters the protected copy.

This is not sensor clipping, exposure, blur, lens obstruction, or a valid-photo
assessment. Original GSA's [frame quality routine](https://github.com/kauevestena/gsa/blob/bb4b6fc15fde66c893e6b1059a47b3425388e0f4/src/Gsa.Core/Sensors/Camera/CameraExposureMetrics.cs)
combines simulated environment and motion with visible features; the
[shared office fixture](https://github.com/kauevestena/gsa-spec/blob/6fbb5e2198336466813d4c9c09a2033d005ec730/specs/hist-01-image-coverage-conformance.md)
starts after photo eligibility has already been determined. This readout
does not set or infer any of those decisions, or qualify a geometric candidate.

`game/campaign/hist_01.gd` owns an independent versioned story save. The story
owner must hold one live service per slot and use a dedicated campaign path, not
a Depot or street save. An unset product validator fails closed. A future story
product service must validate its own accepted facade deliverable; the replay's
approval bit is a test substitute, not a gameplay input. Practice settlements
cannot advance this campaign.

Fresh Ordinary and Calm slots can start HIST-01 without prerequisites. A valid
delivery commits 400 Coords, 100 XP, 2 reputation and access to HIST-02 as a
single transition; it never unlocks a bicycle. An uncommitted write does not
change state. A repeated delivery after re-opening the slot cannot pay twice.

Run `bash tools/verify.sh ../gsa-spec` with the exact shared checkout named in
`SPEC_REVISION`. The shared replay exercises the native story service and
temporary on-disk saves for both variants. Evidence goes to
`evidence/progression-results.json`. This is story-state evidence only, not
scientific product validation or native gameplay acceptance.


### Temporary mask preview

In a verified protected simulated photo, press `M` to choose a rectangle.
Arrow keys move the cursor by 8 source pixels or by 1 with Shift. Enter
sets the first corner; a second Enter explicitly previews a mask through
both selected pixels. Coordinates are zero-based from the top left. `M` or
Esc restores the original; `O` discards the draft and returns to the cart.

This is a local full-resolution adaptation of the [original Office derivative
boundary](https://github.com/kauevestena/gsa/blob/bb4b6fc15fde66c893e6b1059a47b3425388e0f4/specs/features/F07-escritorio/spec.md#L25-L51)
and the [shared authorized-thumbnail example](https://github.com/kauevestena/gsa-spec/blob/b0a3983c4e05ca518992d9c3adabcffdf93c89b2/specs/hist-01-thumbnail-mask-conformance.md).
Only the chosen rectangle is filled with RGB (32, 32, 32) in a temporary
derivative. It uses native image pixels, not legacy thumbnail scaling.
No regions are detected or taken from capture flags; the preview adds no
privacy verdict, applies no QC, writes nothing and cannot be exported.

### Protected review status

Press `J` in the protected gallery's photo view to see the current copy's
checksum and number of selected photos. Up/Down switches copies and refreshes
the entire panel; `J` or Esc returns to the photo, and `O` returns to the cart.
An unreadable copy has no verified selection; a readable copy can have zero
photos selected. The panel changes neither case.

The [shared same-revision review rules](https://github.com/kauevestena/gsa-spec/blob/2005143c5a61e0c5e2b2844b2952487e072bb31c/specs/hist-01-photographic-review-conformance.md)
derive the valid-photo fraction, required facade observations and useful
area from the same protected selection. OTA does not assess those three
checks, privacy or the derived submission format in this panel. A temporary
mask, local checksum, RGB readout or live framing candidate is not a verdict.
No report, product, archive change or delivery is created.

### Manual revisit pin

From a readable protected photo in the gallery, press `B` to pin its
**intended** frontage. This is your manual choice regardless of whether the
photo is included in the review list. Close the gallery to see the stop,
source copy and photo, and along-street direction/distance on the cart HUD.
The notice says “alongside” in the existing inspection window; it does not
record a visit or take a photo. Press `B` on the cart to clear the pin. Another
pinned photo replaces it, and leaving the cart route clears it.

This is practical preparation in the spirit of the original
[recollection guidance](https://github.com/kauevestena/gsa/blob/bb4b6fc15fde66c893e6b1059a47b3425388e0f4/specs/features/F06-contratos-cq/spec.md#L25-L41),
not the original [quality-based diagnosis](https://github.com/kauevestena/gsa/blob/bb4b6fc15fde66c893e6b1059a47b3425388e0f4/src/Gsa.Engine/World/CityContractDelivery.cs#L352-L373).
A pin means neither the photo failed nor the facade was observed. It does not
auto-drive the cart, change review selection, or write to custody or saves.

### Prepare selected Office inputs

From the protected gallery's raw photo view, press `K` to preview the inputs
for the current copy. The temporary tray shows exactly that copy's manually
included photos. Arrows move through the selected subset (four thumbnails
per page); Enter opens that exact source photo in the gallery. `K` or Esc
discards the tray, and `O` returns to the cart. Reopening uses the updated
manual selection. An unreadable copy or an empty selection provides no source
photo to open. A thumbnail that cannot be decoded keeps its place and is
marked unavailable rather than quietly removed.

The [original Office](https://github.com/kauevestena/gsa/blob/bb4b6fc15fde66c893e6b1059a47b3425388e0f4/src/Gsa.Engine/World/CityContractDelivery.cs#L282-L301)
chooses protected samples for its processing recipe. In keeping with the
[shared same-selection rule](https://github.com/kauevestena/gsa-spec/blob/2005143c5a61e0c5e2b2844b2952487e072bb31c/specs/hist-01-photographic-review-conformance.md),
this tray cannot mix copies, even when they display identical capture IDs.
These are unmodified source images resized for temporary display. There is
no job, export, masked product, quality check or delivery, and nothing is
written.

### Keep or cancel one temporary Office mask draft

Use Space at the physical Office curb to open the verified gallery. For one
included photo, open `M`, choose both corners, then press `V` to keep that
rectangle for this Office review. The `K` tray marks that one derived
thumbnail **MASK DRAFT**. Enter still opens the exact immutable raw photo.
Backspace in the gallery cancels the draft. A new retained rectangle replaces
the old one; switching copies, changing the review selection, or closing
the gallery cancels it. The ordinary `O` shortcut does not keep drafts.

The draft is bound to the verified copy checksum, capture ID, raw PNG checksum
and exact current selection. The thumbnail is redrawn on demand from the
unchanged source and the manually retained rectangle. There is no detector,
approval of privacy, approved product, submission, export or storage write.
This adapts the [original Office derivative boundary](https://github.com/kauevestena/gsa/blob/bb4b6fc15fde66c893e6b1059a47b3425388e0f4/specs/features/F07-escritorio/spec.md#L8-L32)
without creating its processing job or product.

The regional notes also provide a read-only Great Survey (HIST-11) reference, following the [shared finale progression](https://github.com/kauevestena/gsa-spec/blob/d40ce1cabfc43023ac027b055df7441b6410831f/specs/progression.md#hist-11--the-great-survey--finale-handoff), [sector delivery](https://github.com/kauevestena/gsa-spec/blob/d40ce1cabfc43023ac027b055df7441b6410831f/specs/hist-11-sector-delivery-conformance.md) and [composed cloud review](https://github.com/kauevestena/gsa-spec/blob/d40ce1cabfc43023ac027b055df7441b6410831f/specs/hist-11-sector-cloud-replay.md). Reading it does not change the save, world, rewards or unlock state.

The read-only Night of Rain (HIST-08) briefing preserves [Inspector Bia's original rainy-night survey and recovery instructions](https://github.com/kauevestena/gsa-spec/blob/0492d3ef14d2e65929db11041db465bb2602fb88/specs/progression.md#hist-08--night-of-rain--briefing-and-recovery-handoff). It is separate from the game's synthetic rain-filter conformance test and cannot change the weather or start a mission.
