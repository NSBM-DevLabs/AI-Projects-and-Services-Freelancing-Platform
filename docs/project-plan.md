# Project plan

## Phase 1 — MVP (completed prototype)

Build a simple gig marketplace using Flask, Jinja, HTML, CSS, and vanilla JavaScript. The existing prototype uses seeded demo gigs and stores changes in server memory. Restarting the app resets demo data. Keep the layout restrained with readable typography, neutral colors, and a muted accent.

- Visitors can open the homepage, browse gigs, and view public freelancer profiles.
- **Become a Freelancer** leads to freelancer signup. A freelancer can complete a basic profile and publish a gig with one to three packages in the prototype.
- Visitors can select a package and continue. Signed-out visitors land on login with a link to client signup. After logging in or signing up, they return to the selected package's request form.
- Use email and password for accounts. Store password hashes and use the signed-in account role to enforce permissions.
- Clients send a short brief to the freelancer. The freelancer who owns the gig can accept or decline and leave an optional short reply. The client can see the response and status.
- Acceptance creates one project assigned to the freelancer who published the gig. The prototype does not yet include public project posting or proposals.

Reviews, payment screens, administrative operations, manager reports, and persistent database integration are outside the completed prototype.

## Phase 2 — SQL Server implementation and integration

### Database implementation

The SQL Server implementation is present in `database/`. The schema comprises 18 tables, 149 attributes, four triggers, three user-defined functions, four views, and six stored procedures. The consolidated installer, `full_database_script.sql`, creates `AIFreelanceDB` and loads demonstration data. Preserve the existing six SQL scripts during application integration.

The database supports freelancer and client profiles, AI categories, skills and services, posted projects, project requirements, proposals, service requests, assignments, project status history, payments, reviews, and disputes. The design supports two assignment origins: an accepted proposal for a posted project or an accepted request for an AI service. Each project has at most one assignment.

The design documentation in `docs/` includes the EER diagram, relational mapping, normalization analysis up to 3NF, and data dictionary. Use these documents and the SQL implementation as the basis for integration and coursework evidence.

### Flask integration (connection layer complete)

The reusable `db.py` connection layer is implemented and registered with Flask. Local tests on 7 December 2026 verified SQL Server connectivity, a temporary browser response, a parameterized matching procedure call, rollback, and committed-record persistence. See the [database integration guide](database-integration.md) for setup and handover instructions.

The remaining application developers should integrate the existing routes with SQL Server using `pyodbc` and the configured ODBC driver. Retain the existing Flask and Jinja architecture where appropriate. Replace in-memory storage with database-backed operations and use the existing views and stored procedures for the workflows they implement.

- Persist accounts, role-specific profiles, AI skills, and service listings. Enforce role permissions, record ownership, and input validation on the server.
- Adapt the existing gig workflow to `AIService` and `ServiceRequest`. The database represents one price and delivery duration per service and has no separate package or request-reply field. Review the prototype interface against this model before integrating it; do not add database tables or fields without an agreed design change.
- Add client project posting, project requirements and required skills, freelancer proposals, and proposal selection alongside the service request workflow.
- Use `usp_AcceptProposal` and `usp_AcceptServiceRequest` for assignment creation. Support project tracking through the implemented lifecycle and `usp_UpdateProjectStatus`.
- Support simulated payments and permitted refunds using `usp_RecordPayment` and `usp_RefundPayment`. Display payment summaries, outstanding balances, and eligible reviews. The demonstration does not transfer real money or collect real payment credentials.
- Provide appropriate administrative operations for accounts, categories, skills, services, and disputes, and manager reporting using the implemented views and functions.
- Keep database connection settings outside source control. Use parameterized queries, appropriate database permissions, and transaction handling. Verify successful operations and rejected invalid operations, including unauthorized access.

The database connection layer is ready for handover; existing marketplace workflows remain in memory. Complete database-backed authentication before using session user IDs for database writes, then migrate and test each workflow. The connection tests do not establish full application integration.

## Phase 3 — UI polish and hosting

Refine the responsive layout and existing interface after the core workflows are integrated. Franken UI remains a candidate for component styling and subtle transitions. Load compiled frontend assets directly from Flask templates if adopted to keep the project npm-free. Chart.js is optional for reporting graphs.

Prioritize a reliable local demonstration of the database-backed application. Hosting is optional and depends on an accessible SQL Server instance, secure configuration, and available time. Do not describe hosting or optional libraries as implemented unless they have been adopted and tested.

## Coursework documentation and submission

- Complete the report with the case study introduction, design assumptions, EER diagram, relational mapping, normalization up to 3NF, and data dictionary.
- Include SQL creation statements and constraint screenshots, the implemented database diagram, and screenshots of meaningful sample records (at least ten per table where applicable).
- Demonstrate at least two triggers, two user-defined functions, two views, and two stored procedures with relevant implementation evidence.
- Provide a critical evaluation, limitations, future improvements, and the required DDL and DML statement list with screenshots.
- Verify the application and database installation, capture actual results, and document individual contributions. Keep demonstration data separate from real personal or payment information.
- Publish the complete project source and SQL scripts to a public GitHub repository and include the public link in the report. Exclude local virtual environments, caches, and secrets from the submitted source.
- Record the 15-minute group presentation demonstrating the design, database operations, web application, and individual contributions. Each member must present while showing their face. Include the accessible cloud recording link in the report.
- Declare AI assistance and other external sources accurately, include the signed Generative AI Declaration, and ensure the group understands and independently verifies the submitted work.

Submit the completed report through the designated DLE coursework submission before 16:00 Sri Lanka time on 10 December 2026, as stated in the assessment brief.
