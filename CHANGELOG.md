# Changelog

## [0.23.0](https://github.com/rambaarde/create-ai-memory/compare/v0.22.0...v0.23.0) (2026-12-25)


### Features

* **shell:** let a project note list the repos it covers ([9854e7d](https://github.com/rambaarde/create-ai-memory/commit/9854e7dbaacd8717540d1927d0a42b776dadff18))

## [0.22.0](https://github.com/rambaarde/create-ai-memory/compare/v0.21.1...v0.22.0) (2026-12-25)


### Features

* **shell:** name a project's domain note at launch ([f742792](https://github.com/rambaarde/create-ai-memory/commit/f7427921b7d8b62d01c1638447ee3ca532ff5812))

## [0.21.1](https://github.com/rambaarde/create-ai-memory/compare/v0.21.0...v0.21.1) (2026-12-24)


### Bug Fixes

* **omp:** start the session when the usage check gets no answer ([d21b25d](https://github.com/rambaarde/create-ai-memory/commit/d21b25d60ce643139b45eb86cf1a20941b6ae2dd))

## [0.21.0](https://github.com/rambaarde/create-ai-memory/compare/v0.20.0...v0.21.0) (2026-12-24)


### Features

* **omp:** load notes whole and share them between sessions ([45095a7](https://github.com/rambaarde/create-ai-memory/commit/45095a7e82be06c752b01a2e1d44de6fc159929a))

## [0.20.0](https://github.com/rambaarde/create-ai-memory/compare/v0.19.2...v0.20.0) (2026-12-15)


### Features

* **shell:** choose the vault entries that load with AI_MEM_CONTEXT_LOAD ([dac6058](https://github.com/rambaarde/create-ai-memory/commit/dac6058b691f252d1b29939a50e8da75c17bbe80))
* **shell:** resolve any skill that omp lists for the OMP session ([4f54198](https://github.com/rambaarde/create-ai-memory/commit/4f54198f9d088fbb846e2a2fcd4ada27d4876f49))

## [0.19.2](https://github.com/rambaarde/create-ai-memory/compare/v0.19.1...v0.19.2) (2026-12-06)


### Bug Fixes

* resolve symlinked bin wrappers and stop pinning the claude model ([2a0e381](https://github.com/rambaarde/create-ai-memory/commit/2a0e3817f24a5343eec226f61da5aacf57cb1e82))

## [0.19.1](https://github.com/rambaarde/create-ai-memory/compare/v0.19.0...v0.19.1) (2026-11-17)


### Bug Fixes

* **agents:** put ai-lesson, ai-note and ai-mem-lint on the agent's PATH ([faa9766](https://github.com/rambaarde/create-ai-memory/commit/faa976611fc24ac43cbb01fdfb3efa38f49439a1))

## [0.19.0](https://github.com/rambaarde/create-ai-memory/compare/v0.18.2...v0.19.0) (2026-11-16)


### Features

* **recall:** log lessons that search shows and report recall misses ([9d234b8](https://github.com/rambaarde/create-ai-memory/commit/9d234b82412a607e915ecc61532b8791ab0616fd))

## [0.18.2](https://github.com/rambaarde/create-ai-memory/compare/v0.18.1...v0.18.2) (2026-11-14)


### Bug Fixes

* **lint:** rank links to unwritten notes instead of listing them as errors ([f26a996](https://github.com/rambaarde/create-ai-memory/commit/f26a9968db2f08ba152d14cd731c17efa8704e8a))

## [0.18.1](https://github.com/rambaarde/create-ai-memory/compare/v0.18.0...v0.18.1) (2026-11-14)


### Bug Fixes

* **lint:** stop false orphan, dangling-previous and stray-output reports ([310dfaa](https://github.com/rambaarde/create-ai-memory/commit/310dfaa66f6d1b90fe2e54beb1e9ec0581adc9a1))
* **lint:** stop reporting code, placeholders and folder paths as dead links ([37be30e](https://github.com/rambaarde/create-ai-memory/commit/37be30e307886baade06f7aa4448c37044d9c209))

## [0.18.0](https://github.com/rambaarde/create-ai-memory/compare/v0.17.0...v0.18.0) (2026-11-14)


### Features

* **search:** widen a phrase with no hits to its words, ranked by coverage ([112ab8a](https://github.com/rambaarde/create-ai-memory/commit/112ab8a4b5639ce59f2272606dfae97855362fdc))

## [0.17.0](https://github.com/rambaarde/create-ai-memory/compare/v0.16.5...v0.17.0) (2026-11-03)


### Features

* **omp:** run the literal omp-start pipeline for GUI RPC and ACP launchers ([9b33361](https://github.com/rambaarde/create-ai-memory/commit/9b3336152b896e1fc4d02a172cd418f78d2d2c50))
* **omp:** run the literal omp-start pipeline for GUI RPC and ACP launchers ([8507c63](https://github.com/rambaarde/create-ai-memory/commit/8507c6351a55387af3f0e624ec5fda48291dc04e))
* **omp:** run the literal omp-start pipeline for GUI RPC and ACP launchers ([16c15c9](https://github.com/rambaarde/create-ai-memory/commit/16c15c977a411747e57140d7654822b6833cc494))

## [0.16.5](https://github.com/rambaarde/create-ai-memory/compare/v0.16.4...v0.16.5) (2026-11-03)


### Bug Fixes

* **sleep:** keep logs whose frontmatter never closes ([ad75ee9](https://github.com/rambaarde/create-ai-memory/commit/ad75ee953d78079568df8c275f12bc5311a5bbde))
* **sleep:** keep logs whose frontmatter never closes ([8f934b4](https://github.com/rambaarde/create-ai-memory/commit/8f934b459ba6dfddb34d039b2ebe402878b1ed11))
* **sleep:** keep logs whose frontmatter never closes ([b16e274](https://github.com/rambaarde/create-ai-memory/commit/b16e2746a75db888913f80009c068b2b76cd3fb4))

## [0.16.4](https://github.com/rambaarde/create-ai-memory/compare/v0.16.3...v0.16.4) (2026-11-03)


### Bug Fixes

* **sleep:** archive unfilled session logs and resolve archived links ([c09ff32](https://github.com/rambaarde/create-ai-memory/commit/c09ff32d1ad5f9fc4c3c2a73f1de87361a3404da))
* **sleep:** archive unfilled session logs and resolve archived links ([00f3bb4](https://github.com/rambaarde/create-ai-memory/commit/00f3bb44f9cfeafea8b3ee17f8c667e541072eaf))
* **sleep:** archive unfilled session logs and resolve archived links ([5f5bc1f](https://github.com/rambaarde/create-ai-memory/commit/5f5bc1fdd2b88a8e451f3a5cdfc7a552b811de15))

## [0.16.3](https://github.com/rambaarde/create-ai-memory/compare/v0.16.2...v0.16.3) (2026-10-10)


### Bug Fixes

* **cli:** handle --version and --help before installing ([2fc4c91](https://github.com/rambaarde/create-ai-memory/commit/2fc4c916f09d7cde8c8c58f63df01df98b30a1f1))
* **cli:** handle --version and --help before installing ([532b553](https://github.com/rambaarde/create-ai-memory/commit/532b5534af6dd5f3e74a68c6ab03fce745189cd2))
* **cli:** handle --version and --help before installing ([9832d8e](https://github.com/rambaarde/create-ai-memory/commit/9832d8ec2a914217e665b9eb496c04b3846d9d8c))

## [0.16.2](https://github.com/rambaarde/create-ai-memory/compare/v0.16.1...v0.16.2) (2026-10-04)


### Bug Fixes

* **digest:** read nested bullets in session outcome fields ([30d8edb](https://github.com/rambaarde/create-ai-memory/commit/30d8edb1be40b4a8d41f414ac9729bdffad682f0))
* **digest:** read nested bullets in session outcome fields ([abea350](https://github.com/rambaarde/create-ai-memory/commit/abea3502bef04ed2398adfd33d2b3772fcb5cfe0))
* **memory:** promote digest nested-bullet fix and two-source research ([ff6e02f](https://github.com/rambaarde/create-ai-memory/commit/ff6e02faa8143723ce48b4cd8cb2481635bdbee8))
* **omp:** tell the agent to use two sources for web research ([c973e46](https://github.com/rambaarde/create-ai-memory/commit/c973e466066176cf0475b0e138503e60adcd7241))
* **omp:** tell the agent to use two sources for web research ([b8abb87](https://github.com/rambaarde/create-ai-memory/commit/b8abb87fd0d433331ee75822b6399e71e04c911d))

## [0.16.1](https://github.com/rambaarde/create-ai-memory/compare/v0.16.0...v0.16.1) (2026-09-27)


### Bug Fixes

* **memory:** create global session logs on the first write ([4c23fc5](https://github.com/rambaarde/create-ai-memory/commit/4c23fc5fb44a1cfb11e74ad307e43839feb037d7))
* **memory:** create global session logs on the first write ([32a586a](https://github.com/rambaarde/create-ai-memory/commit/32a586a4de59a78b257514612957581f5be07ca1))
* **memory:** promote blank global session log reuse ([de689cc](https://github.com/rambaarde/create-ai-memory/commit/de689cc75cb3ed7d7a8682dee2090033a5583ae6))
* **memory:** promote lazy global session logs ([142ca4c](https://github.com/rambaarde/create-ai-memory/commit/142ca4c325e4ea0c586a7abd1a10285079cb2e72))
* **memory:** reuse a blank global session log for GUI context reads ([fc230c2](https://github.com/rambaarde/create-ai-memory/commit/fc230c2d16fd340402afdade03b91763884ef1e3))
* **memory:** reuse a blank global session log for GUI context reads ([01b55d2](https://github.com/rambaarde/create-ai-memory/commit/01b55d2556b609f55e9509ae0bf9320de2bd0232))

## [0.16.0](https://github.com/rambaarde/create-ai-memory/compare/v0.15.4...v0.16.0) (2026-09-25)


### Features

* **memory:** add _about_me notes and ai-about-me interview ([2025699](https://github.com/rambaarde/create-ai-memory/commit/20256992c4a17535cb65d3ac0f5b3396c2e47e02))
* **memory:** add _about_me profile notes and ai-about-me interview ([b278769](https://github.com/rambaarde/create-ai-memory/commit/b278769530fc489c978be460e5584291d90291fd))
* **memory:** promote about-me profile and omp routing ([b53e5e9](https://github.com/rambaarde/create-ai-memory/commit/b53e5e95a55b4acc806390bebf30bc23ce797b79))
* **omp:** tell omp sessions to use ai-internet-search ([49a7290](https://github.com/rambaarde/create-ai-memory/commit/49a72907f1e5b583eeff18c639898b86cb61a95a))
* **vault:** ship _about_me templates for rules and wants ([61dbfab](https://github.com/rambaarde/create-ai-memory/commit/61dbfabca2b86a6c9b2380f6f85da34873a549af))
* **vault:** ship remaining _about_me templates and install them ([81b7c8f](https://github.com/rambaarde/create-ai-memory/commit/81b7c8f94efd7fdfd4c335d2d725249bfe8d2bcd))


### Bug Fixes

* **graph:** hide archived notes from index ([4695702](https://github.com/rambaarde/create-ai-memory/commit/4695702db785bd4568f6f0ee7e581f2a10af524c))
* **graph:** hide archived notes from index ([b9953af](https://github.com/rambaarde/create-ai-memory/commit/b9953af9913cf4f755fb040d827f82296c9baa7e))
* **mcp:** enforce GUI memory context ([2d7f687](https://github.com/rambaarde/create-ai-memory/commit/2d7f6876111b46af400c15b7c3b81a4023f92db2))
* **mcp:** enforce GUI memory context ([2de7866](https://github.com/rambaarde/create-ai-memory/commit/2de78668baddde63d467159811cbf8e256dac1b9))
* **omp:** load memory search and manual skills ([683ad63](https://github.com/rambaarde/create-ai-memory/commit/683ad636151144cf67d28baf25532de5b4c9e932))
* **omp:** route providers by launcher ([5eac938](https://github.com/rambaarde/create-ai-memory/commit/5eac9388e7aaabb2a2285884d3cc68dbc4c95046))
* **omp:** route providers by launcher and load memory search ([7571559](https://github.com/rambaarde/create-ai-memory/commit/7571559527e6627b09afc2074bc81a8e1a8a11ae))
* **shell:** stop test suite writing to the real ~/.zshrc ([9cb5aa2](https://github.com/rambaarde/create-ai-memory/commit/9cb5aa2b03a267d2b3befa4c9aa1cdffe5e1d513))
* **shell:** stop test suite writing to the real ~/.zshrc ([ac5d8fd](https://github.com/rambaarde/create-ai-memory/commit/ac5d8fd4473db697a56a45bc8e8f569bbb294250))
* **shell:** stop test suite writing to the real ~/.zshrc ([108b57b](https://github.com/rambaarde/create-ai-memory/commit/108b57b1f30945f27323e6432194f02ffc673c5b))

## [0.15.4](https://github.com/rambaarde/create-ai-memory/compare/v0.15.3...v0.15.4) (2026-09-19)


### Bug Fixes

* **mcp:** prime global GUI session on initialize ([82a835b](https://github.com/rambaarde/create-ai-memory/commit/82a835b66bc39ac4e5650c28f0193e509dddb5f9))

## [0.15.3](https://github.com/rambaarde/create-ai-memory/compare/v0.15.2...v0.15.3) (2026-09-19)


### Bug Fixes

* **mcp:** globalize GUI session logs ([e684110](https://github.com/rambaarde/create-ai-memory/commit/e68411065356393b7384a76ba24a1dc8294d5094))

## [0.15.2](https://github.com/rambaarde/create-ai-memory/compare/v0.15.1...v0.15.2) (2026-09-18)


### Bug Fixes

* **mcp:** prime GUI clients with global standards ([6069e47](https://github.com/rambaarde/create-ai-memory/commit/6069e4760b22a25ce483cbea708988ba03704ac6))
* **mcp:** prime GUI clients with global standards ([8510d23](https://github.com/rambaarde/create-ai-memory/commit/8510d237cb9af853a1b4eb7cb62e109efed9efa6))
* **mcp:** prime GUI clients with global standards ([e540788](https://github.com/rambaarde/create-ai-memory/commit/e540788c52d21baa060a54f4b40074b46728b911))

## [0.15.1](https://github.com/rambaarde/create-ai-memory/compare/v0.15.0...v0.15.1) (2026-09-17)


### Bug Fixes

* **mcp:** preserve full GUI memory context ([cc175e2](https://github.com/rambaarde/create-ai-memory/commit/cc175e24bde3579383df00a9f0836e234beef99f))
* **mcp:** preserve full GUI memory context ([93c176c](https://github.com/rambaarde/create-ai-memory/commit/93c176cf32d34ef426cd2eb85093e6af7ffac667))
* **session:** preserve notes across same-second context reads ([895ead9](https://github.com/rambaarde/create-ai-memory/commit/895ead9308e1c7fc040da0c35db49c3a557818bd))

## [0.15.0](https://github.com/rambaarde/create-ai-memory/compare/v0.14.7...v0.15.0) (2026-09-14)


### Features

* ai-mem-ingest — land distilled transcript notes in the vault ([79cae10](https://github.com/rambaarde/create-ai-memory/commit/79cae1033f93202d9b7555d21e11a5cb5f478fbb))
* ai-mem-ingest — land distilled transcript notes in the vault ([6697680](https://github.com/rambaarde/create-ai-memory/commit/6697680f18757c2dfaa383bc6473cf2c00933191))
* **ingest:** add ai-mem-ingest for distilled external artifacts ([ef4206b](https://github.com/rambaarde/create-ai-memory/commit/ef4206b8309f8a1ceaa87f1f4d6bf4a2095e42c5))
* launch Antigravity (agy) with vault context ([d0abf81](https://github.com/rambaarde/create-ai-memory/commit/d0abf811f8d881f8eb9aa3435c011ad50759c825))
* launch Antigravity (agy) with vault context ([e87ea72](https://github.com/rambaarde/create-ai-memory/commit/e87ea722a2e52a38bf8bf0b1f9ff275ae66b8da1))
* **search:** rank a lesson by how often it was recalled, not only its date ([155013f](https://github.com/rambaarde/create-ai-memory/commit/155013ff0872536f692d503e6d8c3e282ea91457))
* **search:** rank lessons by reinforcement, not only date ([f176a37](https://github.com/rambaarde/create-ai-memory/commit/f176a37da3c956fcb6c396c44aa6e13e3a64e381))
* **search:** rank lessons by reinforcement; fix Linux test portability ([160c436](https://github.com/rambaarde/create-ai-memory/commit/160c436fdf0606fc3b01638a99cfb3769c3ea610))
* **serve:** surface dangling wikilinks in the graph view ([5044c67](https://github.com/rambaarde/create-ai-memory/commit/5044c6762fbe04a7936204f31f57741f517dfc53))
* **serve:** surface dangling wikilinks in the graph view ([1708bac](https://github.com/rambaarde/create-ai-memory/commit/1708bac79e07504dafee6a4d6352d4e4ca521766))
* **serve:** surface dangling wikilinks in the graph view ([d5827e9](https://github.com/rambaarde/create-ai-memory/commit/d5827e92547c4882d19dbb18fbcb9beeaf56825a))
* **sleep:** add ai-mem-sleep, the vault's bedtime maintenance pass ([ee6c10f](https://github.com/rambaarde/create-ai-memory/commit/ee6c10f7354340427b953bffb060c14b6df1d03f))
* **sleep:** add ai-mem-sleep, the vault's bedtime maintenance pass ([84d8435](https://github.com/rambaarde/create-ai-memory/commit/84d8435601c3199c16d2b16783c1232ab358f339))
* **sleep:** ai-mem-sleep bedtime maintenance pass ([cb57a62](https://github.com/rambaarde/create-ai-memory/commit/cb57a62d1a701e3df5de7265efe0093f735e4039))
* **sleep:** schedule the bedtime pass, and lint dangling wikilinks ([815b922](https://github.com/rambaarde/create-ai-memory/commit/815b922f68f316e7c3b2f36d084ec5bd26397cb1))
* **sleep:** schedule the bedtime pass, and lint dangling wikilinks ([b23bc63](https://github.com/rambaarde/create-ai-memory/commit/b23bc6353ba571d565e8da00a2eeb2f951c938a3))
* **sleep:** scheduled bedtime pass + dangling-wikilink lint ([8ed8799](https://github.com/rambaarde/create-ai-memory/commit/8ed8799db46b3b2bd7cee591abadbe4868eed673))


### Bug Fixes

* bound what an inlined note contributes to the launch prompt ([39e477f](https://github.com/rambaarde/create-ai-memory/commit/39e477fcf2252d3b44ba5a0e1dd24f44815e704d))
* bound what an inlined note contributes to the launch prompt ([be62bec](https://github.com/rambaarde/create-ai-memory/commit/be62bec8182978881eeb9ee109bf12d2eed8d9d4))
* **hooks:** keep notes written below the auto session block ([f4b6f0c](https://github.com/rambaarde/create-ai-memory/commit/f4b6f0c424f83d7a3cd76ba6676679c8a27a8f4c))
* **session:** skip unfilled prior logs and protect session notes ([ff9aa9e](https://github.com/rambaarde/create-ai-memory/commit/ff9aa9eea2a893fd47874182e845581a9222ae5b))
* **session:** skip unfilled prior logs and stale-shell hook writes ([b1526ca](https://github.com/rambaarde/create-ai-memory/commit/b1526cac5ddb52bba30561517a40b0a383d65c42))
* **session:** skip unfilled prior logs and stale-shell hook writes ([003f96b](https://github.com/rambaarde/create-ai-memory/commit/003f96b4a0ca4e2e6441e6a8277d0d61a87c0041))
* **test:** use perl -i so the filled-note assertion passes on Linux ([abb868f](https://github.com/rambaarde/create-ai-memory/commit/abb868fba42797b83426002ba64e6be29e9d2e29))
* **test:** use perl -i so the filled-note assertion passes on Linux ([8cdbc8b](https://github.com/rambaarde/create-ai-memory/commit/8cdbc8b9c8986677c3dfa27d938d908528cde85b))


### Performance Improvements

* stop /ups spawning interactive subshells; export AI_MEM_HOME ([f714728](https://github.com/rambaarde/create-ai-memory/commit/f714728b805971831fa2fefc3bbc812b2f895a24))
* stop /ups spawning interactive subshells; export AI_MEM_HOME ([b0a4b09](https://github.com/rambaarde/create-ai-memory/commit/b0a4b09fc6695ccfcaa6e71b51a61b8887995674))
* stop /ups spawning interactive subshells; export AI_MEM_HOME ([4d22ef9](https://github.com/rambaarde/create-ai-memory/commit/4d22ef99c9dd8aa0bd6c3099b533989d77177e17))

## [0.14.7](https://github.com/rambaarde/create-ai-memory/compare/v0.14.6...v0.14.7) (2026-09-01)


### Bug Fixes

* **backup:** report pushed only when the remote actually has it ([e93026d](https://github.com/rambaarde/create-ai-memory/commit/e93026dad8b1f43fbf244bda824dc4160a1b505f))
* **backup:** report pushed only when the remote actually has it ([c36dc2e](https://github.com/rambaarde/create-ai-memory/commit/c36dc2e42d350519451bc7b60cdc753e59fd1de1))
* **backup:** report pushed only when the remote actually has it ([25f4ac4](https://github.com/rambaarde/create-ai-memory/commit/25f4ac4430789a0a24a3172e3f5fcb0b79065511))

## [0.14.6](https://github.com/rambaarde/create-ai-memory/compare/v0.14.5...v0.14.6) (2026-08-31)


### Bug Fixes

* **viewer:** stop shipping a source file grep refuses to read ([6404ea6](https://github.com/rambaarde/create-ai-memory/commit/6404ea6d952583ee67afd61be536dfab4cef79a7))
* **viewer:** stop shipping a source file grep refuses to read ([3b8671f](https://github.com/rambaarde/create-ai-memory/commit/3b8671ff5be01125cc68aa3eb6387b88b6470f78))
* **viewer:** stop shipping a source file grep refuses to read ([7824855](https://github.com/rambaarde/create-ai-memory/commit/78248556dbf2b98190a9600c84b6dc6ed4669c52))

## [0.14.5](https://github.com/rambaarde/create-ai-memory/compare/v0.14.4...v0.14.5) (2026-08-31)


### Bug Fixes

* **ai-mem:** relink orphaned logs, and answer "why not just CLAUDE.md?" ([bfc7fcf](https://github.com/rambaarde/create-ai-memory/commit/bfc7fcf277af5e3fe486c45919e9eea5f69661a5))
* **ai-mem:** relink orphaned logs, and answer "why not just CLAUDE.md?" ([b359751](https://github.com/rambaarde/create-ai-memory/commit/b359751d29a76b896d30442b0a2a42803c8feefa))
* **ai-mem:** relink orphaned logs, and answer "why not just CLAUDE.md?" ([a7ac41f](https://github.com/rambaarde/create-ai-memory/commit/a7ac41fda5a88d72d78a02328bdfe073c29e9604))

## [0.14.4](https://github.com/rambaarde/create-ai-memory/compare/v0.14.3...v0.14.4) (2026-08-31)


### Bug Fixes

* **context:** say when the project note is still blank ([248f416](https://github.com/rambaarde/create-ai-memory/commit/248f41634fbe3b26598da83b68b97520d4085fa6))
* **context:** say when the project note is still blank ([894e34b](https://github.com/rambaarde/create-ai-memory/commit/894e34b9f6dd9601b4389acef56200c8876c83bc))
* **context:** say when the project note is still blank ([34d1310](https://github.com/rambaarde/create-ai-memory/commit/34d1310e765286fc68cd960b74cedfc392b8b7dc))

## [0.14.3](https://github.com/rambaarde/create-ai-memory/compare/v0.14.2...v0.14.3) (2026-08-31)


### Bug Fixes

* **search:** rank lessons above session logs ([220db71](https://github.com/rambaarde/create-ai-memory/commit/220db7199be9d23f1ff237b8d5735366426f8144))
* **search:** rank lessons above session logs; stop tests opening a browser ([2e758e6](https://github.com/rambaarde/create-ai-memory/commit/2e758e6688a0dc1add078629c53b64aad3313918))
* **search:** rank lessons above session logs; stop tests opening a browser ([7f2715c](https://github.com/rambaarde/create-ai-memory/commit/7f2715c76eb9ec7abf83b500d0bcb8ce41493a47))
* **tests:** stop the suite opening a browser tab ([0072ffa](https://github.com/rambaarde/create-ai-memory/commit/0072ffad7173775cad72a8d98312d975a65568aa))


### Performance Improvements

* **search:** spread results across notes, and search when blocked ([f5ed8cf](https://github.com/rambaarde/create-ai-memory/commit/f5ed8cf93b60a207cd9302239ec809209be956a9))
* **search:** spread results across notes, and search when blocked ([f9b9141](https://github.com/rambaarde/create-ai-memory/commit/f9b9141b273f35c399583f1ab3ede59a66b90f00))
* **search:** spread results across notes; docs: cut the README to signal ([e451afb](https://github.com/rambaarde/create-ai-memory/commit/e451afb592dd019e13672f27397d7a8c7517db3c))

## [0.14.2](https://github.com/rambaarde/create-ai-memory/compare/v0.14.1...v0.14.2) (2026-08-31)


### Bug Fixes

* **serve:** title notes by what distinguishes them, and never attach to the wrong vault ([6e46792](https://github.com/rambaarde/create-ai-memory/commit/6e467925a330063045699b0851c7214605145804))
* **serve:** title notes by what distinguishes them, and never attach to the wrong vault ([a338841](https://github.com/rambaarde/create-ai-memory/commit/a3388410ddfeefd9fc5d838ac92c9c3c63498cfb))
* **serve:** title notes by what distinguishes them, and never attach to the wrong vault ([b9b6989](https://github.com/rambaarde/create-ai-memory/commit/b9b6989bbe5163fcd9e1bf804f7655180b825657))

## [0.14.1](https://github.com/rambaarde/create-ai-memory/compare/v0.14.0...v0.14.1) (2026-08-31)


### Bug Fixes

* **ai-mem:** repair the session log template, not just the logs ([32424ea](https://github.com/rambaarde/create-ai-memory/commit/32424eaa8ae55e0298934f229136dc42a9401088))
* **ai-mem:** repair the session log template, not just the logs ([6891884](https://github.com/rambaarde/create-ai-memory/commit/68918842b2b71193c49a1667eef79ea715b5a1a8))
* **ai-mem:** repair the session log template, not just the logs ([fbb5dd5](https://github.com/rambaarde/create-ai-memory/commit/fbb5dd5b29f53ead14e66487aceab7e4b6e74e0f))

## [0.14.0](https://github.com/rambaarde/create-ai-memory/compare/v0.13.0...v0.14.0) (2026-08-31)


### Features

* **mcp:** give shell-less GUI clients access to the vault ([73d4db3](https://github.com/rambaarde/create-ai-memory/commit/73d4db35b6f95bc3bb6978ab33e9ba887b6b9a6e))
* **mcp:** give shell-less GUI clients access to the vault ([cdf5955](https://github.com/rambaarde/create-ai-memory/commit/cdf5955beea94245973c54876eb618b8b350f4a0))
* **mcp:** give shell-less GUI clients access to the vault ([07a674d](https://github.com/rambaarde/create-ai-memory/commit/07a674d8f36f6f7ef647492a5331a11bfad156ef))
* **mcp:** let GUI clients write back, and cut the per-turn tool cost ([8f22f4b](https://github.com/rambaarde/create-ai-memory/commit/8f22f4b38959652c3731f12c40b9373c4071a553))
* **mcp:** let GUI clients write back, and cut the per-turn tool cost ([65d3763](https://github.com/rambaarde/create-ai-memory/commit/65d3763fb699209d237df1d4f9960a55816479c3))
* **mcp:** let GUI clients write back, and cut the per-turn tool cost ([a498bfb](https://github.com/rambaarde/create-ai-memory/commit/a498bfb33771353d978a8962bfe637756b546c02))
* **serve:** browse the vault as a graph ([da2245c](https://github.com/rambaarde/create-ai-memory/commit/da2245c04726080e43af78d60edea99bfbae9a4d))
* **serve:** browse the vault as a graph ([9dce644](https://github.com/rambaarde/create-ai-memory/commit/9dce6444ab04842498dc107222dc02616687d4b8))
* **serve:** browse the vault as a graph ([25b43e8](https://github.com/rambaarde/create-ai-memory/commit/25b43e88b8c6527d2d5cdbf58e4ca68dbc44b29b))
* **serve:** open the memory graph on request, not by hand ([5ac058a](https://github.com/rambaarde/create-ai-memory/commit/5ac058ab53b59e5f453563406bce1904c7aa39e5))
* **serve:** open the memory graph on request, not by hand ([1bde016](https://github.com/rambaarde/create-ai-memory/commit/1bde016825d874b0fa536f87fa981362ad89a7ad))
* **serve:** open the memory graph on request, not by hand ([667cbc8](https://github.com/rambaarde/create-ai-memory/commit/667cbc88910f7911706bf6b2f193fd6d2c6c63b2))


### Bug Fixes

* **adapters:** launch cursor-agent, which can actually take the prompt ([84687f3](https://github.com/rambaarde/create-ai-memory/commit/84687f3e1b8316f2f3ea2aa8b74a20c26e889d0e))
* **adapters:** launch cursor-agent, which can actually take the prompt ([f460810](https://github.com/rambaarde/create-ai-memory/commit/f46081035081d1d726d8842382c7cd302cda7d82))
* **adapters:** launch cursor-agent, which can actually take the prompt ([3f67aec](https://github.com/rambaarde/create-ai-memory/commit/3f67aec67188aebf50154271f28f6115911de080))

## [0.13.0](https://github.com/rambaarde/create-ai-memory/compare/v0.12.0...v0.13.0) (2026-08-31)


### Features

* **ai-mem:** declare a type on every note, per Open Knowledge Format ([4c7a5a1](https://github.com/rambaarde/create-ai-memory/commit/4c7a5a17fe29db53f9930c16b84241d545c5ab53))
* **ai-mem:** declare a type on every note, per Open Knowledge Format ([75ceede](https://github.com/rambaarde/create-ai-memory/commit/75ceedec4fd0d8e34641cf98a215a0b12b721f97))
* **ai-mem:** list lesson slugs in the launch prompt ([5fe4f2e](https://github.com/rambaarde/create-ai-memory/commit/5fe4f2e44ef7bd3802209cda8c31cb20cd336754))
* **ai-mem:** list lesson slugs in the launch prompt ([e634d1a](https://github.com/rambaarde/create-ai-memory/commit/e634d1af7cc5797c80200cccd0ed27e9eacffe5d))
* **ai-mem:** list lesson slugs in the launch prompt ([f276b87](https://github.com/rambaarde/create-ai-memory/commit/f276b873afd95e91221b0e399d455e17cacbea9c))
* **ai-mem:** OKF type field, mirrored-note dedup, benchmarks and a search diagram ([8f7d0c9](https://github.com/rambaarde/create-ai-memory/commit/8f7d0c964e24b0863a4441497ac6cefce1fa8e7e))


### Bug Fixes

* **ai-mem:** name private helpers so agent shell snapshots keep them ([69632bc](https://github.com/rambaarde/create-ai-memory/commit/69632bcccf7fde361316e77c4bc84f09e86900f4))
* **ai-mem:** name private helpers so agent shell snapshots keep them ([3708e65](https://github.com/rambaarde/create-ai-memory/commit/3708e65c5625e5de2d6000c938c136429c5be228))
* **ai-mem:** name private helpers so agent shell snapshots keep them ([85393df](https://github.com/rambaarde/create-ai-memory/commit/85393df5a1bd0c74fd3b83ed588d14a682a1619f))


### Performance Improvements

* **ai-mem:** inject a mirrored note's differences, not the whole note ([de7fed9](https://github.com/rambaarde/create-ai-memory/commit/de7fed9b79debb7a7a28d9c940385622b91e1131))
* **ai-mem:** inject a mirrored note's differences, not the whole note ([00036eb](https://github.com/rambaarde/create-ai-memory/commit/00036eba9f2539a0b1b32cf26728452c79c08c30))

## [0.12.0](https://github.com/rambaarde/create-ai-memory/compare/v0.11.3...v0.12.0) (2026-08-30)


### Features

* **ai-mem:** warn when a shell is running a stale copy of the module ([151c528](https://github.com/rambaarde/create-ai-memory/commit/151c52879789be673cd0b27ab44350dfe6e59320))
* **ai-mem:** warn when a shell is running a stale copy of the module ([4c4cc36](https://github.com/rambaarde/create-ai-memory/commit/4c4cc36704bfb9d4ae74737400b5911abac16bc8))

## [0.11.3](https://github.com/rambaarde/create-ai-memory/compare/v0.11.2...v0.11.3) (2026-08-30)


### Performance Improvements

* **ai-mem:** sort search results in one awk pass, not a subprocess per line ([8c1e603](https://github.com/rambaarde/create-ai-memory/commit/8c1e60318322211dd3c46b1779bd16a2ed15dd06))
* **ai-mem:** sort search results in one awk pass, not a subprocess per line ([ce352d7](https://github.com/rambaarde/create-ai-memory/commit/ce352d78692229984c872dd07a6d3d78b3df1e90))

## [0.11.2](https://github.com/rambaarde/create-ai-memory/compare/v0.11.1...v0.11.2) (2026-08-30)


### Bug Fixes

* **ai-mem:** make ai-mem-search case-insensitive, literal, and bounded ([a44b0b9](https://github.com/rambaarde/create-ai-memory/commit/a44b0b9101b6af374666c4002cff5c52b8bdd883))
* **ai-mem:** make ai-mem-search case-insensitive, literal, and bounded ([358bf8c](https://github.com/rambaarde/create-ai-memory/commit/358bf8c6ac82f44ea0617069c64a1dc6794db428))

## [0.11.1](https://github.com/rambaarde/create-ai-memory/compare/v0.11.0...v0.11.1) (2026-08-30)


### Bug Fixes

* **ai-mem:** make ai-mem-search's hop-expansion the default, not a flag ([68b2ce0](https://github.com/rambaarde/create-ai-memory/commit/68b2ce086b060ea6b6e19168cc33bec3070c465f))
* **ai-mem:** make ai-mem-search's hop-expansion the default, not a flag ([2c02993](https://github.com/rambaarde/create-ai-memory/commit/2c0299365f8ef1488e4eefd05a4ea52b939eadfc))

## [0.11.0](https://github.com/rambaarde/create-ai-memory/compare/v0.10.0...v0.11.0) (2026-08-30)


### Features

* **ai-mem:** add --hops to ai-mem-search, one hop out along wikilinks ([547495e](https://github.com/rambaarde/create-ai-memory/commit/547495ee491eec1f8a1bf817930213a5e0086868))
* **ai-mem:** add --hops to ai-mem-search, one hop out along wikilinks ([79044c9](https://github.com/rambaarde/create-ai-memory/commit/79044c9c0f765078046308c85fcf18c801ab6621))

## [0.10.0](https://github.com/rambaarde/create-ai-memory/compare/v0.9.1...v0.10.0) (2026-08-30)


### Features

* **ai-mem:** back up the vault on every ai-note/ai-lesson write, not just Stop ([59cbbb1](https://github.com/rambaarde/create-ai-memory/commit/59cbbb1c3209e9de48d768b4c48724e2ed6980ab))
* **ai-mem:** back up the vault on every ai-note/ai-lesson write, not just Stop ([e1a51d4](https://github.com/rambaarde/create-ai-memory/commit/e1a51d435e2eafa52fff6add42bcba6bada11123))
* **ai-mem:** expose ai-mem-vault-backup for writes outside ai-note/ai-lesson ([edf957d](https://github.com/rambaarde/create-ai-memory/commit/edf957d27e1f8214b1ae68cc60811da6a2660bde))
* **ai-mem:** expose ai-mem-vault-backup for writes outside ai-note/ai-lesson ([22c090a](https://github.com/rambaarde/create-ai-memory/commit/22c090a4ec96c8e9a815fda07c2799d64dbb7774))


### Bug Fixes

* **hooks:** make the SessionStart hook fail open on a missing log dir ([dd05448](https://github.com/rambaarde/create-ai-memory/commit/dd0544859421835e2dd0bc158c4eba4debd21732))
* **hooks:** make the SessionStart hook fail open on a missing log dir ([4014e49](https://github.com/rambaarde/create-ai-memory/commit/4014e49113002afdcc74fc2ef346e0bb0a1841a3))

## [0.9.1](https://github.com/rambaarde/create-ai-memory/compare/v0.9.0...v0.9.1) (2026-08-30)


### Bug Fixes

* **ai-mem:** show a real, uncommented example in the lesson template ([64df734](https://github.com/rambaarde/create-ai-memory/commit/64df7345ed7616679e8446c3c394d2bd56d9e855))
* **ai-mem:** show a real, uncommented example in the lesson template ([6f96719](https://github.com/rambaarde/create-ai-memory/commit/6f967198ce5341c71817ed9dba2487e9b5505267))

## [0.9.0](https://github.com/rambaarde/create-ai-memory/compare/v0.8.3...v0.9.0) (2026-08-30)


### Features

* **ai-mem:** give ai-lesson entries their own Problem/Solution headers ([2bb44ee](https://github.com/rambaarde/create-ai-memory/commit/2bb44eeb573deed766b1cc033efc6ddcf56453bc))
* **ai-mem:** give ai-lesson entries their own Problem/Solution headers ([725bca9](https://github.com/rambaarde/create-ai-memory/commit/725bca95b6e29fa36316f70ea0c6cbf1d57c19c6))

## [0.8.3](https://github.com/rambaarde/create-ai-memory/compare/v0.8.2...v0.8.3) (2026-08-30)


### Bug Fixes

* **ai-mem:** guide ai-lesson entries to state the problem before the fix ([0609028](https://github.com/rambaarde/create-ai-memory/commit/0609028a7db620d03b05af69f848ec9540844185))
* **ai-mem:** guide ai-lesson entries to state the problem before the fix ([510c3b7](https://github.com/rambaarde/create-ai-memory/commit/510c3b79002e26c79032d5f1a6e8757cadfc7f9c))

## [0.8.2](https://github.com/rambaarde/create-ai-memory/compare/v0.8.1...v0.8.2) (2026-08-30)


### Bug Fixes

* **ai-mem:** quote {{topic}} in the lesson template, wikilink the project tag ([8c4eb37](https://github.com/rambaarde/create-ai-memory/commit/8c4eb3732e643014b4307d0e588883e93bb25c72))
* **ai-mem:** quote {{topic}} in the lesson template, wikilink the project tag ([a72309d](https://github.com/rambaarde/create-ai-memory/commit/a72309d7c43567b1600b798a2ec6b8bebdf5e2d8))

## [0.8.1](https://github.com/rambaarde/create-ai-memory/compare/v0.8.0...v0.8.1) (2026-08-30)


### Bug Fixes

* **ai-mem:** drive ai-lesson from a template, not a hardcoded string ([c92d38e](https://github.com/rambaarde/create-ai-memory/commit/c92d38e18c70a0d9b226dfb48b70a7b06b951c4b))
* **ai-mem:** drive ai-lesson from a template, not a hardcoded string ([6d690e5](https://github.com/rambaarde/create-ai-memory/commit/6d690e526bb426aaab9cf1b489d9d9bdbec196d0))

## [0.8.0](https://github.com/rambaarde/create-ai-memory/compare/v0.7.1...v0.8.0) (2026-08-30)


### Features

* **ai-mem:** add ai-lesson for cross-project decisions and mistakes ([4ef3a63](https://github.com/rambaarde/create-ai-memory/commit/4ef3a63fee9eabe4c9d96fba29860eabc6a31d57))
* **ai-mem:** add ai-lesson for cross-project decisions and mistakes ([b936ca5](https://github.com/rambaarde/create-ai-memory/commit/b936ca5a1a1145719a1b68e0eb7296aa2e416373))
* **hooks:** add PreCompact hook to nudge ai-note before auto-compact ([b76c8ef](https://github.com/rambaarde/create-ai-memory/commit/b76c8ef0b33b83303d04066590caa9b9bd81c96e))
* **hooks:** add PreCompact hook to nudge ai-note before auto-compact ([4c4ee6d](https://github.com/rambaarde/create-ai-memory/commit/4c4ee6dbacba72f4b0422c38c5a030a295a73dd2))

## [0.7.1](https://github.com/rambaarde/create-ai-memory/compare/v0.7.0...v0.7.1) (2026-08-29)


### Bug Fixes

* **hooks:** stat -f means something different on Linux than macOS ([2667acd](https://github.com/rambaarde/create-ai-memory/commit/2667acdfd3e14ce34b4c043c92e440bb5f288860))

## [0.7.0](https://github.com/rambaarde/create-ai-memory/compare/v0.6.0...v0.7.0) (2026-08-29)


### Features

* **ai-mem:** tell the agent about ai-mem-search/lint, lock the backup commit ([e3a7cab](https://github.com/rambaarde/create-ai-memory/commit/e3a7cab2ffd0bb57b240206eb78bcc39a7b03b81))

## [0.6.0](https://github.com/rambaarde/create-ai-memory/compare/v0.5.0...v0.6.0) (2026-08-28)


### Features

* **ai-mem:** sort ai-mem-search results newest-first ([15394c1](https://github.com/rambaarde/create-ai-memory/commit/15394c11dc20957a4135a34429aadc920f68a879))

## [0.5.0](https://github.com/rambaarde/create-ai-memory/compare/v0.4.0...v0.5.0) (2026-08-28)


### Features

* **ai-mem:** add ai-mem-search for full-text search across the vault ([4ae4622](https://github.com/rambaarde/create-ai-memory/commit/4ae46228e6a156486902cf0a9b4e0764f2932bb7))

## [0.4.0](https://github.com/rambaarde/create-ai-memory/compare/v0.3.0...v0.4.0) (2026-08-28)


### Features

* **ai-mem:** add ai-mem-lint to catch broken vault links ([eb3d975](https://github.com/rambaarde/create-ai-memory/commit/eb3d9755d202099dd980780ec251c5c234eb3c83))

## [0.3.0](https://github.com/rambaarde/create-ai-memory/compare/v0.2.1...v0.3.0) (2026-08-28)


### Features

* **ai-mem:** link session logs to their project note and prior session ([6ad4192](https://github.com/rambaarde/create-ai-memory/commit/6ad41920ef3237cb8dce7dc852c7b332e22da1c2))
* **hooks:** auto commit and push a git-backed vault on session close ([a3aef28](https://github.com/rambaarde/create-ai-memory/commit/a3aef28644cc39fa45f1aba733461ce386c24d40))

## [0.2.1](https://github.com/rambaarde/create-ai-memory/compare/v0.2.0...v0.2.1) (2026-08-28)


### Bug Fixes

* **ai-mem:** clear a conflicting alias before defining launcher functions ([d6c135f](https://github.com/rambaarde/create-ai-memory/commit/d6c135f69abbdb86d004ae84cd6acc6bcb95d399))
* **ci:** verify the published package via direct install, not npx ([aeafb1a](https://github.com/rambaarde/create-ai-memory/commit/aeafb1a5187bc944d41ae640dfbcc2ab977ce129))

## [0.2.0](https://github.com/rambaarde/create-ai-memory/compare/v0.1.2...v0.2.0) (2026-08-27)


### Features

* **ai-mem:** inline session digest instead of a path pointer ([39382e7](https://github.com/rambaarde/create-ai-memory/commit/39382e7650a6b6e1e847f32d8c88d181219bb7b5))


### Bug Fixes

* **ai-mem:** extract digest bullets at read time, no new vault file ([ce8331e](https://github.com/rambaarde/create-ai-memory/commit/ce8331e7cc4326436fff9f780ebba01bebd80d79))
