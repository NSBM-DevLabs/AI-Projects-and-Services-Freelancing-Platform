# Backend audit

## 1. Stack summary and assumptions

### Findings and assumptions

- **Application:** Python 3.10+ with Flask 3.1, Jinja templates, HTML forms, and small vanilla JavaScript helpers. The main WSGI entry point is `app.py`; it creates a module-level Flask app and can be run locally with `flask --app app run --debug` (README, “Run locally”). `gunicorn` is a declared deployment dependency.
- **Persistence:** Microsoft SQL Server through `pyodbc` and parameterized T-SQL in `db.py` and `services/*.py`. There is no ORM or migration framework. The database is created/updated through hand-run SQL scripts under `database/`; the SQL Server schema, stored procedures, views, functions, triggers, and sample data are the persistence layer. `marketplace.py` is a leftover process-local Phase 1 store and is not imported by the current `app.py` routes.
- **Cache / queue:** No application cache, distributed cache, queue, or background worker was found. `db.get_db()` reuses one connection only for the current Flask application context; this is request-scoped connection reuse, not a result cache or a cross-request pool.
- **Authentication:** Database-backed account lookup and password verification using Werkzeug. Flask’s signed cookie session stores the authenticated `UserID`; a `before_request` hook reloads the user and role on each request. Writes use role checks, ownership predicates, and CSRF tokens on POST requests.
- **API shape:** This is primarily a server-rendered web application, not a JSON API. Most endpoints return HTML or redirect after form submission. `/health` returns a small JSON object. There is no OpenAPI or GraphQL specification in the repository.
- **External integrations:** SQL Server is the only runtime data integration identified. No runtime HTTP clients, payment gateway, email service, or remote job system were found. Payments are simulated.
- **Configuration:** `db.py` loads `.env` using `python-dotenv`; connection settings are read from environment variables. `app.py` generates a random secret when `SECRET_KEY` is absent. `.env.example` contains a database username/password-shaped pair in addition to example settings; see finding SEC-1. The README says the example is a reference, while `load_dotenv()` loads `.env`, not `.env.example`.
- **Scope of inspection:** Read README, project plan, database integration guide, relational schema, `.env.example`, requirements, database DDL/procedures/triggers/functions, `app.py`, `db.py`, and service modules before forming findings. No API spec or conventional migration files exist. Findings describe source-level behavior; no database was queried and no tests or migrations were run for this audit.

### Structure

| Concern | Implementation |
|---|---|
| Entrypoint and routing | `app.py`: Flask factory, module-level `app`, routes, request parsing, role checks, page composition, redirects, and error handlers. |
| Request/session middleware | `app.py`: `ProxyFix`, `before_request` session/user loading and POST CSRF check, template context processor. |
| Data access | `db.py`: connection string, request-context connection, fetch helpers, stored-procedure helpers, transaction wrapper, SQL error mapping. |
| Domain services | `services/auth.py`, `catalog.py`, `projects.py`, `assignments.py`, `admin.py`: SQL queries and transactional workflow operations. |
| Data schema/business rules | `database/ddl_create_tables.sql`, `triggers_functions.sql`, `views_procedures.sql`, `dml_sample_data.sql`, consolidated `full_database_script.sql`. |
| Presentation | `templates/*.html`; `static/*.js` and CSS/vendor assets. No separate controller, serializer, or schema-validation package. |
| Legacy prototype | `marketplace.py`: process-local seeded records and locks; not referenced by the current route/service imports found. |

## 2. Functionality inventory

**Conventions:** Unless marked otherwise, inputs below are URL path values, query-string filters, or HTML form fields; POST forms require `csrf_token`. HTML pages render Jinja templates; successful mutations generally flash a message and return a `302` redirect. Errors commonly flash text and redirect back. This convention is not a JSON response contract. “Public” means no sign-in required; record-level visibility still applies.

### Public catalog and profile

| Method and path | Auth | Input shape | Output shape | Implementation |
|---|---|---|---|---|
| `GET /` | Public | None | HTML home with up to three featured services; database-unavailable fallback page state | `app.py`; `services/catalog.py`; `templates/index.html` |
| `GET /health` | Public | None | JSON `{"status":"ok"}`, HTTP 200; does not check database health | `app.py` |
| `GET /gigs` | Public | None | 302 redirect to `/services` | `app.py` |
| `GET /gigs/<service_id>` | Public | Integer path ID | 302 redirect to `/services/<service_id>` | `app.py` |
| `GET /services` | Public | Optional `category` integer and `q` text query parameters | HTML list plus active categories, selected filter, and search term | `app.py`; `services/catalog.py`; `templates/services.html` |
| `GET, POST /services/<service_id>` | GET public subject to service visibility; POST client | POST: `requirements`, `requested_amount`, `requested_delivery_days`, CSRF | GET service detail HTML; POST creates service request and redirects to dashboard | `app.py`; `services/catalog.py`; `templates/service_detail.html` |
| `GET, POST /services/new` | Freelancer | POST: `category_id`, `title`, `description`, `image_url`, `price`, `delivery_days` | Form HTML or 302 to newly created service detail | `app.py`; `services/catalog.py`; `templates/service_form.html` |
| `GET, POST /services/<service_id>/edit` | Owning freelancer | Same service fields | Form HTML or redirect to detail after update | `app.py`; `services/catalog.py`; `templates/service_form.html` |
| `POST /services/<service_id>/status` | Freelancer; service ownership enforced in update | `status` (`Active`/`Inactive`) | Flash and redirect to dashboard | `app.py`; `services/catalog.py` |
| `GET /freelancers/<freelancer_id>` | Public | Integer path ID | Profile HTML with profile, skills, active services, reviews | `app.py`; `services/auth.py`; `services/catalog.py`; `templates/profile.html` |

### Authentication, profile, and skills

| Method and path | Auth | Input shape | Output shape | Implementation |
|---|---|---|---|---|
| `GET, POST /signup/<role>` | Public; role limited to client/freelancer | `first_name`, `last_name`, `email`, `password`, `country`, `phone_number`; role-specific client or freelancer fields; optional `next` | Auth form HTML; on success signed-session cookie and redirect | `app.py`; `services/auth.py`; `templates/auth.html` |
| `GET, POST /login` | Public | `email`, `password`, optional safe local `next` | Auth form HTML; on success signed-session cookie and redirect | `app.py`; `services/auth.py`; `templates/auth.html` |
| `POST /logout` | No sign-in requirement | CSRF form field | Clears session and redirects home | `app.py` |
| `GET, POST /profile/edit` | Freelancer or client | Common name/contact fields and role-specific profile fields | Edit-profile HTML; POST updates and redirects | `app.py`; `services/auth.py`; `templates/edit_profile.html` |
| `POST /profile/skills` | Freelancer | `skill_id`, `proficiency_level`, `years_of_experience` | Flash and redirect to profile editor | `app.py`; `services/auth.py` |
| `POST /profile/skills/<skill_id>/remove` | Freelancer | Integer path ID | Flash and redirect to profile editor | `app.py`; `services/auth.py` |

### Service requests, posted projects, and proposals

| Method and path | Auth | Input shape | Output shape | Implementation |
|---|---|---|---|---|
| `POST /requests/<request_id>/accept` | Freelancer; procedure validates request/service owner | Integer path ID | Flash; redirect to created project detail or dashboard | `app.py`; `services/catalog.py`; `usp_AcceptServiceRequest` |
| `POST /requests/<request_id>/reject` | Freelancer; service ownership enforced | Integer path ID | Flash and redirect to dashboard | `app.py`; `services/catalog.py` |
| `POST /requests/<request_id>/cancel` | Client; client ownership enforced | Integer path ID | Flash and redirect to dashboard | `app.py`; `services/catalog.py` |
| `GET /projects` | Public | Optional `category`, `q` | HTML open posted-project list and categories | `app.py`; `services/projects.py`; `templates/projects.html` |
| `GET, POST /projects/new` | Client | POST: `category_id`, `title`, `description`, `budget`, `deadline`, repeated structured requirement fields and skill fields | Form HTML or redirect to created project detail | `app.py`; `services/projects.py`; `templates/project_new.html` |
| `GET /projects/<project_id>` | Public only for open posted projects; otherwise owner, assigned freelancer, manager, or administrator | Integer path ID | Project detail HTML; composed from project, requirements, skills, proposals, history, and when assigned, payment summary, payments, reviews, and disputes | `app.py`; `services/projects.py`; `services/assignments.py`; `templates/project_detail.html` |
| `POST /projects/<project_id>/proposals` | Freelancer | `cover_letter`, `proposed_amount`, `estimated_delivery_days` | Flash and redirect to project detail | `app.py`; `services/projects.py` |
| `POST /proposals/<proposal_id>/accept` | Client; database procedure checks client/project ownership | `project_id` optional fallback form field | Accepts proposal, creates assignment; redirects to project detail/dashboard | `app.py`; `services/projects.py`; `usp_AcceptProposal` |
| `POST /proposals/<proposal_id>/reject` | Client; client ownership enforced in SQL | `project_id` fallback field | Flash and redirect to project detail/dashboard | `app.py`; `services/projects.py` |
| `POST /proposals/<proposal_id>/withdraw` | Freelancer; freelancer ownership enforced in SQL | `project_id` fallback field | Flash and redirect to project detail/dashboard | `app.py`; `services/projects.py` |

### Assignments, payment, reviews, and disputes

| Method and path | Auth | Input shape | Output shape | Implementation |
|---|---|---|---|---|
| `POST /projects/<project_id>/status` | Client or freelancer; procedure validates actor/transition | `new_status` | Flash and redirect to project detail | `app.py`; `services/assignments.py`; `usp_UpdateProjectStatus` |
| `POST /assignments/<assignment_id>/pay` | Client and assignment’s client owner | `amount`, `payment_method`, optional `transaction_reference` | Flash and redirect to associated project; simulated payment, replay flag handled | `app.py`; `services/assignments.py`; `usp_RecordPayment` |
| `POST /assignments/<assignment_id>/review` | Client/freelancer and assignment participant | `rating` 1–5, optional `comment` | Flash and redirect to associated project | `app.py`; `services/assignments.py` |
| `POST /assignments/<assignment_id>/dispute` | Client/freelancer and assignment participant | `subject`, `description` | Flash and redirect to associated project | `app.py`; `services/assignments.py` |

### Dashboards and administration

| Method and path | Auth | Input shape | Output shape | Implementation |
|---|---|---|---|---|
| `GET /dashboard` | Signed-in user | None | Redirects staff to role dashboard; freelancer page includes profile/services/requests/proposals/assignments; client page includes profile/requests/projects | `app.py`; `services/*.py`; `templates/dashboard.html` |
| `GET /admin` | Administrator | None | Admin HTML containing all users, categories, skills, services, disputes, and refundable payments | `app.py`; `services/admin.py`; `services/catalog.py`; `templates/admin.html` |
| `POST /admin/users/<user_id>/status` | Administrator | `status` | Flash and redirect to admin page | `app.py`; `services/admin.py` |
| `POST /admin/categories` | Administrator | `category_name`, optional `description` | Flash and redirect | `app.py`; `services/admin.py` |
| `POST /admin/categories/<category_id>/toggle` | Administrator | `is_active` | Flash and redirect | `app.py`; `services/admin.py` |
| `POST /admin/skills` | Administrator | `category_id`, `skill_name`, optional `description` | Flash and redirect | `app.py`; `services/admin.py` |
| `POST /admin/skills/<skill_id>/toggle` | Administrator | `is_active` | Flash and redirect | `app.py`; `services/admin.py` |
| `POST /admin/services/<service_id>/status` | Administrator | `status` | Flash and redirect | `app.py`; `services/admin.py` |
| `POST /admin/disputes/<dispute_id>` | Administrator | `status`, optional `resolution_notes` | Flash and redirect | `app.py`; `services/admin.py` |
| `POST /admin/payments/<payment_id>/refund` | Administrator | Integer path ID | Refunds simulated payment; flash and redirect | `app.py`; `services/admin.py`; `usp_RefundPayment` |
| `GET /manager` | Manager or administrator | None | Manager HTML with platform, freelancer, client, and project-payment reports | `app.py`; `services/admin.py`; SQL reporting views; `templates/manager.html` |

### Core data model and key indexes

The SQL schema has 18 tables, 29 foreign keys, 71 checks and 4 triggers (documented in README and represented in the SQL). Main entities are `Role`, `UserAccount`, role profiles `Freelancer` and `Client`, `AICategory`, `AISkill`, `FreelancerSkill`, `AIService`, `Project`, `ProjectRequirement`, `ProjectSkill`, `ProjectStatusHistory`, `Proposal`, `ServiceRequest`, `Assignment`, `Payment`, `Review`, and `Dispute`.

Important relationships: user accounts have a role and optional unique client/freelancer profile; freelancers provide services and associate to skills through `FreelancerSkill`; clients own projects; projects have requirements, skills, proposals, history, and zero/one assignment; assignments reference exactly one accepted proposal or service request; assignments have payments, reviews, and disputes. The SQL implements unique email, profile user IDs, project/freelancer proposal pair, one accepted proposal per project, one assignment per project, unique payment transaction reference, and one review per assignment/reviewer. Composite/filtered indexes and schema details are in `database/ddl_create_tables.sql` lines 477–842. Existing workload-oriented indexes include service category/status, project client/status and category/status, child FKs, proposal freelancer/status, service request client/status and service/status, assignment freelancer/status, payment assignment/status, review reviewer, and dispute status/assignment. These provide a useful baseline, but several actual query shapes remain poorly covered (PERF-2).

### Unused, duplicate, or overlapping paths

- `/gigs` and `/gigs/<id>` are compatibility redirects to `/services`; they overlap by design, but are not dead if old links exist (`app.py` lines 224–230).
- `marketplace.py` contains a complete seeded in-memory `Marketplace` store but the current SQL-backed `app.py` does not import it; it appears to be legacy prototype code (`marketplace.py`, `app.py` imports at lines 1–20). Confirm whether coursework/demo tooling still uses it before removal.
- `/health` is a process liveness response only, despite being easy to interpret as database readiness; it does not touch SQL Server (`app.py` lines 218–220).
- No duplicate workflow handler was identified. The service catalog and project marketplace are intentionally overlapping hiring entry points, with different schema-backed workflows.

## 3. Findings

### SEC-1 — Credential-shaped database secret committed in the example environment file

- **Severity:** Critical
- **Category:** Security
- **Evidence:** `.env.example:21-23` contains a specific SQL login name, password value, database, and long connection timeout. This differs from the placeholder-only examples above it. The file is explicitly referenced as a repository configuration example in README.
- **Impact:** A credential placed in a tracked example file is exposed to every repository reader and may grant database access. The audit cannot verify whether the password remains active or what permissions the login has.
- **Recommendation:** Treat the credential as compromised: revoke/rotate it, confirm least privilege and audit its use, remove the real values from the tracked example, and replace with placeholders. Keep deployment secrets in a secret store or untracked environment configuration. Do not merely delete the text without rotating the credential.

### PERF-1 — Unbounded list queries and full-table administrative screens

- **Severity:** High
- **Category:** Performance
- **Evidence:** `services/catalog.py:42-97` applies `TOP (?)` only when the optional `limit` is passed; only the home route passes a limit. `/services` calls it without one (`app.py:232-248`). `services/projects.py:5-52` has no limit for open projects. User, dispute, and refundable-payment lists have no limits (`services/admin.py:46-67,210-247,294-324`); manager summaries load all rows (`services/admin.py:13-43`). `db.fetch_all()` materializes every row with `fetchall()` (`db.py:176-186`).
- **Impact:** As records grow, each page can scan, transfer, and retain entire result sets in Python before rendering. Admin and manager pages are especially likely to become large and slow.
- **Recommendation:** Add a consistent bounded page/cursor contract (page size cap and stable `(CreatedAt, ID)` keyset cursor where appropriate); preserve filter and sort parameters in links. Add a bounded table view for administration and aggregate/report filtering rather than rendering every record at once.

### PERF-2 — Index gaps for recurring filter and ordering patterns

- **Severity:** Medium
- **Category:** Performance
- **Evidence:** DDL indexes include `IX_ServiceRequest_ClientID_Status` and `IX_ServiceRequest_ServiceID_Status` (`database/ddl_create_tables.sql:817-821`), while actual request lists filter client or service owner and sort by request timestamp/ID (`services/catalog.py:304-368`). `IX_Dispute_Status_HandledByUserID` exists, but the admin list sorts by a status `CASE` expression and `CreatedAt DESC` (`services/admin.py:210-247`). Project browse filters `ProjectType`, `Status`, optional category and orders by `CreatedAt, ProjectID` (`services/projects.py:5-52`); current project indexes are client/status and category/status (`database/ddl_create_tables.sql:793-800`). Service browse sorts by `CreatedAt, ServiceID`, with optional category and status predicates (`services/catalog.py:42-97`); listed service indexes emphasize freelancer and category/status (`database/ddl_create_tables.sql:785-792`).
- **Impact:** Existing indexes may not support these leading predicates/orderings, causing sorts or scans as data grows. The precise impact depends on the deployed SQL Server plan and row distribution; no execution plans were available.
- **Recommendation:** Capture actual plans and Query Store statistics on representative data before adding indexes. Evaluate composite indexes that start with the equality predicates and include ordering keys (for example request owner/service plus request timestamp and ID); do not add indexes solely from this static review.

### PERF-3 — Correlated count and scalar rating work on browse/list rows

- **Severity:** Medium
- **Category:** Performance
- **Evidence:** Open project listing executes a correlated proposal count per returned project (`services/projects.py:22-52`). Service listing computes `fn_CalculateFreelancerRating` for each service result (`services/catalog.py:42-97`); proposal listing does likewise per proposal (`services/projects.py:262-296`). These functions may repeatedly aggregate the same underlying rows; their SQL definitions are in `database/triggers_functions.sql`.
- **Impact:** These expressions can create repeated work per row. The cost scales with list size and function implementation; no runtime plans were available.
- **Recommendation:** Inspect function definitions and actual plans. Prefer one grouped/left-joined aggregate for counts or ratings per result set, or a maintained summary only if measurement justifies it. Combine this with bounded pages so displayed rows drive bounded calculation work.

### PERF-4 — Project detail is assembled through multiple sequential round trips

- **Severity:** Medium
- **Category:** Performance
- **Evidence:** `app.py:689-770` first loads the project, then requirements, skills, proposals, status history (four more calls), and for an assigned project also payment summary, payments, reviews, and disputes (four more calls). Each service function issues its own query (`services/projects.py:170-318`; `services/assignments.py:23-74,107-246`).
- **Impact:** A single detail page needs as many as nine sequential SQL operations, increasing latency and holding the request open. These are fixed round trips, not an N+1 loop.
- **Recommendation:** Consider a single request-scoped read operation that executes multiple parameterized result-set queries on one cursor/connection, or combine related data with carefully bounded joins/aggregates. Keep separate collections where joins would multiply rows; measure before adopting a large nested query.

### PERF-5 — Session identity is reloaded from SQL on every request

- **Severity:** Medium
- **Category:** Performance
- **Evidence:** `app.py:131-151` queries `auth_service.get_user_by_id` for each request containing `session["user_id"]`; that function reads account/profile information (`services/auth.py:10-39`).
- **Impact:** Every signed-in request adds a database round trip, including static-independent page loads and POST redirects. A DB outage also affects identity resolution on otherwise public routes.
- **Recommendation:** First measure the added latency. If material, use a short-lived, explicitly invalidated session identity snapshot or request-scoped loading only once (already one hook per request), with a clear revocation/status policy. Do not introduce a global cache for user-specific records.

### PERF-6 — No result caching or HTTP conditional caching for read-heavy pages

- **Severity:** Low
- **Category:** Performance
- **Evidence:** No cache client or cache headers were found; catalog/profile reads recalculate ratings and fetch data on each request (`services/catalog.py:42-128`, `services/auth.py:209-285`).
- **Impact:** Repeated public reads incur the same database work. Personalized and permission-sensitive responses must not be shared indiscriminately.
- **Recommendation:** After query optimization, consider short-lived caching for public category/catalog/profile data with explicit invalidation on service/profile/review changes, or ETags for stable public representations. Keep private dashboards and participant data unshared.

### API-1 — Application has no stable machine-oriented response contract

- **Severity:** Medium
- **Category:** API design
- **Evidence:** Routes predominantly return Jinja HTML and post/redirect/get flows (`app.py:210-1100`); only `/health` returns JSON (`app.py:218-220`). Mutation results are conveyed through flash strings and redirects. There is no API spec or serializer layer.
- **Impact:** Browser forms can use these routes, but mobile clients, JavaScript clients, integrations, and automated consumers cannot rely on structured success/error payloads or a stable field naming convention.
- **Recommendation:** If non-browser clients are in scope, define a versioned `/api/v1` surface with explicit request/response schemas, stable identifiers, timestamps, pagination, and machine-readable errors. Keep the existing HTML routes as presentation handlers and call shared services.

### API-2 — A project detail view requires many calls and returns broad collections

- **Severity:** Medium
- **Category:** API design
- **Evidence:** The project detail handler makes up to nine read calls and passes all resulting collections into a template (`app.py:689-770`). The project service loads complete proposal letters and all status history (`services/projects.py:262-318`); assignment service loads all payments, reviews, and disputes (`services/assignments.py:53-74,130-246`).
- **Impact:** The HTML page is convenient as one browser navigation, but server-side work is round-trip heavy and the shape would be unwieldy if directly exposed to clients. Long histories/review/dispute lists can grow without bound.
- **Recommendation:** For HTML, use a purpose-built read model with only template-required fields and bound history/activity. For clients, expose a project summary plus separately paginated collections or an explicit `include` mechanism, rather than returning unbounded nested arrays.

### API-3 — Error format and status mapping vary by failure path

- **Severity:** Medium
- **Category:** Reliability
- **Evidence:** Database errors rendered by the global handler return HTTP 503 (`app.py:161-163`), while many route-level validation/database failures are flashed and redirected (e.g. `app.py:773-792`). Access failures return HTML 403/404 (`app.py:165-179`). `/health` returns JSON. No common error envelope or error code is present.
- **Impact:** Clients cannot consistently distinguish validation, conflict, authorization, missing record, and database outage; HTML users may receive a redirect where a direct request expects an error status.
- **Recommendation:** For JSON clients, centralize mapping to `{error:{code,message,details}}` and appropriate 400/401/403/404/409/503 statuses. For HTML, preserve redirects where useful but ensure failures that should be directly visible use the intended status and do not expose raw database diagnostics.

### API-4 — Filtering and sorting are ad hoc; list size and search behavior are inconsistent

- **Severity:** Low
- **Category:** API design
- **Evidence:** Catalog and project browse both accept `category` and `q` (`app.py:232-248,629-645`) but project/catalog service lists differ in available sort and filtering controls (`services/catalog.py:42-97`, `services/projects.py:5-52`). No list route accepts page, cursor, or sort parameters. Search uses `%term%` on title/description/category (`services/catalog.py:61-66`, `services/projects.py:13-18`).
- **Impact:** Clients cannot request stable pages or control ordering; substring searches can be expensive and search conventions are not documented or normalized.
- **Recommendation:** Standardize `q`, category, sort, and cursor/limit conventions. Set maximum query length and page size; decide whether full-text search is needed based on measured usage.

### API-5 — Mutation idempotency is limited to payment replay handling

- **Severity:** Low
- **Category:** Reliability
- **Evidence:** Payment sends an optional transaction reference to `usp_RecordPayment` and handles `IsReplay` (`app.py:854-881`; `services/assignments.py:75-104`). Other create operations such as signup, project, proposal, request, review, and dispute have no request idempotency key. No ETag/If-Match or conditional update mechanism was found.
- **Impact:** Browser double submissions can produce duplicate attempts or integrity errors; concurrent edits may overwrite values without a client-visible version check. Unique constraints and state guards mitigate some duplicates but provide inconsistent client behavior.
- **Recommendation:** Keep database constraints as the final guard. For API clients or retry-prone create operations, accept an idempotency key stored with the operation; consider `rowversion`/ETag only where lost updates are a demonstrated concern.

### REL-1 — Long-lived SQL login timeout is configured as 60 seconds in the example

- **Severity:** Low
- **Category:** Reliability
- **Evidence:** `.env.example:23` sets `DB_CONNECTION_TIMEOUT=60`; `db.py:60-72,115-125` uses it as the `pyodbc.connect` timeout. README’s normal local default is five seconds through `db.py`.
- **Impact:** When the configured host is unreachable, request connection establishment can block for up to a minute. The example may not be loaded directly, but it can be copied into `.env` or deployment settings.
- **Recommendation:** Use a short connect timeout appropriate to the deployment, configure request-level SQL command timeouts separately where needed, and document the distinction. Add retry behavior only at safe boundaries and avoid retrying non-idempotent writes blindly.

### REL-2 — Liveness endpoint does not indicate SQL readiness

- **Severity:** Low
- **Category:** Reliability
- **Evidence:** `/health` always returns `{"status":"ok"}` without querying the configured database (`app.py:218-220`).
- **Impact:** A platform health check may route traffic to an instance whose SQL configuration is broken; conversely, making liveness depend on SQL could cause restart loops.
- **Recommendation:** Keep `/health` as liveness and add a separately named readiness check that performs a bounded lightweight DB check, if deployment orchestration needs it.

### SEC-2 — ProxyFix trusts one forwarded value for host and protocol

- **Severity:** Medium
- **Category:** Security
- **Evidence:** `app.py:115-117` enables `ProxyFix` with `x_for=1, x_proto=1, x_host=1` without an in-repository deployment proxy configuration.
- **Impact:** If the app is directly reachable or the proxy chain differs from this assumption, client-supplied forwarded host/protocol values may be trusted, affecting URL generation and security-sensitive links.
- **Recommendation:** Configure trusted proxy counts to match the actual deployment topology and ensure the WSGI server is reachable only through those proxies. Document the expected ingress.

### SEC-3 — Session secret silently changes on restart when unset

- **Severity:** Low
- **Category:** Security
- **Evidence:** `app.py:117-120` generates a random `SECRET_KEY` when no environment value is set; README says set it for consistent hosted sessions.
- **Impact:** Sessions are invalidated whenever workers restart, and multi-worker deployments may disagree if each process independently generates a key.
- **Recommendation:** Require a configured secret in non-debug/production mode and fail startup clearly if absent; retain generated values only for local development.

### MAINT-1 — Application code and project plan describe different integration status

- **Severity:** Medium
- **Category:** Maintainability
- **Evidence:** The README and project plan describe SQL connection as complete but workflow migration pending (README “Current implementation” and `docs/project-plan.md` Phase 2). The current `app.py` imports and routes through SQL service modules across all major workflows (`app.py:1-20,210-1100`).
- **Impact:** Maintainers and coursework reviewers may treat implemented functionality as pending or miss current behavior and test obligations.
- **Recommendation:** Reconcile README and plan status against the live routes, and distinguish implemented source code from workflows actually runtime-verified. Avoid claiming verification beyond recorded evidence.

### MAINT-2 — Route module owns routing, validation, authorization orchestration, and page composition

- **Severity:** Low
- **Category:** Maintainability
- **Evidence:** `app.py:21-113` defines parsing helpers; `115-208` configures middleware and auth; route handlers through line 1100 also validate forms, orchestrate services, flash, and render.
- **Impact:** Cross-cutting API behavior and route-level validation are harder to apply consistently as endpoints grow. There is no reusable form schema or response layer.
- **Recommendation:** Extract only repeated behavior into focused modules (form validators, authorization helpers, response/error handling) while keeping domain SQL in existing services. Avoid a broad rewrite.

### TEST-1 — Critical workflow test evidence is not represented as automated tests in the repository

- **Severity:** Medium
- **Category:** Reliability
- **Evidence:** No test files or test configuration were found in the repository file inventory. `docs/database-integration.md` section 6 records connection-layer checks, while README states full workflow integration testing remains to be completed.
- **Impact:** Role/ownership, transaction rollback, status transitions, and error behavior can regress without repeatable automated checks. The audit did not execute tests.
- **Recommendation:** Add focused service/route tests using a disposable SQL Server test database or controlled DB fakes, beginning with registration/login, request/proposal acceptance, payment idempotency, authorization failures, and rollback behavior.

## 4. Quick wins (low effort, high impact)

1. **Rotate and remove the credential in `.env.example` (SEC-1).** This is the highest-priority action.
2. **Bound public and staff lists (PERF-1).** Add a maximum page size and stable pagination to `/services`, `/projects`, `/admin`, and `/manager` data.
3. **Add DB readiness separately from liveness (REL-2).** Useful for deployments without changing liveness semantics.
4. **Make production secret configuration mandatory (SEC-3).** Prevent unstable or per-worker session keys.
5. **Document expected proxy topology (SEC-2).** Match `ProxyFix` trust counts to the actual ingress chain.
6. **Update README/plan implementation status (MAINT-1).** Clearly separate code implemented from workflows verified.

## 5. Larger refactors, ordered by impact vs effort

1. **Read-model and query consolidation for project detail (PERF-4/API-2):** High impact, medium effort. Reduce sequential SQL calls and explicitly bound activity/history collections.
2. **Pagination and index verification (PERF-1/PERF-2/API-4):** High impact, medium effort. Add cursor-based list APIs/pages, then validate candidate indexes with actual plans and Query Store.
3. **Stable JSON API layer if external clients are in scope (API-1/API-3/API-4):** High impact, high effort. Add versioned schemas, error envelopes, pagination contracts, and response serialization while retaining HTML pages.
4. **Measured rating/count aggregation improvements (PERF-3/PERF-6):** Medium impact, medium effort. Profile SQL functions and replace repeated scalar work only where execution plans show it matters.
5. **Automated workflow coverage (TEST-1):** High reliability impact, medium effort. Build repeatable disposable-database tests around authorization, transactions, and workflow state.

## 6. Suggested implementation plan

1. Rotate the exposed DB credential, check its permission scope and usage, and replace `.env.example` values with placeholders.
2. Correct the README and phase plan so current routes and the recorded verification state are represented accurately.
3. Confirm production ingress and secret-management expectations; validate `ProxyFix` trust counts and enforce production `SECRET_KEY` configuration.
4. Add focused integration tests for auth, ownership checks, core create/accept/update transactions, payment replay, and expected error cases using `AIFreelanceDB_Test`.
5. Instrument and measure current slow paths: signed-in request identity lookup, project detail queries, list cardinality, scalar rating functions, and search plans.
6. Define a shared list contract and add bounded pagination to catalog, open projects, dashboard history, and admin/manager lists.
7. Use measured query plans to adjust indexes or aggregate function work; preserve existing schema business rules and verify changes on the disposable database first.
8. Decide whether a JSON API is required. If yes, specify schemas and errors before introducing endpoints; otherwise treat the app explicitly as an HTML application and still improve status/validation consistency.

## 7. Open questions for maintainers

1. Is the SQL credential in `.env.example` active, and what permissions does it have? Has it been rotated since it was added?
2. Is a JSON API or non-browser client actually required, or is the intended product exclusively server-rendered Flask pages?
3. What is the production reverse-proxy topology, and is Flask ever reachable directly from untrusted networks?
4. What database row counts and query plans are representative of expected use? Static index observations need this to prioritize schema changes.
5. Do managers need every summary row on one screen, or can those reports be filtered/exported/paginated?
6. Is `marketplace.py` used by any demo or coursework workflow outside the currently imported Flask path?
7. Which documented database tests have automated scripts, and which were temporary manual checks? No test suite was found during this read-only inspection.
8. Should project status history, payment history, reviews, and disputes remain available in full on one project page as records accumulate?
