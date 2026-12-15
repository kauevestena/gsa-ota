# HIST-01: story-state groundwork

Explore the Depot Quarter remains the default title action, and both practice
routes remain separate. Choose **Story briefing** from the title to read the
campaign premise and the first City Hall commission. The briefing does not
start the story or create a save. The cart, field targets, cinematics, product
QC and playable HIST-01 route are not implemented. The briefing follows the
[shared campaign premise](https://github.com/kauevestena/gsa-spec/blob/1e21a5f57071b81d783f5174d6fd3a98f7902bc6/specs/gameplay.md#campaign-premise).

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
