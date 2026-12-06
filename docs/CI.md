# CI and local verification

**GitHub Actions CI is disabled.** The `CI` workflow (`.github/workflows/ci.yml`) stays in the repository
unchanged but is disabled in the repository settings (`gh workflow list --all` shows it as `disabled_manually`),
so pushes run nothing. Every check it ran is now run locally before a merge, with the commands below. The
GitHub Pages workflows (`gh_pages_cleanup.yml`, `gh_pages_readme.yml`), Dependabot and `update-schemas.yml` still
run.

Prerequisites on every host: Flutter 3.50.0 stable (Dart 3.14), melos (`dart pub global activate melos`), submodules
initialised (`git submodule update --init --recursive`), `git config core.hooksPath .githooks`, then
`melos bootstrap`. Desktop hosts also need Rust stable (`cargo`) and Amazon Corretto 21 ≥ 21.0.13.1 (found through
`TACHI_JAVA_HOME`, then `C:\Program Files\Amazon Corretto\jdk21.0.13_1`, then `JAVA_HOME`). Linux additionally
needs `clang cmake ninja-build pkg-config libgtk-3-dev libwebkit2gtk-4.1-dev libsqlite3-dev xvfb`. No step
contacts a source site: never set `MBC_LIVE_SOURCES` for a verification run.

`dart run tool/verify_local.dart` runs the Windows or Linux portion in order and prints a pass/fail summary
(`--list` shows the steps, `--only`/`--skip` take step names). Run each suite from the repository root; `dart test`
inside a package fails with "Flutter SDK required".

## Former required checks

| Former check | Host | Local commands |
|---|---|---|
| Analyze | any | `melos run verify_format`; `dart analyze --fatal-infos` (root; covers every workspace package — `melos run analyze` is the per-package `lib/` variant); `dart run tool/generate_android_aidoku_fixtures.dart --check`; jsoup JNI drift: `melos run jnigen`, then `git status --porcelain -- packages/jsoup_jni/lib/src/bindings` must print nothing |
| Test (windows-latest) | Windows | `flutter test test --no-pub` and `flutter test packages/<pkg>/test --no-pub` for every package with a `test/` directory (`desktop_webview` with `--concurrency 1`; `wasmer_runner` from inside its package — `cd packages/wasmer_runner && flutter test` — because the root does not depend on it and its native asset is not found from the root); not from the root: `jsoup_jni` (its `dart_test.yaml` skips the `jni` tag, which a root run bypasses; the JNI backend is optional and CI never ran it — when needed, `melos run jni_setup`, then `dart test -t jni --run-skipped <file>` one file per run from `packages/jsoup_jni`), `swiftsoup` (macOS/iOS only) and `web_wasm_runner` (browser-only, covered by Test (Web)) — elsewhere both exit 79 "No tests ran"; first `cd tools/tachi-source-runner && ./gradlew --offline test installDist fixtureJar_prefs fixtureJar_cloudflare` so the Tachi loader and e2e tests run instead of skipping |
| Test (ubuntu-latest) | Linux | the same suites; CI also ran the Gradle `test` task here. Coverage (`melos run test`) is optional — Codecov uploads stopped with CI |
| Test (macos-14) | macOS arm64 | the same suites (CI used `melos run flutter_test && melos run dart_test_no_coverage`), plus `flutter test packages/swiftsoup/test --no-pub` from the root (macOS only: the root depends on `swiftsoup`, so its build hook's CodeAsset is built and `swiftsoup_init()` loads it; elsewhere the file is `@TestOn('mac-os')` and nothing runs) |
| Test (Web) | any with Chrome | `melos run web_test` (`flutter_web_test`, then `dart_web_test`; `verify_local.dart` runs them as `test:web-dart` and `test:web-flutter`); `dart_web_test` runs only the packages with browser tests (aidoku_plugin_loader, manga_backup_core, mangabackupconverter_cli, source_runtime, source_runtime_testing, web_wasm_runner) — a package whose tests are all `@TestOn('vm')` exits 79 "No tests ran" and, with failFast, would cancel the rest, so it belongs in the script's `ignore` list. The Flutter half stalls on some Windows Chrome installs even for a fresh `flutter create` app; run `melos run dart_web_test` alone there and record it |
| Build CLI for Windows x64 | Windows | `dart run scripts/package_cli.dart` (set `TACHI_JAVA_HOME`); `dart run scripts/smoke_packaged_cli.dart --receipt build/package-smoke-windows.json`; `dart run tool/check_evidence_receipts.dart build/package-smoke-windows.json`; `dart run tool/check_evidence_receipts.dart`; installer (release only): Inno Setup `ISCC /DBundleDir=<repo>\build\package\windows-x64 /DAppVersion=<version> packages/mangabackupconverter_cli/installer/windows_setup.iss` |
| Build CLI for Linux x64 | Linux | `cd packages/mangabackupconverter_cli && dart build cli`; `dart run scripts/package_cli.dart`; `xvfb-run -a dart run scripts/smoke_packaged_cli.dart --receipt build/package-smoke-linux-x64.json` (CI gated packaging and smoke only on tags); the smoke's scrubbed-PATH check fails on a host with a distro `java` in `/usr/bin` (the scrubbed PATH keeps the OS directories) — use a host without one, or record it |
| Build CLI for macOS arm64 | macOS | `cd packages/mangabackupconverter_cli && dart build cli`; `dart run scripts/package_cli.dart`; `dart run scripts/smoke_packaged_cli.dart --receipt build/package-smoke-macos-arm64.json` (gating only on tags) |
| Build Flutter for Android | Windows or macOS | `flutter build apk --debug`; `flutter build apk --release`; `melos run jnigen:android`, then `git status --porcelain -- packages/source_runtime_android/lib/src/bindings` must print nothing; `dart run scripts/generate_notices.dart android --check` (needs the `android/gradlew` the APK build creates); `python -I scripts/android_package_check.py build/app/outputs/flutter-apk/app-release.apk build/android-package-check.json --build-dir build`; release artefact: `flutter build appbundle --release` |
| Build Flutter for iOS (Without Signing) | macOS | `flutter build ios --release --no-codesign`; `scripts/ios_package_check.sh build/ios/iphoneos/Runner.app build/ios-package-check.json` (never in CI; required here); `dart run scripts/generate_notices.dart ios --check`; tagged releases: `dart run scripts/build_gpl_source_archive.dart --ref <sha> --tag <tag> --out build/gpl-source`. Revert Flutter's `ios/` migrations before committing |
| Build Flutter for MacOS | macOS | `flutter build macos --release` (DMG for releases: `create-dmg … build/macos/Build/Products/Release/mangabackupconverter.app`) |
| Build Flutter for Linux | Linux | `flutter build linux --release` (AppImage for releases: `appimagetool` over `build/linux/x64/release/bundle/` plus `linux/appimage/*`) |
| Build Flutter for Windows x64 | Windows | `flutter build windows --release` (MSIX for releases: `dart run msix:create --build-windows false`) |
| Build Flutter for Web | any | `cd packages/mangabackupconverter_cli && dart run sqflite_common_ffi_web:setup --force`, then `flutter build web --release` |

## Other gates

| Gate | Command |
|---|---|
| Rust crates | `cargo test` in `packages/desktop_webview/helper` and in `packages/scraper/rust` (desktop hosts) |
| Third-party notices | `dart run scripts/generate_notices.dart android --check` (after an APK build) and `… ios --check` |
| Evidence receipts | `dart run tool/check_evidence_receipts.dart` (plus each new smoke receipt) |
| Benchmark results | `dart run tool/check_benchmark_results.dart` (was part of the non-gating `benchmarks` job; the benchmarks themselves are re-run by hand when the sizing rules, worker libraries or QuickJS pin change — see below) |
| Packaging smoke | `scripts/smoke_packaged_cli.dart` on each desktop OS (above) |

Hosts: Windows covers the Windows rows, Android and Web; WSL2 (Ubuntu, WSLg) covers the Linux rows — work from a
clone on the Linux filesystem, never `/mnt/c`, so `.dart_tool` and `build/` are not shared with Windows; macOS
covers the macOS and iOS rows. Record which host ran what in the PR.

---

# Flutter Web Branch Previews: Deploying Each Branch to GitHub Pages

It's common for Flutter apps to include a web demo for the `main` branch hosted on Github Pages, but this can also be done for every branch in your repo. This allows any branch to be previewed and makes reviewing Pull Requests much more convenient with a live preview available. I previously used a slightly different version of this for a Godot 3 team project and all the team members really appreciated the web branch previews when doing code review.

This involves three workflow files: deploying the Flutter Web app, generating an index file, and cleaning up deleted branches.

* Live Demo: [getboolean.github.io/flutter_deploy_branch_demo](https://getboolean.github.io/flutter_deploy_branch_demo)

## Prerequisites

This GitHub Pages setup requires the Flutter `#` from [HashUrlStrategy](https://api.flutter.dev/flutter/package-flutter_web_plugins_url_strategy/HashUrlStrategy-class.html), so ensure it is not disabled for your Flutter Web CI builds deployed to GitHub Pages. If it is disabled, the Navigator 2.0 subroutes will prevent GitHub Pages from resolving the correct app when refreshed.

For example, in your CI workflow using the argument `--dart-define ENABLE_HASH_URL_STRATEGY=true`

```dart
void main() {
  final useHashUrlStrategy = Platform.environment['ENABLE_HASH_URL_STRATEGY'] ?? false;
  if (!useHashUrlStrategy) {
    setUrlStrategy();
  }
  runApp(MyApp());
}
```

## Workflow 1 - Deploy Flutter Web Branch Previews

This workflow file can be added to your `.github/workflows` directory, or integrated into your existing CI workflow. It will build Flutter for Web and deploy it to `gh-pages` under the branch name folder. After this section, the app should now be viewable at URL `gh_pages_url/branch_name`.

This workflow is configured to use a [Personal Access Token (PAT)](https://docs.github.com/en/authentication/keeping-your-account-and-data-secure/creating-a-personal-access-token) so that the index file workflow will be triggered. The PAT can be omitted if you do not add the index file workflow, or only run it manually.

```yaml
name: Deploy Branch Previews

# Can also be restricted by branches if you choose.
on:
  push:
    branches:
      - '**'
      - '!gh-pages'

# Write permissions need to be enabled for the workflow to write to GitHub Pages.
permissions:
  contents: write

jobs:
  deploy_web:
    name: Deploy Flutter Web to GitHub Pages
    runs-on: ubuntu-latest
    steps:
      - name: Checkout Repository
        uses: actions/checkout@v4
      - name: Install and set Flutter version
        uses: subosito/flutter-action@v2
        with:
          channel: "stable"
          flutter-version: "any"
          cache: true
          cache-key: "flutter-:os:-:channel:-:version:-:arch:-:hash:"
          cache-path: "${{ runner.tool_cache }}/flutter/:channel:-:version:-:arch:"
      - name: Get branch name from event
        id: branch-name
        uses: tj-actions/branch-names@v8
      - name: Build Web
        run: |
          flutter pub get
          flutter build web --release --base-href="/${{ github.event.repository.name }}/${{ steps.branch-name.outputs.current_branch }}/"
      - name: Deploy to GitHub Pages 🚀
        uses: JamesIves/github-pages-deploy-action@releases/v4
        with:
          # required for index file workflow to be triggered automatically
          token: ${{ secrets.PAT }}
          branch: gh-pages
          folder: build/web
          target-folder: "${{ steps.branch-name.outputs.current_branch }}"
```

### Repository Settings

* Enable read and write permissions for GitHub Actions
  * `Repository Settings > Actions > General > Workflows permissions`
* Enable GitHub Pages for your repository, see the below images for how it should look.
  * `Repository Settings > Pages`
  * Source: Deploy from a branch
  * Branch: `gh-pages` with `/ (root)` path

![Image description](https://dev-to-uploads.s3.amazonaws.com/uploads/articles/k5zd8ga3axhrb5txz70b.png)

![Image description](https://dev-to-uploads.s3.amazonaws.com/uploads/articles/72uu08bz39lhfd54t9ha.png)

## Workflow 2 - Generating the Index File

This workflow file should be added to your `.github/workflows` directory. It will create a `README.md` file in the `gh-pages` branch that links to each branch preview deployed to GitHub Pages. This workflow *must* be pushed to the `gh-pages` branch, otherwise it will not run.

This workflow requires the other two workflow files to use a [Personal Access Token (PAT)](https://docs.github.com/en/authentication/keeping-your-account-and-data-secure/creating-a-personal-access-token) to run automatically. If you are not comfortable with this, omit this workflow or only run it manually using `workflow_dispatch`.

```yaml
name: gh_pages_readme

on:
  push:
    branches:
      - "gh-pages"

jobs:
  gh_pages_readme:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
        with:
          fetch-depth: 0
          ref: gh-pages
      - name: Delete gh-pages README.md
        run: rm -f README.md
        # get list of branches and generate links to each branch's subfolder in the README.md file
      - name: Generate gh-pages README.md
        run: |
          echo "## Flutter Branch Web Previews" >> README.md
          echo "" >> README.md
          git branch -r | grep -v '\->' | grep -v 'origin/gh-pages' | while read remote; do git branch --track "${remote#origin/}" "$remote"; done
          for branch in `git branch -r | grep -v '\->' | grep -v 'origin/gh-pages'`; do echo "- [${branch#origin/}](./${branch#origin/}/)" >> README.md; done
      - name: Commit and push if changed
        run: |
          git config --global user.name 'GitHub Actions'
          git config --global user.email github-actions@github.com
          git add README.md
          git diff-index --quiet HEAD || git commit -m 'Update README.md'
          git push
```

![Image description](https://dev-to-uploads.s3.amazonaws.com/uploads/articles/9vdw2ljmgtwpgia1nlff.png)

*The generated index file is pretty barebones, but it gets the job done.*

## Workflow 3 - Deleted Branch Cleanup

Finally, we need to clean up deleted branches from `gh-pages`, otherwise the repository size will grow indefinitely. This workflow will run on branch deletions and remove the folder from `gh-pages` with the same name as the branch.

This workflow is configured to use a [Personal Access Token (PAT)](https://docs.github.com/en/authentication/keeping-your-account-and-data-secure/creating-a-personal-access-token) so that the index file workflow will be triggered.

```yaml
name: gh-pages-cleanup
on: delete

jobs:
  cleanup:
    name: Cleanup deleted branch from gh-pages
    runs-on: ubuntu-latest
    if: github.event.ref_type == 'branch'
    steps:
      - name: Checkout
        uses: actions/checkout@v4
        env:
          GITHUB_TOKEN: ${{ secrets.GITHUB_TOKEN }}
        with:
          lfs: true
          ref: gh-pages
          persist-credentials: false # otherwise, the token used is the GITHUB_TOKEN, instead of your personal access token.
          fetch-depth: 0 # otherwise, there would be errors pushing refs to the destination repository.
      - name: Get branch name
        id: branch-name
        uses: tj-actions/branch-names@v8
      - name: Remove deleted branch from gh-pages
        if: steps.branch-name.outputs.is_default == 'true'
        run: |
          git config user.name "Github Actions"
          git config user.email github-actions@github.com

          BASE_REF=$(printf "%q" "${{ github.event.ref }}")
          BASE_REF=${BASE_REF/refs\/heads\/}

          if test -d "$BASE_REF"; then
            echo "Deleting folder: $BASE_REF"
            git rm -rf "$BASE_REF"
            git commit -m "Remove deleted branch"
          else
            echo "Folder $BASE_REF does not exist"
          fi
      - name: Push changes
        uses: ad-m/github-push-action@v0.8.0
        with:
          # required for index file workflow to be triggered automatically
          github_token: ${{ secrets.PAT }}
          branch: gh-pages
```

Thanks for reading, hope it helps. I previously used an older version of this process for a Godot project, so most of this should be reusable in other languages/frameworks.

## Desktop CLI packaging and source-runner reports (`ci.yml`)

These jobs live in `.github/workflows/ci.yml`, not in the GitHub Pages workflows above. CI is disabled: the table
records what each job did; run the same commands locally (see *Former required checks*).

| Job | What it does | Gating |
|---|---|---|
| `build_cli_windows` | `dart run scripts/package_cli.dart` (the `dart build cli` bundle, the JVM worker, a JRE jlinked from the Corretto archive pinned in `tools/tachi-source-runner/runtime/jre-pins.json`, the WebView helper, licences, `runtime/runtime-manifest.json`), then `dart run scripts/smoke_packaged_cli.dart --receipt build/package-smoke-windows.json` and `tool/check_evidence_receipts.dart` on the receipt; the installer is compiled from the package | yes |
| `build_cli_linux`, `build_cli_macos` | the plain `dart build cli` bundle (gating, as before), then the same packaging and smoke steps with `continue-on-error` (Linux installs WebKitGTK 4.1 and runs the smoke under `xvfb-run`) | packaging and smoke are non-gating until the WebView helper has been built and run on those hosts |
| `benchmarks` | the KTD25 benchmarks per desktop OS (Ubuntu, Windows, macOS arm64): the Paperback real-bundle benchmark under JIT and AOT, and the Tachi worker benchmark in `--quick` mode; then `tool/check_benchmark_results.dart`; results are uploaded as `ktd25-benchmarks-<os>` | non-gating report (`continue-on-error`); timing is never asserted |

The JDK archive is cached by the hash of `jre-pins.json` (`build/runtime-cache/`). Raising the JRE pin means editing
that file (version and every SHA-256) and `JRE_FLOOR` in the worker together.

**Comparing benchmark reports.** `tool/check_benchmark_results.dart` (in the `benchmarks` job, non-gating) checks
that the committed results still match the committed rules and workers: the Tachi sizing rule's cited results exist
with the cited timestamps and derive every coefficient, a result that records its worker (`worker`, written by the
Tachi benchmark since U8b) names the current worker version and host compatibility, and the Paperback plan's
profile constants and QuickJS engine match its cited result. It checks only the results the rules cite (not, for
example, the macOS results), and the committed Tachi results predate the recorded worker identity, so their
worker version is reported rather than checked. Timings themselves are still compared by hand with the uploaded
report; re-run the full benchmark when the rule, the worker's host libraries or the QuickJS pin changes.

The benchmark commands the job ran (from the repository root, Corretto 21 on the path):

```bash
mkdir -p build/benchmarks
QJS_BENCH_OUT=build/benchmarks/paperback-bundles-jit.json flutter test packages/paperback_plugin_loader/benchmark/paperback_bundles_benchmark_test.dart
(cd packages/paperback_plugin_loader && dart build cli -t benchmark/bundle_benchmark_main.dart -o ../../build/bench-aot \
  && ../../build/bench-aot/bundle/bin/bundle_benchmark_main ../../fixtures/source_captures/paperback ../../build/benchmarks/paperback-bundles-aot.json)
(cd tools/tachi-source-runner && ./gradlew --quiet benchmark -PbenchmarkArgs="--quick" > ../../build/benchmarks/tachi-worker-quick.json)
dart run tool/check_benchmark_results.dart
```

None of these jobs contacts a source site: the benchmarks and the smoke test replay committed captures or run
offline. The packaging step downloads only the pinned JDK archive (checked against its SHA-256).

## Android release APK check (`ci.yml`, `build_android`)

After `flutter build apk --release` and the JNI bindings drift check, run (formerly `build_android` in CI)
`python3 -I scripts/android_package_check.py <universal apk> build/android-package-check.json --build-dir build`.
Keep the record with the PR's verification notes (CI uploaded it as `android-package-check`). The check fails when:
- minSdk is not 28, or targetSdk/compileSdk is below 36;
- an advertised ABI lacks QuickJS, wasm3 or the scraper;
- a packaged library differs from AGP's stripped output;
- a native or host library has no shipped notice;
- the APK holds an extension artifact, a capture, a catalog/fixture manifest, the test signer, a debug fixture
  asset folder, or names a known extension repository in its code.

Gradle resolves the app against `android/app/gradle.lockfile`. After a dependency change, regenerate it with
`cd android && ./gradlew :app:dependencies --write-locks` (it needs a prior Flutter build so that `gradlew` and
the plugin projects exist).

The Android integration suites (`integration_test/source_runners_android_test.dart`, U11-U14) were never run in CI:
they need an emulator or device and run locally (commands in the Android receipts README). They replay committed
captures and never contact a server, including on WebViews without `PROXY_OVERRIDE`: there the WebView cases skip.
