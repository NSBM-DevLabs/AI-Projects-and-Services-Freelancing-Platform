# AI Projects and Services Freelancing Platform

A group project for PUSL2019 – Information Management & Retrieval. Clients hire AI freelancers through project proposals or service requests. The platform manages profiles, skills, services, projects, assignments, simulated payments, reviews, disputes and reporting using SQL Server.

## Requirements

- Python 3.12 (the version used by the Azure deployment workflow).
- SQL Server 2017 or later (target: SQL Server 2025 Express) and SQL Server Management Studio (SSMS), or an Azure SQL database.
- Microsoft ODBC Driver 18 for SQL Server and permission to access the database.
- A web browser and the Python packages in `requirements.txt`.

The interface uses Flask, Jinja, HTML, CSS and vanilla JavaScript. No Node.js or frontend build step is required.

## Key Features

- **User & Profile Management:** Role-based authentication and profile editing for clients and AI freelancers.
- **Project & Service Marketplace:** Browse AI services, post project requests, and submit freelancer proposals.
- **Assignment & Workflow Tracking:** Manage active project assignments, milestones, and status updates.
- **Payments & Dispute Resolution:** Simulated payment processing, user reviews, dispute handling, and platform reporting.


## Database setup

### Local SQL Server

1. Connect to the intended SQL Server instance in SSMS.
2. Confirm `AIFreelanceDB` does not already exist.
3. Open [full_database_script.sql](database/full_database_script.sql) in a clean query window connected to `master` and execute it once.
4. Review the installation audit. The expected result is 44 passed checks and 430 sample records across 18 tables.

Alternatively, on a fresh database, execute the separate scripts in this order: `ddl_create_tables.sql`, `triggers_functions.sql`, `views_procedures.sql`, `dml_sample_data.sql`. Do not run both installation methods on the same database.

The installer refuses to overwrite an existing database. `reset_database.sql` is intended only for the disposable `AIFreelanceDB_Test` database; do not use it on the demonstration database.

### Azure SQL

Create an empty database named `AIFreelanceDB` and connect directly to it, not to `master`. Execute [azure_sql_setup.sql](database/azure_sql_setup.sql) once. Do not run the local installer on Azure SQL. The Azure script is a separate installation variant; the local installer's 44-check audit is not included in it.

## Run locally (Windows PowerShell)

From the project root:

```powershell
py -3.12 -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r requirements.txt
Copy-Item .env.example .env
```

Copy the example only if `.env` does not already exist. Edit `.env` for your SQL Server instance. For local Windows Authentication, use these settings and leave `DB_USER` and `DB_PASSWORD` unset:

```dotenv
DB_SERVER=.\SQLEXPRESS
DB_NAME=AIFreelanceDB
DB_DRIVER=ODBC Driver 18 for SQL Server
DB_TRUST_CERTIFICATE=yes
DB_CONNECTION_TIMEOUT=5
```

Generate a private session secret and put it in `SECRET_KEY` in `.env`:

```powershell
.\.venv\Scripts\python.exe -c "import secrets; print(secrets.token_hex(32))"
```

Start the application:

```powershell
.\.venv\Scripts\python.exe -m flask --app app run --debug
```

Open http://127.0.0.1:5000. Stop with Ctrl+C. Use the debug server only for local development.

On Linux or macOS, use `python3 -m venv .venv` and `.venv/bin/python` instead of the Windows Python executable. Configure SQL authentication if Windows Authentication is unavailable.

### Hosted configuration

Set `DB_SERVER`, `DB_NAME`, `DB_DRIVER`, `DB_USER`, `DB_PASSWORD`, `DB_TRUST_CERTIFICATE=no` and a stable private `SECRET_KEY` in the hosting environment. The ODBC driver and network access to the SQL server must be available. The application also accepts a complete `DB_CONNECTION_STRING`, which takes precedence over the individual connection settings.

For Azure App Service, the WSGI entry point is `app:app` (Gunicorn). Before deploying, configure a private random `SECRET_KEY` of at least 32 characters and enable HTTPS-only in App Service. Azure is detected through `WEBSITE_SITE_NAME`; on another HTTPS host behind a trusted reverse proxy, set `APP_ENV=production`. Hosted mode requires a stable secret, enables secure session cookies and trusts one proxy hop for the HTTPS scheme. Local HTTP development does not enable hosted mode. The two existing deployment workflows in `.github/workflows/` run automated tests before packaging the application runtime files. Verify the hosted configuration, dependency installation and ODBC driver independently. Do not commit `.env`, database credentials or session secrets. Both existing Azure destinations are retained; confirm with the group whether both are needed. Only use `DB_TRUST_CERTIFICATE=yes` for a trusted local development instance with a self-signed certificate.

## Local demonstration accounts

The sample database contains these accounts:

| Role | Email |
| --- | --- |
| Freelancer | `maya@demo.example` |
| Client | `alex@demo.example` |
| Administrator | `admin@demo.example` |
| Manager | `manager@demo.example` |

The seeded password is `MarketplaceDemo1`. These credentials are for an isolated demonstration database only. Do not expose seeded administrator credentials on a public deployment. Use separate credentials and a restricted environment for hosted demonstrations.

## Database and application

The database contains 18 tables, four triggers, three UDFs, four views and six stored procedures. It supports project hiring and service-request hiring, with at most one assignment per project. Payments are simulated in LKR (the ABC interface's chosen currency); no real funds are transferred. The original sample values are retained as demonstration numbers, not converted from USD. Confirm this single-currency assumption in the report; the original SQL audit labels its sample totals USD. Platform commission is 10% per completed payment, rounded to two decimal places. Manager reports include monthly project activity and commission revenue for the current and previous eleven UTC calendar months, based on current completed payments, plus service counts by category.

Inactive categories prevent new listings from being publicly browsed and new proposals, service requests and skill selections. Previously submitted requests and proposals remain governed by the existing acceptance rules. Existing assignments and historical records are retained. Document and verify these assumptions in the coursework report.

## Testing

Run the automated tests from the project root:

```powershell
.\.venv\Scripts\python.exe -m unittest discover -s tests -v
```

The suite covers pagination, input validation, authorization, report rendering and error recovery using mocked database operations. It does not replace live SQL Server testing. Use an isolated database to verify account registration, profile edits, both hiring workflows, project tracking, partial and duplicate payments, refunds, reviews, disputes, role restrictions and reporting totals. Record actual results in the coursework evidence.

## Project structure

| Path | Purpose |
| --- | --- |
| `app.py` | Routes, sessions, authorization and form validation |
| `db.py` | SQL Server connections, queries and transactions |
| `queries.py` | Authentication, catalogue, project, assignment and administrative database operations |
| `templates/` | Jinja page templates |
| `static/` | Stylesheets, project form JavaScript, fonts and vendor assets |
| `database/` | Local and Azure installers, SQL objects, sample data and test reset |
| `docs/` | EER diagram, generator, relational mapping, normalization and data dictionary |
| `tests/` | Automated tests |
| `.github/workflows/` | Azure deployment workflows |

## Design documentation

- [Editable EER diagram](docs/AIFreelance_EERD.drawio)
- [Relational mapping](docs/relational_schema.md)
- [Normalization](docs/normalization.md)
- [Data dictionary](docs/data_dictionary.xlsx)
- [Diagram generator](docs/generate_logical.py)

To reproduce the diagram without overwriting the existing one, run `python docs/generate_logical.py reproduced.drawio`.

## References

- [Flask documentation](https://flask.palletsprojects.com/)
- [Microsoft SQL Server documentation](https://learn.microsoft.com/en-us/sql/)
- [pyodbc](https://github.com/mkleehammer/pyodbc)
- [Franken UI](https://github.com/franken-ui/ui) – [MIT license](static/vendor/franken-ui/LICENSE.md)
- [Plus Jakarta Sans](https://github.com/tokotype/PlusJakartaSans) – [SIL Open Font License 1.1](static/fonts/OFL.txt)

The group report and signed declaration should accurately identify individual contributions, external code sources and generative AI assistance.
