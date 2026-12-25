# Telarmux dependency inventory

Scope covers the Apple Silicon source build of 1.3.0 (30), reviewed on 2026-12-25. Older installers have different dependencies. This is a build inventory. Some entries are used only by build tools, tests or other targets. Static linking and dead stripping can omit code from the final executable.

## Findings and changes

- The previous engine archive exported symbols from FreeType 2.13.2, libpng 1.6.43, zlib 1.3.1 and glslang 14.2.0. See [FreeType](https://nvd.nist.gov/vuln/detail/CVE-2026-23865), [libpng](https://github.com/pnggroup/libpng/security/advisories), [zlib](https://nvd.nist.gov/vuln/detail/CVE-2026-27171) and [glslang](https://osv.dev/vulnerability/OSV-2024-460). These version matches alone do not demonstrate an exploitable path in Telarmux. The build now uses CoreText and built-in Metal shaders. It removes the optional font and shader dependencies, including SPIRV-Cross, from the archive. HarfBuzz was already absent from the tested Mac archive. The build [checks the actual archive](../Native/Telarmux/tools/check-engine.py).
- [Ghostty 1.4.0](https://ghostty.org/docs/install/release-notes/1-4-0) replaces a development fork. The [local patch](../Native/Telarmux/tools/ghostty.patch) keeps in-memory settings, grid metrics, keyboard input and a wake signal without sending terminal bytes. The engine uses no crash reporter. OSV flags [CVE-2024-56803](https://osv.dev/vulnerability/CVE-2024-56803) against the 1.4.0 commit. The [maintainer advisory](https://github.com/ghostty-org/ghostty/security/advisories/GHSA-5hcq-3j4q-4v6p) lists only 1.0.0 as affected and 1.0.1 as patched. Telarmux explicitly disables title reporting and verifies the effective setting. The scanner still reports the match.
- The simdutf header declared 9.0.0 even though the Zig wrapper said 5.2.8. Version 9.6.0 includes the [Base64](https://github.com/simdutf/simdutf/security/advisories/GHSA-pw55-7mm7-cvhh) and [LASX](https://github.com/simdutf/simdutf/security/advisories/GHSA-2hcf-vh97-g9vq) corrections in 9.2.1. The listed CPU kernels differ from Apple Silicon. Oniguruma moved from 6.9.9 to the final [6.9.10 release](https://github.com/kkos/oniguruma/releases). Its repository is archived. Monitor this maintenance risk while Ghostty depends on it.
- The SQLite 3.55.0 amalgamation bundled by the Rust binding matched five FTS5 notices in OSV. They cover [cursor exhaustion](https://osv.dev/vulnerability/CVE-2026-152923), [page sizes](https://osv.dev/vulnerability/CVE-2026-154739), [prefix merges](https://osv.dev/vulnerability/CVE-2026-154740), [cursor identity](https://osv.dev/vulnerability/CVE-2026-154741) and [secure deletion](https://osv.dev/vulnerability/CVE-2026-154742). The [build helper](../Native/AgentMemory/cargo.sh) compiles a pinned **development snapshot** of SQLite with FTS5 and without loadable extensions. Its history includes all four upstream fix commits. The test suite and package scanner check the SQLite source ID. Prefer a stable release once it incorporates every fix.
- [libevent advisories](https://github.com/libevent/libevent/security/advisories) include issues through 2.1.12. The build requires stable 2.1.13 or later and links the event core. The HTTP examples and WebSocket server are outside this build.

## Review result

RustSec reported no warnings or vulnerabilities. The 50 external Rust entries matched their registry checksums and none had been yanked. OSV returned one match across those 50 versions and the 19 Git revisions below, the title-report mapping discussed above. The 42 CVE identifiers collected across the upstream notices and native checks had no match in the [CISA known exploited catalog](https://www.cisa.gov/known-exploited-vulnerabilities-catalog) dated 2026-12-23. Absence from that catalog does not establish safety. No unredacted secrets or transcripts are needed to repeat the review.

## Repeat the checks

```sh
python3 scripts/verify-local.py
python3 scripts/dependencies.py --audit
Native/AgentMemory/cargo.sh test
```

The offline check compares the crate list with [Cargo.lock](../Native/AgentMemory/Cargo.lock). After reviewing a lockfile update, run `python3 scripts/dependencies.py --write`. Review the native rows separately whenever a source pin or toolchain changes. The optional online check requires cargo-audit. It consults [RustSec](https://rustsec.org/) and sends public crate names, versions and upstream commit IDs to [OSV](https://osv.dev/). It exits nonzero for any match, including the disputed Ghostty mapping. No startup or background checks run in the app.

Also review [GitHub advisories](https://github.com/advisories) and [NVD](https://nvd.nist.gov/) for the specific native versions. Commit queries use upstream baselines and cannot validate local patches. Empty results may reflect missing coverage. Scan the checkout and the proposed commit range with Gitleaks in redacted mode. Do not upload source, profiles, logs or user data.

## Native and build inputs

| Component | Version or role | Upstream Git revision |
|---|---|---|
| tmux | 3.8a with local notifications | `f07aba2f99e150d262f28844c2ccd6a8a34fb809` |
| utf8proc | 2.11.3 | `e5e799221b45bbb90f5fdc5c69b6b8dfbf017e78` |
| libevent | 2.1.13_1 Homebrew | `79ddfb460847999b807cba76d04e73891f29c6ee` |
| SQLite | 3.56.0 development | `534d945ddbd5f51d67d070be11fae55804546566` |
| Oniguruma | 6.9.10 | `4ef89209a239c1aea328cf13c05a2807e5c146d1` |
| simdutf | 9.6.0 | `63c6779587cefaf043442fb248c594b71557336c` |
| Dear ImGui | 1.92.5 docking | `3912b3d9a9c1b3f17431aebafd86d2f40ee6e59c` |
| Ghostty | 1.4.0 with local patch | `83fb95624b0439ee660c2679b43b38c8b63769cd` |
| Highway | 1.2.0 | `66486a10623fa0d72fe91260f96c892e41aceb06` |
| Wuffs | 0.4.0-alpha.10 | `7411f488fe2e2c205c3d3b3d28638b7356522930` |
| libxev | event loop | `819ffa180ca20e31c7eded74e2e1aceb1eab557f` |
| vaxis | 0.6.0 | `6fd944a27fb3d6f596e981076381a3131f2448b4` |
| z2d | 0.13.0 | `40af3e84a4e15a9f31d126b3f281f23ce6a3dae5` |
| zig-objc | Objective-C bindings | `3352c12a868f8787ab71bf2ca6eab9fcfb635c52` |
| uucode | 0.2.0 | `ea62149739404a73c202b48a33bf6dd2af4bd9b0` |
| zf | 0.11.0 | `87153bb86b75d21fbac897b738f316d449f5d0c9` |
| translate-c | 2.0.0 build input | `02ff0c523fb92a38939b04d0145c4a9602a74d56` |
| zigimg | 0.1.0 transitive | `c701c9f99779d7ddf594dcc6da8f858fd277d61f` |
| aro | C parser for translate-c | `d0c8c4d9c55daa7ef6e40cf0f630a5b5e900989b` |

Other inputs include Homebrew ncurses 6.6 (20251230), Dear Bindings 0.17, JetBrains Mono 2.304, Nerd Fonts Symbols 3.4.0 and the Ghostty theme collection at 86a776d. The pinned Ghostty archive supplies the Zig package manifests and source hashes. The compiler is Zig 0.17.0. macOS supplies AppKit, Metal, CoreText, Swift and system libraries. Inspect each executable with `otool -L`. User-installed CLIs, their plugins and cloud services have independent update policies.

## Rust packages

The table includes optional and platform-specific entries in the lockfile. The SQLite binding uses the statically linked snapshot listed above.

<!-- cargo-lock -->
| Crate | Version | Dependency |
|---|---|---|
| [bitflags](https://crates.io/crates/bitflags/2.13.2) | 2.13.2 | Transitive |
| [block-buffer](https://crates.io/crates/block-buffer/0.10.4) | 0.10.4 | Transitive |
| [bytes](https://crates.io/crates/bytes/1.12.2) | 1.12.2 | Transitive |
| [cfg-if](https://crates.io/crates/cfg-if/1.0.5) | 1.0.5 | Transitive |
| [cpufeatures](https://crates.io/crates/cpufeatures/0.2.17) | 0.2.17 | Transitive |
| [crypto-common](https://crates.io/crates/crypto-common/0.1.7) | 0.1.7 | Transitive |
| [data-encoding](https://crates.io/crates/data-encoding/2.11.1) | 2.11.1 | Transitive |
| [digest](https://crates.io/crates/digest/0.10.7) | 0.10.7 | Transitive |
| [fallible-iterator](https://crates.io/crates/fallible-iterator/0.3.0) | 0.3.0 | Transitive |
| [fallible-streaming-iterator](https://crates.io/crates/fallible-streaming-iterator/0.1.9) | 0.1.9 | Transitive |
| [generic-array](https://crates.io/crates/generic-array/0.14.7) | 0.14.7 | Transitive |
| [getrandom](https://crates.io/crates/getrandom/0.3.4) | 0.3.4 | Transitive |
| [http](https://crates.io/crates/http/1.6.0) | 1.6.0 | Transitive |
| [httparse](https://crates.io/crates/httparse/1.10.1) | 1.10.1 | Transitive |
| [itoa](https://crates.io/crates/itoa/1.0.19) | 1.0.19 | Transitive |
| [libc](https://crates.io/crates/libc/0.2.192) | 0.2.192 | Direct |
| [libsqlite3-sys](https://crates.io/crates/libsqlite3-sys/0.41.0) | 0.41.0 | Transitive |
| [log](https://crates.io/crates/log/0.4.35) | 0.4.35 | Transitive |
| [memchr](https://crates.io/crates/memchr/2.8.4) | 2.8.4 | Transitive |
| [pkg-config](https://crates.io/crates/pkg-config/0.3.34) | 0.3.34 | Transitive |
| [ppv-lite86](https://crates.io/crates/ppv-lite86/0.2.21) | 0.2.21 | Transitive |
| [proc-macro2](https://crates.io/crates/proc-macro2/1.0.107) | 1.0.107 | Transitive |
| [quote](https://crates.io/crates/quote/1.0.47) | 1.0.47 | Transitive |
| [r-efi](https://crates.io/crates/r-efi/5.3.0) | 5.3.0 | Transitive |
| [rand](https://crates.io/crates/rand/0.9.5) | 0.9.5 | Transitive |
| [rand_chacha](https://crates.io/crates/rand_chacha/0.9.0) | 0.9.0 | Transitive |
| [rand_core](https://crates.io/crates/rand_core/0.9.5) | 0.9.5 | Transitive |
| [rusqlite](https://crates.io/crates/rusqlite/0.44.0) | 0.44.0 | Direct |
| [serde](https://crates.io/crates/serde/1.0.230) | 1.0.230 | Transitive |
| [serde_core](https://crates.io/crates/serde_core/1.0.230) | 1.0.230 | Transitive |
| [serde_derive](https://crates.io/crates/serde_derive/1.0.230) | 1.0.230 | Transitive |
| [serde_json](https://crates.io/crates/serde_json/1.0.157) | 1.0.157 | Direct |
| [sha1](https://crates.io/crates/sha1/0.10.7) | 0.10.7 | Transitive |
| [sha2](https://crates.io/crates/sha2/0.10.9) | 0.10.9 | Direct |
| [smallvec](https://crates.io/crates/smallvec/1.16.7) | 1.16.7 | Transitive |
| [syn](https://crates.io/crates/syn/2.0.119) | 2.0.119 | Transitive |
| [syn](https://crates.io/crates/syn/3.0.10) | 3.0.10 | Transitive |
| [thiserror](https://crates.io/crates/thiserror/2.0.24) | 2.0.24 | Transitive |
| [thiserror-impl](https://crates.io/crates/thiserror-impl/2.0.24) | 2.0.24 | Transitive |
| [tungstenite](https://crates.io/crates/tungstenite/0.28.0) | 0.28.0 | Direct |
| [typenum](https://crates.io/crates/typenum/1.20.1) | 1.20.1 | Transitive |
| [unicode-ident](https://crates.io/crates/unicode-ident/1.0.27) | 1.0.27 | Transitive |
| [utf-8](https://crates.io/crates/utf-8/0.7.6) | 0.7.6 | Transitive |
| [vcpkg](https://crates.io/crates/vcpkg/0.2.15) | 0.2.15 | Transitive |
| [version_check](https://crates.io/crates/version_check/0.9.5) | 0.9.5 | Transitive |
| [wasip2](https://crates.io/crates/wasip2/1.0.4+wasi-0.2.12) | 1.0.4+wasi-0.2.12 | Transitive |
| [wit-bindgen](https://crates.io/crates/wit-bindgen/0.57.1) | 0.57.1 | Transitive |
| [zerocopy](https://crates.io/crates/zerocopy/0.8.66) | 0.8.66 | Transitive |
| [zerocopy-derive](https://crates.io/crates/zerocopy-derive/0.8.66) | 0.8.66 | Transitive |
| [zmij](https://crates.io/crates/zmij/1.0.23) | 1.0.23 | Transitive |
