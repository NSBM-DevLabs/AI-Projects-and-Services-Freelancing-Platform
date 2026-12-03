# AI Projects and Services Freelancing Platform

A university project for an AI services marketplace. Visitors browse gigs and freelancer profiles. Clients choose a package and send a brief to the freelancer, who can accept or decline. Acceptance creates a project with one assigned freelancer.

## Technology stack

| Technology | Role in the project |
| --- | --- |
| Python 3.10+ and Flask 3.1+ | Serve pages, handle form submissions, manage sessions, and enforce permissions for clients and freelancers. Flask is listed in [requirements.txt](requirements.txt). |
| Jinja | Renders HTML on the server and shares layouts and gig cards across pages. Installed as a Flask dependency. |
| HTML, CSS, and vanilla JavaScript | Provide the phase 1 interface. CSS handles responsive layout, and JavaScript enhances the form for adding and removing gig packages. |
| Werkzeug | Provides password hashing and verification. Installed as a Flask dependency. |
| In-memory Python data | Stores phase 1 accounts, profiles, gigs, requests, and projects for the lifetime of the Flask process. |
| Microsoft SQL Server and T-SQL | Planned for phase 2 to persist data and implement the database objects required by the assignment. |
| Franken UI | Planned for phase 3 to polish the interface. Chart.js is optional for dashboard graphs. |

## Prerequisites

- Python 3.10 or later with `pip` and `venv`.
- A modern web browser.
- Internet access to download Python dependencies on the first setup.
- Git if you are cloning the repository. A downloaded copy of the project also works.

Phase 1 runs without SQL Server, Node.js, npm, or a frontend build step.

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

The commands use the virtual environment's Python directly, so activation is optional. A pip upgrade notice is informational when dependency installation succeeds.

## Configuration and demo data

The app generates a session secret automatically for local use. You can set `SECRET_KEY` in the process environment to supply your own. Keep any real secret out of Git.

Restarting Flask or triggering the debug reloader clears signup accounts, new gigs, requests, and projects. Each new process restores the sample listings and accounts.

## Try the hiring flow

1. Open **Browse Services**, select a package, and continue to login. Create a client account using a local demo email and password.
2. Send a brief for the selected package.
3. Open a separate browser profile or private window and log in as the freelancer who owns the gig.
4. Accept or decline the request, optionally adding a reply. Return to the client dashboard to see the response and the project if accepted.

| Sample freelancer | Email |
| --- | --- |
| Maya Chen | `maya@demo.example` |
| Jamie Silva | `jamie@demo.example` |
| Alex Morgan | `alex@demo.example` |

Each sample account uses the local demo password `MarketplaceDemo1`. To try publishing a gig with one to three packages, choose **Become a Freelancer** and set up a new demo profile.

## Project structure

| Path | Purpose |
| --- | --- |
| [app.py](app.py) | Flask routes, account and session handling, validation, and hiring workflows. |
| [marketplace.py](marketplace.py) | In-memory records and sample data. |
| [templates/](templates/) | Jinja layouts and pages. |
| [static/](static/) | Site CSS and the package form script. |
| [AGENTS.md](AGENTS.md) | Guidance for coding agents working in this repository. |
| [docs/project-plan.md](docs/project-plan.md) | Product rules, phase boundaries, and the assignment requirements. |

## Later phases

In phase 2, the project owner creates the SQL Server database manually and captures coursework screenshots. Flask integration follows after the database is ready. Payments will use simulated records.

Phase 3 covers visual polish with Franken UI and hosting. Render is the candidate for Flask hosting, with Azure SQL Database under consideration for the hosted copy if the assignment permits it.
