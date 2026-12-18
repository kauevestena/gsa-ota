# The Great Survey Office practice

Open **Story → Browse regional landmark names → Great Survey briefing → Practice the Office review**. Arnaldo's prepared evidence gives three different outcomes: four batches with no Serra upload, all four uploads with a failed Serra pavement profile, and four sectors passing both checks. The upload-radius exercise remains separate.

This comparison implements the [original sector gate](https://github.com/kauevestena/gsa/blob/bb4b6fc15fde66c893e6b1059a47b3425388e0f4/src/Gsa.Missions/Quality/FinalCityPavementQuality.cs#L9-L64) against the [shared prepared-evidence cases](https://github.com/kauevestena/gsa-spec/blob/fe87c234f6b1de23c2f9c560fdae06de394442b9/specs/hist-11-sector-delivery-conformance.md). Inputs contain prepared quality verdicts, not measured sensor returns. The practice cannot capture or upload a scan, write a save, approve delivery, complete the story, or award Coords.

The verifier computes all seven shared cases before reading the separate expected results. The previously exercised fixture paths and evaluators are unchanged at the new exact shared-spec revision.

In **Compare cloud coverage and mean density**, the ordinary 64 × 2.5 m example has 64 useful grid cells. The short north row has 1 m² per cell; the south row has 4 m² per cell. The [shared inputs](https://github.com/kauevestena/gsa-spec/blob/fe87c234f6b1de23c2f9c560fdae06de394442b9/fixtures/hist-11-sector-cloud-grid/0.1.0/inputs.json) distinguish 57/64 cells and a passing 20 returns/m² from 58/64 cells and a failing 19.99375 returns/m². The grid shows prepared cells, not lidar points from the player's vehicle.
