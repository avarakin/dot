# references/ — provenance & refresh

Snapshots copied into the `lg-g8-flowpilot` skill on **2026-12-29**.

## Sources

| file here | source | copied from |
|---|---|---|
| `COMMA_PORT.md` | `~/Projects/lg-g8-ubuntu/lg-g8-alphaplus/flowpilot_os/docs/COMMA_PORT.md` @ `flowpilot_os` tip `32500f3` | full port work log §1–§60 + msgq addenda |
| `POWER-BASELINE.md` | same dir | power/thermal measurements |
| `HANDOFF-820tm-UT.md` | same dir | UT bring-up handoff |
| `PORT-NOTES-820tm.md` | same dir | UT port status notes |
| `LEGACY-AGNOS.md` | the skill's own previous `SKILL.md` (AGNOS route), frontmatter stripped, legacy banner prepended | sunset AGNOS 18.2 / LM-G820UM1 documentation |

Deliberately **not** copied: `chroot-apt-history.txt`, `chroot-dpkg-manifest.txt`,
`venv-freeze.txt` (build manifests, not port docs — they stay in the repo).

## Refresh procedure

These are point-in-time snapshots. The live documents live in the `flowpilot_os` repo
(branch `flowpilot_os`) and keep growing (§-numbered work log). To refresh:

1. In `~/Projects/lg-g8-ubuntu/lg-g8-alphaplus/flowpilot_os`: make sure the branch is up to
   date and note the tip commit.
2. `cp docs/COMMA_PORT.md docs/POWER-BASELINE.md docs/HANDOFF-820tm-UT.md
   docs/PORT-NOTES-820tm.md <this dir>`
3. Update the source table above (date + tip commit).
4. If new operational facts change how the phone is operated, fold the deltas into
   `../SKILL.md` as well — the snapshots are the reference, the skill is the operating core.

`LEGACY-AGNOS.md` is frozen: the AGNOS route is sunset; it is only updated if the legacy
device is reworked.