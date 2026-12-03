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

Open http://127.0.0.1:5000. The app runs the phase 1 marketplace demo with in-memory data. Restarting the process clears changes and restores the sample gigs.

## Try the hiring flow

1. Open **Browse Services**, pick a package, and continue through client signup with an email and password.
2. Send a brief from the selected package. Open a separate browser profile or private window and log in as the freelancer for that gig.
3. Accept or decline from the freelancer dashboard. Check the client dashboard for the response and the project created on acceptance.

The sample freelancer accounts are `maya@demo.example`, `jamie@demo.example`, and `alex@demo.example`. Their password is `MarketplaceDemo1`. To try publishing a gig, choose **Become a Freelancer** and create your own demo account. Use a password you only use for this demo.

See the [project plan](docs/project-plan.md) for the agreed workflows and phase boundaries.
