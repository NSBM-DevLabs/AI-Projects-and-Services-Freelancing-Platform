import os
import re
import secrets
from decimal import Decimal
from functools import wraps

from flask import (
    Flask, abort, flash, g, redirect, render_template, request, session, url_for,
)
from werkzeug.middleware.proxy_fix import ProxyFix
from werkzeug.security import check_password_hash, generate_password_hash

from marketplace import Marketplace

import db


def create_app():
    app = Flask(__name__)
    app.wsgi_app = ProxyFix(app.wsgi_app, x_for=1, x_proto=1, x_host=1)
    app.config.update(
        SECRET_KEY=os.environ.get("SECRET_KEY") or secrets.token_hex(32),
        SESSION_COOKIE_SAMESITE="Lax",
        MAX_CONTENT_LENGTH=64 * 1024,
    )

    db.init_app(app)

    store = Marketplace()
    store.seed()


    def csrf_token():
        if "csrf_token" not in session:
            session["csrf_token"] = secrets.token_urlsafe(32)
        return session["csrf_token"]

    @app.before_request
    def load_session():
        g.user = store.accounts.get(session.get("user_id"))
        if request.method == "POST":
            expected = session.get("csrf_token")
            supplied = request.form.get("csrf_token", "")
            if not expected or not secrets.compare_digest(expected.encode(), supplied.encode()):
                abort(400)

    @app.context_processor
    def template_context():
        return dict(current_user=g.user, csrf_token=csrf_token)

    def role_required(role):
        def decorate(view):
            @wraps(view)
            def guarded(**kwargs):
                if not g.user:
                    next_url = request.path if request.method == "GET" else ""
                    return redirect(url_for("login", next=next_url))
                if g.user["role"] != role:
                    abort(403)
                return view(**kwargs)
            return guarded
        return decorate

    def gig_view(gig):
        return dict(gig, freelancer_name=store.profiles[gig["freelancer_id"]]["name"])

    def listed_gigs(freelancer_id=None):
        with store.lock:
            return [gig_view(gig) for gig in store.gigs.values()
                    if freelancer_id is None or gig["freelancer_id"] == freelancer_id]

    def get_gig(gig_id):
        gig = store.gigs.get(gig_id)
        if gig is None:
            abort(404)
        return gig_view(gig)

    def form_value(name):
        return request.form.get(name, "").strip()

    def return_to_package(value):
        match = re.fullmatch(r"/gigs/([0-9]{1,12})/packages/([0-9]{1,12})/request", value)
        if not match:
            return ""
        gig_id, package_id = map(int, match.groups())
        return url_for("request_create", gig_id=gig_id, package_id=package_id)

    def open_account(account, next_path=""):
        session.clear()
        session["user_id"] = account["id"]
        if account["role"] == "client" and next_path:
            return redirect(next_path)
        if account["role"] == "freelancer" and account["id"] not in store.profiles:
            return redirect(url_for("edit_profile"))
        return redirect(url_for("dashboard"))

    @app.get("/")
    def home():
        return render_template("index.html")

    @app.get("/health")
    def health():
        return {"status": "ok"}, 200

    @app.get("/gigs")
    def gigs():
        return render_template("gigs.html", gigs=listed_gigs())

    @app.get("/gigs/<int:gig_id>")
    def gig_detail(gig_id):
        return render_template("gig.html", gig=get_gig(gig_id))

    @app.get("/freelancers/<int:profile_id>")
    def public_profile(profile_id):
        profile = store.profiles.get(profile_id)
        if profile is None:
            abort(404)
        owned = listed_gigs(profile_id)
        return render_template("profile.html", profile=profile, gigs=owned)

    @app.route("/signup/<role>", methods=["GET", "POST"])
    def signup(role):
        if role not in ("client", "freelancer"):
            abort(404)
        if g.user:
            return redirect(url_for("dashboard"))
        next_path = return_to_package(request.values.get("next", "")) if role == "client" else ""
        if request.method == "POST":
            name, email = form_value("name"), form_value("email").casefold()
            password = request.form.get("password", "")
            if not 1 <= len(name) <= 80 or len(email) > 254 or not re.fullmatch(r"[^@\s]+@[^@\s]+\.[^@\s]+", email):
                flash("Enter a name and a valid email address.", "error")
            elif not 8 <= len(password) <= 128:
                flash("Use a password with 8 to 128 characters.", "error")
            else:
                password_hash = generate_password_hash(password)
                with store.lock:
                    if any(account["email"] == email for account in store.accounts.values()):
                        flash("This email already has an account. Please log in.", "error")
                    else:
                        account = store.add(store.accounts, name=name, email=email,
                                            password_hash=password_hash, role=role)
                        return open_account(account, next_path)
        return render_template("auth.html", mode="signup", role=role, next_path=next_path)

    @app.route("/login", methods=["GET", "POST"])
    def login():
        next_path = return_to_package(request.values.get("next", ""))
        if g.user:
            if g.user["role"] == "client" and next_path:
                return redirect(next_path)
            return redirect(url_for("dashboard"))
        if request.method == "POST":
            email = form_value("email").casefold()
            password = request.form.get("password", "")
            with store.lock:
                account = next((item for item in store.accounts.values() if item["email"] == email), None)
            if account and 8 <= len(password) <= 128 and check_password_hash(account["password_hash"], password):
                return open_account(account, next_path)
            flash("Check your email and password and try again.", "error")
        return render_template("auth.html", mode="login", role=None, next_path=next_path)

    @app.post("/logout")
    def logout():
        session.clear()
        return redirect(url_for("home"))

    @app.route("/profile/edit", methods=["GET", "POST"])
    @role_required("freelancer")
    def edit_profile():
        user_id = g.user["id"]
        profile = store.profiles.get(user_id, dict(name=g.user["name"], bio="", skills=""))
        if request.method == "POST":
            name, bio, skills = (form_value(field) for field in ("name", "bio", "skills"))
            if 1 <= len(name) <= 80 and 1 <= len(bio) <= 1000 and 1 <= len(skills) <= 300:
                with store.lock:
                    store.profiles[user_id] = dict(id=user_id, name=name, bio=bio, skills=skills)
                flash("Profile saved.", "success")
                return redirect(url_for("dashboard"))
            flash("Enter a name, a short bio, and your skills within the field limits.", "error")
        return render_template("edit_profile.html", profile=profile)

    @app.route("/gigs/new", methods=["GET", "POST"])
    @role_required("freelancer")
    def new_gig():
        if g.user["id"] not in store.profiles:
            flash("Complete your profile before publishing a gig.", "error")
            return redirect(url_for("edit_profile"))
        if request.method == "POST":
            title, description, category = (form_value(field) for field in ("title", "description", "category"))
            try:
                packages = read_packages(request.form)
                if not (1 <= len(title) <= 120 and 1 <= len(description) <= 2000 and 1 <= len(category) <= 80):
                    raise ValueError("Enter a title, category, and description within the field limits.")
            except ValueError as error:
                flash(str(error), "error")
            else:
                gig = store.add(store.gigs, title=title, description=description, category=category,
                                freelancer_id=g.user["id"], packages=packages)
                flash("Gig published.", "success")
                return redirect(url_for("gig_detail", gig_id=gig["id"]))
        return render_template("new_gig.html")

    @app.route("/gigs/<int:gig_id>/packages/<int:package_id>/request", methods=["GET", "POST"])
    @role_required("client")
    def request_create(gig_id, package_id):
        gig = get_gig(gig_id)
        package = next((option for option in gig["packages"] if option["id"] == package_id), None)
        if package is None:
            abort(404)
        if request.method == "POST":
            brief = form_value("brief")
            if 1 <= len(brief) <= 2000:
                store.add(store.requests, gig_title=gig["title"], gig_id=gig_id, package_id=package_id,
                          package_name=package["name"], price=package["price"], delivery_days=package["delivery_days"],
                          client_id=g.user["id"], client_name=g.user["name"], freelancer_id=gig["freelancer_id"],
                          freelancer_name=gig["freelancer_name"], brief=brief, status="pending", reply="")
                flash("Request sent.", "success")
                return redirect(url_for("dashboard"))
            flash("Describe what you need in up to 2,000 characters.", "error")
        return render_template("hire.html", gig=gig, package=package)

    @app.get("/dashboard")
    def dashboard():
        if not g.user:
            return redirect(url_for("login"))
        user_id = g.user["id"]
        owner_key = "freelancer_id" if g.user["role"] == "freelancer" else "client_id"
        with store.lock:
            owned = listed_gigs(user_id)
            requests = [item.copy() for item in reversed(store.requests.values()) if item[owner_key] == user_id]
            projects = [item.copy() for item in reversed(store.projects.values()) if item[owner_key] == user_id]
        return render_template("dashboard.html", owned_gigs=owned, requests=requests, projects=projects,
                               profile=store.profiles.get(user_id))

    @app.post("/requests/<int:request_id>/respond")
    @role_required("freelancer")
    def respond(request_id):
        decision, reply = form_value("decision"), form_value("reply")
        with store.lock:
            item = store.requests.get(request_id)
            if item is None or item["freelancer_id"] != g.user["id"]:
                abort(404)
            if item["status"] != "pending":
                flash("This request already has a response.", "error")
            elif decision not in ("accepted", "declined") or len(reply) > 1000:
                flash("Choose Accept or Decline and keep your reply within 1,000 characters.", "error")
            else:
                if decision == "accepted":
                    store.add(store.projects, request_id=request_id, gig_title=item["gig_title"],
                              client_id=item["client_id"], client_name=item["client_name"],
                              freelancer_id=item["freelancer_id"], freelancer_name=item["freelancer_name"],
                              status="active")
                item.update(status=decision, reply=reply)
                flash("Response sent.", "success")
        return redirect(url_for("dashboard"))

    return app


def read_packages(form):
    columns = [form.getlist(field) for field in ("package_name", "price", "delivery_days", "package_description")]
    count = len(columns[0])
    if not 1 <= count <= 3 or any(len(column) != count for column in columns):
        raise ValueError("Provide one to three complete packages.")
    packages = []
    for number, fields in enumerate(zip(*columns), 1):
        name, price, days, description = (field.strip() for field in fields)
        if number > 1 and not any((name, price, days, description)):
            continue
        if not 1 <= len(name) <= 40 or not 1 <= len(description) <= 500:
            raise ValueError(f"Enter a name and description for package {number}.")
        if not re.fullmatch(r"[0-9]{1,7}(?:\.[0-9]{1,2})?", price) or Decimal(price) <= 0:
            raise ValueError(f"Enter a positive price for package {number}, with up to two decimal places.")
        if not re.fullmatch(r"[0-9]{1,3}", days) or not 1 <= int(days) <= 365:
            raise ValueError(f"Enter a delivery time of 1 to 365 days for package {number}.")
        packages.append(dict(id=len(packages) + 1, name=name, price=Decimal(price),
                             delivery_days=int(days), description=description))
    return packages


app = create_app()
