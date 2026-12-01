# Saved page numbering per app

Checked 2026-12-01 on fresh, disposable iOS 26.5 simulators. Only the apps'
own traffic was allowed: Aidoku loading the restored WeebCentral chapter, and
Paperback loading its built-in "Getting Started" series. No product code
changed. Backups referenced below stayed in a scratch folder; their SHA-256
digests are listed so they can be matched later.

| App | Field | Convention | Evidence |
| --- | --- | --- | --- |
| Mihon 0.21.3 | `BackupChapter.lastPageRead` (`chapters.last_page_read`) | **0-based page index** | Source, `ReaderViewModel.updateChapterProgress` at tag v0.21.3: `lastPageRead = page.index`, while the reader shows `currentPage = pageIndex + 1`. Resume sets `requestedPage = chapter.lastPageRead`. |
| Paperback 0.8.11-r2 | `__CHAPTER_PROGRESS_MARKER_V4-*`: `lastPage` (with `totalPages`, `completed`) | **0-based page index** (written and read) | Write side: stopped on reader "1 of 2" → app backup has `lastPage: 0`; stopped on "2 of 2" → `lastPage: 1`, `completed: true`. Read side: the same backup with `lastPage` set to `1` and `completed: false`, restored into a fresh install, opens on "2 of 2" (a fresh open shows "1 of 2"). |
| Aidoku 0.9.1 | `.aib` `history[].progress` (Core Data `History.progress`), with `total`, `completed` | **1-based page number** | Write side: stopped on reader "6 of 14" → store and app-made backup both have `progress: 6`. Read side: restored `progress: 4` opens on "4 of 14". The source (`ReaderViewController`) starts `currentPage` at 1 and saves it as `progress`. A completed chapter is written as `progress: -1`. |

## Consequences for the writers

- Mihon ↔ Paperback: both 0-based; copy the value.
- Mihon or Paperback → Aidoku: write `progress = index + 1`.
- Aidoku → Mihon or Paperback: read `index = progress - 1`, for `progress >= 1` only. Treat `progress <= 0` (completed is written as `-1`) as no page position.

Before commit 951a7784 the converter copied the number unchanged in every
direction. It now holds a 0-based page index and converts only at the Aidoku
boundary (`aidokuProgressToPageIndex` / `aidokuProgressFromPageIndex`).
Restore receipts `ios/mihon-to-aidoku-restore-simulator.json` and
`ios/paperback-to-aidoku-restore-simulator.json` show the effect: a 0-based
index 4 (the fifth page) reopens on page 4 of 14.

## Limits

- Paperback was measured on its 2-page built-in demo chapter. WeebCentral Step 2
  cannot be opened in Paperback 0.8 without a WeebCentral extension, which this
  check did not install. Values 0 and 1 cover both directions, but larger
  values were not exercised.
- Paperback 0.9 was not checked.
- Aidoku keeps the restored `total` (18) after the reader reports a different page
  count (14). Only `progress` decides where the reader opens.

## Evidence backups (scratch, not committed)

| File | SHA-256 | Content |
| --- | --- | --- |
| Paperback backup after "1 of 2" | `343e505d1607c8dbd4b2f300eb47ff14339e26c973d0fc1aad672f2e95addb17` | `lastPage: 0`, `completed: false` |
| Paperback backup after "2 of 2" | `8a5dc0b7768418a3d9448b17d0faf66f9e84392f3817ed13445697b7f451a702` | `lastPage: 1`, `completed: true` |
| First backup with `lastPage` set to 1 (restored) | `a7ac597699fc52ebb6e34a4399d20cb2ad2155356835b8b3d751542890de60bd` | opens on "2 of 2" |
| Aidoku backup after "6 of 14" | `4609307d7690b93c63a90595d8956464c0913e919645dd01ee2c5de6dcc2ec9d` | `progress: 6`, `total: 18` |
