from decimal import Decimal
from itertools import count
from threading import RLock

from werkzeug.security import generate_password_hash


class Marketplace:
    """Process-local data for the Phase 1 demo."""

    def __init__(self):
        self.lock = RLock()
        self._ids = count(1)
        self.accounts = {}
        self.profiles = {}
        self.gigs = {}
        self.requests = {}
        self.projects = {}

    def add(self, records, **fields):
        with self.lock:
            record_id = next(self._ids)
            record = dict(id=record_id, **fields)
            records[record_id] = record
            return record

    def seed(self):
        samples = (
            ("Maya Chen", "Natural Language Processing, Text Classification",
             "Build a text classifier", "Natural Language Processing",
             "Turn labeled examples into a classifier for support tickets or customer feedback.",
             (("Basic", "45", 3, "Baseline classifier and evaluation summary."),
              ("Plus", "90", 6, "Improved classifier, error analysis, and reusable notebook."))),
            ("Jamie Silva", "Computer Vision, Python",
             "Review your image dataset", "Computer Vision",
             "Find labeling inconsistencies and gaps before you train an image model.",
             (("Basic", "60", 4, "Dataset review and prioritized next steps."),)),
            ("Alex Morgan", "Data Analytics, Data Visualization",
             "Analyze your spreadsheet data", "Data Analytics",
             "Clean up a spreadsheet and summarize the trends that matter to your team.",
             (("Basic", "35", 2, "Data cleanup and a summary table."),
              ("Gold", "70", 4, "Cleanup, analysis, and charts."),
              ("Platinum", "110", 7, "Analysis, charts, and a walkthrough."))),
        )
        for name, skills, title, category, description, packages in samples:
            email = name.split()[0].lower() + "@demo.example"
            account = self.add(self.accounts, name=name, email=email, role="freelancer",
                               password_hash=generate_password_hash("MarketplaceDemo1"))
            profile = dict(id=account["id"], name=name, skills=skills,
                           bio=f"I help teams with practical {category.lower()} projects.")
            self.profiles[profile["id"]] = profile
            self.add(self.gigs, title=title, category=category, description=description,
                     freelancer_id=profile["id"], packages=[
                         dict(id=index, name=label, price=Decimal(price),
                              delivery_days=days, description=details)
                         for index, (label, price, days, details) in enumerate(packages, 1)
                     ])
