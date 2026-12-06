# GSA OTA look and feel

The original 2001 PlayStation 2 release of GTA III is the primary reference for how GSA OTA looks and feels in motion. Strong resemblance to its early-2000s street-level presentation is OTA's highest development priority and a requirement for accepting the first playable block. The setting is São Datum, with original buildings, streets, characters, vehicles, interfaces and sound. The playable job is a Mobile Mapping Systems (MMS) facade survey.

Use the [original PlayStation 2 screenshot gallery](https://thegta.wiki/wiki/grand-theft-auto-iii/screenshots/) to align on street composition, asset treatment and atmosphere. For camera and driving review, identify gameplay footage from the same release and record the source and timecodes. Use public references for comparison and track the origin and redistribution terms of assets included in the build.

### Character readability target

Use the original PS2 **San Andreas** as the quality bar for the people, while retaining GTA III as the reference for the streets, lighting and camera. From the normal walking or driving view, the surveyor should be recognisable by field clothing, and residents by their silhouette, clothes and gait rather than just a recolour. Keep all characters and clothing artwork original. Use visibly different shoulder breadths, waistlines, and chest profiles, not just changes in height. Check different head silhouettes in front and profile, including the surveyor’s brim, the dock worker’s beanie, and varied hair shapes. A lineup checks close details; a normal-route recording and hands-on review check what actually reads at gameplay distance. Faces should blink briefly at different times, keeping the features attached in profile. Passing residents may give the on-foot surveyor a brief glance, without staring, looking through walls, or changing their route. A shoe should stay in place on the pavement while it carries weight, then visibly clear the ground on the next step. When standing still, the torso and shoulders should shift and breathe gently without sliding either shoe or moving the player’s camera. At the surveyor’s faster pace, show a clear running stride with synchronized footstep sounds; do not change the pace as part of presentation. Let the body turn around a supporting shoe while it can reach the pavement, then release into the next step without delaying the player’s input. Trouser fabric should bend continuously around the knee rather than exposing separate rigid mesh ends. Hands should read as relaxed palms with a thumb and tapered fingers, not as rectangular mittens. Both rolled and long sleeves should flex at the elbow and stay joined to the forearm at the cuff.

## First playable block

Start with one compact mixed-use block and a connected driving loop with at least one intersection, a side street or alley and a recognizable landmark. Enter from the title screen, walk to the survey car, drive the loop, and stop for several views of the target facade. If the art or driving falls short, keep the area small and improve it before expanding the map or doing broad MTA feature catch-up.

| Area | Required in the first block |
| --- | --- |
| Street composition | Close street walls, continuous sidewalks and distinct storefront and service entrances. Place streetlights, signs, utility fixtures and other props at a believable scale for the player and car. Include pedestrian and vehicle movement visible during a normal run. |
| Models and materials | Low-poly buildings, vehicles and pedestrians with readable silhouettes. Use low-resolution textures with deliberate grime, wear and facade detail. Sidewalk edges, asphalt, windows, shopfronts and masonry must read as different surfaces from behind the car. |
| Lighting and distance | Muted daylight, visible shadows and atmospheric falloff that softens the far end of the street while keeping nearby signs and markings readable. Establish this look in the default playable view. |
| Camera and locomotion | Third-person walking and driving views at street level. The driving camera follows low behind the car, settles behind it again after turns and keeps the car and road ahead readable. Entering and leaving the car returns control smoothly. Keep the surveyor visible in the seat through the tinted cabin glass when driving, with both hands following the wheel rather than floating in front of it. |
| Handling and feedback | Readable arcade acceleration, braking and steering with a sense of weight. The car can slow, corner and stop at survey viewpoints without fighting the camera. Engine, tire and street sounds respond to what is happening on screen. |
| HUD and job prompts | Use compact, original navigation and objective indicators that leave the street visible. Display capture and QC information when needed for the survey. |

## Acceptance in the Godot build

1. Record the commit, Godot version, platform, graphics preset and route. From a normal launch, capture an uncut clip that shows the title-to-street transition, walking, entering the survey car, taking an intersection, braking at the survey target and resuming the route. Include street-level stills from the on-foot and driving cameras.
2. Compare the clip and stills with the original-release references. Record a pass or rework for each table row, with a timestamp or still and a short reason. Review driving and camera response by playing the route in the actual build. All rows must pass to accept the first playable block.
3. Complete the same MMS job in the build. Accept the contract, capture from several viewpoints, process, inspect and fill a coverage gap, deliver, then restart and check that payment occurred once. Report this result alongside the automated MMS conformance results in the PR.

Use presentation settings for atmosphere and visual fidelity. Keep the scientific camera calibration, observation geometry, timing, coverage and QC governed by the shared MMS requirements.
