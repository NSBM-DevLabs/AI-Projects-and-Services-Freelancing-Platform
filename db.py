import os

import pyodbc
from flask import g


# Build the connection string using environment settings.

def build_connection_string():
    server = os.getenv("DB_SERVER", r".\SQLEXPRESS")
    database = os.getenv("DB_NAME", "AIFreelanceDB")
    driver = os.getenv("DB_DRIVER", "ODBC Driver 18 for SQL Server")
    trust_certificate = os.getenv("DB_TRUST_CERTIFICATE", "no")

    return (
        f"DRIVER={{{driver}}};"
        f"SERVER={server};"
        f"DATABASE={database};"
        "Trusted_Connection=yes;"
        "Encrypt=yes;"
        f"TrustServerCertificate={trust_certificate};"
    )


# Reuse one database connection within the current application context.

def get_db():
    if "db" not in g:
        g.db = pyodbc.connect(
            build_connection_string(),
            timeout=5,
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
