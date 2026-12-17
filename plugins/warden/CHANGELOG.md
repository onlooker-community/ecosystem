# Changelog

## [0.9.0](https://github.com/onlooker-community/ecosystem/compare/warden-v0.8.11...warden-v0.9.0) (2026-12-17)


### Features

* record the tokens of every plugin model call :abacus: ([#703](https://github.com/onlooker-community/ecosystem/issues/703)) ([3c0516b](https://github.com/onlooker-community/ecosystem/commit/3c0516b5470f6438fd8c840f8a3e9d0d6ed61fc4))

## [0.8.11](https://github.com/onlooker-community/ecosystem/compare/warden-v0.8.10...warden-v0.8.11) (2026-12-15)


### Bug Fixes

* **warden:** judge the content warden read, & and all :jigsaw: ([#688](https://github.com/onlooker-community/ecosystem/issues/688)) ([c4b45db](https://github.com/onlooker-community/ecosystem/commit/c4b45dbe025498de8ac177ba8b998030d19eedd3))

## [0.8.10](https://github.com/onlooker-community/ecosystem/compare/warden-v0.8.9...warden-v0.8.10) (2026-12-15)


### Bug Fixes

* **warden:** escalate through the session's claude, not a raw API key :key: ([#686](https://github.com/onlooker-community/ecosystem/issues/686)) ([a26e97a](https://github.com/onlooker-community/ecosystem/commit/a26e97a936d0969ba8c4b6bf178a13a6876edc3f))

## [0.8.9](https://github.com/onlooker-community/ecosystem/compare/warden-v0.8.8...warden-v0.8.9) (2026-12-09)


### Bug Fixes

* **warden:** let the evaluator judge send verbs near tokens :mag: ([#653](https://github.com/onlooker-community/ecosystem/issues/653)) ([540cd6b](https://github.com/onlooker-community/ecosystem/commit/540cd6b3675cd54b87057da8bae74791c621c82b))

## [0.8.8](https://github.com/onlooker-community/ecosystem/compare/warden-v0.8.7...warden-v0.8.8) (2026-12-07)


### Bug Fixes

* **warden:** let only the user's own prompt reopen the gate :key: ([#651](https://github.com/onlooker-community/ecosystem/issues/651)) ([2dd497b](https://github.com/onlooker-community/ecosystem/commit/2dd497b450de47c15539c3184eca3ec150e2ebf1))

## [0.8.7](https://github.com/onlooker-community/ecosystem/compare/warden-v0.8.6...warden-v0.8.7) (2026-12-06)


### Bug Fixes

* **warden:** stop closing the gate on ordinary source files :see_no_evil: ([#645](https://github.com/onlooker-community/ecosystem/issues/645)) ([80e846d](https://github.com/onlooker-community/ecosystem/commit/80e846da1b774e8dbf85afc5b69a2dc9fccd5766))

## [0.8.6](https://github.com/onlooker-community/ecosystem/compare/warden-v0.8.5...warden-v0.8.6) (2026-11-22)


### Bug Fixes

* write each event in one append so hooks can't tear it :scissors: ([#622](https://github.com/onlooker-community/ecosystem/issues/622)) ([f5e0d30](https://github.com/onlooker-community/ecosystem/commit/f5e0d30779cb3d6951234dd7a6a29f80c4c0e28d))

## [0.8.5](https://github.com/onlooker-community/ecosystem/compare/warden-v0.8.4...warden-v0.8.5) (2026-11-21)


### Performance Improvements

* ask git only what SessionStart hooks don't already know :scissors: ([#617](https://github.com/onlooker-community/ecosystem/issues/617)) ([98b0fbf](https://github.com/onlooker-community/ecosystem/commit/98b0fbf79c44d46c31cb63251d037bc4cc64ccbe))

## [0.8.4](https://github.com/onlooker-community/ecosystem/compare/warden-v0.8.3...warden-v0.8.4) (2026-11-13)


### Performance Improvements

* parse each SessionStart payload once, and hash without cut :scissors: ([#602](https://github.com/onlooker-community/ecosystem/issues/602)) ([8dc2e03](https://github.com/onlooker-community/ecosystem/commit/8dc2e0383308a17fdb8f5752706bdc02ad43252c))

## [0.8.3](https://github.com/onlooker-community/ecosystem/compare/warden-v0.8.2...warden-v0.8.3) (2026-11-10)


### Performance Improvements

* answer config_get from a table the config load builds :card_index: ([#586](https://github.com/onlooker-community/ecosystem/issues/586)) ([34c8b93](https://github.com/onlooker-community/ecosystem/commit/34c8b93ddfc7565a1dfc5a857ea467a099fd3d9c))

## [0.8.2](https://github.com/onlooker-community/ecosystem/compare/warden-v0.8.1...warden-v0.8.2) (2026-11-09)


### Performance Improvements

* start fewer processes in the libs every hook loads :feather: ([#584](https://github.com/onlooker-community/ecosystem/issues/584)) ([dad527e](https://github.com/onlooker-community/ecosystem/commit/dad527ee3dd2b8b8bf95879939c36f9cc2c56fcc))

## [0.8.1](https://github.com/onlooker-community/ecosystem/compare/warden-v0.8.0...warden-v0.8.1) (2026-11-08)


### Bug Fixes

* **cartographer:** find global instruction files in CLAUDE_CONFIG_DIR :compass: ([#580](https://github.com/onlooker-community/ecosystem/issues/580)) ([c1b2759](https://github.com/onlooker-community/ecosystem/commit/c1b275902c025e49afb7d18de88578280a10dcf8))

## [0.8.0](https://github.com/onlooker-community/ecosystem/compare/warden-v0.7.3...warden-v0.8.0) (2026-11-07)


### Features

* **hook-health:** record which kind of SessionStart a run was :mag: ([#566](https://github.com/onlooker-community/ecosystem/issues/566)) ([b2413cb](https://github.com/onlooker-community/ecosystem/commit/b2413cb670502823d8688ad27b0dbeb2cebef7f3))

## [0.7.3](https://github.com/onlooker-community/ecosystem/compare/warden-v0.7.2...warden-v0.7.3) (2026-11-01)


### Bug Fixes

* **skills:** give skill runs their real session ID :label: ([#529](https://github.com/onlooker-community/ecosystem/issues/529)) ([39a435c](https://github.com/onlooker-community/ecosystem/commit/39a435cc5f6f2d6e6897f0bb049aab4914e3d61f))

## [0.7.2](https://github.com/onlooker-community/ecosystem/compare/warden-v0.7.1...warden-v0.7.2) (2026-11-01)


### Bug Fixes

* **skills:** make skill shell blocks run from the tool shell :shell: ([#527](https://github.com/onlooker-community/ecosystem/issues/527)) ([dbbaee2](https://github.com/onlooker-community/ecosystem/commit/dbbaee23a28e1d6c3853b6b4d44ff00410503388))

## [0.7.1](https://github.com/onlooker-community/ecosystem/compare/warden-v0.7.0...warden-v0.7.1) (2026-10-08)


### Bug Fixes

* **plugins:** read config ints as ints in the user-scope five :shield: ([#422](https://github.com/onlooker-community/ecosystem/issues/422)) ([8689641](https://github.com/onlooker-community/ecosystem/commit/8689641c1d92fcaab67af25328104e0094fe5fd6))

## [0.7.0](https://github.com/onlooker-community/ecosystem/compare/warden-v0.6.5...warden-v0.7.0) (2026-10-04)


### Features

* **config:** add a validating integer accessor :shield: ([#415](https://github.com/onlooker-community/ecosystem/issues/415)) ([879969e](https://github.com/onlooker-community/ecosystem/commit/879969ecc01cf1e293135d52c77aab4985575221))

## [0.6.5](https://github.com/onlooker-community/ecosystem/compare/warden-v0.6.4...warden-v0.6.5) (2026-09-22)


### Bug Fixes

* **hook-health:** stop a re-source relabeling lib_schema :relieved: ([#369](https://github.com/onlooker-community/ecosystem/issues/369)) ([ff2868f](https://github.com/onlooker-community/ecosystem/commit/ff2868f0f609ec29a1efcf665d873d0e5185ba82))

## [0.6.4](https://github.com/onlooker-community/ecosystem/compare/warden-v0.6.3...warden-v0.6.4) (2026-09-21)


### Bug Fixes

* **hook-health:** stop hooks/.. erasing the plugin name :label: ([#367](https://github.com/onlooker-community/ecosystem/issues/367)) ([90af8c1](https://github.com/onlooker-community/ecosystem/commit/90af8c19df9c3536695eaad585608a87a874947d))

## [0.6.3](https://github.com/onlooker-community/ecosystem/compare/warden-v0.6.2...warden-v0.6.3) (2026-09-19)


### Bug Fixes

* **hook-health:** see the runs that die without a trap :footprints: ([#341](https://github.com/onlooker-community/ecosystem/issues/341)) ([92a1a59](https://github.com/onlooker-community/ecosystem/commit/92a1a59d26e571dd13698125346c9144766c23b6))
* **hook-health:** stop reading a killed hook as a healthy one :mag: ([#343](https://github.com/onlooker-community/ecosystem/issues/343)) ([6dfaaaf](https://github.com/onlooker-community/ecosystem/commit/6dfaaafe82c91e47606631f0675bba42f30b4230))

## [0.6.2](https://github.com/onlooker-community/ecosystem/compare/warden-v0.6.1...warden-v0.6.2) (2026-09-13)


### Bug Fixes

* **config:** resolve settings roots in the loader, not at call sites :compass: ([#327](https://github.com/onlooker-community/ecosystem/issues/327)) ([50c5687](https://github.com/onlooker-community/ecosystem/commit/50c56873299401296a6ba6436adba3d56477f331))

## [0.6.1](https://github.com/onlooker-community/ecosystem/compare/warden-v0.6.0...warden-v0.6.1) (2026-09-10)


### Bug Fixes

* **ecosystem:** let each hook keep its own name in the health log :mag: ([#309](https://github.com/onlooker-community/ecosystem/issues/309)) ([de701bf](https://github.com/onlooker-community/ecosystem/commit/de701bf958134709d0884aef018619c685b227de))

## [0.6.0](https://github.com/onlooker-community/ecosystem/compare/warden-v0.5.0...warden-v0.6.0) (2026-09-08)


### Features

* **ecosystem:** stamp the plugin version each session actually runs :mag: ([#305](https://github.com/onlooker-community/ecosystem/issues/305)) ([d58361d](https://github.com/onlooker-community/ecosystem/commit/d58361dbd22909d683087e1a0dde1d644cff6e42))

## [0.5.0](https://github.com/onlooker-community/ecosystem/compare/warden-v0.4.5...warden-v0.5.0) (2026-09-07)


### Features

* **hook-health:** let a record say which vendored copy wrote it :fingerprint: ([#290](https://github.com/onlooker-community/ecosystem/issues/290)) ([37bdbe5](https://github.com/onlooker-community/ecosystem/commit/37bdbe55ec5a01ece82c34dfc8ee95a6c2eda64b))

## [0.4.5](https://github.com/onlooker-community/ecosystem/compare/warden-v0.4.4...warden-v0.4.5) (2026-09-06)


### Bug Fixes

* **events:** emit through the newest ecosystem, not the first one listed :satellite: ([#276](https://github.com/onlooker-community/ecosystem/issues/276)) ([1b3541c](https://github.com/onlooker-community/ecosystem/commit/1b3541c8bbeaf9c00a992ee339e2a726fa9e087c))

## [0.4.4](https://github.com/onlooker-community/ecosystem/compare/warden-v0.4.3...warden-v0.4.4) (2026-09-05)


### Bug Fixes

* **hooks:** attribute nested sessions to their own id :straight_ruler: ([#252](https://github.com/onlooker-community/ecosystem/issues/252)) ([74b34ec](https://github.com/onlooker-community/ecosystem/commit/74b34ecdc038d1e90b7a236077601ea1b6ec9ee8))

## [0.4.3](https://github.com/onlooker-community/ecosystem/compare/warden-v0.4.2...warden-v0.4.3) (2026-09-03)


### Performance Improvements

* **clock:** stop paying python3 to ask what time it is :zap: ([#239](https://github.com/onlooker-community/ecosystem/issues/239)) ([2be081c](https://github.com/onlooker-community/ecosystem/commit/2be081c36ac7dd907ca55ce49bba51764aeb4396))

## [0.4.2](https://github.com/onlooker-community/ecosystem/compare/warden-v0.4.1...warden-v0.4.2) (2026-09-03)


### Bug Fixes

* **config:** honor CLAUDE_CONFIG_DIR for user settings :mag: ([#237](https://github.com/onlooker-community/ecosystem/issues/237)) ([057a40d](https://github.com/onlooker-community/ecosystem/commit/057a40d65d221dadef9d6fda235c87e032375235))

## [0.4.1](https://github.com/onlooker-community/ecosystem/compare/warden-v0.4.0...warden-v0.4.1) (2026-08-30)


### Bug Fixes

* **hook-health:** make duration_ms mean what it claims :straight_ruler: ([#215](https://github.com/onlooker-community/ecosystem/issues/215)) ([0db5750](https://github.com/onlooker-community/ecosystem/commit/0db57505a8beb1fee915457875ed45018de0ec40))

## [0.4.0](https://github.com/onlooker-community/ecosystem/compare/warden-v0.3.4...warden-v0.4.0) (2026-08-29)


### Features

* **hook-health:** measure latency for every plugin hook :bar_chart: ([#213](https://github.com/onlooker-community/ecosystem/issues/213)) ([afcc9ff](https://github.com/onlooker-community/ecosystem/commit/afcc9ffebb206a78330f03a17f82b20198873c37))

## [0.3.4](https://github.com/onlooker-community/ecosystem/compare/warden-v0.3.3...warden-v0.3.4) (2026-08-29)


### Bug Fixes

* **gates:** emit the documented permissionDecision deny shape :shield: ([#211](https://github.com/onlooker-community/ecosystem/issues/211)) ([c68e758](https://github.com/onlooker-community/ecosystem/commit/c68e758c48fbfe1359435ef7143724e3686968e2))

## [0.3.3](https://github.com/onlooker-community/ecosystem/compare/warden-v0.3.2...warden-v0.3.3) (2026-08-29)


### Bug Fixes

* **plugins:** vendor config-loader.sh into every plugin :relieved: ([#209](https://github.com/onlooker-community/ecosystem/issues/209)) ([b23c291](https://github.com/onlooker-community/ecosystem/commit/b23c291a1283324171a6fd414a2ecc7b3e766eb4))

## [0.3.2](https://github.com/onlooker-community/ecosystem/compare/warden-v0.3.1...warden-v0.3.2) (2026-08-22)


### Bug Fixes

* **config:** let every config lib find the loader from its own path :broom: ([#198](https://github.com/onlooker-community/ecosystem/issues/198)) ([249fe41](https://github.com/onlooker-community/ecosystem/commit/249fe41bf191db48239c2028ba77a10b3dcb03af))

## [0.3.1](https://github.com/onlooker-community/ecosystem/compare/warden-v0.3.0...warden-v0.3.1) (2026-08-01)


### Bug Fixes

* **plugins:** glob-discover ecosystem root so sub-plugins work from cache :relieved: ([#110](https://github.com/onlooker-community/ecosystem/issues/110)) ([3639240](https://github.com/onlooker-community/ecosystem/commit/3639240383e1b820e5d8ea42639e0b863ef0d90e))

## [0.3.0](https://github.com/onlooker-community/ecosystem/compare/warden-v0.2.0...warden-v0.3.0) (2026-07-03)


### Features

* **plugins:** installation enables plugins — remove per-plugin 'enabled' config key ([#108](https://github.com/onlooker-community/ecosystem/issues/108)) ([45e4e6b](https://github.com/onlooker-community/ecosystem/commit/45e4e6bd29a0a7545dbd5007bf3f09600e1be391))

## [0.2.0](https://github.com/onlooker-community/ecosystem/compare/warden-v0.1.0...warden-v0.2.0) (2026-06-02)


### Features

* **warden:** untrusted-content gate enforcing the Agents Rule of Two :shield: ([#53](https://github.com/onlooker-community/ecosystem/issues/53)) ([210aa51](https://github.com/onlooker-community/ecosystem/commit/210aa51bff66226a0eec1f17292a2af4ea4ef56a))

## Changelog
