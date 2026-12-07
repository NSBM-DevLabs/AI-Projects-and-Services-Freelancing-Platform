# AI Projects and Services Freelancing Platform

A university group project for PUSL2019 - Information Management & Retrieval. The platform connects clients with freelancers who provide AI-related projects and services. Clients can hire freelancers through service requests or posted projects and proposals. The database tracks assignments, project status, simulated payments, reviews, and disputes.

## Current implementation

- Phase 1: The Flask marketplace prototype is complete. It supports account registration, freelancer profiles, gig listings, service requests, and accepted projects using in-memory data.
- Phase 2: The SQL Server database is implemented, with 18 tables, 149 attributes, constraints, demonstration data, triggers, functions, views, and stored procedures. The Flask connection layer is implemented and tested; migration of the marketplace workflows is pending.
- Phase 3: Interface refinement and optional hosting follow the database integration.

Flask can connect to SQL Server through `db.py`. The existing marketplace routes still use in-memory storage, so changes made through those pages are not saved to SQL Server. See the [database integration guide](docs/database-integration.md) for connection setup, test results, and the remaining integration work.

## Technology stack

| Technology | Role in the project |
| --- | --- |
| Python 3.10+ and Flask 3.1+ | Serve pages, handle form submissions, manage sessions, and enforce application permissions. |
| Jinja | Renders HTML on the server and shares layouts and gig cards across pages. |
| HTML, CSS, and vanilla JavaScript | Provide the prototype interface, responsive layout, and package form. |
| Werkzeug | Provides password hashing and verification. |
| In-memory Python data | Stores prototype accounts, profiles, gigs, requests, and projects for the lifetime of the Flask process. |
| Microsoft SQL Server and T-SQL | Implement the relational database, business rules, workflows, and reporting. The target environment is SQL Server 2025 Express. |
| pyodbc | Provides SQL Server connectivity through [db.py](db.py) and is included in [requirements.txt](requirements.txt). |

The prototype does not require Node.js, npm, or a frontend build step.

## Prerequisites

- Python 3.10 or later with `pip` and `venv` for the web application.
- A modern web browser.
- Internet access to download Python dependencies on the first setup.
- SQL Server 2017 or later and SQL Server Management Studio (SSMS) for database installation and inspection.
- Permission to create a database on the selected SQL Server instance.
- ODBC Driver 18 for SQL Server for the tested local connection, and a Windows account with appropriate database permissions. Other authentication environments may require configuration changes.
- Git if cloning the repository. A downloaded copy of the project also works.

## Run locally

Open a terminal in the project root, where `app.py` and `requirements.txt` are located.

### macOS and Linux

```sh
python3 --version
python3 -m venv .venv
.venv/bin/python -m pip install -r requirements.txt
.venv/bin/python -m flask --app app run --debug
```

### Windows PowerShell

```powershell
py --version
py -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r requirements.txt
.\.venv\Scripts\python.exe -m flask --app app run --debug
```

Open [http://127.0.0.1:5000](http://127.0.0.1:5000). Stop the server with **Ctrl+C**. If port 5000 is occupied, rerun the last command with `--port 5001` and open [http://127.0.0.1:5001](http://127.0.0.1:5001).

The commands use the virtual environment's Python directly, so activation is optional. The debug server is intended for local development only.

### SQL Server connection settings (Windows)

After installing the database, configure these settings in the same PowerShell terminal used to start Flask:

```powershell
$env:DB_SERVER = ".\SQLEXPRESS"
$env:DB_NAME = "AIFreelanceDB"
$env:DB_DRIVER = "ODBC Driver 18 for SQL Server"
$env:DB_TRUST_CERTIFICATE = "yes"

.\.venv\Scripts\python.exe -m flask --app app run --debug
```

Change the server name to match the local instance. The connection uses Windows Authentication and encryption. Enable certificate trust only for local development; use a trusted certificate and disable the exception elsewhere. The settings in [.env.example](.env.example) are a reference and are not loaded automatically. Repeat the PowerShell assignments when starting a new terminal. The tested configuration is Windows; the prototype startup commands for macOS and Linux do not establish SQL Server authentication on those systems.

Use `AIFreelanceDB_Test` for isolated write tests. See the [database integration guide](docs/database-integration.md) for query examples and transaction handling.

## Database installation

The scripts in [database/](database/) target `AIFreelanceDB`. Install the database before using database-backed application operations.

### Complete installation (recommended)

1. Connect to the intended SQL Server instance in SSMS.
2. Confirm that `AIFreelanceDB` does not already exist.
3. Open [full_database_script.sql](database/full_database_script.sql) in a new query window with no active transaction or session user context.
4. Execute the entire script once. It creates the database, installs the SQL objects, loads demonstration data, and runs the installation audit.
5. Refresh the Databases node in Object Explorer and expand `AIFreelanceDB`.
6. Review the audit result grids before using the database.

A successful fresh installation is expected to report 44 passed checks, no failed checks, and 430 application records, including 72 project status history records. The audit verifies object counts, trusted constraints, sample data, workflow consistency, reporting totals, and session state.

The installer refuses to replace an existing target database. If installation fails, inspect the error and any existing database before deciding how to recover. The installer does not automatically drop the database after a failure.

### Separate script installation

For a fresh database, the individual scripts can be executed in this order instead of the complete installer:

| Order | Script | Purpose |
| --- | --- | --- |
| 1 | [ddl_create_tables.sql](database/ddl_create_tables.sql) | Creates the database, tables, constraints, and indexes. |
| 2 | [triggers_functions.sql](database/triggers_functions.sql) | Installs four triggers and three user-defined functions. |
| 3 | [views_procedures.sql](database/views_procedures.sql) | Installs four views and six stored procedures. |
| 4 | [dml_sample_data.sql](database/dml_sample_data.sql) | Loads demonstration records and checks their expected distribution. |

Do not run the separate installation scripts after a successful complete installation. The sample data script requires empty application tables and must be run once in a clean query session.

The separate scripts do not run the consolidated installer's complete 44-check audit.

### Test database reset

[reset_database.sql](database/reset_database.sql) removes only `AIFreelanceDB_Test`, the disposable test database. Its confirmation variable defaults to `0`. Do not use it to reset `AIFreelanceDB` or run it unless the test database can safely be discarded.

## Database implementation

The database supports two hiring workflows: accepting a proposal for a posted project or accepting a request for an AI service. Each project can have at most one assignment. Service requests retain their quoted price and delivery duration.

| Database object | Count | Purpose |
| --- | --- | --- |
| Tables | 18 | Store accounts, profiles, AI catalogue, projects, hiring records, and transactions. |
| Foreign keys | 29 | Maintain relationships between application records. |
| Check constraints | 71 | Enforce valid values and row-level business rules. |
| Triggers | 4 | Record status history, validate assignments and payments, and enforce review eligibility. |
| User-defined functions | 3 | Calculate total paid, outstanding balances, and freelancer ratings. |
| Views | 4 | Provide project payment summaries, platform analytics, and freelancer and client summaries. |
| Stored procedures | 6 | Accept proposals and service requests, record payments, update project status, find matching freelancers, and refund payments. |

Payments are simulated in USD. No real funds are transferred. The database calculates a 10% platform commission on each completed payment, rounded to two decimal places. Refunds are restricted to active assignments, and reviews are restricted to the participants of completed assignments.

The design documentation in [docs/](docs/) explains the relational structure, normalization, relationships, and business rules in detail.

## Configuration and demo data

The prototype generates a session secret automatically for local use. Set `SECRET_KEY` in the process environment to supply a consistent secret. Keep real secrets and machine-specific connection settings out of Git.

Restarting Flask or triggering the debug reloader clears signup accounts, new gigs, requests, and projects. Each new process restores the prototype's sample listings and accounts. SQL Server records are stored independently and are not affected by restarting Flask.

### Prototype demo accounts

| Sample freelancer | Email |
| --- | --- |
| Maya Chen | `maya@demo.example` |
| Jamie Silva | `jamie@demo.example` |
| Alex Morgan | `alex@demo.example` |

### Database demo accounts

| Role | Sample account | Email |
| --- | --- | --- |
| Freelancer | Maya Chen | `maya@demo.example` |
| Client | Alex Morgan | `alex@demo.example` |
| Administrator | Sam Lee | `admin@demo.example` |
| Manager | Ivy Park | `manager@demo.example` |

Both sets of demonstration accounts use the password `MarketplaceDemo1`. This password is for local demonstration only and must not be used for real accounts.

The SQL Server accounts cannot yet be used to authenticate through Flask. In particular, Alex Morgan is a freelancer in the prototype but a client in the database. Administrator and manager web interfaces are not implemented yet.

## Try the prototype hiring flow

1. Open **Browse Services**, select a package, and continue to login. Create a client account using a local demo email and password.
2. Send a brief for the selected package.
3. Open a separate browser profile or private window and log in as the freelancer who owns the gig.
4. Accept or decline the request, optionally adding a reply. Return to the client dashboard to see the response and the project if accepted.

To try publishing a gig with one to three packages, choose **Become a Freelancer** and set up a new demo profile. The package and reply features belong to the prototype; the SQL Server model stores one price and delivery duration per service and has no dedicated request-reply field. These differences will be resolved during integration.

## Project structure

| Path | Purpose |
| --- | --- |
| [app.py](app.py) | Flask routes, account and session handling, validation, and hiring workflows. |
| [db.py](db.py) | SQL Server connection settings, application-context connection reuse, and cleanup. |
| [.env.example](.env.example) | Reference settings for local database connectivity. |
| [marketplace.py](marketplace.py) | In-memory records and prototype sample data. |
| [templates/](templates/) | Jinja layouts and pages. |
| [static/](static/) | Site CSS and the package form script. |
| [database/](database/) | Database installation, sample data, SQL objects, and test database reset. |
| [docs/AIFreelance_EERD.drawio](docs/AIFreelance_EERD.drawio) | Editable EER diagram. |
| [docs/generate_logical.py](docs/generate_logical.py) | Python generator for the EER diagram. |
| [docs/relational_schema.md](docs/relational_schema.md) | Relational mapping and design assumptions. |
| [docs/normalization.md](docs/normalization.md) | Normalization analysis up to 3NF. |
| [docs/data_dictionary.xlsx](docs/data_dictionary.xlsx) | Table, column, relationship, and business rule definitions. |
| [docs/database-integration.md](docs/database-integration.md) | Connection setup, SQL object reference, integration requirements, and test results. |
| [docs/project-plan.md](docs/project-plan.md) | Project scope, implementation phases, and coursework requirements. |
| [docs/original-coursework-overview.md](docs/original-coursework-overview.md) | Original coursework reference. |
| [requirements.txt](requirements.txt) | Python dependencies. |
| [AGENTS.md](AGENTS.md) | Guidance for coding agents working in this repository. |

## Remaining work

Use the tested connection layer to migrate the remaining Flask routes to SQL Server. Replace prototype authentication before using session user IDs for database writes. Use parameterized operations, existing stored procedures and views, and appropriate access controls. Extend the prototype to support posted projects, proposals, project tracking, payments, reviews, administrative operations, and manager reporting.

The connection, temporary browser response, read-only stored procedure call, rollback, and committed-record persistence tests passed locally on 7 December 2026. These checks verify the connection layer, not the complete application. Complete workflow integration testing and capture coursework evidence from the implemented system. Interface refinement and optional hosting follow the core integration work. See the [project plan](docs/project-plan.md) for the agreed scope and phase boundaries.
