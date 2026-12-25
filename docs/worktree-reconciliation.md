# Local worktree reconciliation

## C04 · integrated at b50bfc7

The 12 December post-merge audit in `evidence/whole-game/c04-merged-worktrees.json` passed. All 70 working copies were accounted for, including clean master, the integrated reef preview and the original 68 side heads. No accepted feature remained in another checkout. The two unaccepted alternatives and both import-only trees were preserved in place. The historical decisions and original file statuses below explain why each branch was retained. The preview checkout continues as `t3/interaction-c05` for work after this checkpoint.

## C03 original snapshot

12 December 2026, 09:45 CET. Baseline `master` at `c22e3faa53bc9089e6baae41b4900db7e547af30`. Snapshot taken before writing this ledger. Branches and working copies may advance afterward.

### Integration decision at the original snapshot

- **First, finish the in-progress master changes** listed below. Review the lighting, Tidal art and regression scripts together. Include the separate pacing and design documents in their own review. Rerun the focused suite, isolated export and playthrough against the resulting exact revision before selecting a build.
- **No outstanding accepted side-branch change was identified.** Of 68 side worktrees, four heads are ancestors of master, 54 have all their ahead patches represented, and ten require the semantic comparisons below. No side-worktree merge commits were omitted. The 98 ahead patch occurrences include 76 matches and 22 unmatched occurrences. Several pilots repeat the same work, so these are not PR counts.
- **Preserve every worktree.** Two side drafts are separate from accepted work. Two more report normalized import files. No staging, checkout, cleanup, engine runs, artifact promotion or publication was part of this audit. Ignored evidence, private takes and caches stay local and outside the dirty counts.

## Working copies with changes

The Git status snapshot includes tracked and non-ignored untracked files. Paths in this section are local to their respective worktree.

### Master

```text
 M game/scale/encore.gd
 M game/scale/ridge.gdshader
 M game/scale/rooms.gd
 M game/scale/stage_light.gdshaderinc
 M game/scale/tidal_passage.gd
 M scripts/verify-focused.ps1
 M verify/contract_halls.gd
?? assets/scale/tidal-whale.glb
?? assets/scale/tidal-whale.glb.import
?? docs/tour-priorities.md
?? game/scale/glass_light.gdshader
?? game/scale/glass_light.gdshader.uid
?? game/scale/marine_life.gd
?? game/scale/marine_life.gd.uid
?? game/scale/reef_school.gd
?? game/scale/reef_school.gd.uid
?? game/scale/whale_skin.gdshader
?? game/scale/whale_skin.gdshader.uid
?? scripts/blender/tidal_whale.py
?? scripts/tour-pacing.py
?? verify/focused/reef_checks.gd
?? verify/focused/reef_checks.gd.uid
```

### Side drafts

- **t3/stage-crew-bag-meter** has modified `ui/hud.gd` and `ui/tests/ui_harness.gd` plus untracked `ui/bag_plate.gd`. The draft draws Stage Crew Tape. Preserve it as an alternative. The integrated custom metallic HUD uses the separate meter and art system from `40810e4` and later revisions. Importing this draft would replace that layout.
- **t3/natural-confetti-mound** has modified `game/buried/dense_pilot.gd`, `game/buried/dense_pilot_view.gd`, `scripts/dense_pilot_audit.py` and `verify/focused/dense_pilot.gd`. This is a distinct unfinished 4.4 × 2.6 m lobed mound and feathered-cut experiment. Its exact draft is absent from master. Keep it isolated for a matched comparison with the accepted drift if that experiment resumes.
- **t3/consolidate-metallic-ui** reports 114 modified `.import` files and **t3/buried-paper-instancing-prototype** reports 124. For both, `git --no-optional-locks diff --quiet HEAD --` returned 0 and `git ls-files --eol` showed LF in index and files for those imports. No untracked or staged content to port. Leave normalization work to each owner.

## Semantic comparison for unmatched patches

| Key | Worktree change | Disposition at baseline |
| --- | --- | --- |
| A | `d70da2f` Compatibility IDs | Included by `bee210e` with the same packed IDs and decoder plus the integrated resting-pose flight API. Renderer readback follows in `935e0ff`. |
| B | `4839d1f` four-chunk fan settlement | Included by `4bdca8f`. All paths touched by this branch match at that integration. |
| C | `5ee7da3` packed walkthrough | Included by `3d0d030`. The only difference on touched paths is a trailing blank line in `docs/packed-pile.md`. |
| D | `c1e0807` relic and photo cues | Included by `876114b`. Both event calls remain in `game/main.gd`. Keep later HUD text and audio dispatch. |
| E | `f8abf9c`, `57690ae` metallic layout and wording | Carried forward by `fca40fb` and `0d8bdb1`. HUD and theme at that integration retain the fit fixes alongside newer shop audio and focus behavior. Subsequent custom HUD refinements supersede the original percent-tab implementation. |
| F | Opt-in floor-scale paper, dense pilots, 15.6× pitch and rolling drift | Combined in `a0d6f0a`. The packed shader and view match the floor-size prototype. The dense fixture retains the original footprint via an overridable function, adds drift audits and omits the rejected exposed-edge pose. The final drift model and pilot view match `290c10b`. Follow-ups `b596b94` and `c5490b6` retain the spacing experiment and measurement limits. Campaign bundles in `3bc037b` are separate. The local mound draft above remains outside this equivalence. |

## Complete head inventory

Reproduce with `git worktree list --porcelain`, `git --no-optional-locks -C <path> status --porcelain=v1 -uall` and `git cherry -v c22e3fa <head>`. Matched counts reflect Git patch equivalence. Unmatched IDs refer to the comparisons above. Each registered path uses one of these roots.

- P = `~/.t3/projects/`
- W = `~/.t3/worktrees/confetti-afterparty/`

| Branch | Path | Exact head | Dirty | Matched | Unmatched |
| --- | --- | --- | ---: | ---: | --- |
| master | P/confetti-afterparty | `c22e3faa53bc9089e6baae41b4900db7e547af30` | 22 | 0 | baseline |
| t3/earned-ember-tidal | P/confetti-earned-ember | `64b270845c2d5f3acde82129304114aebeda2250` | 0 | 0 | ancestor |
| t3/express-replay-dcc38c9 | P/confetti-express-replay-dcc38c9 | `9fa37d2920351a4d2f36239268a88e94cdfaf672` | 0 | 1 | — |
| t3/forge-aim-coverage | P/confetti-forge-aim-coverage | `f6b0233390a30ad96b620c64830fe3a27cff7d8d` | 0 | 1 | — |
| t3/neon-shock-iv-24000 | P/confetti-neon-iv-24000 | `de846ab518cfd804d5dabbbc9407c3de05cc36c5` | 0 | 0 | ancestor |
| t3/night-key-prompt-proof | P/confetti-night-key-prompt-proof | `ae9d0d1d94aa8a7b22a45668b375cab9baec802b` | 0 | 1 | — |
| t3/night-piston-check | P/confetti-night-piston-check | `170df4fe39bff1a7b669b49d6e6beb027643b5ef` | 0 | 1 | — |
| t3/orbital-passage | P/confetti-orbital-passage | `4a9a6afb5f44488f3e4a78946fe70341c8b67952` | 0 | 1 | — |
| t3/night-piston-sound-2feab7c | P/confetti-piston-sound-2feab7c | `fac33d0b4ef7c4077cd6411cd4b5d42bfa7eafed` | 0 | 2 | — |
| t3/night-key-notice-dcc38c9 | W/night-key-notice-dcc38c9 | `1514f4986a0b29ca45fa288bfaadcc31e7579b59` | 0 | 1 | — |
| t3/night-piston-2feab7c | W/night-piston-2feab7c | `4d4f83f1c09bc0b2a68b629e60c5c11c27ebbea2` | 0 | 3 | — |
| t3/seal-contrast-488ba9b | W/seal-contrast-488ba9b | `cc4387ea9118a1f79595826f2376e7b8890fdafe` | 0 | 1 | — |
| t3/offline-foley-bank | W/t3-0056983a-5bce2b1e48a080cd | `d22bc7ff00f7998fbacf31be5142674ce12cea94` | 0 | 1 | — |
| t3/fix-packed-pile-half-float-ids | W/t3-02f8301e-7c55878b3b4409b6 | `d70da2f783dcfb11ace8b696e860269e9f1b192f` | 0 | 0 | A `d70da2f` |
| t3/packaged-benchmark-entry | W/t3-06855d29-3ec355e001e90604 | `b91b44bbef66c9a4535bbb7ed97c89bf663f1dc2` | 0 | 2 | — |
| t3/bound-fan-flight-arcs | W/t3-1086b051-a924176c22e5ad97 | `bf3a5d8689da6d8342a81f57fdbffab3a93a4fa5` | 0 | 1 | — |
| t3/author-lobby-dancefloor-assets | W/t3-17ae2af5-0e566ceacd7f4cb6 | `7c2f5ac5235ffb8ef1c829b61ab1a75a4cfa6b06` | 0 | 1 | — |
| t3/blender-prop-hill-climb | W/t3-1c8c9edb-69e6012faf905177 | `70bcc22f523f28afb052d6e255648fc5d42217af` | 0 | 2 | — |
| t3/straight-nozzle-confetti-intake | W/t3-1fc76620-9ef8668ac104ddd8 | `9c3ac879156ed7362962fb8cdd9e87bc55f751fd` | 0 | 1 | — |
| t3/consolidate-silent-verification | W/t3-267a034f-5fd6faf95a521d84 | `029c869145a4b753ed1b43525569f699d81f6b63` | 0 | 1 | — |
| t3/integrate-foley-runtime-cues | W/t3-2b4a41f9-d9bc764d97f4c659 | `e77dfebdec4b4effc944ccc9a1b123e055e76004` | 0 | 2 | — |
| t3/vacuum-hardware-improvement | W/t3-34f9e893-7c1ad487d176fb77 | `f07db51279d06c7107d612295b2260b7a3e29ad6` | 0 | 1 | — |
| t3/animate-vacuum-hose | W/t3-3960700c-b2be3805cab959f1 | `d9c6258409434bf6ad346d8f0ff9c477182ffc22` | 0 | 1 | — |
| t3/focused-godot-test-runner | W/t3-3a7b6015-68ba1aa42163f110 | `b18fc1220e37f846c7894d549b7e1b229e2e1a48` | 0 | 3 | — |
| t3/optimize-recipe4-settlement | W/t3-3f266698-c271f32f77b9b5ef | `4839d1f7435a36c79da8f52cd22756f92d87ef79` | 0 | 0 | B `4839d1f` |
| t3/consolidate-metallic-ui | W/t3-4767b085-16c769c99c64f1f4 | `28c96bf1c43bc419e94cddbc0c813eb1d83a8e9a` | 114 | 2 | — |
| t3/repair-stage-curtains | W/t3-49c54e75-0bc74f3750edb1d2 | `6fded108563f7eb0760ec75f02d98bb9ae29fc5c` | 0 | 1 | — |
| t3/add-narrator-tutorial | W/t3-4c11fd41-5e4845bc8d3a5085 | `abf4e4dc7740e82e15b363a4cb069d040232fc60` | 0 | 1 | — |
| t3/natural-drift-art-pilot | W/t3-50adda0b-a1b65e275fe3b181 | `290c10bbc0d82f4c84f2d4d9dc3ad9f2154bfe72` | 0 | 0 | F `f155ef8` `cf783ed` `4c37725` `c0bc566` `290c10b` |
| t3/level5-coverage-experiment | W/t3-512c7ad7-6dfe3652a34e8633 | `b66a2b2baa59f052007fde2a9bb37dae4f877ebb` | 0 | 1 | — |
| t3/add-original-foley-cues | W/t3-516d7d5b-5376f1db28c287e4 | `bbe09f0f941460d22902b014f839919107f8fbc6` | 0 | 1 | — |
| t3/54945666 | W/t3-54945666-1de8be1b8cbb5923 | `13a4e2e19327e10137eeab6952ca4dbdc619b32c` | 0 | 1 | — |
| t3/60cf3159 | W/t3-60cf3159-1dcf012ef55e9a03 | `8eacf46e141af19358efd91c03a6fa604cc1f014` | 0 | 1 | — |
| t3/author-room-light-fixtures | W/t3-6212f91c-a6e1b3652ceb0873 | `194f546fba545ca0d4d92dd86426ba40765ff251` | 0 | 1 | — |
| t3/crew-glove-sleeve-upgrade | W/t3-681c55ae-c68b6d6419ccaee7 | `77c43b31a218739624e06ad7434123db7758056b` | 0 | 1 | — |
| t3/add-neon-cleaner-voice-lines | W/t3-69e70b66-a34fed998b32652a | `84c1081ce3f40886945f2aae10e7b81584d3eeed` | 0 | 1 | — |
| t3/mount-mirror-ball-neon-tubes | W/t3-704e8967-fb0421dd141f5093 | `3715befd7384b77bad807bfbc1c7632c49a9436c` | 0 | 1 | — |
| t3/packed-paper-walkthrough | W/t3-7c1dc480-8c9c4c7bac7f7442 | `5ee7da3626e64b68205fcaadd1aad3ba875ff9ec` | 0 | 0 | C `5ee7da3` |
| t3/author-dance-stage-assets | W/t3-7f22f550-7f005ad8b827e61f | `ed2c0a865e45e38608632cda7d07e840ebe00db9` | 0 | 1 | — |
| t3/benchmark-evidence-manifest | W/t3-823d362f-cfaacc47d377c1a9 | `0d6fdf894fae3a84b6036e9ce537d850f4016683` | 0 | 1 | — |
| t3/blocked-chokepoint-proof | W/t3-83ec22f2-db1d30ae1dfc524a | `965fd70874e97cbc017970d7e50a4bf895575848` | 0 | 1 | — |
| t3/856815a7 | W/t3-856815a7-7a30153b087ec5d1 | `445db03674d67e57d42a2aa3ed3765d769c7cfc4` | 0 | 9 | — |
| t3/vacuum-grip-animation | W/t3-86cde63e-ed42cfc329260c25 | `d38cd7b3272a96dee6955ecdc7a60dd92147cf93` | 0 | 1 | — |
| t3/native-pile-renderer-verification | W/t3-8e02a703-5f55c9930ceb56e9 | `f174c862655affce16ca78ee5971aba680743065` | 0 | 1 | — |
| t3/stage-crew-bag-meter | W/t3-8fe14ddc-bf56224afefeb762 | `8f7d1f3ea03b0cc6a7e3527c9a17fb1e7972a6bc` | 3 | 0 | ancestor |
| t3/94734651 | W/t3-94734651-b0d0e55668b05c2e | `47a7e51848204898f1f83e5721776167e5d351e7` | 0 | 1 | — |
| t3/dense-pile-art-pilot | W/t3-9b6f484d-d4ed8c72974f383f | `7236d749648f04b925e40af5c71590d004312e1c` | 0 | 0 | F `97452f7` `7236d74` |
| t3/add-room-music-assets-player | W/t3-9f50c77b-04031bdf8a5630ff | `070e77b3b7347e6c00eb83340ef5d58727016255` | 0 | 1 | — |
| t3/buried-bank-v2-proof | W/t3-a1d99a52-3b617389d5effcbd | `dc5f48fc873302965115a56dcf1a024a4ac36334` | 0 | 1 | — |
| t3/wire-v2-bank-runtime | W/t3-a30effd0-dbf5965c7ee6d544 | `c1e08079d4ced8ab4eb8b377ec3c88cb0c89b20f` | 0 | 2 | D `c1e0807` |
| t3/larger-layered-confetti-piles | W/t3-a7312f42-be894aa3bb95a0fb | `58d3af44a6776925e508300292c9872cafe1a53b` | 0 | 1 | — |
| t3/opt-in-campaign-trial | W/t3-adbccfa5-d2fe306558bec7a2 | `4fefb3b9d708294bda5d4bba95d9dd75b077d217` | 0 | 1 | — |
| t3/natural-confetti-mound | W/t3-afd4b34c-329eb7c64abe352e | `ded11405afd6202b45649fb08fefe09f45841be0` | 4 | 0 | F `f976600` `75653ae` `9a1be45` `ded1140` |
| t3/metallic-godot-ui | W/t3-b3312efc-fb893bf91e155fab | `57690aee12b10902df3e3b5239c27be5b7f8e4f2` | 0 | 2 | E `f8abf9c` `57690ae` |
| t3/native-benchmark-verification-gate | W/t3-bd4c8f02-1941d0f650d94dab | `76f16d64bfcadc04a09233bf378cefe831f232d0` | 0 | 1 | — |
| t3/confetti-pile-scrap-scale | W/t3-c36b70bc-0725b6d025bf3561 | `c2c9fa56b3e12027d47f63bf0669ccb5b6dc96a2` | 0 | 0 | F `c2c9fa5` |
| t3/author-wall-modules | W/t3-c703afb8-e55ea8661b5e064a | `b6d347b7ee6dc9cfb0e1546b10526244ca51d659` | 0 | 1 | — |
| t3/bank-approach-visual-checkpoint | W/t3-c72d040c-3a5c4aefb83a733c | `d53a54233c7493a3e2104ba211ba3c13b1061418` | 0 | 0 | ancestor |
| t3/muse-fan-hardware-repair | W/t3-d3478c07-6a1eb9aeefc4c9a9 | `3589e6e2b40ccef949e980a014d2ea32a80b3316` | 0 | 1 | — |
| t3/booth-furniture | W/t3-d5025d9a-bbc35e66ce3fec30 | `ee9796214c09df09113a437c2218f7e4876135c5` | 0 | 1 | — |
| t3/buried-scoring-trace | W/t3-d81b0cd6-c9210597ae65d7b3 | `4a0ade11dec2f812347edf3fcb8cebb1b857283d` | 0 | 1 | — |
| t3/godot-ui-implementation | W/t3-d9096f52-aaf68080c791f8cc | `d158f4afcffd356802aa985b8bc2cbfd1fa939ad` | 0 | 1 | — |
| t3/dense-pilot-pitch-15x | W/t3-d9bec2a9-274cf4569c1ba982 | `fad8747fc4f1a0374f7a043fd4537e106d414a1f` | 0 | 0 | F `2227379` `89f74a6` `8f68c6a` `fad8747` |
| t3/improve-tool-animations | W/t3-de563eba-5f8bae2528caf19f | `4107ba0ab9611d3e02ce5d473e23def0eff82f43` | 0 | 2 | — |
| t3/buried-paper-instancing-prototype | W/t3-e638ade4-be5c49c85bdbfd3b | `504b0f5c9644835a505bb8d66e88be5de9ee00cd` | 124 | 1 | — |
| t3/venue-static-lighting | W/t3-e80470f1-bf8a72a00e9c69e8 | `f816e437c428bcb0defcb38398eb6267b8bcc6a7` | 0 | 1 | — |
| t3/headless-voice-checks | W/t3-e88cd772-f6fb8ca81aa7860c | `08b360b17f29bcb8084893aa00463ae3c21442f8` | 0 | 1 | — |
| t3/hotel-reception-showcase-prop | W/t3-f0ec3fde-904c1b1b87a68cb3 | `a6ef8aa4a874437bce372c3dbee979d13cb84233` | 0 | 1 | — |
| t3/venue-realtime-lighting | W/t3-f5e593dd-d96e50935f08a093 | `22e2aaaad0b7f9319a59ee38e2cdaecd513bd468` | 0 | 1 | — |
