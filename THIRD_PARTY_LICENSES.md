# Telarmux third-party notices

The [project license](LICENSE) preserves the upstream notice. Its references to separate server directories concern the historical tree. These services are absent from this checkout.

The application bundles the Ghostty engine, Oniguruma, tmux, utf8proc, libevent and ncurses. Their notices are copied into the application under Contents/Resources/Notices. The Rust helper uses the locked dependencies listed in [Cargo.lock](Native/AgentMemory/Cargo.lock), including SQLite via rusqlite. See [Ghostty build](Native/Telarmux/tools/ghostty.sh) and [tmux build](Native/Telarmux/tools/tmux.sh) for source revisions and hashes.

The disk image includes `THIRD_PARTY_NOTICES.txt` with [additional engine notices](Native/Telarmux/tools/engine-notices.txt), including simdutf, and notices for the Rust dependencies selected by Cargo for Apple Silicon. [Source revisions and versions](docs/dependencies.md) identify the build inputs. The [packager](Native/Telarmux/package.sh) collects the Rust notices offline from the locked dependency sources.

## Ghostty

- **License:** MIT License
- **Copyright:** Copyright (c) 2024 Mitchell Hashimoto, Ghostty contributors
- **Source:** https://github.com/ghostty-org/ghostty

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
