# Azure hosting guide

This guide explains how to host the Flask application on **Azure App Service** and the SQL Server database on **Azure SQL Database** (available with Azure for Students without a credit card).

The existing prototype routes still use the in-memory `Marketplace` store until Phase 2 route migration is completed. Deploying now lets teammates preview the site while development continues.

## 1. Create the Azure SQL Database

1. In the Azure Portal, create an **Azure SQL Database** (and a new logical SQL server if you do not have one).
2. Set the database name to `AIFreelanceDB`.
3. Choose **SQL authentication** (or Microsoft Entra + SQL authentication) and save your server admin login and password.
4. Under **Networking**, allow Azure services and resources to access the server, and add your current client IP address if you plan to run SQL scripts from your machine.

### Loading the database scripts into Azure SQL

Preserve the six original verified SQL scripts in [database/](../database/) unchanged for local SQL Server Express and coursework evidence.

Azure SQL Database does not allow cross-database `USE` statements or creating a database from `master` inside the same batch, so do not run `full_database_script.sql` directly against Azure SQL. Instead, pass [azure_sql_setup.sql](../database/azure_sql_setup.sql) to whoever is setting up Azure SQL:

1. Connect directly to the empty `AIFreelanceDB` database in SSMS, Azure Data Studio, VS Code (`mssql`), or `sqlcmd`.
2. Execute [azure_sql_setup.sql](../database/azure_sql_setup.sql) once. It runs the table definitions, triggers, functions, views, stored procedures, and sample data in order without `USE` or `CREATE DATABASE` statements.
3. Confirm the final sample-data audit grid reports `PASS` across all 18 tables.

### Handoff checklist for your teammate

If someone else is creating the Azure SQL Database for you, share [azure_sql_setup.sql](../database/azure_sql_setup.sql) and ask them to:

1. Create the Azure SQL Server and database named `AIFreelanceDB` with **SQL authentication** enabled.
2. Enable **Allow Azure services and resources to access this server** under Networking.
3. Run [azure_sql_setup.sql](../database/azure_sql_setup.sql) against `AIFreelanceDB`.
4. Send you back these four values for Azure App Service environment variables:
   - `DB_SERVER` (e.g. `your-server.database.windows.net`)
   - `DB_NAME` (`AIFreelanceDB`)
   - `DB_USER`
   - `DB_PASSWORD`

## 2. Create the Azure App Service

1. Create an **Azure App Service** (**Web App**, **Code**, Python 3.11 or 3.12 on **Linux**).
2. In **Deployment Center**, connect your GitHub repository and select the branch you want to deploy.
3. Under **Configuration / General settings**, set the **Startup Command** to:

```sh
gunicorn --bind=0.0.0.0:8000 --workers 1 --threads 4 app:app
```

Use `--workers 1` while any prototype routes still store state in process memory so all requests share the same in-memory store. Once all workflows are migrated to SQL Server, you can increase the worker count.

4. Optionally configure the **Health check** path to `/health`.

## 3. Configure Environment Variables

In Azure App Service **Settings > Environment variables**, add:

| Variable | Example value | Notes |
| --- | --- | --- |
| `SECRET_KEY` | Random 64-char hex string | Required so Flask sessions stay valid across restarts. |
| `DB_SERVER` | `your-server.database.windows.net` | Your Azure SQL logical server hostname. |
| `DB_NAME` | `AIFreelanceDB` | Target database name. |
| `DB_USER` | `your_sql_admin` | Enables SQL authentication in [db.py](../db.py). |
| `DB_PASSWORD` | `your_strong_password` | Required whenever `DB_USER` is set. |
| `DB_DRIVER` | `ODBC Driver 18 for SQL Server` | Default in [db.py](../db.py). |
| `DB_TRUST_CERTIFICATE` | `no` | Enforce TLS certificate verification on Azure SQL. |
| `DB_CONNECTION_TIMEOUT` | `30` | Recommended if using Azure SQL Serverless so auto-resume has time to wake. |

Keep all real secrets and credentials out of Git.

## 4. Local development compatibility

- **Windows (SQLEXPRESS):** Leave `DB_USER` and `DB_PASSWORD` unset; [db.py](../db.py) falls back to `Trusted_Connection=yes`.
- **macOS / Linux:** Prototype routes run without `pyodbc` installed locally. When testing SQL Server locally (for example, SQL Server in Docker), install `unixODBC` and `ODBC Driver 18 for SQL Server` and set `DB_SERVER=127.0.0.1,1433`, `DB_USER`, `DB_PASSWORD`, and `DB_TRUST_CERTIFICATE=yes`.
