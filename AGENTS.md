# Working on this project

Read [README.md](README.md) for setup and [the project plan](docs/project-plan.md) for product rules, scope, and phased delivery. Use those files to orient yourself before inspecting the files relevant to the task.

## Project scope

- Work within the requested phase. Phase 1 is the completed in-memory MVP. Phase 2 includes the implemented SQL Server database, the tested Flask connection layer, and the pending migration of application workflows. Phase 3 covers UI refinement and optional hosting.
- Retain Flask and Jinja with plain HTML, CSS, and JavaScript. Keep the project npm-free unless the owner agrees to a change.
- Use `pyodbc` for SQL Server integration. Reuse the connection module in `db.py` and the guidance in [database-integration.md](docs/database-integration.md). Keep database access separate from route handling and presentation where practical.
- Treat the implemented database as the basis for integration. Adapt the prototype's package and request-reply features to the existing schema rather than introducing unapproved database changes.
- Do not describe a planned feature as implemented until it has been implemented and verified.

## Coding and documentation style

- Follow the conventions in the existing files, particularly the SQL scripts in [database/](database/). Keep the code well organized, consistently indented, and easy to read.
- Use four spaces for SQL and Python indentation. Keep meaningful blocks separated by blank lines and avoid tabs and trailing whitespace.
- Use uppercase SQL keywords, PascalCase database identifiers, and the established prefixes for constraints, indexes, triggers, functions, views, and procedures. Follow the existing naming conventions in Python and frontend files.
- Write concise, natural comments that explain important decisions, business rules, and non-obvious behavior. Avoid comments that simply repeat the code, decorative banners, and unnecessary abstraction.
- Preserve the existing documentation organization, terminology, and visual formatting. Make only justified changes and keep descriptions consistent with the implementation.

## Database integration and integrity

- Preserve all six verified SQL scripts during application integration. Do not change the schema, business rules, sample data, or SQL objects without discussing the change with the owner.
- Read the relevant SQL definitions and design documentation before integrating a workflow. Use the existing stored procedures for proposal acceptance, service request acceptance, payment recording, status changes, freelancer matching, and refunds. Use the existing views and functions for reporting and calculations where applicable.
- Use parameterized SQL queries and request-scoped connections through `db.get_db()`. Commit successful writes explicitly and roll back failures; teardown must not commit. Keep connection settings and real credentials outside source control, and use appropriate database permissions.
- Validate input, account status, roles, and record ownership on the server. Migrate prototype authentication before using session IDs for database writes. Derive the acting user from the authenticated database-backed session, not from submitted form values. Preserve password hashing and CSRF protection.
- Respect the existing transaction and session context handling in the SQL objects. Handle errors and rollbacks correctly, and prevent session user context from leaking between requests. Do not bypass database constraints or triggers.
- Use decimal values for monetary calculations and follow the database's payment, refund, and review rules. Payments are simulated; do not collect real payment credentials.
- Coordinate database installation and SSMS evidence with the owner. Use the disposable `AIFreelanceDB_Test` database for destructive testing. Retain the verified baseline backup outside source control. Never reset or drop `AIFreelanceDB` as part of routine development.

## Verification and Git workflow

- Review each meaningful change before moving to the next task. Test successful workflows, invalid input, unauthorized access, and relevant edge cases. Report what was tested and distinguish static checks from runtime verification.
- Do not fabricate database results, screenshots, test evidence, or individual contributions. Record AI assistance and external sources accurately in accordance with the assessment brief.
- Keep unrelated changes out of each milestone. Review the Git diff, use descriptive commit messages, and commit or push only when the owner explicitly requests it.
- Keep local environments, caches, secrets, and temporary files out of the repository. Update the plan when the owner changes an agreed requirement.
