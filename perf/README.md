# Performance tests

Repeatable speed checks for the web app and the Flutter mobile app. Every run
writes JSON to `perf-results/` and `npm run perf:check` compares it with
[`budgets.json`](budgets.json). CI writes the comparison table to the job summary.

## Web

```bash
export NEXT_PUBLIC_SUPABASE_URL=http://127.0.0.1:54321 NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY=dummy
npm run perf:web                      # build, then everything below
npm run perf:web -- --no-lighthouse   # skip Lighthouse (faster)
npm run perf:web -- -g "drag"         # only matching Playwright scenarios
```

`perf:web` builds with the `/preview` route enabled (no Supabase needed), then:

| Step | File | What it measures |
| --- | --- | --- |
| Bundle size | `scripts/check-bundle-size.mjs` | All client JS and CSS in `.next/static`: raw, gzip, brotli, largest chunk |
| Load | `perf/web/load.perf.ts` | Cold load of `/preview` (median of 3): FCP, LCP, CLS, TBT, JS/CSS/image KB actually downloaded, time and script ms to open a journal |
| Interactions | `perf/web/interactions.perf.ts` | Sticker drag (1 and 12 stickers), typing, save, page switch, camera-sized photo upload |
| Lighthouse | `scripts/lighthouse.mjs` | Mobile and desktop presets, median of 3 runs: scores, LCP, TBT, page weight |

Each Playwright scenario runs in two projects: **desktop** (1280×900) and
**mobile** (390×844, touch, CPU slowed 4×, close to a mid-range phone).

### Metrics

- **…ToPaint** (ms): from the input event's timestamp to the end of the next
  frame (requestAnimationFrame, then a task). The same idea as INP: handler,
  React render, style, layout and paint. Under 16 ms means the frame was not
  delayed; one frame at 60 Hz shows up as about 16–33 ms.
- **scriptMsPerMove** (ms): JavaScript time per pointer move during a drag, from
  Chrome's `Performance.getMetrics`.
- **clickToNewPage** (ms): click on next/previous until the new page content is
  in the DOM. Includes the 360 ms page-turn animation in `goPage`.
- **longestTaskMs**: the longest main-thread task while photos are processed.
  Anything over 50 ms is a moment where the page cannot respond.
- **libraryJsKb / libraryCssKb**: compressed bytes the browser downloaded.

### Budgets

Timing budgets have about 2× headroom over a local run because CI runners are
noisy; size budgets have about 10%. A result over its limit fails the CI
`performance` job. When something gets faster on purpose, lower its limit in
the same PR so the gain is protected.

## Mobile (Flutter)

The scenarios live here, not in `mobile/`, so they can be written before the app
lands without touching its code. `perf/mobile/install.sh` copies them in:

```bash
bash perf/mobile/install.sh            # into ./mobile
cd mobile
flutter drive --profile --driver=test_driver/perf_driver.dart --target=integration_test/perf_test.dart
cd .. && npm run perf:check
```

`install.sh` also writes `integration_test/perf_launch.dart`. For this app
(package `pin_paper` with `test/support/fake_backend.dart`) it starts signed in
against the in-memory backend with 12 seeded journals, so every scenario runs
with no network or secrets; seeding is not counted in startup time. For any
other app it calls `main()`. On Linux, `flutter_secure_storage` needs an
unlocked keyring: see `.github/workflows/mobile-perf.yml` for the
`dbus-run-session` + `gnome-keyring-daemon` wrapper.

Always use `--profile` on a real phone for numbers you trust; debug mode is
many times slower and the emulator in CI is only a trend line.

Scenarios: startup (to first rasterized frame), library scroll (flings),
opening a journal, typing, and dragging a sticker on a page with 12 stickers.
Each frame-timing scenario reports p90/p99 build time, p90 raster time and the
share of frames that missed the 16 ms budget (`jankyFramePercent`).

The scenarios find widgets by key. The app needs these `ValueKey`s; a scenario
whose key is missing is skipped and listed in the output:

| Key | Widget |
| --- | --- |
| `library-list` | the scrollable list or grid of journals |
| `journal-card-0` | the first journal in the library |
| `journal-page` | the open page canvas |
| `page-writing` | the page's main text field |
| `add-sticker` | a button that places a sticker on the page |
| `placed-sticker` | each sticker on the page |

For a true cold start on a device, also run
`flutter run --profile --trace-startup` and read `build/start_up_info.json`
(`timeToFirstFrameMicros`).

The `Mobile performance` workflow runs the scenarios on an Android emulator when
`mobile/` or `perf/mobile/` changes, and skips itself while there is no app.
