# Database integration

The SQL Server database is implemented and the Flask connection layer has been tested. The existing marketplace routes still use the in-memory `Marketplace` store. The connection layer does not automatically migrate those routes or their accounts to SQL Server.

## 1. Local setup

Install the database using [README.md](../README.md), unless it is already installed. Install ODBC Driver 18 for SQL Server and the Python dependencies in [requirements.txt](../requirements.txt).

Open PowerShell in the repository root and configure the connection before starting Flask.

```powershell
$env:DB_SERVER = ".\SQLEXPRESS"
$env:DB_NAME = "AIFreelanceDB"
$env:DB_DRIVER = "ODBC Driver 18 for SQL Server"
$env:DB_TRUST_CERTIFICATE = "yes"

.\.venv\Scripts\python.exe -m flask --app app run --debug
```

Change the server setting to match the local SQL Server instance. When `DB_USER` is unset, the connection uses Windows Authentication, so the Windows account running Flask must have the required database permissions. When deploying to Azure SQL Database or connecting with SQL authentication, set `DB_USER`, `DB_PASSWORD`, and optionally `DB_CONNECTION_TIMEOUT` (see [azure-hosting.md](azure-hosting.md)).

The [.env.example](../.env.example) file documents the settings and is not loaded automatically by the connection module. PowerShell environment variables apply to the current terminal and its child processes. Enable certificate trust only for local development; use a trusted server certificate and disable this exception elsewhere.

Select `AIFreelanceDB_Test` instead of `AIFreelanceDB` for isolated write tests and experiments. Do not reset the main database or commit backups and credentials.

## 2. Database access

The [db.py](../db.py) module opens a connection when requested and reuses it within the current Flask application context. `db.init_app(app)` registers cleanup in the application factory.

| Function | Purpose |
| --- | --- |
| `build_connection_string()` | Read connection settings from the environment. |
| `get_db()` | Return the connection for the current application context. |
| `close_db()` | Roll back unfinished transactions and close the connection. |
| `init_app(app)` | Register connection cleanup with Flask. |

Connections use `autocommit=False`. Commit successful writes explicitly and roll back failed operations. Do not commit during teardown or share connections between requests.

The following example retrieves a service using a parameterized query within a Flask application context, such as a route.

```python
from contextlib import closing

from db import get_db


def find_service(service_id):
    connection = get_db()

    with closing(connection.cursor()) as cursor:
        cursor.execute("""
            SELECT
                ServiceID,
                Title,
                Price,
                DeliveryDays
            FROM dbo.AIService
            WHERE ServiceID = ?;
        """, service_id)

        return cursor.fetchone()
```

Use `?` placeholders for query values. Do not interpolate form input into SQL strings.

## 3. Stored procedures

Use the existing procedures in [views_procedures.sql](../database/views_procedures.sql) for the corresponding workflows.

| Procedure | Parameters | Main result |
| --- | --- | --- |
| `usp_AcceptProposal` | `ProposalID`, `ClientUserID` | Assignment and agreed project terms |
| `usp_AcceptServiceRequest` | `RequestID`, `FreelancerUserID` | Assignment and service-origin project |
| `usp_RecordPayment` | `AssignmentID`, `ClientUserID`, `Amount`, `PaymentMethod`, `TransactionReference` | Payment status, outstanding balance and replay indicator |
| `usp_UpdateProjectStatus` | `ProjectID`, `ActingUserID`, `NewStatus` | Project and assignment status |
| `usp_FindMatchingFreelancers` | `ProjectID` | Ranked eligible freelancers and skill match percentages |
| `usp_RefundPayment` | `PaymentID`, `AdministratorUserID` | Refunded amount, payment status and outstanding balance |

The matching procedure is read-only. An authorized route can execute it using this pattern.

```python
with closing(get_db().cursor()) as cursor:
    cursor.execute(
        "EXEC dbo.usp_FindMatchingFreelancers @ProjectID = ?",
        project_id
    )
    matches = cursor.fetchall()
```

For procedures that change data, retrieve their results and explicitly commit the connection on success. On failure, roll back before continuing or returning an error. The procedures manage transactions or savepoints according to the caller's transaction state; an uncommittable caller transaction requires a full rollback.

## 4. Reporting and calculations

| SQL object | Purpose |
| --- | --- |
| `vw_ProjectPaymentSummary` | Project payment totals and outstanding balances |
| `vw_PlatformAnalytics` | Platform-wide statistics and financial reporting |
| `vw_FreelancerProjectSummary` | Freelancer activity and project summaries |
| `vw_ClientProjectSummary` | Client activity and project summaries |
| `fn_CalculateTotalPaid` | Completed payment total for an assignment |
| `fn_CalculateOutstandingBalance` | Outstanding assignment balance |
| `fn_CalculateFreelancerRating` | Freelancer rating |

Read the SQL definitions for the exact result columns. Restrict reporting queries to the authenticated user's permitted records and roles. The four triggers enforce their existing integrity rules automatically.

## 5. Application responsibilities

- Replace in-memory account handling with database-backed authentication before using session user IDs in database writes. Prototype IDs must not be treated as SQL Server `UserID` values.
- Verify passwords with Werkzeug against `UserAccount.PasswordHash`. Validate account status, role and ownership on the server. Create an account and its corresponding profile within one registration transaction.
- Derive acting user IDs from authenticated database-backed sessions, never from form values. Preserve CSRF protection.
- Use the existing procedures for the workflows listed above. For direct project writes requiring status history attribution, set `SESSION_CONTEXT(N'UserID')` using the authenticated user and clear it after the operation, including error paths. Session context is not cleared by transaction rollback alone. Do not return connections with uncleared user context to a pool.
- Catch `pyodbc.Error`, roll back failed operations and map SQL errors to appropriate user-facing messages. Do not expose raw SQL diagnostics in the browser. The connection module does not implement complete application error mapping.
- Use `Decimal` for monetary values. Payments are simulated; no real payment credentials are required.
- Adapt the service interface to one price and delivery duration per service. Remove the unsupported request-reply field from database-backed workflows.
- Enforce application-level rules, including profile and role consistency and dispute authorization. Consult the [relational schema](relational_schema.md) and [data dictionary](data_dictionary.xlsx).

The remaining routes, templates, authentication changes and application workflows are part of the application integration work.

## 6. Verification

The following tests were performed locally on 7 December 2026 using the Flask connection layer.

| Test | Database | Result |
| --- | --- | --- |
| Connection and application context cleanup | `AIFreelanceDB` | Passed |
| Temporary browser endpoint reading AIService | `AIFreelanceDB` | Passed; 20 services |
| Parameterized freelancer matching procedure | `AIFreelanceDB` | Passed; two matches for Seasonal sales prediction |
| Uncommitted service update and rollback | `AIFreelanceDB_Test` | Passed; original title restored |
| Committed diagnostic record retrieval and cleanup | `AIFreelanceDB_Test` | Passed; diagnostic table removed |

The browser endpoint and diagnostic scripts were executed temporarily from PowerShell and are not permanent application routes. These tests establish connection-layer functionality; they do not establish that all marketplace workflows have been integrated or tested.

Retain the original database backup and genuine test screenshots outside source control. Test each application workflow as it is integrated, including invalid input, unauthorized access and transaction failures.
