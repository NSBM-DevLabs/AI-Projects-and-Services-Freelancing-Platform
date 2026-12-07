from contextlib import closing
import logging
import os
import re

from flask import g
from dotenv import load_dotenv

logger = logging.getLogger(__name__)

try:
    import pyodbc
except ImportError:
    pyodbc = None


load_dotenv()


class DatabaseError(Exception):
    """Safe user-facing database error."""


def _is_pyodbc_error(exc):
    return pyodbc is not None and isinstance(exc, pyodbc.Error)


def extract_sql_error_message(exc):
    """Map pyodbc/SQL Server errors to safe user-facing messages."""
    raw = str(exc)
    code_match = re.search(r"\((\d{3,6})\)\s*\(SQL", raw)
    code = int(code_match.group(1)) if code_match else None

    if code is not None and 50000 <= code <= 51999:
        msg_match = re.search(r"\[SQL Server\](.*?)\s*\(\d+\)", raw)
        if msg_match:
            message = msg_match.group(1).strip()
            if message:
                return message

    if code in (2601, 2627):
        return "A duplicate record already exists."
    if code == 547:
        return "This action conflicts with existing data rules or references."
    if code in (53, 18456, 4060):
        return "Database connection is unavailable. Check database configuration."

    if pyodbc is not None and isinstance(exc, (pyodbc.OperationalError, pyodbc.InterfaceError)):
        return "Database connection is unavailable. Please try again shortly."

    logger.warning("Unmapped database error: %s", raw)
    return "Unable to complete the database operation."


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
    if "db" not in g:
        if pyodbc is None:
            raise RuntimeError(
                "pyodbc is not installed. Install ODBC Driver 18 for SQL Server and requirements.txt."
            )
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


def get_db_or_raise():
    """Return the active connection or raise DatabaseError when unavailable."""
    try:
        return get_db()
    except RuntimeError as exc:
        raise DatabaseError(str(exc)) from exc
    except Exception as exc:
        if _is_pyodbc_error(exc):
            raise DatabaseError(extract_sql_error_message(exc)) from exc
        raise DatabaseError("Database connection is unavailable.") from exc


def rows_to_dicts(cursor, rows):
    """Convert cursor rows to plain dictionaries keyed by column name."""
    if not cursor.description or not rows:
        return []
    columns = [column[0] for column in cursor.description]
    return [dict(zip(columns, row)) for row in rows]


def row_to_dict(cursor, row):
    """Convert one cursor row to a dictionary keyed by column name."""
    if row is None or not cursor.description:
        return None
    columns = [column[0] for column in cursor.description]
    return dict(zip(columns, row))


def fetch_all(sql, *params):
    """Execute a read-only parameterized query and return a list of dicts."""
    connection = get_db_or_raise()
    with closing(connection.cursor()) as cursor:
        try:
            cursor.execute(sql, *params)
            return rows_to_dicts(cursor, cursor.fetchall())
        except Exception as exc:
            if _is_pyodbc_error(exc):
                raise DatabaseError(extract_sql_error_message(exc)) from exc
            raise


def fetch_one(sql, *params):
    """Execute a read-only parameterized query and return a dict or None."""
    connection = get_db_or_raise()
    with closing(connection.cursor()) as cursor:
        try:
            cursor.execute(sql, *params)
            return row_to_dict(cursor, cursor.fetchone())
        except Exception as exc:
            if _is_pyodbc_error(exc):
                raise DatabaseError(extract_sql_error_message(exc)) from exc
            raise


def fetch_proc_all(cursor, sql, *params):
    """Execute a stored procedure and return all rows from its result set."""
    cursor.execute(sql, *params)
    while cursor.description is None:
        if not cursor.nextset():
            return []
    return rows_to_dicts(cursor, cursor.fetchall())


def fetch_proc_one(cursor, sql, *params):
    """Execute a stored procedure and return one row dict from its result set."""
    rows = fetch_proc_all(cursor, sql, *params)
    return rows[0] if rows else None


def fetch_scalar(cursor, sql, *params):
    """Execute a batch (such as INSERT + SCOPE_IDENTITY) and return its scalar value."""
    cursor.execute(sql, *params)
    while cursor.description is None:
        if not cursor.nextset():
            return None
    row = cursor.fetchone()
    return row[0] if row is not None else None


def run_transaction(callback, session_user_id=None):
    """Run a database write callback inside one committed transaction."""
    connection = get_db_or_raise()
    with closing(connection.cursor()) as cursor:
        try:
            if session_user_id is not None:
                cursor.execute(
                    "EXEC sys.sp_set_session_context @key = N'UserID', @value = ?",
                    session_user_id,
                )
            result = callback(cursor)
            if session_user_id is not None:
                cursor.execute(
                    "EXEC sys.sp_set_session_context @key = N'UserID', @value = NULL"
                )
            connection.commit()
            return result
        except Exception as exc:
            try:
                connection.rollback()
            except Exception:
                pass
            if session_user_id is not None:
                try:
                    cursor.execute(
                        "EXEC sys.sp_set_session_context @key = N'UserID', @value = NULL"
                    )
                    connection.commit()
                except Exception:
                    pass
            if isinstance(exc, DatabaseError):
                raise
            if _is_pyodbc_error(exc):
                raise DatabaseError(extract_sql_error_message(exc)) from exc
            raise
