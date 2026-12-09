from contextlib import closing
import os

from flask import g
from dotenv import load_dotenv

try:
    import pyodbc
except ImportError:
    pyodbc = None

load_dotenv()


class DatabaseError(Exception):
    pass


def is_db_error(exc):
    return pyodbc is not None and isinstance(exc, pyodbc.Error)


def format_db_error(exc):
    raw = str(exc)

    if "40613" in raw:
        return "Database 'AIFreelanceDB' is unavailable. The Azure SQL database may be paused, restarting, or have access restrictions."
    if "18456" in raw:
        return "Database login failed. Check the Azure SQL username and password."
    if "4060" in raw:
        return "The configured database could not be opened. Check DB_NAME and database permissions."

    if "[SQL Server]" in raw:
        msg = raw.split("[SQL Server]")[-1].split("(")[0].strip()
        if msg:
            return msg
    if pyodbc is not None and isinstance(exc, (pyodbc.OperationalError, pyodbc.InterfaceError)):
        return "Database connection is unavailable. Please try again shortly."
    return "Unable to complete the database operation."


def build_connection_string():
    explicit = os.getenv("DB_CONNECTION_STRING", "").strip()
    if explicit:
        return explicit

    server = os.getenv("DB_SERVER", r".\SQLEXPRESS").strip()
    database = os.getenv("DB_NAME", "AIFreelanceDB").strip()
    driver = os.getenv("DB_DRIVER", "ODBC Driver 18 for SQL Server").strip()
    trust_cert = os.getenv("DB_TRUST_CERTIFICATE", "yes").strip().lower()
    if trust_cert not in ("yes", "no"):
        raise RuntimeError("DB_TRUST_CERTIFICATE must be 'yes' or 'no'.")
    user = os.getenv("DB_USER", "").strip()
    password = os.getenv("DB_PASSWORD", "")

    parts = [
        f"DRIVER={{{driver}}}",
        f"SERVER={{{server}}}",
        f"DATABASE={{{database}}}",
    ]
    if user:
        parts.append(f"UID={{{user}}}")
        parts.append(f"PWD={{{password}}}")
    else:
        parts.append("Trusted_Connection=yes")
    parts.extend(["Encrypt=yes", f"TrustServerCertificate={trust_cert}"])
    return ";".join(parts) + ";"


def get_db():
    if "db" not in g:
        if pyodbc is None:
            raise RuntimeError("pyodbc is not installed.")
        timeout = int(os.getenv("DB_CONNECTION_TIMEOUT", "5").strip())
        g.db = pyodbc.connect(build_connection_string(), timeout=timeout, autocommit=False)
    return g.db


def close_db(error=None):
    conn = g.pop("db", None)
    if conn is not None:
        try:
            conn.rollback()
        finally:
            conn.close()


def init_app(app):
    app.teardown_appcontext(close_db)


def get_db_or_raise():
    try:
        return get_db()
    except Exception as exc:
        if is_db_error(exc):
            raise DatabaseError(format_db_error(exc))
        raise DatabaseError("Database connection is unavailable.")


def _rows_to_dicts(cursor, rows):
    if not cursor.description or not rows:
        return []
    cols = [col[0] for col in cursor.description]
    return [dict(zip(cols, row)) for row in rows]


def _row_to_dict(cursor, row):
    if row is None or not cursor.description:
        return None
    cols = [col[0] for col in cursor.description]
    return dict(zip(cols, row))


def fetch_all(sql, *params):
    conn = get_db_or_raise()
    with closing(conn.cursor()) as cursor:
        try:
            cursor.execute(sql, *params)
            return _rows_to_dicts(cursor, cursor.fetchall())
        except Exception as exc:
            if is_db_error(exc):
                raise DatabaseError(format_db_error(exc))
            raise


def fetch_one(sql, *params):
    conn = get_db_or_raise()
    with closing(conn.cursor()) as cursor:
        try:
            cursor.execute(sql, *params)
            return _row_to_dict(cursor, cursor.fetchone())
        except Exception as exc:
            if is_db_error(exc):
                raise DatabaseError(format_db_error(exc))
            raise


def fetch_proc_all(cursor, sql, *params):
    cursor.execute(sql, *params)
    while cursor.description is None:
        if not cursor.nextset():
            return []
    return _rows_to_dicts(cursor, cursor.fetchall())


def fetch_proc_one(cursor, sql, *params):
    rows = fetch_proc_all(cursor, sql, *params)
    return rows[0] if rows else None


def fetch_scalar(cursor, sql, *params):
    cursor.execute(sql, *params)
    while cursor.description is None:
        if not cursor.nextset():
            return None
    row = cursor.fetchone()
    return row[0] if row is not None else None


def run_transaction(callback, session_user_id=None):
    conn = get_db_or_raise()
    with closing(conn.cursor()) as cursor:
        try:
            if session_user_id is not None:
                cursor.execute("EXEC sys.sp_set_session_context @key = N'UserID', @value = ?", session_user_id)
            result = callback(cursor)
            if session_user_id is not None:
                cursor.execute("EXEC sys.sp_set_session_context @key = N'UserID', @value = NULL")
            conn.commit()
            return result
        except Exception as exc:
            try:
                conn.rollback()
            except Exception:
                pass
            if isinstance(exc, DatabaseError):
                raise
            if is_db_error(exc):
                raise DatabaseError(format_db_error(exc))
            raise
