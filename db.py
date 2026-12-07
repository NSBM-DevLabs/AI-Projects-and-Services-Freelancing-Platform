import os

from flask import g

try:
    import pyodbc
except ImportError:
    pyodbc = None


def _format_odbc_value(value):
    """Wrap an ODBC attribute value in braces and escape closing braces."""
    return "{" + value.replace("}", "}}") + "}"


def _get_connection_timeout():
    raw_timeout = os.getenv("DB_CONNECTION_TIMEOUT", "5").strip()
    try:
        timeout = int(raw_timeout)
    except ValueError as exc:
        raise RuntimeError("DB_CONNECTION_TIMEOUT must be a positive integer.") from exc

    if timeout <= 0:
        raise RuntimeError("DB_CONNECTION_TIMEOUT must be a positive integer.")

    return timeout


# Build the connection string using environment settings.

def build_connection_string():
    explicit_connection_string = os.getenv("DB_CONNECTION_STRING", "").strip()
    if explicit_connection_string:
        return explicit_connection_string

    server = os.getenv("DB_SERVER", r".\SQLEXPRESS").strip()
    database = os.getenv("DB_NAME", "AIFreelanceDB").strip()
    driver = os.getenv("DB_DRIVER", "ODBC Driver 18 for SQL Server").strip()
    trust_certificate = os.getenv("DB_TRUST_CERTIFICATE", "no").strip().lower()
    if trust_certificate not in ("yes", "no"):
        raise RuntimeError("DB_TRUST_CERTIFICATE must be 'yes' or 'no'.")
    user = os.getenv("DB_USER", "").strip()
    password = os.getenv("DB_PASSWORD", "")

    parts = [
        f"DRIVER={_format_odbc_value(driver)}",
        f"SERVER={_format_odbc_value(server)}",
        f"DATABASE={_format_odbc_value(database)}",
    ]

    # Use SQL authentication when DB_USER is configured (e.g. Azure SQL or Docker),
    # and keep Windows Authentication as the default for local SQLEXPRESS setups.
    if user:
        if not password:
            raise RuntimeError("DB_PASSWORD must be set when DB_USER is provided.")
        parts.append(f"UID={_format_odbc_value(user)}")
        parts.append(f"PWD={_format_odbc_value(password)}")
    else:
        parts.append("Trusted_Connection=yes")

    parts.extend([
        "Encrypt=yes",
        f"TrustServerCertificate={trust_certificate}",
    ])

    return ";".join(parts) + ";"


# Reuse one database connection within the current application context.

def get_db():
    if pyodbc is None:
        raise RuntimeError(
            "pyodbc is not installed. Install ODBC Driver 18 for SQL Server and requirements.txt."
        )

    if "db" not in g:
        g.db = pyodbc.connect(
            build_connection_string(),
            timeout=_get_connection_timeout(),
            autocommit=False
        )

    return g.db


# Roll back unfinished transactions before releasing the connection.

def close_db(error=None):
    connection = g.pop("db", None)

    if connection is not None:
        try:
            connection.rollback()
        finally:
            connection.close()


# Register database cleanup with the Flask application.

def init_app(app):
    app.teardown_appcontext(close_db)
