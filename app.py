from datetime import datetime, timezone
from decimal import Decimal, InvalidOperation
from functools import wraps
import os
import secrets

from flask import Flask, abort, flash, g, redirect, render_template, request, session, url_for
from werkzeug.middleware.proxy_fix import ProxyFix


import db
import queries

PAGE_SIZE = 5


def get_page_args(prefix=None):
    limit_key = f"{prefix}_limit" if prefix else "limit"
    offset_key = f"{prefix}_offset" if prefix else "offset"
    try:
        limit = int(request.args.get(limit_key, PAGE_SIZE))
        offset = int(request.args.get(offset_key, 0))
    except ValueError:
        abort(400, description="Invalid pagination values.")
    if not 1 <= limit <= 100 or offset < 0:
        abort(400, description="Invalid pagination range.")
    return limit, offset


def make_pagination(total, limit, offset):
    total = int(total or 0)
    last_offset = max(0, ((total - 1) // limit) * limit) if total else 0
    offset = (min(offset, last_offset) // limit) * limit
    page_count = max(1, (total + limit - 1) // limit)
    return {
        "total": total,
        "limit": limit,
        "offset": offset,
        "page": (offset // limit) + 1,
        "page_count": page_count,
        "has_prev": offset > 0,
        "has_next": offset + limit < total,
        "first": offset + 1 if total else 0,
        "last": min(offset + limit, total),
    }


def pagination_url(endpoint, limit_param, offset_param, limit, offset):
    query = {k: v for k, v in request.args.lists()}
    query[limit_param] = limit
    query[offset_param] = offset
    return url_for(endpoint, **query)


def parse_int(raw, label, minimum=1, maximum=365):
    try:
        val = int((raw or "").strip())
    except ValueError:
        raise ValueError(f"Enter a whole number for {label}.")
    if not minimum <= val <= maximum:
        raise ValueError(f"{label} must be between {minimum} and {maximum}.")
    return val


def parse_money(raw, label):
    try:
        amount = Decimal((raw or "").strip())
    except InvalidOperation:
        raise ValueError(f"Enter a valid amount for {label}.")
    if amount <= 0:
        raise ValueError(f"{label} must be greater than zero.")
    return amount.quantize(Decimal("0.01"))


def parse_future_deadline(raw):
    text = (raw or "").strip()
    if not text:
        raise ValueError("Choose a project deadline.")
    try:
        if len(text) == 10:
            parsed = datetime.strptime(text, "%Y-%m-%d").replace(hour=23, minute=59, second=0)
        else:
            parsed = datetime.fromisoformat(text).replace(tzinfo=None, microsecond=0)
    except ValueError:
        raise ValueError("Enter a valid deadline date and time.")
    now_utc = datetime.now(timezone.utc).replace(tzinfo=None, microsecond=0)
    if parsed <= now_utc:
        raise ValueError("Project deadline must be in the future.")
    return parsed


def safe_next_path(value):
    text = (value or "").strip()
    if text.startswith(("/services/", "/projects/")) and text.split("/")[-1].isdigit():
        return text
    return ""


def read_requirements(form):
    titles = form.getlist("requirement_title")
    descriptions = form.getlist("requirement_description")
    mandatory = set(form.getlist("requirement_mandatory"))
    items = []
    for i, (t, d) in enumerate(zip(titles, descriptions)):
        t, d = t.strip(), d.strip()
        if not t and not d:
            continue
        if not t or not d:
            raise ValueError(f"Complete both title and description for requirement {i + 1}.")
        items.append({"title": t[:200], "description": d[:2000], "is_mandatory": str(i) in mandatory})
    return items


def read_skills(form):
    skill_ids = form.getlist("skill_id")
    profs = form.getlist("skill_proficiency")
    mandatory = set(form.getlist("skill_mandatory"))
    items = []
    for i, (sid, prof) in enumerate(zip(skill_ids, profs)):
        if not sid.strip():
            continue
        skill_id = parse_int(sid, "skill", minimum=1, maximum=1000000)
        if prof not in queries.VALID_PROFICIENCY_LEVELS:
            raise ValueError("Choose a valid minimum proficiency level.")
        items.append({"skill_id": skill_id, "minimum_proficiency": prof, "is_mandatory": str(i) in mandatory})
    return items


def create_app():
    app = Flask(__name__)
    app.wsgi_app = ProxyFix(app.wsgi_app, x_for=1, x_proto=1, x_host=1)
    app.config.update(
        SECRET_KEY=os.environ.get("SECRET_KEY") or secrets.token_hex(32),
        SESSION_COOKIE_SECURE=True,
        SESSION_COOKIE_HTTPONLY=True,
        SESSION_COOKIE_SAMESITE="Lax",
        MAX_CONTENT_LENGTH=64 * 1024,
    )
    db.init_app(app)

    def csrf_token():
        if "csrf_token" not in session:
            session["csrf_token"] = secrets.token_urlsafe(32)
        return session["csrf_token"]

    @app.before_request
    def load_session():
        g.user = None
        g.db_unavailable = None
        if request.method == "POST":
            expected = session.get("csrf_token", "")
            supplied = request.form.get("csrf_token", "")
            if not expected or not secrets.compare_digest(expected, supplied):
                abort(400)
        user_id = session.get("user_id")
        if user_id is not None:
            try:
                user = queries.get_user_by_id(user_id)
            except db.DatabaseError as exc:
                g.db_unavailable = str(exc)
            else:
                if user and user["Status"] == "Active":
                    g.user = user
                else:
                    session.pop("user_id", None)

    @app.context_processor
    def template_context():
        return {
            "current_user": g.user,
            "csrf_token": csrf_token,
            "pagination_url": pagination_url,
            "db_unavailable": getattr(g, "db_unavailable", None),
        }

    @app.errorhandler(db.DatabaseError)
    def handle_db_error(error):
        return render_template("error.html", title="Database unavailable", message=str(error)), 503

    @app.errorhandler(403)
    def handle_forbidden(error):
        return render_template("error.html", title="Access denied", message="You do not have permission to access this page."), 403

    @app.errorhandler(404)
    def handle_not_found(error):
        return render_template("error.html", title="Page not found", message="The requested page could not be found."), 404

    @app.errorhandler(400)
    def handle_bad_request(error):
        return render_template("error.html", title="Invalid request", message=error.description or "Invalid request."), 400

    def role_required(*roles):
        def decorator(view):
            @wraps(view)
            def wrapper(**kwargs):
                if not g.user:
                    next_url = safe_next_path(request.path) if request.method == "GET" else ""
                    return redirect(url_for("login", next=next_url or None))
                if g.user["RoleName"] not in roles:
                    abort(403)
                return view(**kwargs)
            return wrapper
        return decorator

    def form_val(name):
        return request.form.get(name, "").strip()

    def read_service_form():
        title = form_val("title")
        description = form_val("description")
        image_url = form_val("image_url")
        category_id = parse_int(form_val("category_id"), "category", minimum=1, maximum=1000000)
        if not title or not description:
            raise ValueError("Enter a title and service description.")
        price = parse_money(form_val("price"), "price")
        delivery_days = parse_int(form_val("delivery_days"), "delivery time (days)")
        return category_id, title[:200], description[:4000], price, delivery_days, image_url[:500]

    def redirect_after_auth(user, next_path=""):
        session.clear()
        session["user_id"] = user["UserID"]
        if next_path:
            return redirect(next_path)
        if user["RoleName"] == "Administrator":
            return redirect(url_for("admin_dashboard"))
        if user["RoleName"] == "Manager":
            return redirect(url_for("manager_dashboard"))
        return redirect(url_for("dashboard"))

    # Home & health check

    @app.get("/")
    def home():
        try:
            featured = queries.list_services(active_only=True, limit=3)
        except db.DatabaseError:
            return render_template("index.html", services=(), catalog_unavailable=True)
        return render_template("index.html", services=featured, catalog_unavailable=False)

    @app.get("/health")
    def health():
        return {"status": "ok"}, 200

    # Services

    @app.get("/gigs")
    def gigs():
        return redirect(url_for("services"))

    @app.get("/gigs/<int:service_id>")
    def gig_detail(service_id):
        return redirect(url_for("service_detail", service_id=service_id))

    @app.get("/services")
    def services():
        limit, offset = get_page_args()
        raw_cat = request.args.get("category", "").strip()
        search = request.args.get("q", "").strip()
        category_id = int(raw_cat) if raw_cat.isdigit() else None

        categories = queries.list_categories(active_only=True)
        total = queries.count_services(category_id=category_id, search=search, active_only=True)
        pagination = make_pagination(total, limit, offset)
        items = queries.list_services(
            category_id=category_id, search=search, active_only=True, limit=limit, offset=pagination["offset"]
        )
        return render_template(
            "services.html",
            services=items,
            categories=categories,
            selected_category=category_id,
            search=search,
            services_pagination=pagination,
        )

    @app.route("/services/<int:service_id>", methods=["GET", "POST"])
    def service_detail(service_id):
        service = queries.get_service(service_id)
        if service is None:
            abort(404)

        is_owner = g.user is not None and g.user["RoleName"] == "Freelancer" and g.user["FreelancerID"] == service["FreelancerID"]
        if service["Status"] != "Active" and not is_owner and (not g.user or g.user["RoleName"] != "Administrator"):
            abort(404)

        if request.method == "POST":
            if not g.user:
                return redirect(url_for("login", next=url_for("service_detail", service_id=service_id)))
            if g.user["RoleName"] != "Client":
                abort(403)
            requirements = form_val("requirements")
            try:
                if not requirements:
                    raise ValueError("Describe your project requirements.")
                amount = parse_money(form_val("requested_amount"), "requested amount")
                days = parse_int(form_val("requested_delivery_days"), "delivery days")
                queries.create_service_request(g.user["ClientID"], service_id, requirements[:4000], amount, days)
            except (ValueError, db.DatabaseError) as err:
                flash(str(err), "error")
            else:
                flash("Service request sent to the freelancer.", "success")
                return redirect(url_for("dashboard"))

        return render_template("service_detail.html", service=service, is_owner=is_owner)

    @app.route("/services/new", methods=["GET", "POST"])
    @role_required("Freelancer")
    def new_service():
        categories = queries.list_categories(active_only=True)
        if request.method == "POST":
            try:
                cat_id, title, desc, price, days, img = read_service_form()
                sid = queries.create_service(g.user["FreelancerID"], cat_id, title, desc, price, days, img)
            except (ValueError, db.DatabaseError) as err:
                flash(str(err), "error")
            else:
                flash("Service published.", "success")
                return redirect(url_for("service_detail", service_id=sid))
        return render_template("service_form.html", categories=categories, service=None)

    @app.route("/services/<int:service_id>/edit", methods=["GET", "POST"])
    @role_required("Freelancer")
    def edit_service(service_id):
        service = queries.get_service(service_id)
        if service is None or service["FreelancerID"] != g.user["FreelancerID"]:
            abort(404)
        categories = queries.list_categories(active_only=True)
        if request.method == "POST":
            try:
                cat_id, title, desc, price, days, img = read_service_form()
                queries.update_service(service_id, g.user["FreelancerID"], cat_id, title, desc, price, days, img)
            except (ValueError, db.DatabaseError) as err:
                flash(str(err), "error")
            else:
                flash("Service updated.", "success")
                return redirect(url_for("service_detail", service_id=service_id))
        return render_template("service_form.html", categories=categories, service=service)

    @app.post("/services/<int:service_id>/status")
    @role_required("Freelancer")
    def toggle_service_status(service_id):
        new_status = form_val("status")
        try:
            queries.set_service_status(service_id, g.user["FreelancerID"], new_status)
        except (ValueError, db.DatabaseError) as err:
            flash(str(err), "error")
        else:
            flash(f"Service marked {new_status.lower()}.", "success")
        return redirect(url_for("dashboard"))

    @app.post("/requests/<int:request_id>/accept")
    @role_required("Freelancer")
    def accept_request(request_id):
        try:
            result = queries.accept_service_request(request_id, g.user["UserID"])
        except db.DatabaseError as err:
            flash(str(err), "error")
            return redirect(url_for("dashboard"))
        flash("Service request accepted and project assignment created.", "success")
        if result and result.get("ProjectID"):
            return redirect(url_for("project_detail", project_id=result["ProjectID"]))
        return redirect(url_for("dashboard"))

    @app.post("/requests/<int:request_id>/reject")
    @role_required("Freelancer")
    def reject_request(request_id):
        try:
            queries.reject_service_request(request_id, g.user["FreelancerID"])
        except db.DatabaseError as err:
            flash(str(err), "error")
        else:
            flash("Service request rejected.", "success")
        return redirect(url_for("dashboard"))

    @app.post("/requests/<int:request_id>/cancel")
    @role_required("Client")
    def cancel_request(request_id):
        try:
            queries.cancel_service_request(request_id, g.user["ClientID"])
        except db.DatabaseError as err:
            flash(str(err), "error")
        else:
            flash("Service request cancelled.", "success")
        return redirect(url_for("dashboard"))

    # Auth & profiles

    @app.get("/freelancers/<int:freelancer_id>")
    def public_profile(freelancer_id):
        profile = queries.get_freelancer_profile(freelancer_id)
        if profile is None:
            abort(404)
        return render_template(
            "profile.html",
            profile=profile,
            skills=queries.list_freelancer_skills(freelancer_id),
            services=queries.list_services(freelancer_id=freelancer_id, active_only=True),
            reviews=queries.list_freelancer_reviews(freelancer_id),
        )

    @app.route("/signup/<role>", methods=["GET", "POST"])
    def signup(role):
        role_name = {"client": "Client", "freelancer": "Freelancer"}.get(role.lower())
        if role_name is None:
            abort(404)
        if g.user:
            return redirect(url_for("dashboard"))

        next_path = safe_next_path(request.values.get("next", ""))
        if request.method == "POST":
            first_name = form_val("first_name")
            last_name = form_val("last_name")
            email = form_val("email").casefold()
            password = request.form.get("password", "")
            try:
                if not first_name or not last_name:
                    raise ValueError("Enter your first and last name.")
                if "@" not in email or "." not in email.split("@")[-1]:
                    raise ValueError("Enter a valid email address.")
                if not 8 <= len(password) <= 128:
                    raise ValueError("Use a password with 8 to 128 characters.")
                user = queries.register_user(
                    role_name=role_name,
                    first_name=first_name[:50],
                    last_name=last_name[:50],
                    email=email[:254],
                    password=password,
                    country=form_val("country"),
                    phone_number=form_val("phone_number"),
                    client_type=form_val("client_type") or "Individual",
                    organization_name=form_val("organization_name"),
                    industry=form_val("industry"),
                    professional_title=form_val("professional_title"),
                )
            except (ValueError, db.DatabaseError) as err:
                flash(str(err), "error")
            else:
                return redirect_after_auth(user, next_path)
        return render_template("auth.html", mode="signup", role=role_name, next_path=next_path)

    @app.route("/login", methods=["GET", "POST"])
    def login():
        next_path = safe_next_path(request.values.get("next", ""))
        if g.user:
            return redirect_after_auth(g.user, next_path)
        if request.method == "POST":
            email = form_val("email").casefold()
            password = request.form.get("password", "")
            if not email or not password:
                flash("Enter your email and password.", "error")
            else:
                try:
                    user, error_msg = queries.authenticate_user(email, password)
                except db.DatabaseError as err:
                    flash(str(err), "error")
                else:
                    if user:
                        return redirect_after_auth(user, next_path)
                    flash(error_msg, "error")
        return render_template("auth.html", mode="login", role=None, next_path=next_path)

    @app.post("/logout")
    def logout():
        session.clear()
        return redirect(url_for("home"))

    @app.route("/profile/edit", methods=["GET", "POST"])
    @role_required("Freelancer", "Client")
    def edit_profile():
        if g.user["RoleName"] == "Freelancer":
            profile = queries.get_freelancer_profile(g.user["FreelancerID"])
            freelancer_skills = queries.list_freelancer_skills(g.user["FreelancerID"])
            all_skills = queries.list_skills(active_only=True)
            if request.method == "POST":
                first_name, last_name = form_val("first_name"), form_val("last_name")
                try:
                    if not first_name or not last_name:
                        raise ValueError("Enter your first and last name.")
                    years = parse_int(form_val("years_of_experience") or "0", "years of experience", minimum=0, maximum=80)
                    queries.update_freelancer_profile(
                        g.user["UserID"], g.user["FreelancerID"], first_name[:50], last_name[:50],
                        form_val("country"), form_val("phone_number"), form_val("professional_title")[:150],
                        form_val("biography"), years, form_val("portfolio_url")[:500],
                        request.form.get("is_available") == "1",
                    )
                except (ValueError, db.DatabaseError) as err:
                    flash(str(err), "error")
                else:
                    flash("Profile updated.", "success")
                    return redirect(url_for("edit_profile"))
            return render_template(
                "edit_profile.html",
                profile=profile,
                freelancer_skills=freelancer_skills,
                all_skills=all_skills,
                proficiency_levels=queries.VALID_PROFICIENCY_LEVELS,
            )

        profile = queries.get_client_profile(g.user["UserID"])
        if request.method == "POST":
            first_name, last_name = form_val("first_name"), form_val("last_name")
            try:
                if not first_name or not last_name:
                    raise ValueError("Enter your first and last name.")
                queries.update_client_profile(
                    g.user["UserID"], g.user["ClientID"], first_name[:50], last_name[:50],
                    form_val("country"), form_val("phone_number"), form_val("client_type"),
                    form_val("organization_name"), form_val("industry"),
                    form_val("website_url"), form_val("description"),
                )
            except (ValueError, db.DatabaseError) as err:
                flash(str(err), "error")
            else:
                flash("Client profile updated.", "success")
                return redirect(url_for("dashboard"))
        return render_template("edit_profile.html", profile=profile)

    @app.post("/profile/skills")
    @role_required("Freelancer")
    def save_freelancer_skill():
        try:
            skill_id = parse_int(form_val("skill_id"), "skill", minimum=1, maximum=1000000)
            years = parse_int(form_val("years_of_experience") or "0", "years of experience", minimum=0, maximum=80)
            queries.upsert_freelancer_skill(g.user["FreelancerID"], skill_id, form_val("proficiency_level"), years)
        except (ValueError, db.DatabaseError) as err:
            flash(str(err), "error")
        else:
            flash("Skill saved.", "success")
        return redirect(url_for("edit_profile"))

    @app.post("/profile/skills/<int:skill_id>/remove")
    @role_required("Freelancer")
    def remove_freelancer_skill(skill_id):
        try:
            queries.remove_freelancer_skill(g.user["FreelancerID"], skill_id)
        except db.DatabaseError as err:
            flash(str(err), "error")
        else:
            flash("Skill removed.", "success")
        return redirect(url_for("edit_profile"))

    # Projects & proposals

    @app.get("/projects")
    def projects():
        limit, offset = get_page_args()
        raw_cat = request.args.get("category", "").strip()
        search = request.args.get("q", "").strip()
        category_id = int(raw_cat) if raw_cat.isdigit() else None

        categories = queries.list_categories(active_only=True)
        total = queries.count_open_projects(category_id=category_id, search=search)
        pagination = make_pagination(total, limit, offset)
        items = queries.list_open_projects(
            category_id=category_id, search=search, limit=limit, offset=pagination["offset"]
        )
        return render_template(
            "projects.html",
            projects=items,
            categories=categories,
            selected_category=category_id,
            search=search,
            projects_pagination=pagination,
        )

    @app.route("/projects/new", methods=["GET", "POST"])
    @role_required("Client")
    def new_project():
        categories = queries.list_categories(active_only=True)
        skills = queries.list_skills(active_only=True)
        if request.method == "POST":
            title, description = form_val("title"), form_val("description")
            try:
                cat_id = parse_int(form_val("category_id"), "category", minimum=1, maximum=1000000)
                if not title or not description:
                    raise ValueError("Enter a project title and description.")
                budget = parse_money(form_val("budget"), "budget")
                deadline = parse_future_deadline(form_val("deadline"))
                project_id = queries.create_posted_project(
                    g.user["ClientID"], g.user["UserID"], cat_id, title[:200], description[:5000],
                    budget, deadline, read_requirements(request.form), read_skills(request.form),
                )
            except (ValueError, db.DatabaseError) as err:
                flash(str(err), "error")
            else:
                flash("Project posted.", "success")
                return redirect(url_for("project_detail", project_id=project_id))
        return render_template(
            "project_new.html", categories=categories, skills=skills, proficiency_levels=queries.VALID_PROFICIENCY_LEVELS
        )

    @app.get("/projects/<int:project_id>")
    def project_detail(project_id):
        project = queries.get_project_detail(project_id)
        if project is None:
            abort(404)

        is_owner_client = g.user is not None and g.user["RoleName"] == "Client" and g.user["ClientID"] == project["ClientID"]
        is_assigned_freelancer = (
            g.user is not None and g.user["RoleName"] == "Freelancer"
            and project["FreelancerID"] is not None and g.user["FreelancerID"] == project["FreelancerID"]
        )
        is_staff = g.user is not None and g.user["RoleName"] in ("Administrator", "Manager")
        is_public_open = project["ProjectType"] == "Posted" and project["Status"] == "Open"

        if not (is_public_open or is_owner_client or is_assigned_freelancer or is_staff):
            if not g.user:
                return redirect(url_for("login", next=url_for("project_detail", project_id=project_id)))
            abort(403)

        proposals = queries.list_project_proposals(project_id)
        my_proposal = next((p for p in proposals if g.user and g.user["RoleName"] == "Freelancer" and p["FreelancerID"] == g.user["FreelancerID"]), None)
        visible_proposals = proposals if (is_owner_client or is_staff) else ([my_proposal] if my_proposal else [])

        matching_freelancers = []
        if is_public_open and (is_owner_client or is_staff):
            try:
                matching_freelancers = queries.find_matching_freelancers(project_id)
            except db.DatabaseError:
                matching_freelancers = []

        payment_summary, payments, reviews, disputes, my_review = None, [], [], [], None
        if project["AssignmentID"] is not None and (is_owner_client or is_assigned_freelancer or is_staff):
            payment_summary = queries.get_project_payment_summary(project_id)
            payments = queries.list_assignment_payments(project["AssignmentID"])
            reviews = queries.list_assignment_reviews(project["AssignmentID"])
            disputes = queries.list_assignment_disputes(project["AssignmentID"])
            if g.user:
                my_review = next((r for r in reviews if r["ReviewerUserID"] == g.user["UserID"]), None)

        return render_template(
            "project_detail.html",
            project=project,
            requirements=queries.list_project_requirements(project_id),
            required_skills=queries.list_project_skills(project_id),
            proposals=visible_proposals,
            my_proposal=my_proposal,
            matching_freelancers=matching_freelancers,
            history=queries.list_project_status_history(project_id),
            payment_summary=payment_summary,
            payments=payments,
            reviews=reviews,
            disputes=disputes,
            my_review=my_review,
            is_owner_client=is_owner_client,
            is_assigned_freelancer=is_assigned_freelancer,
            is_staff=is_staff,
            payment_methods=queries.VALID_PAYMENT_METHODS,
        )

    @app.post("/projects/<int:project_id>/proposals")
    @role_required("Freelancer")
    def submit_proposal(project_id):
        cover_letter = form_val("cover_letter")
        try:
            if not cover_letter:
                raise ValueError("Write a cover letter.")
            amount = parse_money(form_val("proposed_amount"), "proposed amount")
            days = parse_int(form_val("estimated_delivery_days"), "estimated delivery days")
            queries.submit_proposal(project_id, g.user["FreelancerID"], cover_letter[:4000], amount, days)
        except (ValueError, db.DatabaseError) as err:
            flash(str(err), "error")
        else:
            flash("Proposal submitted.", "success")
        return redirect(url_for("project_detail", project_id=project_id))

    @app.post("/proposals/<int:proposal_id>/accept")
    @role_required("Client")
    def accept_proposal(proposal_id):
        fallback_pid = form_val("project_id")
        try:
            result = queries.accept_proposal(proposal_id, g.user["UserID"])
        except db.DatabaseError as err:
            flash(str(err), "error")
            if fallback_pid.isdigit():
                return redirect(url_for("project_detail", project_id=int(fallback_pid)))
            return redirect(url_for("dashboard"))
        flash("Proposal accepted and freelancer assigned.", "success")
        if result and result.get("ProjectID"):
            return redirect(url_for("project_detail", project_id=result["ProjectID"]))
        return redirect(url_for("dashboard"))

    @app.post("/proposals/<int:proposal_id>/reject")
    @role_required("Client")
    def reject_proposal(proposal_id):
        pid = form_val("project_id")
        try:
            queries.reject_proposal(proposal_id, g.user["ClientID"])
        except db.DatabaseError as err:
            flash(str(err), "error")
        else:
            flash("Proposal rejected.", "success")
        return redirect(url_for("project_detail", project_id=int(pid))) if pid.isdigit() else redirect(url_for("dashboard"))

    @app.post("/proposals/<int:proposal_id>/withdraw")
    @role_required("Freelancer")
    def withdraw_proposal(proposal_id):
        pid = form_val("project_id")
        try:
            queries.withdraw_proposal(proposal_id, g.user["FreelancerID"])
        except db.DatabaseError as err:
            flash(str(err), "error")
        else:
            flash("Proposal withdrawn.", "success")
        return redirect(url_for("project_detail", project_id=int(pid))) if pid.isdigit() else redirect(url_for("dashboard"))

    # Workspace actions

    @app.post("/projects/<int:project_id>/status")
    @role_required("Client", "Freelancer")
    def update_project_status(project_id):
        new_status = form_val("new_status")
        try:
            queries.update_project_status(project_id, g.user["UserID"], new_status)
        except db.DatabaseError as err:
            flash(str(err), "error")
        else:
            flash(f"Project status updated to {new_status}.", "success")
        return redirect(url_for("project_detail", project_id=project_id))

    @app.post("/assignments/<int:assignment_id>/pay")
    @role_required("Client")
    def record_payment(assignment_id):
        participants = queries.get_assignment_participants(assignment_id)
        if participants is None or participants["ClientUserID"] != g.user["UserID"]:
            abort(404)
        try:
            amount = parse_money(form_val("amount"), "payment amount")
            ref = form_val("transaction_reference")
            result = queries.record_payment(assignment_id, g.user["UserID"], amount, form_val("payment_method"), ref[:100])
        except (ValueError, db.DatabaseError) as err:
            flash(str(err), "error")
        else:
            flash("Payment already recorded." if result and result.get("IsReplay") else "Simulated payment recorded.", "success")
        return redirect(url_for("project_detail", project_id=participants["ProjectID"]))

    @app.post("/assignments/<int:assignment_id>/review")
    @role_required("Client", "Freelancer")
    def submit_review(assignment_id):
        participants = queries.get_assignment_participants(assignment_id)
        if participants is None or g.user["UserID"] not in (participants["ClientUserID"], participants["FreelancerUserID"]):
            abort(404)
        try:
            rating = parse_int(form_val("rating"), "rating", minimum=1, maximum=5)
            queries.submit_review(assignment_id, g.user["UserID"], rating, form_val("comment")[:2000])
        except (ValueError, db.DatabaseError) as err:
            flash(str(err), "error")
        else:
            flash("Review submitted.", "success")
        return redirect(url_for("project_detail", project_id=participants["ProjectID"]))

    @app.post("/assignments/<int:assignment_id>/dispute")
    @role_required("Client", "Freelancer")
    def create_dispute(assignment_id):
        participants = queries.get_assignment_participants(assignment_id)
        if participants is None or g.user["UserID"] not in (participants["ClientUserID"], participants["FreelancerUserID"]):
            abort(404)
        subject, description = form_val("subject"), form_val("description")
        try:
            if not subject or not description:
                raise ValueError("Enter a dispute subject and description.")
            queries.create_dispute(assignment_id, g.user["UserID"], subject[:200], description[:4000])
        except (ValueError, db.DatabaseError) as err:
            flash(str(err), "error")
        else:
            flash("Dispute submitted for administrator review.", "success")
        return redirect(url_for("project_detail", project_id=participants["ProjectID"]))

    # Dashboards

    @app.get("/dashboard")
    def dashboard():
        if not g.user:
            return redirect(url_for("login"))
        role = g.user["RoleName"]
        if role == "Administrator":
            return redirect(url_for("admin_dashboard"))
        if role == "Manager":
            return redirect(url_for("manager_dashboard"))
        if role == "Freelancer":
            fid = g.user["FreelancerID"]
            return render_template(
                "dashboard.html",
                profile=queries.get_freelancer_profile(fid),
                owned_services=queries.list_services(freelancer_id=fid, active_only=False),
                requests=queries.list_service_requests_for_freelancer(fid),
                proposals=queries.list_freelancer_proposals(fid),
                assignments=queries.list_freelancer_assignments(fid),
            )
        cid = g.user["ClientID"]
        return render_template(
            "dashboard.html",
            profile=queries.get_client_profile(g.user["UserID"]),
            requests=queries.list_service_requests_for_client(cid),
            projects=queries.list_client_projects(cid),
        )

    # Admin & manager views

    @app.get("/admin")
    @role_required("Administrator")
    def admin_dashboard():
        specs = (
            ("users", queries.count_users),
            ("categories", lambda: queries.count_categories(active_only=False)),
            ("skills", lambda: queries.count_skills(active_only=False)),
            ("services", lambda: queries.count_services(active_only=False)),
            ("disputes", queries.count_disputes),
            ("refundable_payments", queries.count_refundable_payments),
        )
        pages = {}
        for name, count_fn in specs:
            lim, off = get_page_args(name)
            pages[name] = make_pagination(count_fn(), lim, off)

        return render_template(
            "admin.html",
            users=queries.list_users(pages["users"]["limit"], pages["users"]["offset"]),
            categories=queries.list_categories(active_only=False, limit=pages["categories"]["limit"], offset=pages["categories"]["offset"]),
            category_options=queries.list_categories(active_only=False),
            skills=queries.list_skills(active_only=False, limit=pages["skills"]["limit"], offset=pages["skills"]["offset"]),
            services=queries.list_services(active_only=False, limit=pages["services"]["limit"], offset=pages["services"]["offset"]),
            disputes=queries.list_disputes(pages["disputes"]["limit"], pages["disputes"]["offset"]),
            refundable_payments=queries.list_refundable_payments(pages["refundable_payments"]["limit"], pages["refundable_payments"]["offset"]),
            **{f"{name}_pagination": state for name, state in pages.items()},
            user_statuses=queries.VALID_USER_STATUSES,
            dispute_statuses=queries.VALID_DISPUTE_STATUSES,
        )

    @app.post("/admin/users/<int:user_id>/status")
    @role_required("Administrator")
    def admin_update_user_status(user_id):
        try:
            queries.update_user_status(user_id, g.user["UserID"], form_val("status"))
        except (ValueError, db.DatabaseError) as err:
            flash(str(err), "error")
        else:
            flash("User account status updated.", "success")
        return redirect(url_for("admin_dashboard"))

    @app.post("/admin/categories")
    @role_required("Administrator")
    def admin_create_category():
        name = form_val("category_name")
        try:
            if not name:
                raise ValueError("Enter a category name.")
            queries.create_category(name[:100], form_val("description")[:500])
        except (ValueError, db.DatabaseError) as err:
            flash(str(err), "error")
        else:
            flash("Category added.", "success")
        return redirect(url_for("admin_dashboard"))

    @app.post("/admin/categories/<int:category_id>/toggle")
    @role_required("Administrator")
    def admin_toggle_category(category_id):
        try:
            queries.toggle_category(category_id, form_val("is_active") == "1")
        except db.DatabaseError as err:
            flash(str(err), "error")
        else:
            flash("Category updated.", "success")
        return redirect(url_for("admin_dashboard"))

    @app.post("/admin/skills")
    @role_required("Administrator")
    def admin_create_skill():
        name = form_val("skill_name")
        try:
            cat_id = parse_int(form_val("category_id"), "category", minimum=1, maximum=1000000)
            if not name:
                raise ValueError("Enter a skill name.")
            queries.create_skill(cat_id, name[:100], form_val("description")[:500])
        except (ValueError, db.DatabaseError) as err:
            flash(str(err), "error")
        else:
            flash("Skill added.", "success")
        return redirect(url_for("admin_dashboard"))

    @app.post("/admin/skills/<int:skill_id>/toggle")
    @role_required("Administrator")
    def admin_toggle_skill(skill_id):
        try:
            queries.toggle_skill(skill_id, form_val("is_active") == "1")
        except db.DatabaseError as err:
            flash(str(err), "error")
        else:
            flash("Skill updated.", "success")
        return redirect(url_for("admin_dashboard"))

    @app.post("/admin/services/<int:service_id>/status")
    @role_required("Administrator")
    def admin_toggle_service(service_id):
        try:
            queries.admin_set_service_status(service_id, form_val("status"))
        except (ValueError, db.DatabaseError) as err:
            flash(str(err), "error")
        else:
            flash("Service status updated.", "success")
        return redirect(url_for("admin_dashboard"))

    @app.post("/admin/disputes/<int:dispute_id>")
    @role_required("Administrator")
    def admin_update_dispute(dispute_id):
        try:
            queries.update_dispute(dispute_id, g.user["UserID"], form_val("status"), form_val("resolution_notes"))
        except (ValueError, db.DatabaseError) as err:
            flash(str(err), "error")
        else:
            flash("Dispute updated.", "success")
        return redirect(url_for("admin_dashboard"))

    @app.post("/admin/payments/<int:payment_id>/refund")
    @role_required("Administrator")
    def admin_refund_payment(payment_id):
        try:
            queries.refund_payment(payment_id, g.user["UserID"])
        except db.DatabaseError as err:
            flash(str(err), "error")
        else:
            flash("Simulated payment refunded.", "success")
        return redirect(url_for("admin_dashboard"))

    @app.get("/manager")
    @role_required("Manager", "Administrator")
    def manager_dashboard():
        specs = (
            ("freelancer_summaries", queries.count_freelancer_summaries),
            ("client_summaries", queries.count_client_summaries),
            ("project_payments", queries.count_project_payment_summaries),
        )
        pages = {}
        for name, count_fn in specs:
            lim, off = get_page_args(name)
            pages[name] = make_pagination(count_fn(), lim, off)

        return render_template(
            "manager.html",
            analytics=queries.get_platform_analytics(),
            freelancer_summaries=queries.list_freelancer_summaries(pages["freelancer_summaries"]["limit"], pages["freelancer_summaries"]["offset"]),
            client_summaries=queries.list_client_summaries(pages["client_summaries"]["limit"], pages["client_summaries"]["offset"]),
            project_payments=queries.list_project_payment_summaries(pages["project_payments"]["limit"], pages["project_payments"]["offset"]),
            **{f"{name}_pagination": state for name, state in pages.items()},
        )

    return app


app = create_app()
