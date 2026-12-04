# Inventory modules fix report (Flutter only)

Date: 2025-12-03  
Scope: Issue Material (IMR), Scrap, Transfer — compare with `AvidusProduct-Frontend` (read-only).

## 1. Root cause — Issue Material infinite loading

**Cause:** `ImrListScreen` (and the same pattern on Transfer/Scrap lists) ran a **sequential** bootstrap in `initState`: `await sites.listAll()` → `await items/staff listAll()` → only then `await _load()`. `listAll` can issue many paginated requests (up to 50×100 rows). Until that chain finished, `_load()` never ran while `_loading` stayed `true`, so the UI showed an endless loader even when the IMR API was healthy.

**Secondary:** When an issue-date filter was applied, Flutter sent `issue_Date_from` / `issue_Date_to` as **YYYY-MM-DD** (`isoDateOnly`). The website sends **DD-MM-YYYY** (`toApiDate` in `IssuedMaterialRecordsPage.jsx`), which could make filtered lists appear empty (not the primary infinite-spinner case).

**Fix:** Bootstrap loads master data with `unawaited(...)` and calls `_load()` immediately. Issue-date filters use `apiDayDmy()` (DD-MM-YYYY).

## 2. Root cause — Scrap Edit infinite loading

**Cause:** `ScrapCreateScreen` (edit mode) set `_loadingDoc = true` and kept the form hidden until **both** `sites.listAll` + `items.listAll` **and** `getScrap` completed, strictly in sequence. Slow or failing master lists blocked `_loadExisting()`. Non-`ApiException` errors in `_loadExisting` did not clear `_loadingDoc`, so the spinner could persist forever.

**Fix:** `_bootstrap()` loads masters and `getScrap` **in parallel** (`Future.wait`), applies the document, uses `finally` to always clear `_loadingDoc`, and handles generic errors.

## 3. Transfer module

**Loading:** Same sequential `await _loadSites()` before `_load()` as IMR — fixed with the same bootstrap pattern.

**Parity vs website (`IntersiteInventoryTransferPage.jsx`):**

| Feature | Website | Flutter (after fix) |
|--------|---------|---------------------|
| List + pagination | Yes | Yes |
| Search | `search` query param | Yes (+ item/site fan-out when needed) |
| Filters: type, origin, dest, status, date | Yes | Yes (`created_from`/`to` as YYYY-MM-DD, matches web) |
| Create | Yes | Yes |
| View detail | Yes | Yes |
| Dispatch / Receive workflows | Yes | Yes (existing screens) |
| Edit pending transfer (PUT) | No dedicated web edit form | Flutter has edit where API allows (backend-supported; not on web UI) |
| Delete | Web via approval/rules | Flutter delete where permitted |

No Transfer API or layout gaps identified beyond the list bootstrap fix.

## 4. Website vs Flutter — missing / extra functionality

### Issue Material

| Item | Website | Flutter |
|------|---------|---------|
| List columns / sort | Yes | Yes |
| Filters: inventory type, site, issue date | Yes | Yes (+ search, issue type, item, WO, authorized-by — mobile extras using same list API) |
| Create | Yes | Yes |
| View / PDF | View (+ PDF on web) | View; PDF/share if already implemented on detail |
| Edit / Delete | **No** edit/delete in web API client | Edit/delete via existing backend PUT/DELETE (mobile; permission-gated) |

### Scrap

| Item | Website | Flutter |
|------|---------|---------|
| List + site filter | Yes | Yes |
| Search | Server `search` param | **Fixed:** server `search` (was client-only filter + large limit) |
| Create | Yes | Yes |
| Edit | No create-route edit on web | Yes (PUT) |
| Delete | List action | Yes |

### Transfer

See table in §3. Flutter aligns with web for list/create/view/status flows.

## 5. CRUD testing

| Module | Automated | Manual on device |
|--------|-----------|------------------|
| All | `flutter test` — **106 passed** | **Not run in this session** (staging API / emulator not executed here) |

Recommended manual checklist on staging:

- IMR: open list (no spinner stall), create, view, edit/delete if permitted, issue-date filter, search.
- Scrap: list, search, create, edit opens with prefilled lines, update, delete if permitted.
- Transfer: list, filters, create, view, dispatch/receive, edit/delete if permitted.

## 6. Filter and search testing

| Module | Change verified in code | Manual |
|--------|-------------------------|--------|
| IMR issue date | `apiDayDmy` matches web | Manual |
| Scrap search | `search` sent to API | Manual |
| Transfer dates | Already `isoDateOnly` (YMD) like web `parseDashboardYmd` | Manual |

## 7. Flutter files modified (this task)

- `lib/features/inventory/screens/inventory_screens.dart` — list bootstrap (IMR, Transfer, Scrap); Scrap edit bootstrap; Scrap list API search; IMR date filter format.
- `lib/core/utils/list_query.dart` — `apiDayDmy()` helper.
- `INVENTORY_MODULES_FIX_REPORT.md` — this report.

## 8. Backend not modified

No files under `AvidusProduct-Beckend` (or other backend paths) were changed in this task.

## 9. Website not modified

`AvidusProduct-Frontend` was used **read-only** for comparison only.

## 10. Remaining blockers

- **Device/emulator QA:** Rebuild APK with `--dart-define=API_BASE_URL=...` pointing at reachable staging (not `127.0.0.1` on a physical device unless port-forwarded).
- **IMR edit/delete on web:** Web does not expose these; Flutter uses backend endpoints that already exist — behavior is intentional mobile parity with API, not with web UI.
- **Master list slowness:** Sites/items still load in background; picker UX may be briefly empty until masters arrive (list no longer blocked).

## Rebuild staging APK (optional)

```powershell
Set-Location "...\BLDTrack-version-7-flutter"
flutter build apk --release --dart-define=API_BASE_URL=https://YOUR_STAGING_HOST
Copy-Item build\app\outputs\flutter-apk\app-release.apk "..\BldTrack-STAGING-release.apk"
```