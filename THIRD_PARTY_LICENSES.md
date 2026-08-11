# Third-Party Licenses and Notices

The MIT License in [`LICENSE`](LICENSE) applies to material authored for
SwiftParticleMenuDemo. It does not replace or override the terms of the
third-party material listed below.

## Character corpus

### All-Chinese-Character-Set

- Upstream project: <https://github.com/wy-luke/All-Chinese-Character-Set>
- Upstream author/maintainer: `wy-luke` and project contributors
- Material used by this repository:
  - `tools/charset/3500.txt`, sourced from `source/3500.txt`
  - `tools/charset/symbols.txt`, sourced from `source/symbols.txt`
- Purpose: defines the common Chinese, Latin, numeric, punctuation, and symbol
  coverage used to generate Particle Text glyph resources.

As checked on 2026-08-11, the upstream repository does not declare a license
in its root or README. Consequently, these two character-list files are **not
covered by SwiftParticleMenuDemo's MIT License**. Copyright and other rights
remain with their upstream author(s) and contributor(s). This notice provides
attribution only and is not a license grant. Confirm redistribution permission
with the upstream rights holder before publishing or redistributing copies.

The configured `Microsoft YaHei UI` font is loaded from the developer's local
Windows installation during asset generation. No Microsoft font file is
included in this repository.

## Menu Studio runtime dependencies

The checked-in Menu Studio browser bundle contains code from these direct
runtime dependencies:

| Component | Bundled version | Copyright notice | License | Upstream |
| --- | --- | --- | --- | --- |
| Vue.js | 3.5.40 | Copyright (c) 2018-present, Yuxi (Evan) You | MIT | <https://github.com/vuejs/core> |
| Pinia | 3.0.4 | Copyright (c) 2019-present Eduardo San Martin Morote | MIT | <https://github.com/vuejs/pinia> |
| Element Plus | 2.14.3 | Copyright (c) 2020-PRESENT Element Plus | MIT | <https://github.com/element-plus/element-plus> |
| Element Plus Icons Vue | 2.3.2 | Copyright (c) 2020-PRESENT Element Plus | MIT | <https://github.com/element-plus/element-plus-icons> |

These components are provided under the following MIT terms:

> Permission is hereby granted, free of charge, to any person obtaining a copy
> of this software and associated documentation files (the "Software"), to deal
> in the Software without restriction, including without limitation the rights
> to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
> copies of the Software, and to permit persons to whom the Software is
> furnished to do so, subject to the following conditions:
>
> The above copyright notice and this permission notice shall be included in
> all copies or substantial portions of the Software.
>
> THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
> IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
> FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
> AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
> LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
> OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
> SOFTWARE.

Build-time dependencies and the complete resolved JavaScript dependency graph
are recorded in `tools/menu_designer/pnpm-lock.yaml`; each installed package
retains its own upstream license and notice.
