import os
import re

from flask import current_app, g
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
    code_match = re.search(r"\((\d{3,6})\)\s*\(SQL", raw)
    code = int(code_match.group(1)) if code_match else None

    if code is not None and 50000 <= code <= 51999:
        msg_match = re.search(r"\[SQL Server\](.*?)\s*\(\d+\)", raw)
        if msg_match and msg_match.group(1).strip():
            return msg_match.group(1).strip()

    if code in (2601, 2627):
        return "A duplicate record already exists."
    if code == 547:
        return "This action conflicts with existing data rules or references."
    if code in (53, 18456, 4060, 40613):
        return "Database connection is unavailable. Check database configuration."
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
    trust_cert = os.getenv("DB_TRUST_CERTIFICATE", "no").strip().lower()
    if trust_cert not in ("yes", "no"):
        raise RuntimeError("DB_TRUST_CERTIFICATE must be 'yes' or 'no'.")

    user = os.getenv("DB_USER", "").strip()
    password = os.getenv("DB_PASSWORD", "")

    def wrap(val):
        return "{" + val.replace("}", "}}") + "}"

    parts = [
        f"DRIVER={wrap(driver)}",
        f"SERVER={wrap(server)}",
        f"DATABASE={wrap(database)}",
    ]

    if user:
        if not password:
            raise RuntimeError("DB_PASSWORD must be set when DB_USER is provided.")
        parts.append(f"UID={wrap(user)}")
        parts.append(f"PWD={wrap(password)}")
    else:
        parts.append("Trusted_Connection=yes")

    parts.extend(["Encrypt=yes", f"TrustServerCertificate={trust_cert}"])
    return ";".join(parts) + ";"


def get_db():
    if "db" not in g:
        if pyodbc is None:
            raise RuntimeError("pyodbc is not installed. Check requirements.txt.")
        raw_timeout = os.getenv("DB_CONNECTION_TIMEOUT", "5").strip()
        try:
            timeout = int(raw_timeout)
        except ValueError:
            raise RuntimeError("DB_CONNECTION_TIMEOUT must be a positive integer.")
        if timeout <= 0:
            raise RuntimeError("DB_CONNECTION_TIMEOUT must be a positive integer.")
        g.db = pyodbc.connect(build_connection_string(), timeout=timeout, autocommit=False)
    return g.db


def close_db(error=None):
    conn = g.pop("db", None)
    if conn is not None:
        try:
            conn.rollback()
        except Exception:
            current_app.logger.warning("Database rollback failed during cleanup.")
        try:
            conn.close()
        except Exception:
            current_app.logger.warning("Database connection could not be closed.")


def init_app(app):
    app.teardown_appcontext(close_db)


def get_db_or_raise():
    try:
        return get_db()
    except RuntimeError as exc:
        raise DatabaseError(str(exc))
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


def _close_cursor(cursor):
    try:
        cursor.close()
    except Exception:
        current_app.logger.warning("Database cursor could not be closed.")
        return False
    return True


def _fetch(sql, params, many):
    conn = get_db_or_raise()
    cursor = None
    discard_connection = False
    try:
        cursor = conn.cursor()
        cursor.execute(sql, *params)
        if many:
            return _rows_to_dicts(cursor, cursor.fetchall())
        return _row_to_dict(cursor, cursor.fetchone())
    except Exception as exc:
        if is_db_error(exc):
            discard_connection = True
            raise DatabaseError(format_db_error(exc)) from exc
        raise
    finally:
        if cursor is not None and not _close_cursor(cursor):
            discard_connection = True
        if discard_connection:
            close_db()


def fetch_all(sql, *params):
    return _fetch(sql, params, many=True)


def fetch_one(sql, *params):
    return _fetch(sql, params, many=False)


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
    cursor = None
    discard_connection = False
    try:
        cursor = conn.cursor()
        if session_user_id is not None:
            cursor.execute("EXEC sys.sp_set_session_context @key = N'UserID', @value = ?", session_user_id)
        result = callback(cursor)
        if session_user_id is not None:
            cursor.execute("EXEC sys.sp_set_session_context @key = N'UserID', @value = NULL")
        conn.commit()
        return result
    except Exception as exc:
        discard_connection = cursor is None or is_db_error(exc)
        try:
            conn.rollback()
            if session_user_id is not None and cursor is not None:
                cursor.execute("EXEC sys.sp_set_session_context @key = N'UserID', @value = NULL")
                conn.commit()
        except Exception:
            # Never commit after a failed rollback or reuse an uncertain connection.
            discard_connection = True
            current_app.logger.warning("Database transaction cleanup failed.")
        if isinstance(exc, DatabaseError):
            raise
        if is_db_error(exc):
            raise DatabaseError(format_db_error(exc)) from exc
        raise
    finally:
        if cursor is not None and not _close_cursor(cursor):
            discard_connection = True
        if discard_connection:
            close_db()
