# Working on Comforts (native Horizon mod, SDK format)

> **Build/test is hosted only:** use `ports/tools/gh-slice.sh` (`test/github-actions-<mod>`);
> the workflow runs fmt/clippy/test, package x2 + check/fits + e2e and uploads `hmod-package-<runid>`;
> `mirror` deploys the `.hmod`. Do not run local cargo/build/test/e2e; see `../_shared/github-actions-pipeline.md`.

This is a **flat SDK package** (mod API 0.2): `horizon-mod.toml` + `Cargo.toml` + `src/lib.rs`
(`impl mod_api::Hooks`) + `src/runtime.rs` (the pure rules and their tests) + `assets/` + `data/`.
Horizon retired the `.hnmod` container in the mod-API merge (#16941), so there is no
`compatibility.json`, `mixins/<id>/`, `horizon-mixin.toml`, plan/injection schema or
`rust-toolchain.toml` here, and none of them should be recreated. The retired tree is at
`../_shared/evidence/comforts/retired-hnmod-0.1.0/`.

- **Every rule lives in `src/runtime.rs`** (the pure engine, no game types): `src/lib.rs` only
  converts SDK types to theirs. New rule → a test in `runtime.rs`; new glue → a private fn and a
  test in `lib.rs`.

- The six sleep moments are `Hooks` methods (`can_player_sleep`, `player_bed_enter`,
  `player_bed_leave`, `player_deep_sleep`, `player_set_spawn`, `sleep_finished_time`); the config
  is the four config hooks. `sleep_finished_time` is contract **v2**: it writes
  `ClockAdjustment::Absolute`, not `new_time`.

- Only the API the SDK publishes: `cargo horizon-mod hooks <text>` finds the exact method; never
  guess a name, and record an API gap in `notes.md` instead of faking one.

- The delivered package is `comforts.hmod` **in the port root**, never in `target/`; the LGPL
  text and `LICENSE-NOTICE.md` travel inside it.

- Keep the port separate from Horizon and horizon-mixins; never modify the pin checkouts, never
  commit binaries, exported sources or Minecraft assets, and never put Mojang files in the tree.

- `python3 ports/tools/check-skills.py --notes ports/comforts` must stay green, and `notes.md`
  records every claim with its command and output.
