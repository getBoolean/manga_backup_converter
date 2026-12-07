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
| Paperback 0.9 (r219) | `.pas5` `__CHAPTER_PROGRESS_MARKER_V5-*`: `position.index` (`kind: page`, with `totalPages`, `fraction`); it also restores `.pas4` and maps V4 `lastPage` to `position.index` unchanged | **0-based page index** (written and read) | Read side: restored `.pas4` with `lastPage: 4` (both `totalPages: 18` and `0`) lists Step 2 as "Page 5" and opens it on "5 of 14". Write side: closed the reader on "5 of 14" → the app's `.pas5` backup has `position.index: 4`, `totalPages: 14` (`ios/aidoku-to-paperback09-restore-simulator.json`). |
| Aidoku 0.9.1 | `.aib` `history[].progress` (Core Data `History.progress`), with `total`, `completed` | **1-based page number** | Write side: stopped on reader "6 of 14" → store and app-made backup both have `progress: 6`. Read side: restored `progress: 4` opens on "4 of 14". The source (`ReaderViewController`) starts `currentPage` at 1 and saves it as `progress`. A completed chapter is written as `progress: -1`. |

## Consequences for the writers

- Mihon ↔ Paperback: both 0-based; copy the value.
- Mihon or Paperback → Aidoku: write `progress = index + 1`.
- Aidoku → Mihon or Paperback: read `index = progress - 1`, for `progress >= 1` only. Treat `progress <= 0` (completed is written as `-1`) as no page position.

Before commit 951a7784 the converter copied the number unchanged in every
direction. It now holds a 0-based page index and converts only at the Aidoku
boundary (`aidokuProgressToPageIndex` / `aidokuProgressFromPageIndex`).
Inputs written before that commit stored index 4 (the fifth page) as Aidoku
`progress: 4`, which reopened on page 4 of 14. With the inputs regenerated at
875bb9dc, both `.aib` files store `progress: 5` and reopen on page 5 of 14
(`ios/mihon-to-aidoku-restore-simulator.json`,
`ios/paperback-to-aidoku-restore-simulator.json`).

## Confirmation on a real chapter (875bb9dc inputs)

Paperback 0.8.11 with WeebCentral 2.0.12 (numby 0.8) restoring the unmodified
`.pas4` files: Step 2's `lastPage: 4` is listed as "Page: 5" and opening the
chapter resumes on page 5 of 14, both with `totalPages: 18` (Aidoku origin) and
`totalPages: 0` (Mihon origin). `totalPages: 0` is accepted.

Paperback's **Read Now** button picks the chapter by progress-marker `time`, not
by page. The Mihon-origin file writes Step 2's marker `time` as 1970-01-01 (the
writer's unknown date) and Step 1's as 2024-01-01, so Read Now treats Step 1 as
the last read chapter and opens Step 2 from page 1. With only that `time` set to
a real date (scratch copy), Read Now resumes on page 5; with only `totalPages`
set to 14 it still starts on page 1. A partially read chapter's marker needs a
real `time` for Read Now to resume it (`ios/mihon-to-paperback-restore-simulator.json`).

Since ccc7d263, opened chapters share one read time. In the regenerated inputs
Step 1 and Step 2 both carry 2024-01-01 (a tie, because the inputs record no manga
last-read date or date added). Paperback 0.8 does not break that tie the same
way every time: with the ccc7d263 inputs Read Now resumed Step 2 on page 5 in
three runs, and with the f644867b inputs (same times, `lastPage` and
`totalPages`) it opened Step 2 at page 1 in one run for each file. A scratch copy
with only Step 2's marker `time` one second newer resumed on page 5. Opening
Step 2 from its row always resumed on page 5. Paperback 0.9's Continue resumed
page 5 with the tie. Since c741d287 fallback read times follow reading order (Step 2 one second after
Step 1); Read Now then resumed Step 2 on page 5 on two clean installs per file.

## Limits

- The Paperback write side (what Paperback stores when you stop on a page) was
  measured only on its 2-page built-in demo chapter (values 0 and 1). The read
  side is also confirmed with `lastPage: 4` on WeebCentral Step 2.
- Paperback 0.9 was checked on the simulator only, with the user's IPA. Its Continue
  button resumes Step 2 on page 5. Its chapter refresh failed on the ffc0bc4f
  inputs (tag ID with a space) and succeeds on the f644867b inputs (see the 0.9
  receipts).
- Aidoku keeps the restored `total` (18) after the reader reports a different page
  count (14). Only `progress` decides where the reader opens.

## Evidence backups (scratch, not committed)

| File | SHA-256 | Content |
| --- | --- | --- |
| Paperback backup after "1 of 2" | `343e505d1607c8dbd4b2f300eb47ff14339e26c973d0fc1aad672f2e95addb17` | `lastPage: 0`, `completed: false` |
| Paperback backup after "2 of 2" | `8a5dc0b7768418a3d9448b17d0faf66f9e84392f3817ed13445697b7f451a702` | `lastPage: 1`, `completed: true` |
| First backup with `lastPage` set to 1 (restored) | `a7ac597699fc52ebb6e34a4399d20cb2ad2155356835b8b3d751542890de60bd` | opens on "2 of 2" |
| Aidoku backup after "6 of 14" | `4609307d7690b93c63a90595d8956464c0913e919645dd01ee2c5de6dcc2ec9d` | `progress: 6`, `total: 18` |
| Paperback 0.9 backup after restoring Aidoku-to-Paperback.pas4 | `804701cf1d38f81306991a5b96f6de2539dd43924eb5d12eb376a6eb5b571212` | Step 2 `position.index: 4`, `totalPages: 18` |
| Paperback 0.9 backup after closing on "5 of 14" | `fcd19bac26c3dd3378081009ad184414c985ad46ec577bc66805f5b509268ffb` | Step 2 `position.index: 4`, `totalPages: 14` |
