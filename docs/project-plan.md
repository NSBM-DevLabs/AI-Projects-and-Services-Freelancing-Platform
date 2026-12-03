# Project plan

## Phase 1 — MVP

Build a simple gig marketplace using Flask, Jinja, HTML, CSS, and vanilla JavaScript. Use seeded demo gigs and hold changes in server memory. Restarting the app resets demo data. Keep the layout restrained with readable typography, neutral colors, and a muted accent.

- Visitors can open the homepage, browse gigs, and view public freelancer profiles.
- **Become a Freelancer** leads to freelancer signup. A freelancer can complete a basic profile and publish a gig with one to three packages. Each package has a name, price, delivery time, and description.
- Visitors can select a package and continue. Signed-out visitors land on login with a link to client signup. After logging in or signing up, they return to the selected package's request form.
- Use regular email and password for accounts. Store password hashes and use the signed-in account role to enforce permissions.
- Clients send a short brief asking whether the freelancer can do the work. The freelancer who owns the gig can accept or decline and leave an optional short reply. The client can see the response and status.
- Acceptance creates one project assigned to the freelancer who published the gig. Every request starts from a gig package. The marketplace has no public project posting flow.

Keep reviews, star ratings, payment screens, advanced dashboards, database integration, and frontend libraries outside phase 1.

## Phase 2 — SQL Server integration

The project owner writes and runs the database creation scripts manually and collects assignment screenshots. Integrate Flask after the SQL Server database is ready. Persist accounts, gigs, skills, packages, requests, and assignments. Plan the remaining assignment features, including project tracking, simulated payment records, reviews, admin operations, and manager reports. The demo transfers no money.

The brief calls for constraints, triggers, user-defined functions, stored procedures, and views. Confirm with the lecturer how the private gig request and acceptance flow maps to the brief's project posting and proposal requirements. ER diagrams are outside the requested deliverables.

## Phase 3 — UI polish and hosting

Use Franken UI for components and subtle built-in transitions. Load the compiled assets directly from Flask templates to keep the project npm-free. Chart.js is optional for reporting graphs. Refine the responsive layout and deploy the site with a reachable SQL Server instance.
