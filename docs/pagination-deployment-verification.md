# Pagination and deployment verification

## Scope and source files

This is a read-only, source-level review plus offline Flask test-client checks. No Azure SQL database, App Service, or external service was contacted. No source code was changed.

The files previously named `app(2).py` and `SQLQuery1.sql` are not present in this checkout. The current route source is [app.py](../app.py). The available SQL source is [database/ddl_create_tables.sql](../database/ddl_create_tables.sql), plus [database/views_procedures.sql](../database/views_procedures.sql) and [database/dml_sample_data.sql](../database/dml_sample_data.sql). Therefore, this report can compare application queries to the repository schema, but cannot confirm that the live Azure database has that exact schema.

### Current verification state

| Area | Result |
|---|---|
| SQL text and ordering | **Verified in source:** every app-generated `OFFSET`/`FETCH NEXT` statement has an `ORDER BY` and a deterministic ID tiebreaker, or a unique sort key. SQL execution on SQL Server is **not verified**. |
| Count logic | **Verified in source:** count predicates match list filters, and joins are one-to-one/many-to-one under the repository constraints. Actual Azure counts and data are **not verified**. |
| Flask route and template pagination | **Verified offline with mocks:** route parsing, clamping, headers, context, links, and template rendering. Actual records and page transitions on Azure are **not verified**. |
| Mobile and keyboard use | **Partly reviewed statically:** responsive wrapping, minimum control size, focus styling, and DOM order are present. Real browser/phone and assistive-technology behavior are **not tested**. |
| Azure settings and rotation | **Not verified:** source documents the settings but cannot show their deployed values, whether a credential was rotated, or whether an old credential still works. |

## 1. Requirement 1 — Pagination SQL verification

### Every paginated query found

The route layer passes a `limit` to these service functions, which append the literal `OFFSET ? ROWS FETCH NEXT ? ROWS ONLY` clause (`app.py:299-328,710-732,1058-1103,1212-1243`; service references below). The last two values passed to `pyodbc` are the effective offset and limit. SQL Server receives `?` as ODBC parameters.

There are ten paginated query implementations. The service-list implementation is used in three ways: homepage (limit 3), public catalog (default 20 or requested limit), and admin all-services moderation. The SQL in this section is copied from the service modules, with the service/project optional filter branches called out immediately below the base statement.

#### Catalog categories — admin list

`services/catalog.py:4-20`; admin calls with `active_only=False`, so there is no `WHERE` clause.

```sql
SELECT
    CategoryID,
    CategoryName,
    Description,
    IsActive
FROM dbo.AICategory
ORDER BY CategoryName, CategoryID
OFFSET ? ROWS FETCH NEXT ? ROWS ONLY;
```

The optional active-only branch used by other, unpaginated category lookups is `WHERE IsActive = 1`.

#### Catalog skills — admin list

`services/catalog.py:29-49`; admin calls with `active_only=False`, so there is no `WHERE` clause.

```sql
SELECT
    s.SkillID,
    s.CategoryID,
    c.CategoryName,
    s.SkillName,
    s.Description,
    s.IsActive
FROM dbo.AISkill AS s
INNER JOIN dbo.AICategory AS c
    ON c.CategoryID = s.CategoryID
ORDER BY c.CategoryName, s.SkillName, s.SkillID
OFFSET ? ROWS FETCH NEXT ? ROWS ONLY;
```

With `active_only=True`, the exact additional predicate is `s.IsActive = 1 AND c.IsActive = 1`; this mode is used in non-paginated forms.

#### Catalog services — homepage and public listing

`services/catalog.py:65-120`; `GET /` calls the same function with `limit=3` and no offset (`app.py:289-297`), so it executes this query with offset 0 and limit 3. `GET /services` passes the validated page limit and offset (`app.py:305-328`).

```sql
SELECT
    s.ServiceID,
    s.FreelancerID,
    s.CategoryID,
    c.CategoryName,
    s.Title,
    s.Description,
    s.Price,
    s.DeliveryDays,
    s.ImageURL,
    s.Status,
    s.CreatedAt,
    CONCAT(u.FirstName, N' ', u.LastName) AS FreelancerName,
    f.ProfessionalTitle,
    f.IsAvailable,
    dbo.fn_CalculateFreelancerRating(f.FreelancerID) AS AverageRating
FROM dbo.AIService AS s
INNER JOIN dbo.Freelancer AS f
    ON f.FreelancerID = s.FreelancerID
INNER JOIN dbo.UserAccount AS u
    ON u.UserID = f.UserID
INNER JOIN dbo.AICategory AS c
    ON c.CategoryID = s.CategoryID
WHERE s.Status = 'Active'
    AND u.Status = 'Active'
    AND c.IsActive = 1
ORDER BY s.CreatedAt DESC, s.ServiceID DESC
OFFSET ? ROWS FETCH NEXT ? ROWS ONLY;
```

For public filters, the function conditionally appends `AND s.CategoryID = ?`; if a search term is present, it appends `AND (s.Title LIKE ? OR s.Description LIKE ? OR c.CategoryName LIKE ?)`. The search value is bound three times as `%<search>%`. If both filters are present, category is bound first, followed by the three search values, then offset and limit. The homepage does not request the count query.

The admin all-services list calls the same SQL builder with `active_only=False`, no category/search/freelancer filters, and the following exact `WHERE` omission: the statement above has no `WHERE` clause. Its order and page clause remain unchanged (`app.py:1086-1088`).

#### Posted open projects

`services/projects.py:5-56`; route `GET /projects` (`app.py:710-732`).

```sql
SELECT
    p.ProjectID,
    p.ClientID,
    p.CategoryID,
    c.CategoryName,
    p.Title,
    p.Description,
    p.Budget,
    p.Deadline,
    p.Status,
    p.CreatedAt,
    CONCAT(cu.FirstName, N' ', cu.LastName) AS ClientName,
    cl.ClientType,
    cl.OrganizationName,
    (
        SELECT COUNT(*)
        FROM dbo.Proposal AS pr
        WHERE pr.ProjectID = p.ProjectID
    ) AS ProposalCount
FROM dbo.Project AS p
INNER JOIN dbo.Client AS cl
    ON cl.ClientID = p.ClientID
INNER JOIN dbo.UserAccount AS cu
    ON cu.UserID = cl.UserID
INNER JOIN dbo.AICategory AS c
    ON c.CategoryID = p.CategoryID
WHERE p.ProjectType = 'Posted'
    AND p.Status = 'Open'
    AND cu.Status = 'Active'
ORDER BY p.CreatedAt DESC, p.ProjectID DESC
OFFSET ? ROWS FETCH NEXT ? ROWS ONLY;
```

The optional category predicate is `AND p.CategoryID = ?`. Search appends `AND (p.Title LIKE ? OR p.Description LIKE ? OR c.CategoryName LIKE ?)` with the same search term bound three times. Category, search values, offset, and limit are bound in that order.

#### Manager freelancer summary

`services/admin.py:13-22`.

```sql
SELECT *
FROM dbo.vw_FreelancerProjectSummary
ORDER BY NetEarnings DESC, CompletedProjects DESC, FreelancerName ASC, FreelancerID ASC
OFFSET ? ROWS FETCH NEXT ? ROWS ONLY;
```

#### Manager client summary

`services/admin.py:25-34`.

```sql
SELECT *
FROM dbo.vw_ClientProjectSummary
ORDER BY TotalSpending DESC, TotalProjects DESC, ClientName ASC, ClientID ASC
OFFSET ? ROWS FETCH NEXT ? ROWS ONLY;
```

#### Manager project/payment summary

`services/admin.py:37-46`.

```sql
SELECT *
FROM dbo.vw_ProjectPaymentSummary
ORDER BY ProjectID DESC
OFFSET ? ROWS FETCH NEXT ? ROWS ONLY;
```

#### Admin users

`services/admin.py:49-70`.

```sql
SELECT
    u.UserID,
    r.RoleName,
    u.FirstName,
    u.LastName,
    CONCAT(u.FirstName, N' ', u.LastName) AS FullName,
    u.Email,
    u.Country,
    u.Status,
    u.CreatedAt,
    u.LastLoginAt
FROM dbo.UserAccount AS u
INNER JOIN dbo.Role AS r
    ON r.RoleID = u.RoleID
ORDER BY u.UserID ASC
OFFSET ? ROWS FETCH NEXT ? ROWS ONLY;
```

#### Admin disputes

`services/admin.py:234-272`.

```sql
SELECT
    d.DisputeID,
    d.AssignmentID,
    a.ProjectID,
    p.Title AS ProjectTitle,
    d.Subject,
    d.Description,
    d.Status,
    d.ResolutionNotes,
    d.CreatedAt,
    d.ResolvedAt,
    CONCAT(ru.FirstName, N' ', ru.LastName) AS RaisedByName,
    CASE
        WHEN hu.UserID IS NOT NULL THEN CONCAT(hu.FirstName, N' ', hu.LastName)
    END AS HandledByName
FROM dbo.Dispute AS d
INNER JOIN dbo.Assignment AS a
    ON a.AssignmentID = d.AssignmentID
INNER JOIN dbo.Project AS p
    ON p.ProjectID = a.ProjectID
INNER JOIN dbo.UserAccount AS ru
    ON ru.UserID = d.RaisedByUserID
LEFT JOIN dbo.UserAccount AS hu
    ON hu.UserID = d.HandledByUserID
ORDER BY
    CASE d.Status
        WHEN 'Open' THEN 0
        WHEN 'UnderReview' THEN 1
        ELSE 2
    END,
    d.CreatedAt DESC,
    d.DisputeID DESC
OFFSET ? ROWS FETCH NEXT ? ROWS ONLY;
```

#### Admin refundable payments

`services/admin.py:324-354`.

```sql
SELECT
    py.PaymentID,
    py.AssignmentID,
    a.ProjectID,
    p.Title AS ProjectTitle,
    py.TransactionReference,
    py.Amount,
    py.PaymentMethod,
    py.Status AS PaymentStatus,
    py.PaidAt,
    a.Status AS AssignmentStatus,
    CONCAT(cu.FirstName, N' ', cu.LastName) AS ClientName
FROM dbo.Payment AS py
INNER JOIN dbo.Assignment AS a
    ON a.AssignmentID = py.AssignmentID
INNER JOIN dbo.Project AS p
    ON p.ProjectID = a.ProjectID
INNER JOIN dbo.Client AS c
    ON c.ClientID = p.ClientID
INNER JOIN dbo.UserAccount AS cu
    ON cu.UserID = c.UserID
WHERE py.Status = 'Completed'
    AND a.Status = 'Active'
ORDER BY py.PaidAt DESC, py.PaymentID DESC
OFFSET ? ROWS FETCH NEXT ? ROWS ONLY;
```

### Count SQL and comparison

Count statements are separate statements from the page SELECTs. They use `COUNT_BIG(*)` and return one scalar row. Exact source forms are:

```sql
-- Categories (admin uses active_only=False)
SELECT COUNT_BIG(*) AS TotalCount FROM dbo.AICategory;

-- Skills (admin uses active_only=False)
SELECT COUNT_BIG(*) AS TotalCount
FROM dbo.AISkill AS s
INNER JOIN dbo.AICategory AS c ON c.CategoryID = s.CategoryID;

-- Services: same joins and optional predicates as list_services; admin has no WHERE.
SELECT COUNT_BIG(*) AS TotalCount
FROM dbo.AIService AS s
INNER JOIN dbo.Freelancer AS f ON f.FreelancerID = s.FreelancerID
INNER JOIN dbo.UserAccount AS u ON u.UserID = f.UserID
INNER JOIN dbo.AICategory AS c ON c.CategoryID = s.CategoryID;

-- Open projects: same joins and predicates as list_open_projects.
SELECT COUNT_BIG(*) AS TotalCount
FROM dbo.Project AS p
INNER JOIN dbo.Client AS cl ON cl.ClientID = p.ClientID
INNER JOIN dbo.UserAccount AS cu ON cu.UserID = cl.UserID
INNER JOIN dbo.AICategory AS c ON c.CategoryID = p.CategoryID
WHERE p.ProjectType = 'Posted'
    AND p.Status = 'Open'
    AND cu.Status = 'Active';

-- Admin users, disputes, manager report row counts:
SELECT COUNT_BIG(*) AS TotalCount FROM dbo.UserAccount;
SELECT COUNT_BIG(*) AS TotalCount FROM dbo.Dispute;
SELECT COUNT_BIG(*) AS TotalCount FROM dbo.Freelancer;
SELECT COUNT_BIG(*) AS TotalCount FROM dbo.Client;
SELECT COUNT_BIG(*) AS TotalCount FROM dbo.Project;

-- Refundable payments: same eligibility predicates as list_refundable_payments.
SELECT COUNT_BIG(*) AS TotalCount
FROM dbo.Payment AS py
INNER JOIN dbo.Assignment AS a ON a.AssignmentID = py.AssignmentID
WHERE py.Status = 'Completed' AND a.Status = 'Active';
```

For public services, the count includes `s.Status = 'Active'`, `u.Status = 'Active'`, and `c.IsActive = 1`, plus the same optional category/search predicates used in the list SELECT. For open projects, count and page both use the three fixed predicates plus identical optional category/search predicates. Thus, source-level predicate drift was not found.

The joins in the list/count pairs do not appear to multiply base rows under this repository schema: service joins use the service, freelancer, account, and category keys; project joins use project, client, account, and category keys; users join to the role key; disputes/refunds join through primary and foreign keys. The relevant uniqueness/FK definitions are in `database/ddl_create_tables.sql` (tables and keys at lines 46-141, 162-255, 282-302, 611-629, and 712-735). Manager counts use the base `Freelancer`, `Client`, and `Project` tables; the corresponding views select one row per respective base entity (`database/views_procedures.sql:124-227,231-311` and `vw_ProjectPaymentSummary` at lines 13-63).

The count and page are separate SELECTs with no explicit shared snapshot transaction in `app.py` or these service functions. Concurrent inserts/deletes/status changes can therefore make the rendered total briefly differ from the page rows. This is a low-frequency consistency issue, not a static predicate mismatch. If strict point-in-time totals are required, use an appropriate snapshot transaction for count plus page query, or accept and document eventual page-count changes.

### SQL Server validity, ordering, and indexes

- **Syntax:** SQL Server supports `ORDER BY … OFFSET … ROWS FETCH NEXT … ROWS ONLY` (SQL Server 2012+). The project targets SQL Server 2017+ in README. Every paged statement has `ORDER BY`. This is a static syntax assessment only; actual Azure execution remains untested.
- **Determinism:** Each order includes an ID tiebreaker: `ServiceID`, `ProjectID`, `SkillID`, `FreelancerID`, `ClientID`, `UserID`, `DisputeID`, or `PaymentID`. Category name is unique in the schema and also has `CategoryID` as a tiebreaker. Manager project summaries order by the unique `ProjectID`.
- **Potential index work:** Existing DDL indexes include AI service `(CategoryID, Status)`, project `(CategoryID, Status)`, payment `(AssignmentID, Status) INCLUDE (Amount)`, and dispute `(Status, HandledByUserID)` (`database/ddl_create_tables.sql:789-842`). They do not directly match all page orderings. After capturing Azure actual execution plans, evaluate service `(Status, CreatedAt, ServiceID)`, open-project `(ProjectType, Status, CreatedAt, ProjectID)` (and a category-led variant if plans justify it), refundable payment `(PaidAt, PaymentID)`, and dispute status-priority/date/ID access. Manager sort values are calculated summaries, so inspect plans before considering any view/index design. No index change is recommended from source alone.

## 2. Requirement 2 — Four-page functionality and usability

### What source and offline tests verify

- `/services` parses `limit`/`offset`, counts matching active services, clamps/aligns offset, requests the page, passes `services_pagination`, and returns total/limit/offset headers (`app.py:26-80,305-328`). The template includes the shared pagination partial after service cards (`templates/services.html:30-32`).
- `/projects` does the same for open posted projects (`app.py:710-732`; `templates/projects.html:58-60`).
- `/admin` has six independent states: `users`, `categories`, `skills`, `services`, `disputes`, and `refundable_payments` (`app.py:1058-1103`).
- `/manager` has three independent states: `freelancer_summaries`, `client_summaries`, and `project_payments` (`app.py:1212-1243`).
- Pagination links are assembled by one `url_for` helper using all current query arguments (`app.py:68-73`); the partial uses the helper and displays previous/next, page number, and range (`templates/_pagination.html:1-22`). Link-query encoding and independence are covered in `tests/test_pagination.py:222-241`.
- The admin template's users, services, categories, skills, disputes, and refund controls each use their own parameter names (`templates/admin.html:58-59,98-99,143-144,176-177,216-217,257-258`). Manager lists do likewise (`templates/manager.html:83-84,118-119,153-154`). Clicking a users page link changes `users_offset` and preserves the other list query values; this is tested at route/helper level, not with a live database.
- Current route/service tests use mocks. `tests/test_pagination.py` checks default/custom limits, invalid and over-maximum values, offset clamping, per-list arguments, link preservation, template rendering, and query ordering. It does **not** verify SQL rows/counts on Azure.

### Seed-data capacity versus default page size

The repository's SQL seed script expects 24 user accounts, 20 AI services, 25 projects, and 10 disputes, and explicitly expects 8 open projects (`database/dml_sample_data.sql:574-610`). One service is seeded inactive (`database/dml_sample_data.sql:248-276`), so the public `/services` filter should show 19 seeded active services if the Azure database contains this exact seed. The seed includes 10 freelancers and 10 clients.

At the default page size 20, the seed would show no next-page control for public services (19), open projects (8), admin categories (10), skills (20), services (20), disputes (10), or manager freelancer/client summaries (10 each). Admin users (24) and manager project summaries (25) should span two pages. Lower limits can exercise the other lists: use `limit=5` on `/services` and `/projects`, list-specific `*_limit=5` on admin/manager lists, and `refundable_payments_limit=1` for the small refundable list. The seeded payment/status flow suggests a small eligible refund list; confirm its count with Azure rather than relying on this static derivation.

These are counts expected from the checked-in seed script, **not verified counts from Azure**. The Azure database may contain a different data set. There is no page-size selector in the templates, so a user must start with a smaller query parameter to reveal page links when the total is at most 20; once visible, the links work with that limit.

### Mobile and keyboard assessment

- Static CSS has a global `:focus-visible` outline (`static/styles.css:36`), wrapping flex layout for the pager and controls (`static/styles.css:367-380`), and `min-height: 44px` pager targets (`static/styles.css:383-384`). The main stylesheet also has a small-screen breakpoint (`static/styles.css:329-330`); the table wrapper permits horizontal scroll (`static/styles.css:363-365`). This is evidence of intended responsive behavior, not a phone-browser test.
- Pager links are in document order after their list. Admin and manager have many per-row forms before each pager, so keyboard users may need to tab through row actions first. Disabled previous/next controls are non-link spans with `aria-disabled` and an accessible label; they are not in the tab order (`templates/_pagination.html:4-14`).
- Flask's test client rendered each relevant template offline, and the shared partial appeared with expected labels and state. No graphical browser was used. Actual 320–390px layout, zoom/reflow, keyboard traversal, and screen-reader announcements remain unverified.

### Route-level issue: admin actions discard page state

The pagination links preserve all per-list query parameters, so changing the users page alone does not reset the services page. However, admin POST handlers redirect to the bare admin route after a mutation (for example status/category/skill/service/dispute/refund handlers around `app.py:1106-1208`), and the forms do not carry pagination state (`templates/admin.html:35,85,125,151,167,183,207,243`). A successful update therefore returns the administrator to default list positions. Small fix if this is undesirable: include that section's current limit/offset in each form or redirect with the list state; do not change the SQL.

## 3. Requirement 3 — Unusual and legacy URL tests

The Flask test client was run with route service functions mocked, so these results verify routing/validation/clamping but not Azure counts. `@role_required` runs before the pagination parser (`app.py:253-267` and protected route decorators); unauthenticated requests redirect to login before parameter validation. The 400 handler renders the existing `error.html` template (`app.py:245-251`).

| URL | Authenticated admin behavior | Result and safety |
|---|---|---|
| `/admin?users_offset=9999` | `users_limit` defaults to 20. 9999 passes numeric/range validation, then `_pagination_state` clamps it to the last page boundary using the current users count. Other lists use their own defaults. In an offline mocked run with total 45, the users query was called with `(limit=20, offset=40)` and HTTP 200. | Correctly bounded; it does not issue a huge SQL offset. Actual last offset depends on Azure `COUNT_BIG`. With zero users, offset becomes 0 and the partial shows an empty message/back link. |
| `/admin?limit=0` | Each prefixed list falls back to the legacy generic `limit`, which is rejected because limit must be 1–100. | HTTP 400 for a signed-in admin. An anonymous request redirects to login first. |
| `/admin?limit=abc` | Same legacy fallback; non-digits are rejected. | HTTP 400 for a signed-in admin; anonymous users redirect first. |
| `/admin?limit=5&offset=5` | For each list without a prefixed parameter, the generic values are used. All six admin lists use limit 5 and effective offset 5 (unless a list has fewer rows, in which case it clamps). | HTTP 200. This legacy URL intentionally affects every admin list and every manager list. It is backward-compatible but not independent. New per-list URLs should be used to page a single collection. |

Other inspected edge cases: limits outside 1–100, negative or nonnumeric offsets, and offsets above 2,147,483,647 return 400; an offset larger than the last valid page but within the maximum clamps to that page; offsets are aligned down to a limit boundary; empty results with a positive requested offset show a “Back to first page” link. These paths are covered by source and offline tests (`app.py:26-65`; `tests/test_pagination.py:98-120,188-219`).

Per-list names are `users_limit/users_offset`, `categories_limit/categories_offset`, `skills_limit/skills_offset`, `services_limit/services_offset`, `disputes_limit/disputes_offset`, `refundable_payments_limit/refundable_payments_offset`; manager names are `freelancer_summaries_limit/freelancer_summaries_offset`, `client_summaries_limit/client_summaries_offset`, and `project_payments_limit/project_payments_offset`. A prefixed value overrides the generic fallback for that collection.

## 4. Requirement 4 — Credential and deployment security

### What is in source

- Flask uses `SECRET_KEY` from the process environment, with a generated random fallback (`app.py:182`). If Azure does not define a stable value, sessions will be invalidated on process restart and separate workers may disagree. `docs/azure-hosting.md:57-62` instructs maintainers to set a stable key, but that guide is not proof that App Service currently has one.
- `db.py` calls `load_dotenv()` and reads `DB_CONNECTION_STRING`, or `DB_SERVER`, `DB_NAME`, `DB_DRIVER`, `DB_TRUST_CERTIFICATE`, `DB_USER`, and `DB_PASSWORD` from environment variables (`db.py:17,75-108`). `DB_CONNECTION_STRING` takes precedence and can itself contain credentials. No database password is hardcoded in the connection-building code.
- `.env` exists locally and is excluded by `.gitignore` (`.gitignore:5-7`). `.env.example` is tracked and currently contains obvious placeholders, not a usable credential (`.env.example:1-23`). A current index-based scan found `.env` is not a tracked file and found no match for the local DB credential among currently tracked files. This does not inspect historical commits or another GitHub branch.
- The GitHub Actions deployment workflow references an Actions secret for the Azure publish profile (`.github/workflows/main_my-ai-freelancing-space.yml:43-51`); the value is not in the workflow. The workflow does not set `SECRET_KEY` or DB settings, so those are expected to be configured separately in App Service.
- The seed SQL inserts a password hash for demonstration accounts (`database/dml_sample_data.sql:35-36`) and README documents shared demo-account credentials. These are intentionally public demo credentials and must remain limited to demo data, not reused for production accounts.
- `docs/backend-audit.md:13,151` still says `.env.example` contains a specific database login/password, although the current file has placeholders. The audit report is stale and should be corrected so maintainers do not mistake the old finding for current source contents. This does not prove the previous credential was rotated.

### Rotation evidence not available

Neither repository state nor a masked App Service setting proves a password was rotated. To verify rotation, the maintainer should retain a dated change record (without the secret), confirm the old SQL credential is rejected, update the App Service setting to the new credential, restart the app, and verify a successful database-backed page. Also review Azure SQL audit/sign-in logs for use of the old login after the change. For the Flask key, verify the configured App Service setting is stable across restart and that a session behaves as intended. For the deployment publish profile, review the GitHub Actions secret update history/organization audit evidence and rotate the profile if exposure is suspected.

This checkout has a `.git` directory but no `git` executable was available in the shell, so Git commit history was not searched. GitHub-side secret scanning and historical-branch checks remain necessary. No secret values are included in this report.

## 5. Issues found

| ID | Location | Impact | Recommended smallest safe action |
|---|---|---|---|
| V-1 — Live SQL not executed | Missing `SQLQuery1.sql`; Azure SQL unavailable to this audit | Cannot confirm SQL compilation, deployed schema match, actual page rows/counts, query plans, or Azure-specific permission/network behavior. | In SSMS, connect read-only to the configured Azure database and execute the exact count/list statements above with the same filters/parameters. Capture result counts, page IDs, errors, and actual plans. Do not run installation/reset scripts. |
| V-2 — Seed default does not expose all page controls | `database/dml_sample_data.sql:574-610`; default limit 20 in `app.py:21-24` | Several seeded lists fit on one default page, so their pager is hidden. | For acceptance testing, start with a lower list-specific limit (5; 1 for the refundable list) and verify next/previous. If a reviewer requires visible controls at the default limit, add safe test records only to the disposable test database, not production. |
| V-3 — Count/page can race | Count and list calls are separate in `app.py:315-319,720-724,1060-1097,1214-1238` | Concurrent writes can make total metadata differ briefly from page content. | Decide whether exact snapshot consistency is required. If yes, use a read transaction with an appropriate snapshot isolation policy for each count/page pair; do not change DB isolation without checking Azure configuration. |
| V-4 — Generic legacy parameters page all collections | `app.py:26-45,1060-1074,1214-1223` | `/admin?limit=5&offset=5` and `/manager?...` changes all lists without a prefixed override. | Keep for backward compatibility if required; document it. Prefer per-list names in links and user instructions. Remove fallback only after confirming no old caller depends on it. |
| V-5 — Admin mutations reset pagination | `app.py:1106-1208`; forms in `templates/admin.html` | A mutation redirects to the bare dashboard, returning all lists to defaults. | Carry the relevant list's limit/offset through the form and redirect, or preserve a validated local return URL. |
| V-6 — Azure secret configuration unverified | `app.py:182`, `db.py:75-108`, `.github/workflows/main_my-ai-freelancing-space.yml:43-51` | A missing `SECRET_KEY` silently generates a new key; missing/mismatched DB settings prevent startup/data access. The workflow does not configure these values. | Confirm App Service environment settings in Azure Portal, keep secrets masked, restart and exercise the app. Do not infer rotation from placeholders. |
| V-7 — Git history not checked; prior audit text is stale | `.git` history unavailable in shell; `docs/backend-audit.md:13,151` | A removed credential can remain in old commits; stale report text misstates current `.env.example`. | Use GitHub secret scanning/history review (or a secret scanner configured not to print matches), rotate any historical exposure, and update the old report after verification. Do not rewrite history as part of this verification. |
| V-8 — Sort indexes need plan evidence | `database/ddl_create_tables.sql:785-842`; list queries in `services/*.py` | Page queries may sort/scan as data grows; source alone cannot establish the deployed cost. | Capture Azure actual execution plans/Query Store before adding indexes. Candidate keys are listed in section 1; do not add them without measured evidence. |
| V-9 — Hosting guide has stale app-state text | `docs/azure-hosting.md:3` | It says routes still use in-memory state, while the inspected current routes call SQL services. This may lead to wrong deployment assumptions. | Update the guide after confirming deployed branch/version and live settings. |

## 6. Manual testing instructions

### A. SSMS / Azure SQL — read-only verification

1. In Azure Portal, identify the intended SQL logical server and database name. In SSMS, connect directly to that database with a read-only login if available. Do not run `database/azure_sql_setup.sql`, `full_database_script.sql`, or reset scripts on the live database.
2. Open the exact SELECT and `COUNT_BIG` statements in section 1. For ODBC `?` parameters, declare local values in SSMS and substitute them only for the test session: use the same category/search, status conditions, offset, and limit that the browser URL sends. Never paste credentials into the query window or screenshots.
3. For each list, record: count result, first and last IDs on page 1, first and last IDs on page 2, row count per page, and whether any ID repeats across adjacent pages. Check page 2 uses the expected offset and that the count equals the number of qualifying rows across the complete filtered result.
4. Capture the actual execution plan for the services, project, dispute, refund, and manager queries. Compare it to existing indexes in `database/ddl_create_tables.sql`. Save screenshots with server/database details redacted as required by the assessment.
5. Compare Azure results with the seed expectations only if the deployed database was loaded from this exact script. Do not reset/reseed the production database to make a pagination test pass.

### B. Browser — page links and independent lists

1. Sign in as an administrator and a manager using accounts authorized for the deployment. Verify these pages load: `/services`, `/projects`, `/admin`, `/manager`.
2. Start with smaller test page sizes so seeded lists expose controls: `/services?limit=5&offset=0`; `/projects?limit=5&offset=0`; admin `/admin?users_limit=5&users_offset=0&services_limit=5&services_offset=0&disputes_limit=5&disputes_offset=0`; manager `/manager?freelancer_summaries_limit=5&freelancer_summaries_offset=0&client_summaries_limit=5&client_summaries_offset=0&project_payments_limit=5&project_payments_offset=0`. Use `refundable_payments_limit=1&refundable_payments_offset=0` to test a small refund list.
3. Follow Next and Previous. Confirm the displayed ID set changes without duplication, totals/ranges stay consistent, search/category filters remain in the URL, and advancing users leaves `services_offset` unchanged. Repeat for every admin/manager list.
4. Compare legacy `/admin?limit=5&offset=5` with the prefixed URL: the legacy form applies to all lists without prefixed values. Confirm malformed values return 400 when signed in; anonymous requests may redirect to login first.
5. Test a very large valid offset (for example `users_offset=9999`) and verify the route shows the last available page or a clear empty-state return link, rather than an unbounded query or blank list.
6. Use browser responsive mode at 320, 375, and 390 CSS pixels. Check the pager wraps, table sections scroll horizontally rather than widening the page, and the Previous/Next targets remain easy to tap.
7. Reload at the top of each page and use Tab/Shift+Tab only. Check visible focus, a sensible order through row actions then that list's pager, and that disabled pager controls are skipped. For stronger evidence, repeat with a screen reader and keyboard-only navigation.
8. Inspect DevTools Network response headers: single lists should return `X-Limit`, `X-Offset`, and `X-Total-Count`; admin/manager also return list-specific `X-Limit-*`, `X-Offset-*`, and `X-Total-Count-*` values.

### C. Azure App Service — deployment and rotation checks

1. In **App Service → Settings → Environment variables**, verify `SECRET_KEY` exists and is a stable secret, and inspect the names (not values) of `DB_SERVER`, `DB_NAME`, `DB_USER`, `DB_PASSWORD` or `DB_CONNECTION_STRING`, `DB_DRIVER`, `DB_TRUST_CERTIFICATE`, and `DB_CONNECTION_TIMEOUT`.
2. Verify the app setting targets the same database checked in SSMS and that `DB_CONNECTION_STRING` is not unexpectedly overriding the separate settings. Check App Service networking and Azure SQL firewall/private networking from the app's outbound path.
3. To rotate: have the Azure SQL owner change/create the least-privilege application login credential, update the corresponding App Service setting, save and restart the app, then verify a database-backed route and sign-in. Confirm the old credential fails without recording either value in chat, source, logs, or screenshots. Retain only the change date, owner, target login, and pass/fail evidence.
4. Verify `SECRET_KEY` survives restart by checking it remains configured and testing session behavior after restart. Review the GitHub Actions secret and Azure publish-profile lifecycle separately; the deployment publish profile is not the SQL credential.
5. Check Azure App Service and Azure SQL audit/diagnostic logs for startup errors and any use of a retired credential. Do not copy raw connection strings into tickets.

## 7. Final status checklist

- [x] Current repository files identified; supplied `app(2).py` and `SQLQuery1.sql` are absent.
- [x] Every source-level paginated SELECT located; each has deterministic ordering.
- [x] Source count predicates and join keys reviewed; no static duplicate/count mismatch found.
- [x] Four route/template flows rendered and pagination behavior tested offline with mocks.
- [x] Required unusual URLs exercised against Flask route logic with mocks; legacy generic behavior identified.
- [x] Current tracked `.env` status and placeholder example inspected without displaying secret values.
- [ ] Execute the exact SQL against Azure SQL and compare returned records/counts.
- [ ] Verify deployed Azure schema matches the checked-in schema.
- [ ] Test four pages with real Azure records across multiple pages.
- [ ] Test phone-width layout and keyboard/screen-reader behavior in a real browser.
- [ ] Verify App Service `SECRET_KEY` and database settings are present and stable.
- [ ] Obtain evidence of credential rotation and old-credential rejection.
- [ ] Review GitHub history/secret-scanning results and deployment-secret rotation evidence.

**Final assessment:** Pagination implementation is internally consistent and its Flask behavior passes offline tests. The database execution, live Azure record totals, browser accessibility/mobile behavior, deployed settings, and credential rotation remain unverified until the manual checks above are completed.
