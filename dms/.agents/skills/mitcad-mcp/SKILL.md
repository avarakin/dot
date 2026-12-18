---
name: mitcad-mcp
description: >-
  Drive Mitcad CAD through the mitcad MCP server: model and edit designs,
  build sketches, place primitives on faces, set up CAM (machines, tools,
  setups, contour ops) and produce CNC G-code for a router. Use when the user
  asks to model, edit, or inspect a Mitcad design, or to generate CNC/G-code
  from one.
---

# mitcad-mcp — driving Mitcad through its MCP server

The `mitcad` MCP server (Mitcad AppImage `cli mcp --connect`) exposes
`model_reference`, `model_query`, `model_command`, `document_*`, and `ui_*`
tools. Everything below is hard-won: follow it and you avoid the refusals and
dead ends this skill was written to record.

## Tool conventions (read first)

- `model_query` / `model_command` take their payload as an **object**:
  `model_query({document, query: {query: "bodies", properties: true}})`,
  `model_command({document, command: {cmd: "add_feature", ...}, timeline: "none"})`.
- **`model_command` THROWS on refusal** — it does not return an error object.
  Wrap every call in try/catch and treat the thrown message as the refusal text
  (it usually names the missing field and points at `model_reference`).
- A `model_command` **array** of commands runs in order as **one undo step** and
  stops at the first refusal, undoing the entries before it. Batch dependent
  steps, but expect partial rollback.
- Results are JSON strings; parse and unwrap `result` when present.
- **Units:** JSON numbers are millimeters and radians. Write degrees as text
  (`"90 deg"`). A design in another length unit still reads mm numbers.

## `model_reference` is the source of truth

Never guess a schema — look it up first:

- `model_reference({})` — lists every command, query, feature type and guide.
- `model_reference({feature: "box"})` — a feature type's fields + example def
  (`extended: true` for the full prose).
- `model_reference({command: "cam_setup_add"})` — a command's JSON Schema.
- `model_reference({section: "CAM: setups, operations and machines"})` —
  section prose (stock, wcs, contour semantics…).
- `model_reference({guide: "references"})` — placement rules (datums, faces,
  edges, `at` vs `plane`).
- `model_reference({search: "contour"})` — fuzzy search across the reference.

## Sketches

- **Points, curves and texts share ONE id numbering.** `p1` then the next
  entity is `c2`, not `p2` — reusing a number under a different prefix is
  refused ("curves, points and texts share one numbering"). Use a single
  counter for all entity ids.
- Constraints and dimensions use **`k`-numbering** (`k1`, `k2`, …), separate
  from entity ids.
- Entity reference syntax: lines `"c5"`, points by id, regions
  `r{c5[c8,c6],c6[c5,c7],c7[c6,c8],c8[c7,c5]}`. Region ids **stay stable
  across coordinate edits** of the same curves — query `profiles` once and
  reuse the strings for CAM.
- `query: {query: "profiles", measures: false}` after adding a sketch returns
  its region ids.
- Keep sketches fully constrained and dimensioned (dimensions for sizes that
  matter, named parameters where a value repeats) until the sketch query's
  dof is 0, unless the user says otherwise.

## Primitives and placement

- `box` / `cylinder` / `cone` / `sphere` / `torus` via `add_feature`:
  `{"type": "box", "plane": ..., "corner": [u, v], "length": L, "width": W,
  "height": H, "operation": "new_body", "participants": []}`.
  Height runs along the plane normal (negative = against it). Sizes may be
  expressions or parameters (`"-L/2"`, `"d19"`) and become feature dimensions.
- `plane` accepts origin datums (`"xy"`, `"xz"`, `"yz"`, `"x"`, `"y"`, `"z"`,
  `"origin"`), a construction feature uid, or **a planar face of an existing
  body**: `{"face": "F3:side(c16[c15,c17])", "body": "F3.b0"}`. Get real face
  names from `model_query {query: "faces", body: "F3.b0", geometry: true}`.
- **Face-frame convention (verified empirically):** the frame origin is the
  projection of the *global* origin onto the face plane; the in-plane axes are
  right-handed around the outward normal, so their signs **vary per face**
  (e.g. right wall n=+X: u=+Y, v=+Z; left wall n=−X: u=+Y, v=−Z; top wall
  n=+Y: u=+X, v=−Z). Origin planes like `"yz"` have their own frames that may
  not match what you assume.
- **Never trust the convention blindly — probe it:** add a small test box
  (60×30×2) at corner `[0,0]` on the target face, read its bbox with
  `model_query {query: "bodies", properties: true, bbox: true}`, decode the
  axes, then `delete_feature` the test. This takes one batch and saves hours.
- Verify real geometry the same way: bbox + volume of every new body against
  the intended dimensions.

## Editing features

- `edit_feature` **replaces the whole definition** (same type) — resend every
  field, not just the changed one. `query: {query: "feature", uid: "F16"}`
  returns the current def (sizes may be parameter names like `d19`).
- `delete_feature {uid}` removes a feature (and its bodies).
- After coordinate edits, region ids in sketches stay valid (same curve ids),
  so CAM ops referencing `r{...}` keep working — regenerate toolpaths anyway.

## CAM chain recipe (verified end-to-end)

For cutting flat nested parts on a sheet router:

1. **Cut-layout sketch** on `"xy"`: one rectangle per part, nested with
   margin/spacing, placed clear of the 3D body. Query `profiles` for region
   ids.
2. **Stock body:** a `box` feature sized to the sheet, top face at the
   sketch plane (negative height), e.g. `corner:[100,0], length:702,
   width:134, height:-2`.
3. **Machine:** `cam_machine_put` with `machine: {id, machine: {name,
   controller: "linuxcnc", travel, spindle, max_feed, rapid_feed, rigidity}}`.
   **The spindle REQUIRES `nose_diameter` and `nose_length`** or the command
   is refused. (grbl also works for milling; Fanuc is lathe-only.)
4. **Tool:** `cam_tool_put {machine, tool: {number, name, diameter, flutes,
   shape: {kind: "flat"}, cutting: {feed, plunge_feed, spindle_rpm}}}`.
5. **Setup:** `cam_setup_add {setup: {name, machine, dialect: "linuxcnc",
   stock: {kind: "body", body: "F20.b0"},
   wcs: {origin: {kind: "stock", corner: "top_front_right"}}, safe_height}}`.
   Stock corners: `top|bottom` × `front|back` × `left|right`, plus
   `top_center`, `bottom_center`; default `bottom_center`. `wcs.origin` also
   accepts `{kind: "point", at: <point ref>}`.
6. **Operations:** `cam_operation_add {setup, operation: {name,
   inputs: [{kind: "region", region: "r{...}", sketch: "F19"}],
   kind: {type: "contour", side: "outside"}, tool: 1,
   depths: {top: 0, bottom: -2}}}`.
   **`side: "outside"` keeps the parts at nominal size** — the tool center
   path is the outline offset by the tool radius with rounded corners.
   (`"inside"` shrinks parts; `"on"` cuts the line itself.)
7. **Generate:** `cam_generate {setup}` → ops go `up_to_date`.
8. **Verify:** `model_query {query: "cam_toolpaths", setup}` — check each
   op's `bounds`, `cut_length`, and the move list before posting.

### CAM gotchas

- **`cam_setup_edit` wraps field changes under `changes`:**
  `{cmd: "cam_setup_edit", setup: 1, changes: {wcs: {...}}}` — top-level
  fields are refused ("unknown field `wcs`, expected `setup` or `changes`").
- **`cam_post` is NOT exposed to MCP** (the generate/setup/toolpath commands
  are, posting isn't). Two routes:
  - **Post by hand from `cam_toolpaths` moves** (worked reliably): rapid →
    `G0`, line → `G1 X.. Y.. Z.. F<move.feed>`, arc → `G2`/`G3` by `ccw`
    with **I/J = center − current point**; track the current point between
    moves; round to ~3 decimals; header `G17 G21 G40 G49 G80 G90`, `T1 M6`,
    `S<rpm> M3`, footer `M5 / G0 Z<safe> / M30`. Comments in parens per op.
  - Or have the user press **Post** in the Mitcad app (the setup and
    toolpaths are saved in the design) as a cross-check.
- Changing the WCS corner or the layout invalidates toolpaths — always
  `cam_generate` again and re-issue the G-code.

## Verification, rendering, UI

- Geometric checks: `model_query {query: "bodies", properties: true, bbox: true}`
  (uid, name, bbox, volume) and `{query: "document"}` (features, bodies,
  `modified`, `revision`).
- **`model_render` uses its own far camera** — thin/small features (2 mm lips
  on a 700 mm part) can be invisible even when correct. For close-ups use
  `ui_camera {document, eye, target, up}` then `ui_screenshot {max_size}`.
- `ui_bounds {of: "shown"}` confirms what the 3D view actually contains
  (count + bbox) — the cheapest "did it land" check.
- `ui_state` reports mode (idle/sketch/command/pick_plane) and open comments.

## Comments and hygiene

- **Read the user's pinned comments before other work:**
  `model_query {query: "comments", status: "open"}` (images via
  `comment_attachment`). Address one with
  `{cmd: "address_comment", id: "C3", resolution: "<what was done>"}` **in the
  same `model_command` array as the fix** so both undo together. Resolving is
  the user's call.
- **Save when done:** `document_save {document}`; confirm with
  `{query: "document"}` → `modified: false`.
- Design files live wherever the user keeps them (e.g.
  `~/Dropbox/CAD/Camper/SinkTop.mitcad`); companion G-code goes beside them.

## Workflow notes

- Plan before modeling: identify target faces (`faces` query), probe unknown
  frames with test boxes, batch the real features, verify by bbox/volume.
- When the user changes dimensions mid-job, re-query the feature defs before
  editing (`edit_feature` needs the full def), and remember downstream
  consumers (CAM layout, G-code) must be regenerated.
- If a command is refused, the error text names the missing field and the
  reference section — fix that field, don't retry verbatim.