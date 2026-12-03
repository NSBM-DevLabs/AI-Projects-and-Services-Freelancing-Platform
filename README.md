# AI Projects and Services Freelancing Platform

A university project for an AI services marketplace. Visitors browse gigs and freelancer profiles. Clients select a gig package and send a brief to its freelancer, who can accept or decline the request.

## Run locally

Use Python 3.10 or newer. From the project root on macOS or Linux, run:

```sh
python3 -m venv .venv
source .venv/bin/activate
python -m pip install -r requirements.txt
python -m flask --app app run --debug
```

Open http://127.0.0.1:5000. The initial scaffold serves the landing page. See the [project plan](docs/project-plan.md) for the agreed workflows and phase boundaries.
