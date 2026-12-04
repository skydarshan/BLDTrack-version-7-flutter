# Avidus Phase 1 Mobile — Work List (PDF-aligned)

**Source PDF:** `Avidus_Phase1_Mobile_Handoff_20Nov2026.pdf`  
**App:** `BLDTrack-version-7-flutter`  
**Backend:** `{host}/api/v1` · Contract: `API_CONTRACT.md` · `npm run test:contract`

**Legend:** `[x]` Done · `[~]` Partial · `[ ]` Pending · `—` Out of scope (PDF §22)

Open the PDF section → do only `[ ]` / `[~]` items below.

---

## PDF §1 — Phase 1 scope

### §1.1 In scope (build on mobile)

| PDF area | User outcome | Status | Work if not done |
|----------|--------------|--------|------------------|
| Platform | Login, app config, version 426, direct uploads, FCM devices, offline client_id | `[~]` | §3, §5, §11, §17 |
| Projects | Site-scoped project list and picker | `[x]` | — |
| Progress | 2D structure grid (`compact=1`) → unit/floor task list | `[ ]` | §7 (grid API + screen) |
| DPR | Create, edit, submit, labour and media, approve / send back | `[~]` | §9 labour + §5 direct upload |
| Actions | Unified approvals inbox + badge (DPR, task completion, documents) | `[ ]` | §10 |
| Documents | List/search per project, open latest revision, workflow from inbox | `[ ]` | §13 |
| Notifications | In-app list + push deep links | `[~]` | §11 FCM + routing |
| Quality (stretch) | Templates, inspections Pass/Fail/NA, snags + photos | `[ ]` | §14 (after MVP) |

### §1.2 Not available yet (do not build)

| Item | Status |
|------|--------|
| Drawing pin routes on document revisions | `—` |
| quality_approval inbox type | `—` |
| Progress `GET .../structure/progress?mode=quality` | `—` |
| Full procurement / inventory / rate approval on mobile | `—` |
| CAD viewer, 3D model viewer | `—` |
| Org admin: folder templates admin, document approval settings UI | `—` |

### §1.3 Suggested implementation order (planning)

Do in this order (matches PDF):

1. `[~]` Login, config, headers, errors → finish §2, §3, §17  
2. `[ ]` Projects + progress grid + node tasks → §6–§7  
3. `[~]` DPR + uploads + client_id → §5, §9  
4. `[ ]` Inbox + DPR/document approvals → §10, §13.5  
5. `[ ]` Documents list + open file → §13  
6. `[~]` Push + deep links → §11  
7. `[ ]` Quality (if time) → §14  

---

## PDF §2 — Conventions

| # | PDF requirement | Status | App action |
|---|-----------------|--------|------------|
| 2.1 | Every authenticated call: `Authorization`, `Content-Type`, `X-App-Platform`, `X-App-Version` | `[ ]` | `lib/core/network/api_client.dart` |
| 2.1 | `GET /app/config` and `/health` without auth (still send version headers) | `[ ]` | Same + cold start in `app.dart` |
| 2.2 | Success/error envelope handling | `[x]` | `api_helpers.dart` |
| 2.3 | Pagination (`page`, `limit`, `data.pagination`) | `[x]` | Used on lists |
| 2.4 | 400 — show message + field errors | `[~]` | Verify forms show `errors` |
| 2.4 | 401 — re-login or refresh token | `[~]` | Today: clear session only; add refresh if API supports |
| 2.4 | 403 — module off / permission / site | `[~]` | Friendly site message pending |
| 2.4 | 404 — not found | `[x]` | — |
| 2.4 | 409 — conflict | `[~]` | client_id flows not built |
| 2.4 | 426 — blocking update screen | `[ ]` | New screen + interceptor |
| 2.4 | 429 — backoff and retry | `[ ]` | Dio retry policy |
| 2.5 | Tenant from JWT (no tenant header) | `[x]` | — |

---

## PDF §3 — Platform: auth, version, config

| # | PDF requirement | Status | App action |
|---|-----------------|--------|------------|
| 3.1 | `POST /auth/login` | `[x]` | `auth_api.dart` |
| 3.1 | `POST /auth/logout` | `[x]` | Missing device delete before logout → §11.2 |
| 3.1 | `GET /auth/me` — permissions, assigned sites[] | `[x]` | Cache in `AuthProvider` |
| 3.1 | Login flow: login → token → `/auth/me` → `POST /devices` when push on | `[ ]` | Devices + FCM |
| 3.1 | Logout: `DELETE /devices/:fcmToken` → logout → clear storage | `[ ]` | `auth_provider.dart` |
| 3.2 | 426 body `APP_UPDATE_REQUIRED` + store_url | `[ ]` | §2.4 |
| 3.3 | `GET /app/config?platform=&version=` on cold start | `[ ]` | New `AppConfigApi` + bootstrap |
| 3.3 | Use `server_time`, `version`, `features`, `upload_purposes[]`, `modules` | `[ ]` | Gating direct upload + modules |
| 3.3 | If `direct_uploads` false → legacy multipart | `[ ]` | After §5 |
| 3.4 | `GET /organizations/current` (optional) | `[ ]` | For `documents_config` |

---

## PDF §4 — Organisation, modules and permissions

| # | PDF requirement | Status | App action |
|---|-----------------|--------|------------|
| 4.1 | Submodule keys: projects, tasks, task_progress, dpr, structure, progress_model, documents, drawings, quality | `[~]` | `org_modules.dart` — align tab visibility |
| 4.2 | Hide tabs/screens when submodule or permission missing | `[~]` | §16.1 full matrix on bottom nav |
| 4.3 | Non–Super Admin: assigned sites only; 403 on other sites | `[x]` | Server filter + access helpers |
| 4.4 | Permission matrix (project list, grid, tasks, DPR, inbox, documents, quality) | `[~]` | Map each screen in §16.2 |

**§4.4 minimum permissions — screen checklist**

| Screen | Submodule | Permission | Status |
|--------|-----------|------------|--------|
| Project list | projects | project:read | `[x]` |
| Progress grid | structure / progress_model | projectstructure:read OR projectmodel:read | `[~]` progress model exists, not grid |
| Task detail / progress | tasks, task_progress | task:read, taskprogress:create | `[x]` |
| DPR | dpr | dpr:read, create, submit, approve | `[x]` |
| Inbox | per type | Same as web approver | `[ ]` unified inbox |
| Documents | documents / drawings | document:read, drawing:read | `[ ]` |
| Document workflow | — | document:update / drawing:update | `[ ]` |
| Quality | quality | qualitychecklist:read, snag:read | `[ ]` |

---

## PDF §5 — Direct uploads and files

| # | PDF requirement | Status | App action |
|---|-----------------|--------|------------|
| 5.1 | Flow: presign → PUT S3 → confirm → use upload_id | `[ ]` | New direct upload service |
| 5.1 | Presign body: purpose, file_name, content_type, size, links | `[ ]` | |
| 5.1 | Confirm idempotent | `[ ]` | |
| 5.2 | Purposes: dpr_media, task_media, document, drawing, image, attachment | `[ ]` | From config/purposes API |
| 5.3 | `GET /uploads/:id`, download with disposition; refetch URL | `[ ]` | No long-lived cache |
| 5.4 | `client_id` on DPR create + task progress; 200/201 synced, 409 rules | `[ ]` | `dpr_api`, `tasks_api`, local UUID |

---

## PDF §6 — Projects and site scope

| # | PDF requirement | Status | App action |
|---|-----------------|--------|------------|
| 6 | `GET /projects` site-filtered | `[x]` | `projects_api.dart` |
| 6 | `GET /projects/:id` — 403 if not assigned | `[x]` | |
| 6 | `GET /projects/:id/constraints` (optional) | `[ ]` | §15 |

---

## PDF §7 — Structure tree and progress grid

| # | PDF requirement | Status | App action |
|---|-----------------|--------|------------|
| 7.1 | Structure CRUD, flat, resolve, progress, model, grid, node tasks | `[~]` | Admin CRUD in app; mobile field app needs grid only |
| 7.2 | **Mobile default:** `GET /projects/:id/structure/grid?compact=1` | `[ ]` | `structure_api.dart` + new UI |
| 7.2 | Response: legend, summary, buildings, floors, tiles, cores, unplaced | `[ ]` | `progress_grid_screen` |
| 7.3 | `GET .../structure/:nodeId/tasks?compact=1` | `[ ]` | Add `compact=1` query |
| UX | Grid → tap tile → task list; pull-to-refresh; no 3D required | `[ ]` | Replace/alongside `ProgressModelView` |

**Note:** Today app uses `GET .../structure/progress` + `ProgressModelView` (web-style). PDF wants **grid + compact=1**.

---

## PDF §8 — Tasks and task progress

| # | PDF requirement | Status | App action |
|---|-----------------|--------|------------|
| 8.1 | Task list/detail; filters; tree/timeline (web-heavy) | `[x]` | Mobile: grid drill-down enough |
| 8.1 | Show `actual_start`, `actual_end`, `expected_progress`, `delayed_by_days` | `[ ]` | `task_detail_screen.dart` |
| 8.2 | `POST /tasks/:id/progress` + optional client_id | `[~]` | POST yes; client_id no |
| 8.2 | `POST /tasks/:id/constraints` (raise constraint) | `[ ]` | §15 |
| 8.2 | Completion approval via inbox `task_completion` | `[~]` | Separate task approvals screen |

---

## PDF §9 — Daily progress reports (DPR)

| # | PDF requirement | Status | App action |
|---|-----------------|--------|------------|
| 9 | CRUD, today, pending approvals, missing, submit, approve, revise, delete media | `[x]` | `dpr_api.dart` + screens |
| 9.1 | Labour array on create/update | `[ ]` | `dpr_editor_screen.dart` |
| 9.2 | Weather: humidity, wind, shift, workable, workable_hours | `[~]` | Partial condition/temp/remarks |
| 9.3 | Media via direct upload `dpr_media` (prefer presign for video) | `[ ]` | §5 |
| 9.4 | Approve/revise via inbox or direct API | `[x]` detail; `[ ]` from unified inbox |
| Optional | PDF, labour-pdf, prefill-work-summary | `[~]` | prefill exists |

---

## PDF §10 — Approvals inbox

| # | PDF requirement | Status | App action |
|---|-----------------|--------|------------|
| 10 | `GET /approvals/inbox` with page, limit, type, site | `[ ]` | New `ApprovalsApi` |
| 10 | `GET /approvals/inbox/count` | `[ ]` | Tab badge |
| 10 | Types: dpr, task_completion, requisition_request, rate_comparative, document | `[ ]` | Phase 1: dpr, task_completion, document |
| 10 | Actions: DPR approve/revise; task completion; document `POST .../status` | `[~]` | DPR/task separate screens only |
| 10 | rate_comparative: navigate only, no inline approve | `[ ]` | If shown in inbox |
| 10 | Sort oldest request first | `[ ]` | Inbox UI |

**Today:** `/pms/approvals` (tasks) + `/pms/dpr/approvals` (DPR) — **not** `GET /approvals/inbox`.

---

## PDF §11 — Notifications and push

| # | PDF requirement | Status | App action |
|---|-----------------|--------|------------|
| 11.1 | `GET /notifications`, unread-count, mark read, read-all | `[x]` | `platform_apis.dart` |
| 11.1 | Preferences GET/PUT | `[x]` | Settings optional |
| 11.1 | Document notification types → document screen | `[ ]` | No documents module |
| 11.2 | `POST /devices` with FCM token | `[ ]` | firebase_messaging |
| 11.2 | Push data: type, id, entity_type, project_id, link (all strings) | `[~]` | Polling + local; not FCM payload |
| 11.2 | Route: dpr_*, task_*, document_* | `[~]` | Extend `push_notification_service.dart` |

---

## PDF §12 — Linked records

| # | PDF requirement | Status | App action |
|---|-----------------|--------|------------|
| 12 | `GET /links/:type/:id?types=...` | `[ ]` | Optional after MVP |

---

## PDF §13 — Documents and drawings

| # | PDF requirement | Status | App action |
|---|-----------------|--------|------------|
| 13.1 | Folders list filters (light); no full admin | `[ ]` | |
| 13.2 | Create after confirm: `POST /documents` with upload_id | `[ ]` | |
| 13.3 | List/search: `GET /documents`, `GET /documents/search?q=` | `[ ]` | New feature module |
| 13.4 | Open: `GET /documents/:id/latest-revision?disposition=inline` | `[ ]` | Viewer; refetch each time |
| 13.5 | Workflow: `POST /documents/:id/status` | `[ ]` | From Actions inbox |
| 13.6 | Status enum draft → for_review → approved → issued_for_construction | `[ ]` | |
| 13.7 | Inbox type `document` | `[ ]` | §10 |

**Today:** No `lib/features/documents/` — entire §13 pending.

---

## PDF §14 — Quality checklists and snags

| # | PDF requirement | Status | App action |
|---|-----------------|--------|------------|
| 14 | Templates, apply, inspections, unit-states, snags + photos | `[ ]` | Stretch / after MVP |

---

## PDF §15 — Constraints (optional)

| # | PDF requirement | Status | App action |
|---|-----------------|--------|------------|
| 15 | `GET/POST/PATCH/DELETE /projects/:id/constraints` | `[ ]` | Could have |

---

## PDF §16 — Mobile app: navigation and screens

### §16.1 Bottom tabs (suggested)

| Tab | When visible | PDF | Current app |
|-----|--------------|-----|-------------|
| Projects | project:read + PM on | Required | Tab “Projects” `[x]` |
| Progress | structure or progress_model read | Required | **Missing** (inside project detail only) |
| DPR | dpr:read | Required | **Missing tab** (under More) |
| Actions | inbox count > 0 or approver | Required | “Approvals” tasks only `[~]` |
| More | Documents, Quality, Settings, Logout | Required | More hub `[~]` no Documents |

### §16.2 Screen checklist

| Screen | PDF requirement | Status |
|--------|-----------------|--------|
| Projects | `GET /projects`; open progress/DPR/documents | `[~]` — no documents entry |
| Progress | grid `compact=1` → node tasks `compact=1`; legend | `[ ]` |
| DPR | list, create, labour, direct upload media, submit, client_id | `[~]` |
| Actions | inbox + badge; §10 actions | `[ ]` |
| Documents | list, search, latest-revision viewer | `[ ]` |
| Quality | templates, inspections, snags | `[ ]` |
| Settings | profile, notification prefs, version, logout | `[~]` |

### §16.3 Deep links

| Notification family | Open | Status |
|--------------------|------|--------|
| dpr_* | DPR detail / approval | `[~]` |
| task_* | Task / completion | `[~]` |
| document_* | Document detail | `[ ]` |
| Parse project_id from push | | `[~]` |

---

## PDF §17 — Mobile technical rules

| Topic | Rule | Status |
|-------|------|--------|
| Compact API | `compact=1` on grid, node tasks | `[ ]` |
| Signed URLs | Never store past expires_in | `[ ]` |
| Site scope | Friendly 403 message | `[ ]` |
| 426 | Block with store link | `[ ]` |
| Background upload | After presign for large files | `[ ]` |
| Rate comparative | Inbox opens screen only | `[ ]` |
| Procurement | Phase 1 optional (hide on mobile) | `[~]` | App has full procurement — product trim |

---

## PDF §18 — Acceptance criteria (sign-off)

### Must have

| # | Criterion | Status |
|---|-----------|--------|
| M1 | Login/logout; site-scoped projects | `[x]` |
| M2 | Progress grid compact + drill-down tasks | `[ ]` |
| M3 | DPR create/edit/submit with photo via **direct upload** | `[ ]` |
| M4 | Inbox badge; DPR and **document** approve/send back | `[ ]` |
| M5 | Documents: project list + open latest revision | `[ ]` |
| M6 | FCM register; one notification type deep link | `[ ]` |
| M7 | App config + 426 handling | `[ ]` |
| M8 | X-App-Platform / X-App-Version on all calls | `[ ]` |

**MVP: 1/8 complete**

### Should have

| # | Criterion | Status |
|---|-----------|--------|
| S1 | Task progress with client_id retry | `[ ]` |
| S2 | DPR revise with remarks from inbox | `[~]` |
| S3 | Document search by name | `[ ]` |

### Could have

| # | Criterion | Status |
|---|-----------|--------|
| C1 | Quality inspections | `[ ]` |
| C2 | Constraints list | `[ ]` |

---

## PDF §19 — API contract freeze

| # | Action | Status |
|---|--------|--------|
| 19 | Use frozen endpoints only; ignore unknown fields | `[ ]` Dev process |
| 19 | Confirm `npm run test:contract` on staging before integration | `[ ]` |

---

## PDF §20 — Postman collections

| # | Action | Status |
|---|--------|--------|
| 20 | Import handoff zip collections; variables baseUrl, accessToken, projectId | `[ ]` Team setup |
| 20 | Run folders in dependency order on staging | `[ ]` |

---

## PDF §21 — Web parity reference

| # | Action | Status |
|---|--------|--------|
| 21 | When in doubt, match React: gating + API order (see PDF table) | Ongoing |

---

## PDF §22 — Out of scope (do not build)

Drawing pins · quality_approval inbox · progress mode=quality · full folder admin · rate comparative approve UI · procurement/inventory primary · Phase 2 AI/HR/CAD/assets.

---

## Single work sequence (PDF §1.3 + §18)

Use this as your day-by-day list; tick in order:

```
[ ] 1.  §2.1 + §3.3 — Headers + GET /app/config cold start
[ ] 2.  §2.4 + §3.2 — HTTP 426 blocking update screen
[ ] 3.  §5 — Direct upload presign → PUT → confirm
[ ] 4.  §9.3 + §5.4 — DPR media direct upload + DPR client_id
[ ] 5.  §7.2–7.3 + §17 — structure/grid?compact=1 + node tasks compact + Progress screen
[ ] 6.  §8.1 — Task delay/plan fields on detail
[ ] 7.  §10 — GET /approvals/inbox + count + Actions screen + badge
[ ] 8.  §13 — Documents list, search, latest-revision, POST /status
[ ] 9.  §10 + §13.5 — Document approve/send back from inbox
[ ] 10. §3.1 + §11.2 — POST/DELETE /devices + FCM + deep links
[ ] 11. §16.1–16.2 — Bottom nav: Projects | Progress | DPR | Actions | More
[ ] 12. §9.1–9.2 — DPR labour + full weather
[ ] 13. §8.2 — Task progress client_id
[ ] 14. §14 — Quality (if time)
[ ] 15. §15 — Constraints (if time)
[ ] 16. §18 — Run Must-have checklist M1–M8 before sign-off
```

---

*Generated for PDF-side-by-side use. Update `[x]` / `[~]` / `[ ]` as you ship.*