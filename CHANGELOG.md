# Changelog

## [0.3.0](https://github.com/seelowbei/url-shortener/compare/v0.2.0...v0.3.0) (2026-12-04)


### Features

* **api:** add auth endpoints with hardened session cookies ([#44](https://github.com/seelowbei/url-shortener/issues/44)) ([3e02fb5](https://github.com/seelowbei/url-shortener/commit/3e02fb551a098092000b598ad05067f6f8382ae4))
* **api:** add Google login ([#59](https://github.com/seelowbei/url-shortener/issues/59)) ([884e6ca](https://github.com/seelowbei/url-shortener/commit/884e6cac96a26bd076d63d6df81ac42a28d2923c))
* **api:** add password change ([#63](https://github.com/seelowbei/url-shortener/issues/63)) ([400207a](https://github.com/seelowbei/url-shortener/commit/400207ac79ca773d7a21cec04670f649350b6c03))
* **api:** add POST /api/links ([#36](https://github.com/seelowbei/url-shortener/issues/36)) ([27825c6](https://github.com/seelowbei/url-shortener/commit/27825c68ee448a3f4588067d0295b8ede8be5861))
* **api:** add the delete account API ([#61](https://github.com/seelowbei/url-shortener/issues/61)) ([a4d3868](https://github.com/seelowbei/url-shortener/commit/a4d386808136cc1c502dd29b0b60d186c412bf79))
* **api:** add the links model and short code generation ([#34](https://github.com/seelowbei/url-shortener/issues/34)) ([917dee5](https://github.com/seelowbei/url-shortener/commit/917dee5e12affa8939420c915c27797e802b770d))
* **api:** add the password reset API ([#57](https://github.com/seelowbei/url-shortener/issues/57)) ([5bb1f08](https://github.com/seelowbei/url-shortener/commit/5bb1f08e4b0a91d888fd7e14fdaa43fc24c9a90e))
* **api:** add the QR code for a link ([#74](https://github.com/seelowbei/url-shortener/issues/74)) ([58da19d](https://github.com/seelowbei/url-shortener/commit/58da19d3f3f1679dcbbe895c84ca7d7572fb3750))
* **api:** add the short link redirect ([#35](https://github.com/seelowbei/url-shortener/issues/35)) ([939fa95](https://github.com/seelowbei/url-shortener/commit/939fa95a8c107730fc9e746e3f974b4167e46c5c))
* **api:** add users and sessions models ([#43](https://github.com/seelowbei/url-shortener/issues/43)) ([1c9f0ef](https://github.com/seelowbei/url-shortener/commit/1c9f0ef7ebc95a2cd0a5c3a55e2ca2a6008d8023))
* **api:** allow passwordless Google users in the users schema ([#56](https://github.com/seelowbei/url-shortener/issues/56)) ([9e29034](https://github.com/seelowbei/url-shortener/commit/9e2903498baa438094c983d5cc8e622378766073))
* **api:** brand the link not found page ([#41](https://github.com/seelowbei/url-shortener/issues/41)) ([fc1bcda](https://github.com/seelowbei/url-shortener/commit/fc1bcda799d10c779a5ab8f3397177d5561b4bd8))
* **api:** clear stale session cookies ([#48](https://github.com/seelowbei/url-shortener/issues/48)) ([ba8e2e9](https://github.com/seelowbei/url-shortener/commit/ba8e2e902309ab530872026fc6fa03facfeff77e))
* **api:** count clicks and capture them in PostHog ([#71](https://github.com/seelowbei/url-shortener/issues/71)) ([a4aa072](https://github.com/seelowbei/url-shortener/commit/a4aa072c7d2b110880744b9d2068248b9e7e57da))
* **api:** edit, disable and delete links ([#73](https://github.com/seelowbei/url-shortener/issues/73)) ([38039c8](https://github.com/seelowbei/url-shortener/commit/38039c88dcb63fbf82c27dd5aaf2ebc8c460d5cd))
* **api:** list own links and show link detail ([#70](https://github.com/seelowbei/url-shortener/issues/70)) ([1050b9f](https://github.com/seelowbei/url-shortener/commit/1050b9fbe1143025bd34f1620da2bdb43388f12a))
* **api:** own links created by logged-in users ([#47](https://github.com/seelowbei/url-shortener/issues/47)) ([59705fd](https://github.com/seelowbei/url-shortener/commit/59705fd4af54dc7553c63920c4c7f8af8c9a7d27))
* **api:** send a welcome email on sign-up ([#55](https://github.com/seelowbei/url-shortener/issues/55)) ([d4dffb6](https://github.com/seelowbei/url-shortener/commit/d4dffb63dfdd0851c514eb93ae7dea6d4c546b62))
* remove the demo account ([#62](https://github.com/seelowbei/url-shortener/issues/62)) ([e4294f3](https://github.com/seelowbei/url-shortener/commit/e4294f3c68dd09b378151aaedf592791e7896b1b))
* **web:** add login, signup and the signed-in shell ([#50](https://github.com/seelowbei/url-shortener/issues/50)) ([8254ae5](https://github.com/seelowbei/url-shortener/commit/8254ae57e080d297e51be17bb91900455eafe233))
* **web:** add logo and favicon ([#40](https://github.com/seelowbei/url-shortener/issues/40)) ([330df20](https://github.com/seelowbei/url-shortener/commit/330df207a0fdf7f37e467cd7c170f5503ca4280b))
* **web:** add the Account page with account deletion ([#64](https://github.com/seelowbei/url-shortener/issues/64)) ([49026d4](https://github.com/seelowbei/url-shortener/commit/49026d49173623e7c9fcb1637078bbbbbe6343b3))
* **web:** add the analytics placeholder to the link detail page ([#80](https://github.com/seelowbei/url-shortener/issues/80)) ([583030b](https://github.com/seelowbei/url-shortener/commit/583030ba9ae38933ce7198d7c4337b4f6b2925fc))
* **web:** add the API client, TanStack Query and auth hooks ([#49](https://github.com/seelowbei/url-shortener/issues/49)) ([fd8850b](https://github.com/seelowbei/url-shortener/commit/fd8850b9e08b34d9c93df041c4ea548720875006))
* **web:** add the change password form ([#65](https://github.com/seelowbei/url-shortener/issues/65)) ([a001927](https://github.com/seelowbei/url-shortener/commit/a001927b26b8edaa2f8aff20f65acdffc6c1d25d))
* **web:** add the forgot and reset password pages ([#58](https://github.com/seelowbei/url-shortener/issues/58)) ([8224414](https://github.com/seelowbei/url-shortener/commit/822441492f4112e94868c048dac5366596cb0b04))
* **web:** add the Google login button ([#60](https://github.com/seelowbei/url-shortener/issues/60)) ([0e26be9](https://github.com/seelowbei/url-shortener/commit/0e26be98700c814fa6b60b8cbeca57fce7f1b87b))
* **web:** add the link detail page ([#77](https://github.com/seelowbei/url-shortener/issues/77)) ([afa8b7c](https://github.com/seelowbei/url-shortener/commit/afa8b7c1b189fc3162b8bd4d196eb0750f79b530))
* **web:** add the links table to the dashboard ([#75](https://github.com/seelowbei/url-shortener/issues/75)) ([5247853](https://github.com/seelowbei/url-shortener/commit/52478533fca574bb0c69459086aa15602cf25628))
* **web:** add the shorten form to the landing page ([#72](https://github.com/seelowbei/url-shortener/issues/72)) ([97e309a](https://github.com/seelowbei/url-shortener/commit/97e309af1f5696ac1512cf655cb29a5886bc85be))


### Bug Fixes

* **api:** answer unknown /api paths with the JSON 404 ([#76](https://github.com/seelowbei/url-shortener/issues/76)) ([0e75564](https://github.com/seelowbei/url-shortener/commit/0e755641ba30518c961e686c33d1b061c90b89b6))
* **api:** close the remaining client IP leaks ([#46](https://github.com/seelowbei/url-shortener/issues/46)) ([7e34365](https://github.com/seelowbei/url-shortener/commit/7e34365be163dc6658c09f8280208e42335dee48))
* **api:** keep client IPs out of request logs ([#45](https://github.com/seelowbei/url-shortener/issues/45)) ([15ceedf](https://github.com/seelowbei/url-shortener/commit/15ceedf63adbbdd257a4e9d6a7600a582080330d))
* harden login, password reset and password change ([#66](https://github.com/seelowbei/url-shortener/issues/66)) ([404500f](https://github.com/seelowbei/url-shortener/commit/404500f9504370c50794a4d74a8d56d38363e86b))
* **infra:** recover staging start/stop from Pulumi drift ([#37](https://github.com/seelowbei/url-shortener/issues/37)) ([fdcb8e8](https://github.com/seelowbei/url-shortener/commit/fdcb8e86aedbf5bede310bcb2ec96a3de79fea60))
* **web:** accept the __Host- session cookie in proxy.ts ([#52](https://github.com/seelowbei/url-shortener/issues/52)) ([f4577d8](https://github.com/seelowbei/url-shortener/commit/f4577d831166f50474834b6eed4a14f20e768e50))
* **web:** let users request another reset link after sending one ([#67](https://github.com/seelowbei/url-shortener/issues/67)) ([66ea36b](https://github.com/seelowbei/url-shortener/commit/66ea36bbbb50409a71cba74ed0332d9133209572))

## [0.2.0](https://github.com/seelowbei/url-shortener/compare/v0.1.0...v0.2.0) (2026-11-27)


### Features

* add Sentry and uptime monitoring (build step 2.9) ([#31](https://github.com/seelowbei/url-shortener/issues/31)) ([9f18d53](https://github.com/seelowbei/url-shortener/commit/9f18d53318f179619fe3bd62f5c6c986afeeaf4f))
* **web:** show the app version in the footer ([#28](https://github.com/seelowbei/url-shortener/issues/28)) ([29850f8](https://github.com/seelowbei/url-shortener/commit/29850f876e8a181abf58ec8071a44a36b825da85))

## 0.1.0 (2026-11-27)


### Features

* **api:** add nightly Postgres backups to S3 (build step 2.4) ([#20](https://github.com/seelowbei/url-shortener/issues/20)) ([6aa08de](https://github.com/seelowbei/url-shortener/commit/6aa08dee0a1b8314701bfa88fa2df5f458ff5a79))
* **api:** add Rails 8.1 API skeleton with health endpoints ([#1](https://github.com/seelowbei/url-shortener/issues/1)) ([f7b29e1](https://github.com/seelowbei/url-shortener/commit/f7b29e1ac2d19acafca5b370608c317202b95196))
* **api:** add the Kamal production destination (build step 2.3) ([#19](https://github.com/seelowbei/url-shortener/issues/19)) ([98491b9](https://github.com/seelowbei/url-shortener/commit/98491b9146769dd73b04cee25566a932fec2cba4))
* **api:** first Kamal deploy to staging (build step 1.7) ([#8](https://github.com/seelowbei/url-shortener/issues/8)) ([cf20624](https://github.com/seelowbei/url-shortener/commit/cf20624e01712f3e1e72450dfcbd631d3a054d2d))
* **infra:** add Pulumi staging stack on AWS EC2 (build step 1.6) ([#7](https://github.com/seelowbei/url-shortener/issues/7)) ([f08afda](https://github.com/seelowbei/url-shortener/commit/f08afda6e8805d64f03e765cb56f11332f7e629e))
* **infra:** add the Pulumi prod stack (build step 2.1) ([#17](https://github.com/seelowbei/url-shortener/issues/17)) ([427fd63](https://github.com/seelowbei/url-shortener/commit/427fd630bdfab2a6293795f20f8b4c6bd370ed59))
* **infra:** start and stop staging with pnpm scripts ([#15](https://github.com/seelowbei/url-shortener/issues/15)) ([08c0958](https://github.com/seelowbei/url-shortener/commit/08c095875e49434c3a1a5d5c08bb3df5d512c378))
* **web:** add Next.js skeleton (build step 1.3) ([#3](https://github.com/seelowbei/url-shortener/issues/3)) ([d15ed8e](https://github.com/seelowbei/url-shortener/commit/d15ed8ee7186828b05761a2fd6b0c921694516e4))
* **web:** add vercel.json for Vercel staging (build step 1.8) ([#10](https://github.com/seelowbei/url-shortener/issues/10)) ([d9cdb53](https://github.com/seelowbei/url-shortener/commit/d9cdb537d37c51967ca43ef0da1e8d63dc9766ea))


### Bug Fixes

* **api:** harden the Kamal deploy (SHORT_HOST, secrets check, Postgres connections) ([#9](https://github.com/seelowbei/url-shortener/issues/9)) ([cf55f85](https://github.com/seelowbei/url-shortener/commit/cf55f85c1aa843781a1c719c5c12af19ac88d46a))
* **ci:** pass the Vercel team scope to vercel alias ([#12](https://github.com/seelowbei/url-shortener/issues/12)) ([c67780e](https://github.com/seelowbei/url-shortener/commit/c67780e572f1b1789f476d33e53840271c465035))
* **ci:** set the staging alias through the Vercel REST API ([#13](https://github.com/seelowbei/url-shortener/issues/13)) ([5d7c2c9](https://github.com/seelowbei/url-shortener/commit/5d7c2c9790c9903bbb6ac00052f8651c5bbe74bb))
