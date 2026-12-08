from datetime import datetime, timezone
from decimal import Decimal, InvalidOperation
from functools import wraps
import os
import re
import secrets

from flask import (
    Flask, abort, flash, g, redirect, render_template, request, session, url_for,
)
from werkzeug.middleware.proxy_fix import ProxyFix

import db
from services import admin as admin_service
from services import assignments as assignment_service
from services import auth as auth_service
from services import catalog as catalog_service
from services import projects as project_service


DEFAULT_PAGE_SIZE = 5
MAX_PAGE_SIZE = 100
MAX_PAGE_OFFSET = 2147483647


def _pagination_args(prefix=None):
    values = {}
    for name, default, minimum, maximum in (
        ("limit", DEFAULT_PAGE_SIZE, 1, MAX_PAGE_SIZE),
        ("offset", 0, 0, MAX_PAGE_OFFSET),
    ):
        parameter = f"{prefix}_{name}" if prefix else name
        raw_value = request.args.get(parameter)
        if raw_value is None and prefix:
            raw_value = request.args.get(name)
        if raw_value is None:
            values[name] = default
            continue
        if not re.fullmatch(r"[0-9]{1,10}", raw_value):
            abort(400, description=f"{name} must be a whole number between {minimum} and {maximum}.")
        value = int(raw_value)
        if not minimum <= value <= maximum:
            abort(400, description=f"{name} must be between {minimum} and {maximum}.")
        values[name] = value
    return values["limit"], values["offset"]


def _pagination_state(total, limit, offset):
    total = int(total or 0)
    last_offset = max(0, ((total - 1) // limit) * limit) if total else 0
    offset = min(offset, last_offset)
    offset = (offset // limit) * limit
    page_count = max(1, (total + limit - 1) // limit)
    page = (offset // limit) + 1
    return {
        "total": total,
        "limit": limit,
        "offset": offset,
        "page": page,
        "page_count": page_count,
        "has_prev": offset > 0,
        "has_next": offset + limit < total,
        "first": offset + 1 if total else 0,
        "last": min(offset + limit, total),
    }


def _pagination_url(endpoint, limit_param, offset_param, limit, offset):
    query = {key: values for key, values in request.args.lists()}
    query[limit_param] = limit
    query[offset_param] = offset
    return url_for(endpoint, **query)


def _set_pagination_headers(response, limit, offset, totals):
    response.headers["X-Limit"] = str(limit)
    response.headers["X-Offset"] = str(offset)
    for name, total in totals.items():
        header = "X-Total-Count" if name == "" else f"X-Total-Count-{name}"
        response.headers[header] = str(total)
    return response


def _parse_positive_int(raw_value, label, minimum=1, maximum=365):
    text = (raw_value or "").strip()
    if not re.fullmatch(r"[0-9]{1,9}", text):
        raise ValueError(f"Enter a whole number between {minimum} and {maximum} for {label}.")
    value = int(text)
    if not minimum <= value <= maximum:
        raise ValueError(f"{label} must be between {minimum} and {maximum}.")
    return value


def _parse_money(raw_value, label):
    text = (raw_value or "").strip()
    if not re.fullmatch(r"[0-9]{1,10}(?:\.[0-9]{1,2})?", text):
        raise ValueError(f"Enter a positive amount with up to two decimal places for {label}.")
    try:
        amount = Decimal(text)
    except InvalidOperation as exc:
        raise ValueError(f"Enter a valid amount for {label}.") from exc
    if amount <= 0:
        raise ValueError(f"{label} must be greater than zero.")
    return amount


def _parse_future_deadline(raw_value):
    text = (raw_value or "").strip()
    if not text:
        raise ValueError("Choose a project deadline.")
    try:
        if len(text) == 10:
            parsed = datetime.strptime(text, "%Y-%m-%d").replace(hour=23, minute=59, second=0)
        else:
            parsed = datetime.fromisoformat(text).replace(tzinfo=None, microsecond=0)
    except ValueError as exc:
        raise ValueError("Enter a valid deadline date and time.") from exc

    now_utc = datetime.now(timezone.utc).replace(tzinfo=None, microsecond=0)
    if parsed <= now_utc:
        raise ValueError("Project deadline must be in the future.")
    return parsed


def _safe_next_path(value):
    text = (value or "").strip()
    if re.fullmatch(r"/(services|projects)/[0-9]{1,12}", text):
        return text
    return ""


def _parse_project_requirements(form):
    titles = form.getlist("requirement_title")
    descriptions = form.getlist("requirement_description")
    mandatory_flags = set(form.getlist("requirement_mandatory"))
    requirements = []

    for index, (title, description) in enumerate(zip(titles, descriptions)):
        clean_title = title.strip()
        clean_desc = description.strip()
        if not clean_title and not clean_desc:
            continue
        if not 1 <= len(clean_title) <= 200 or not 1 <= len(clean_desc) <= 2000:
            raise ValueError(f"Complete both title and description for requirement {index + 1}.")
        requirements.append(
            dict(
                title=clean_title,
                description=clean_desc,
                is_mandatory=str(index) in mandatory_flags,
            )
        )
    return requirements


def _parse_project_skills(form):
    skill_ids = form.getlist("skill_id")
    proficiencies = form.getlist("skill_proficiency")
    mandatory_flags = set(form.getlist("skill_mandatory"))
    skills = []

    for index, (raw_skill_id, proficiency) in enumerate(zip(skill_ids, proficiencies)):
        clean_skill_id = raw_skill_id.strip()
        if not clean_skill_id:
            continue
        skill_id = _parse_positive_int(clean_skill_id, "skill", minimum=1, maximum=1000000)
        if proficiency not in auth_service.VALID_PROFICIENCY_LEVELS:
            raise ValueError("Choose a valid minimum proficiency level.")
        skills.append(
            dict(
                skill_id=skill_id,
                minimum_proficiency=proficiency,
                is_mandatory=str(index) in mandatory_flags,
            )
        )
    return skills


def create_app():
    app = Flask(__name__)
    app.wsgi_app = ProxyFix(app.wsgi_app, x_for=1, x_proto=1, x_host=1)
    app.config.update(
        SECRET_KEY=os.environ.get("SECRET_KEY") or secrets.token_hex(32),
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
            expected = session.get("csrf_token")
            supplied = request.form.get("csrf_token", "")
            if not expected or not secrets.compare_digest(expected.encode(), supplied.encode()):
                abort(400)

        user_id = session.get("user_id")
        if user_id is not None:
            try:
                user = auth_service.get_user_by_id(user_id)
            except db.DatabaseError as exc:
                g.db_unavailable = str(exc)
            else:
                if user and user["Status"] == "Active":
                    g.user = user
                else:
                    session.pop("user_id", None)

    @app.context_processor
    def template_context():
        return dict(
            current_user=g.user,
            csrf_token=csrf_token,
            pagination_url=_pagination_url,
            db_unavailable=getattr(g, "db_unavailable", None),
        )

    @app.errorhandler(db.DatabaseError)
    def handle_database_error(error):
        return render_template("error.html", title="Database unavailable", message=str(error)), 503

    @app.errorhandler(403)
    def handle_forbidden(error):
        return render_template(
            "error.html",
            title="Access denied",
            message="You do not have permission to view or perform that action.",
        ), 403

    @app.errorhandler(404)
    def handle_not_found(error):
        return render_template(
            "error.html",
            title="Page not found",
            message="The requested record or page could not be found.",
        ), 404

    @app.errorhandler(400)
    def handle_bad_request(error):
        return render_template(
            "error.html",
            title="Invalid request",
            message=error.description or "The request parameters are invalid.",
        ), 400

    def role_required(*roles):
        def decorate(view):
            @wraps(view)
            def guarded(**kwargs):
                if not g.user:
                    next_url = _safe_next_path(request.path) if request.method == "GET" else ""
                    return redirect(url_for("login", next=next_url or None))
                if g.user["RoleName"] not in roles:
                    abort(403)
                return view(**kwargs)

            return guarded

        return decorate

    def form_value(name):
        return request.form.get(name, "").strip()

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

    @app.get("/")
    def home():
        try:
            featured = catalog_service.list_services(active_only=True, limit=3)
        except db.DatabaseError:
            return render_template("index.html", services=(), catalog_unavailable=True)
        return render_template("index.html", services=featured, catalog_unavailable=False)

    @app.get("/health")
    def health():
        return {"status": "ok"}, 200

    # --- Browse AI Services (Fiverr-style marketplace) ---

    @app.get("/gigs")
    def gigs():
        return redirect(url_for("services"))

    @app.get("/gigs/<int:service_id>")
    def gig_detail(service_id):
        return redirect(url_for("service_detail", service_id=service_id))

    @app.get("/services")
    def services():
        limit, offset = _pagination_args()
        raw_category = request.args.get("category", "").strip()
        search = request.args.get("q", "").strip()
        category_id = None
        if raw_category and re.fullmatch(r"[0-9]{1,9}", raw_category):
            category_id = int(raw_category)

        categories = catalog_service.list_categories(active_only=True)
        total = catalog_service.count_services(category_id=category_id, search=search, active_only=True)
        pagination = _pagination_state(total, limit, offset)
        items = catalog_service.list_services(
            category_id=category_id, search=search, active_only=True,
            limit=limit, offset=pagination["offset"],
        )
        response = app.make_response(render_template(
            "services.html",
            services=items,
            categories=categories,
            selected_category=category_id,
            search=search,
            services_pagination=pagination,
        ))
        return _set_pagination_headers(response, limit, pagination["offset"], {"": total})

    @app.route("/services/<int:service_id>", methods=["GET", "POST"])
    def service_detail(service_id):
        service = catalog_service.get_service(service_id)
        if service is None:
            abort(404)

        is_owner = (
            g.user is not None
            and g.user["RoleName"] == "Freelancer"
            and g.user["FreelancerID"] == service["FreelancerID"]
        )
        if service["Status"] != "Active" and not is_owner and (not g.user or g.user["RoleName"] != "Administrator"):
            abort(404)

        if request.method == "POST":
            if not g.user:
                return redirect(url_for("login", next=url_for("service_detail", service_id=service_id)))
            if g.user["RoleName"] != "Client":
                abort(403)

            requirements = form_value("requirements")
            try:
                if not 1 <= len(requirements) <= 4000:
                    raise ValueError("Describe your project requirements (up to 4,000 characters).")
                requested_amount = _parse_money(form_value("requested_amount"), "requested amount")
                requested_days = _parse_positive_int(form_value("requested_delivery_days"), "delivery days")
                catalog_service.create_service_request(
                    client_id=g.user["ClientID"],
                    service_id=service_id,
                    requirements=requirements,
                    requested_amount=requested_amount,
                    requested_delivery_days=requested_days,
                )
            except (ValueError, db.DatabaseError) as error:
                flash(str(error), "error")
            else:
                flash("Service request sent to the freelancer.", "success")
                return redirect(url_for("dashboard"))

        return render_template("service_detail.html", service=service, is_owner=is_owner)

    @app.route("/services/new", methods=["GET", "POST"])
    @role_required("Freelancer")
    def new_service():
        categories = catalog_service.list_categories(active_only=True)
        if request.method == "POST":
            title = form_value("title")
            description = form_value("description")
            image_url = form_value("image_url")
            try:
                category_id = _parse_positive_int(form_value("category_id"), "category", minimum=1, maximum=1000000)
                if not 1 <= len(title) <= 200 or not 1 <= len(description) <= 4000:
                    raise ValueError("Enter a title (max 200 chars) and service description.")
                if len(image_url) > 500:
                    raise ValueError("Image URL must be 500 characters or fewer.")
                price = _parse_money(form_value("price"), "price")
                delivery_days = _parse_positive_int(form_value("delivery_days"), "delivery time (days)")
                service_id = catalog_service.create_service(
                    freelancer_id=g.user["FreelancerID"],
                    category_id=category_id,
                    title=title,
                    description=description,
                    price=price,
                    delivery_days=delivery_days,
                    image_url=image_url,
                )
            except (ValueError, db.DatabaseError) as error:
                flash(str(error), "error")
            else:
                flash("AI service published.", "success")
                return redirect(url_for("service_detail", service_id=service_id))

        return render_template("service_form.html", categories=categories, service=None)

    @app.route("/services/<int:service_id>/edit", methods=["GET", "POST"])
    @role_required("Freelancer")
    def edit_service(service_id):
        service = catalog_service.get_service(service_id)
        if service is None or service["FreelancerID"] != g.user["FreelancerID"]:
            abort(404)
        categories = catalog_service.list_categories(active_only=True)

        if request.method == "POST":
            title = form_value("title")
            description = form_value("description")
            image_url = form_value("image_url")
            try:
                category_id = _parse_positive_int(form_value("category_id"), "category", minimum=1, maximum=1000000)
                if not 1 <= len(title) <= 200 or not 1 <= len(description) <= 4000:
                    raise ValueError("Enter a title (max 200 chars) and service description.")
                if len(image_url) > 500:
                    raise ValueError("Image URL must be 500 characters or fewer.")
                price = _parse_money(form_value("price"), "price")
                delivery_days = _parse_positive_int(form_value("delivery_days"), "delivery time (days)")
                catalog_service.update_service(
                    service_id=service_id,
                    freelancer_id=g.user["FreelancerID"],
                    category_id=category_id,
                    title=title,
                    description=description,
                    price=price,
                    delivery_days=delivery_days,
                    image_url=image_url,
                )
            except (ValueError, db.DatabaseError) as error:
                flash(str(error), "error")
            else:
                flash("Service updated.", "success")
                return redirect(url_for("service_detail", service_id=service_id))

        return render_template("service_form.html", categories=categories, service=service)

    @app.post("/services/<int:service_id>/status")
    @role_required("Freelancer")
    def toggle_service_status(service_id):
        new_status = form_value("status")
        try:
            catalog_service.set_service_status(service_id, g.user["FreelancerID"], new_status)
        except (ValueError, db.DatabaseError) as error:
            flash(str(error), "error")
        else:
            flash(f"Service marked {new_status.lower()}.", "success")
        return redirect(url_for("dashboard"))

    @app.post("/requests/<int:request_id>/accept")
    @role_required("Freelancer")
    def accept_request(request_id):
        try:
            result = catalog_service.accept_service_request(request_id, g.user["UserID"])
        except db.DatabaseError as error:
            flash(str(error), "error")
            return redirect(url_for("dashboard"))

        flash("Service request accepted and project assignment created.", "success")
        if result and result.get("ProjectID"):
            return redirect(url_for("project_detail", project_id=result["ProjectID"]))
        return redirect(url_for("dashboard"))

    @app.post("/requests/<int:request_id>/reject")
    @role_required("Freelancer")
    def reject_request(request_id):
        try:
            catalog_service.reject_service_request(request_id, g.user["FreelancerID"])
        except db.DatabaseError as error:
            flash(str(error), "error")
        else:
            flash("Service request rejected.", "success")
        return redirect(url_for("dashboard"))

    @app.post("/requests/<int:request_id>/cancel")
    @role_required("Client")
    def cancel_request(request_id):
        try:
            catalog_service.cancel_service_request(request_id, g.user["ClientID"])
        except db.DatabaseError as error:
            flash(str(error), "error")
        else:
            flash("Service request cancelled.", "success")
        return redirect(url_for("dashboard"))

    # --- Freelancer profiles & authentication ---

    @app.get("/freelancers/<int:freelancer_id>")
    def public_profile(freelancer_id):
        profile = auth_service.get_freelancer_profile(freelancer_id)
        if profile is None:
            abort(404)
        skills = auth_service.list_freelancer_skills(freelancer_id)
        services_list = catalog_service.list_services(freelancer_id=freelancer_id, active_only=True)
        reviews = auth_service.list_freelancer_reviews(freelancer_id)
        return render_template(
            "profile.html",
            profile=profile,
            skills=skills,
            services=services_list,
            reviews=reviews,
        )

    @app.route("/signup/<role>", methods=["GET", "POST"])
    def signup(role):
        role_map = {"client": "Client", "freelancer": "Freelancer"}
        role_name = role_map.get(role.lower())
        if role_name is None:
            abort(404)
        if g.user:
            return redirect(url_for("dashboard"))

        next_path = _safe_next_path(request.values.get("next", ""))
        if request.method == "POST":
            first_name = form_value("first_name")
            last_name = form_value("last_name")
            email = form_value("email").casefold()
            password = request.form.get("password", "")
            country = form_value("country")
            phone_number = form_value("phone_number")
            client_type = form_value("client_type") or "Individual"
            organization_name = form_value("organization_name")
            industry = form_value("industry")
            professional_title = form_value("professional_title")

            try:
                if not 1 <= len(first_name) <= 50 or not 1 <= len(last_name) <= 50:
                    raise ValueError("Enter a first and last name (up to 50 characters each).")
                if len(email) > 254 or not re.fullmatch(r"[^@\s]+@[^@\s]+\.[^@\s]+", email):
                    raise ValueError("Enter a valid email address.")
                if not 8 <= len(password) <= 128:
                    raise ValueError("Use a password with 8 to 128 characters.")
                user = auth_service.register_user(
                    role_name=role_name,
                    first_name=first_name,
                    last_name=last_name,
                    email=email,
                    password=password,
                    country=country,
                    phone_number=phone_number,
                    client_type=client_type,
                    organization_name=organization_name,
                    industry=industry,
                    professional_title=professional_title,
                )
            except (ValueError, db.DatabaseError) as error:
                flash(str(error), "error")
            else:
                return redirect_after_auth(user, next_path)

        return render_template("auth.html", mode="signup", role=role_name, next_path=next_path)

    @app.route("/login", methods=["GET", "POST"])
    def login():
        next_path = _safe_next_path(request.values.get("next", ""))
        if g.user:
            return redirect_after_auth(g.user, next_path)

        if request.method == "POST":
            email = form_value("email").casefold()
            password = request.form.get("password", "")
            if not email or not password:
                flash("Enter your email and password.", "error")
            else:
                try:
                    user, error_message = auth_service.authenticate_user(email, password)
                except db.DatabaseError as error:
                    flash(str(error), "error")
                else:
                    if user:
                        return redirect_after_auth(user, next_path)
                    flash(error_message, "error")

        return render_template("auth.html", mode="login", role=None, next_path=next_path)

    @app.post("/logout")
    def logout():
        session.clear()
        return redirect(url_for("home"))

    @app.route("/profile/edit", methods=["GET", "POST"])
    @role_required("Freelancer", "Client")
    def edit_profile():
        if g.user["RoleName"] == "Freelancer":
            profile = auth_service.get_freelancer_profile(g.user["FreelancerID"])
            freelancer_skills = auth_service.list_freelancer_skills(g.user["FreelancerID"])
            all_skills = catalog_service.list_skills(active_only=True)

            if request.method == "POST":
                first_name = form_value("first_name")
                last_name = form_value("last_name")
                country = form_value("country")
                phone_number = form_value("phone_number")
                professional_title = form_value("professional_title")
                biography = form_value("biography")
                portfolio_url = form_value("portfolio_url")
                is_available = request.form.get("is_available") == "1"

                try:
                    if not 1 <= len(first_name) <= 50 or not 1 <= len(last_name) <= 50:
                        raise ValueError("Enter a first and last name (up to 50 characters each).")
                    if len(professional_title) > 150 or len(portfolio_url) > 500:
                        raise ValueError("Keep title within 150 characters and portfolio URL within 500.")
                    years = _parse_positive_int(
                        form_value("years_of_experience") or "0",
                        "years of experience",
                        minimum=0,
                        maximum=80,
                    )
                    auth_service.update_freelancer_profile(
                        user_id=g.user["UserID"],
                        freelancer_id=g.user["FreelancerID"],
                        first_name=first_name,
                        last_name=last_name,
                        country=country,
                        phone_number=phone_number,
                        professional_title=professional_title,
                        biography=biography,
                        years_of_experience=years,
                        portfolio_url=portfolio_url,
                        is_available=is_available,
                    )
                except (ValueError, db.DatabaseError) as error:
                    flash(str(error), "error")
                else:
                    flash("Freelancer profile updated.", "success")
                    return redirect(url_for("edit_profile"))

            return render_template(
                "edit_profile.html",
                profile=profile,
                freelancer_skills=freelancer_skills,
                all_skills=all_skills,
                proficiency_levels=auth_service.VALID_PROFICIENCY_LEVELS,
            )

        profile = auth_service.get_client_profile(g.user["UserID"])
        if request.method == "POST":
            first_name = form_value("first_name")
            last_name = form_value("last_name")
            country = form_value("country")
            phone_number = form_value("phone_number")
            client_type = form_value("client_type")
            organization_name = form_value("organization_name")
            industry = form_value("industry")
            website_url = form_value("website_url")
            description = form_value("description")

            try:
                if not 1 <= len(first_name) <= 50 or not 1 <= len(last_name) <= 50:
                    raise ValueError("Enter a first and last name (up to 50 characters each).")
                auth_service.update_client_profile(
                    user_id=g.user["UserID"],
                    client_id=g.user["ClientID"],
                    first_name=first_name,
                    last_name=last_name,
                    country=country,
                    phone_number=phone_number,
                    client_type=client_type,
                    organization_name=organization_name,
                    industry=industry,
                    website_url=website_url,
                    description=description,
                )
            except (ValueError, db.DatabaseError) as error:
                flash(str(error), "error")
            else:
                flash("Client profile updated.", "success")
                return redirect(url_for("dashboard"))

        return render_template("edit_profile.html", profile=profile)

    @app.post("/profile/skills")
    @role_required("Freelancer")
    def save_freelancer_skill():
        try:
            skill_id = _parse_positive_int(form_value("skill_id"), "skill", minimum=1, maximum=1000000)
            proficiency = form_value("proficiency_level")
            years = _parse_positive_int(
                form_value("years_of_experience") or "0",
                "years of experience",
                minimum=0,
                maximum=80,
            )
            auth_service.upsert_freelancer_skill(g.user["FreelancerID"], skill_id, proficiency, years)
        except (ValueError, db.DatabaseError) as error:
            flash(str(error), "error")
        else:
            flash("Skill saved.", "success")
        return redirect(url_for("edit_profile"))

    @app.post("/profile/skills/<int:skill_id>/remove")
    @role_required("Freelancer")
    def remove_freelancer_skill(skill_id):
        try:
            auth_service.remove_freelancer_skill(g.user["FreelancerID"], skill_id)
        except db.DatabaseError as error:
            flash(str(error), "error")
        else:
            flash("Skill removed.", "success")
        return redirect(url_for("edit_profile"))

    # --- Posted Projects & Proposals (Freelancer.com-style marketplace) ---

    @app.get("/projects")
    def projects():
        limit, offset = _pagination_args()
        raw_category = request.args.get("category", "").strip()
        search = request.args.get("q", "").strip()
        category_id = None
        if raw_category and re.fullmatch(r"[0-9]{1,9}", raw_category):
            category_id = int(raw_category)

        categories = catalog_service.list_categories(active_only=True)
        total = project_service.count_open_projects(category_id=category_id, search=search)
        pagination = _pagination_state(total, limit, offset)
        items = project_service.list_open_projects(
            category_id=category_id, search=search, limit=limit, offset=pagination["offset"]
        )
        response = app.make_response(render_template(
            "projects.html",
            projects=items,
            categories=categories,
            selected_category=category_id,
            search=search,
            projects_pagination=pagination,
        ))
        return _set_pagination_headers(response, limit, pagination["offset"], {"": total})

    @app.route("/projects/new", methods=["GET", "POST"])
    @role_required("Client")
    def new_project():
        categories = catalog_service.list_categories(active_only=True)
        skills = catalog_service.list_skills(active_only=True)

        if request.method == "POST":
            title = form_value("title")
            description = form_value("description")
            try:
                category_id = _parse_positive_int(form_value("category_id"), "category", minimum=1, maximum=1000000)
                if not 1 <= len(title) <= 200 or not 1 <= len(description) <= 5000:
                    raise ValueError("Enter a project title (max 200 chars) and description.")
                budget = _parse_money(form_value("budget"), "budget")
                deadline = _parse_future_deadline(form_value("deadline"))
                requirements = _parse_project_requirements(request.form)
                required_skills = _parse_project_skills(request.form)

                project_id = project_service.create_posted_project(
                    client_id=g.user["ClientID"],
                    acting_user_id=g.user["UserID"],
                    category_id=category_id,
                    title=title,
                    description=description,
                    budget=budget,
                    deadline=deadline,
                    requirements=requirements,
                    skills=required_skills,
                )
            except (ValueError, db.DatabaseError) as error:
                flash(str(error), "error")
            else:
                flash("Project posted.", "success")
                return redirect(url_for("project_detail", project_id=project_id))

        return render_template(
            "project_new.html",
            categories=categories,
            skills=skills,
            proficiency_levels=auth_service.VALID_PROFICIENCY_LEVELS,
        )

    @app.get("/projects/<int:project_id>")
    def project_detail(project_id):
        project = project_service.get_project_detail(project_id)
        if project is None:
            abort(404)

        is_owner_client = (
            g.user is not None
            and g.user["RoleName"] == "Client"
            and g.user["ClientID"] == project["ClientID"]
        )
        is_assigned_freelancer = (
            g.user is not None
            and g.user["RoleName"] == "Freelancer"
            and project["FreelancerID"] is not None
            and g.user["FreelancerID"] == project["FreelancerID"]
        )
        is_staff = g.user is not None and g.user["RoleName"] in ("Administrator", "Manager")
        is_public_open = project["ProjectType"] == "Posted" and project["Status"] == "Open"

        if not (is_public_open or is_owner_client or is_assigned_freelancer or is_staff):
            if not g.user:
                return redirect(url_for("login", next=url_for("project_detail", project_id=project_id)))
            abort(403)

        requirements = project_service.list_project_requirements(project_id)
        required_skills = project_service.list_project_skills(project_id)
        proposals = project_service.list_project_proposals(project_id)
        history = project_service.list_project_status_history(project_id)

        my_proposal = None
        if g.user and g.user["RoleName"] == "Freelancer":
            my_proposal = next(
                (item for item in proposals if item["FreelancerID"] == g.user["FreelancerID"]),
                None,
            )

        # Restrict full proposal list to project owner, staff, or the bidder's own proposal.
        visible_proposals = proposals if (is_owner_client or is_staff) else ([my_proposal] if my_proposal else [])

        matching_freelancers = []
        if is_public_open and (is_owner_client or is_staff):
            try:
                matching_freelancers = project_service.find_matching_freelancers(project_id)
            except db.DatabaseError:
                matching_freelancers = []

        payment_summary = None
        payments = []
        reviews = []
        disputes = []
        my_review = None

        if project["AssignmentID"] is not None and (is_owner_client or is_assigned_freelancer or is_staff):
            payment_summary = assignment_service.get_project_payment_summary(project_id)
            payments = assignment_service.list_assignment_payments(project["AssignmentID"])
            reviews = assignment_service.list_assignment_reviews(project["AssignmentID"])
            disputes = assignment_service.list_assignment_disputes(project["AssignmentID"])
            if g.user:
                my_review = next(
                    (item for item in reviews if item["ReviewerUserID"] == g.user["UserID"]),
                    None,
                )

        return render_template(
            "project_detail.html",
            project=project,
            requirements=requirements,
            required_skills=required_skills,
            proposals=visible_proposals,
            my_proposal=my_proposal,
            matching_freelancers=matching_freelancers,
            history=history,
            payment_summary=payment_summary,
            payments=payments,
            reviews=reviews,
            disputes=disputes,
            my_review=my_review,
            is_owner_client=is_owner_client,
            is_assigned_freelancer=is_assigned_freelancer,
            is_staff=is_staff,
            payment_methods=assignment_service.VALID_PAYMENT_METHODS,
        )

    @app.post("/projects/<int:project_id>/proposals")
    @role_required("Freelancer")
    def submit_proposal(project_id):
        cover_letter = form_value("cover_letter")
        try:
            if not 1 <= len(cover_letter) <= 4000:
                raise ValueError("Write a cover letter (up to 4,000 characters).")
            proposed_amount = _parse_money(form_value("proposed_amount"), "proposed amount")
            estimated_days = _parse_positive_int(form_value("estimated_delivery_days"), "estimated delivery days")
            project_service.submit_proposal(
                project_id=project_id,
                freelancer_id=g.user["FreelancerID"],
                cover_letter=cover_letter,
                proposed_amount=proposed_amount,
                estimated_delivery_days=estimated_days,
            )
        except (ValueError, db.DatabaseError) as error:
            flash(str(error), "error")
        else:
            flash("Proposal submitted.", "success")
        return redirect(url_for("project_detail", project_id=project_id))

    @app.post("/proposals/<int:proposal_id>/accept")
    @role_required("Client")
    def accept_proposal(proposal_id):
        fallback_project_id = form_value("project_id")
        try:
            result = project_service.accept_proposal(proposal_id, g.user["UserID"])
        except db.DatabaseError as error:
            flash(str(error), "error")
            if re.fullmatch(r"[0-9]{1,12}", fallback_project_id):
                return redirect(url_for("project_detail", project_id=int(fallback_project_id)))
            return redirect(url_for("dashboard"))

        flash("Proposal accepted and freelancer assigned.", "success")
        if result and result.get("ProjectID"):
            return redirect(url_for("project_detail", project_id=result["ProjectID"]))
        return redirect(url_for("dashboard"))

    @app.post("/proposals/<int:proposal_id>/reject")
    @role_required("Client")
    def reject_proposal(proposal_id):
        project_id = form_value("project_id")
        try:
            project_service.reject_proposal(proposal_id, g.user["ClientID"])
        except db.DatabaseError as error:
            flash(str(error), "error")
        else:
            flash("Proposal rejected.", "success")
        if re.fullmatch(r"[0-9]{1,12}", project_id):
            return redirect(url_for("project_detail", project_id=int(project_id)))
        return redirect(url_for("dashboard"))

    @app.post("/proposals/<int:proposal_id>/withdraw")
    @role_required("Freelancer")
    def withdraw_proposal(proposal_id):
        project_id = form_value("project_id")
        try:
            project_service.withdraw_proposal(proposal_id, g.user["FreelancerID"])
        except db.DatabaseError as error:
            flash(str(error), "error")
        else:
            flash("Proposal withdrawn.", "success")
        if re.fullmatch(r"[0-9]{1,12}", project_id):
            return redirect(url_for("project_detail", project_id=int(project_id)))
        return redirect(url_for("dashboard"))

    # --- Shared Post-Hire Workspace (Status, Simulated Payments, Reviews, Disputes) ---

    @app.post("/projects/<int:project_id>/status")
    @role_required("Client", "Freelancer")
    def update_project_status(project_id):
        new_status = form_value("new_status")
        try:
            assignment_service.update_project_status(project_id, g.user["UserID"], new_status)
        except db.DatabaseError as error:
            flash(str(error), "error")
        else:
            flash(f"Project status updated to {new_status}.", "success")
        return redirect(url_for("project_detail", project_id=project_id))

    @app.post("/assignments/<int:assignment_id>/pay")
    @role_required("Client")
    def record_payment(assignment_id):
        participants = assignment_service.get_assignment_participants(assignment_id)
        if participants is None or participants["ClientUserID"] != g.user["UserID"]:
            abort(404)

        try:
            amount = _parse_money(form_value("amount"), "payment amount")
            payment_method = form_value("payment_method")
            transaction_ref = form_value("transaction_reference")
            if len(transaction_ref) > 100:
                raise ValueError("Transaction reference must be 100 characters or fewer.")
            result = assignment_service.record_payment(
                assignment_id=assignment_id,
                client_user_id=g.user["UserID"],
                amount=amount,
                payment_method=payment_method,
                transaction_reference=transaction_ref,
            )
        except (ValueError, db.DatabaseError) as error:
            flash(str(error), "error")
        else:
            if result and result.get("IsReplay"):
                flash("Payment already recorded for this transaction reference.", "success")
            else:
                flash("Simulated payment recorded.", "success")
        return redirect(url_for("project_detail", project_id=participants["ProjectID"]))

    @app.post("/assignments/<int:assignment_id>/review")
    @role_required("Client", "Freelancer")
    def submit_review(assignment_id):
        participants = assignment_service.get_assignment_participants(assignment_id)
        if participants is None or g.user["UserID"] not in (
            participants["ClientUserID"],
            participants["FreelancerUserID"],
        ):
            abort(404)

        comment = form_value("comment")
        try:
            rating = _parse_positive_int(form_value("rating"), "rating", minimum=1, maximum=5)
            if len(comment) > 2000:
                raise ValueError("Review comment must be 2,000 characters or fewer.")
            assignment_service.submit_review(assignment_id, g.user["UserID"], rating, comment)
        except (ValueError, db.DatabaseError) as error:
            flash(str(error), "error")
        else:
            flash("Review submitted.", "success")
        return redirect(url_for("project_detail", project_id=participants["ProjectID"]))

    @app.post("/assignments/<int:assignment_id>/dispute")
    @role_required("Client", "Freelancer")
    def create_dispute(assignment_id):
        participants = assignment_service.get_assignment_participants(assignment_id)
        if participants is None or g.user["UserID"] not in (
            participants["ClientUserID"],
            participants["FreelancerUserID"],
        ):
            abort(404)

        subject = form_value("subject")
        description = form_value("description")
        try:
            if not 1 <= len(subject) <= 200 or not 1 <= len(description) <= 4000:
                raise ValueError("Enter a dispute subject (max 200 chars) and description.")
            assignment_service.create_dispute(assignment_id, g.user["UserID"], subject, description)
        except (ValueError, db.DatabaseError) as error:
            flash(str(error), "error")
        else:
            flash("Dispute submitted for administrator review.", "success")
        return redirect(url_for("project_detail", project_id=participants["ProjectID"]))

    # --- Role Dashboards ---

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
            freelancer_id = g.user["FreelancerID"]
            profile = auth_service.get_freelancer_profile(freelancer_id)
            owned_services = catalog_service.list_services(freelancer_id=freelancer_id, active_only=False)
            requests_list = catalog_service.list_service_requests_for_freelancer(freelancer_id)
            proposals_list = project_service.list_freelancer_proposals(freelancer_id)
            assignments_list = project_service.list_freelancer_assignments(freelancer_id)
            return render_template(
                "dashboard.html",
                profile=profile,
                owned_services=owned_services,
                requests=requests_list,
                proposals=proposals_list,
                assignments=assignments_list,
            )

        client_id = g.user["ClientID"]
        profile = auth_service.get_client_profile(g.user["UserID"])
        requests_list = catalog_service.list_service_requests_for_client(client_id)
        projects_list = project_service.list_client_projects(client_id)
        return render_template(
            "dashboard.html",
            profile=profile,
            requests=requests_list,
            projects=projects_list,
        )

    # --- Administrator & Manager Views ---

    @app.get("/admin")
    @role_required("Administrator")
    def admin_dashboard():
        # Admin list parameters are users, categories, skills, services, disputes, and refundable_payments + _limit/_offset.
        list_specs = (
            ("users", "Users", admin_service.count_users),
            ("categories", "Categories", lambda: catalog_service.count_categories(active_only=False)),
            ("skills", "Skills", lambda: catalog_service.count_skills(active_only=False)),
            ("services", "Services", lambda: catalog_service.count_services(active_only=False)),
            ("disputes", "Disputes", admin_service.count_disputes),
            ("refundable_payments", "Refundable-Payments", admin_service.count_refundable_payments),
        )
        paginations = {}
        totals = {
            label: count() for _, label, count in list_specs
        }
        for prefix, label, _ in list_specs:
            list_limit, requested_offset = _pagination_args(prefix)
            paginations[prefix] = _pagination_state(totals[label], list_limit, requested_offset)
        default_limit, default_offset = _pagination_args()
        response = app.make_response(render_template(
            "admin.html",
            users=admin_service.list_users(paginations["users"]["limit"], paginations["users"]["offset"]),
            categories=catalog_service.list_categories(
                active_only=False, limit=paginations["categories"]["limit"], offset=paginations["categories"]["offset"]
            ),
            category_options=catalog_service.list_categories(active_only=False),
            skills=catalog_service.list_skills(
                active_only=False, limit=paginations["skills"]["limit"], offset=paginations["skills"]["offset"]
            ),
            services=catalog_service.list_services(
                active_only=False, limit=paginations["services"]["limit"], offset=paginations["services"]["offset"]
            ),
            disputes=admin_service.list_disputes(
                paginations["disputes"]["limit"], paginations["disputes"]["offset"]
            ),
            refundable_payments=admin_service.list_refundable_payments(
                paginations["refundable_payments"]["limit"], paginations["refundable_payments"]["offset"]
            ),
            **{f"{name}_pagination": state for name, state in paginations.items()},
            user_statuses=admin_service.VALID_USER_STATUSES,
            dispute_statuses=admin_service.VALID_DISPUTE_STATUSES,
        ))
        _set_pagination_headers(response, default_limit, default_offset, {})
        for prefix, state in paginations.items():
            response.headers[f"X-Limit-{prefix.replace('_', '-').title()}"] = str(state["limit"])
            response.headers[f"X-Offset-{prefix.replace('_', '-').title()}"] = str(state["offset"])
            response.headers[f"X-Total-Count-{prefix.replace('_', '-').title()}"] = str(state["total"])
        return response

    @app.post("/admin/users/<int:user_id>/status")
    @role_required("Administrator")
    def admin_update_user_status(user_id):
        try:
            admin_service.update_user_status(user_id, g.user["UserID"], form_value("status"))
        except (ValueError, db.DatabaseError) as error:
            flash(str(error), "error")
        else:
            flash("User account status updated.", "success")
        return redirect(url_for("admin_dashboard"))

    @app.post("/admin/categories")
    @role_required("Administrator")
    def admin_create_category():
        name = form_value("category_name")
        description = form_value("description")
        try:
            if not 1 <= len(name) <= 100 or len(description) > 500:
                raise ValueError("Enter a category name (max 100 chars) and optional description (max 500 chars).")
            admin_service.create_category(name, description)
        except (ValueError, db.DatabaseError) as error:
            flash(str(error), "error")
        else:
            flash("AI category added.", "success")
        return redirect(url_for("admin_dashboard"))

    @app.post("/admin/categories/<int:category_id>/toggle")
    @role_required("Administrator")
    def admin_toggle_category(category_id):
        is_active = form_value("is_active") == "1"
        try:
            admin_service.toggle_category(category_id, is_active)
        except db.DatabaseError as error:
            flash(str(error), "error")
        else:
            flash("AI category updated.", "success")
        return redirect(url_for("admin_dashboard"))

    @app.post("/admin/skills")
    @role_required("Administrator")
    def admin_create_skill():
        name = form_value("skill_name")
        description = form_value("description")
        try:
            category_id = _parse_positive_int(form_value("category_id"), "category", minimum=1, maximum=1000000)
            if not 1 <= len(name) <= 100 or len(description) > 500:
                raise ValueError("Enter a skill name (max 100 chars) and optional description (max 500 chars).")
            admin_service.create_skill(category_id, name, description)
        except (ValueError, db.DatabaseError) as error:
            flash(str(error), "error")
        else:
            flash("AI skill added.", "success")
        return redirect(url_for("admin_dashboard"))

    @app.post("/admin/skills/<int:skill_id>/toggle")
    @role_required("Administrator")
    def admin_toggle_skill(skill_id):
        is_active = form_value("is_active") == "1"
        try:
            admin_service.toggle_skill(skill_id, is_active)
        except db.DatabaseError as error:
            flash(str(error), "error")
        else:
            flash("AI skill updated.", "success")
        return redirect(url_for("admin_dashboard"))

    @app.post("/admin/services/<int:service_id>/status")
    @role_required("Administrator")
    def admin_toggle_service(service_id):
        try:
            admin_service.admin_set_service_status(service_id, form_value("status"))
        except (ValueError, db.DatabaseError) as error:
            flash(str(error), "error")
        else:
            flash("AI service status updated.", "success")
        return redirect(url_for("admin_dashboard"))

    @app.post("/admin/disputes/<int:dispute_id>")
    @role_required("Administrator")
    def admin_update_dispute(dispute_id):
        try:
            admin_service.update_dispute(
                dispute_id=dispute_id,
                admin_user_id=g.user["UserID"],
                new_status=form_value("status"),
                resolution_notes=form_value("resolution_notes"),
            )
        except (ValueError, db.DatabaseError) as error:
            flash(str(error), "error")
        else:
            flash("Dispute updated.", "success")
        return redirect(url_for("admin_dashboard"))

    @app.post("/admin/payments/<int:payment_id>/refund")
    @role_required("Administrator")
    def admin_refund_payment(payment_id):
        try:
            admin_service.refund_payment(payment_id, g.user["UserID"])
        except db.DatabaseError as error:
            flash(str(error), "error")
        else:
            flash("Simulated payment refunded.", "success")
        return redirect(url_for("admin_dashboard"))

    @app.get("/manager")
    @role_required("Manager", "Administrator")
    def manager_dashboard():
        # Manager list parameters are freelancer_summaries, client_summaries, and project_payments + _limit/_offset.
        list_specs = (
            ("freelancer_summaries", "Freelancers", admin_service.count_freelancer_summaries),
            ("client_summaries", "Clients", admin_service.count_client_summaries),
            ("project_payments", "Project-Payments", admin_service.count_project_payment_summaries),
        )
        totals = {label: count() for _, label, count in list_specs}
        paginations = {}
        for prefix, label, _ in list_specs:
            list_limit, requested_offset = _pagination_args(prefix)
            paginations[prefix] = _pagination_state(totals[label], list_limit, requested_offset)
        default_limit, default_offset = _pagination_args()
        response = app.make_response(render_template(
            "manager.html",
            analytics=admin_service.get_platform_analytics(),
            freelancer_summaries=admin_service.list_freelancer_summaries(
                paginations["freelancer_summaries"]["limit"], paginations["freelancer_summaries"]["offset"]
            ),
            client_summaries=admin_service.list_client_summaries(
                paginations["client_summaries"]["limit"], paginations["client_summaries"]["offset"]
            ),
            project_payments=admin_service.list_project_payment_summaries(
                paginations["project_payments"]["limit"], paginations["project_payments"]["offset"]
            ),
            **{f"{name}_pagination": state for name, state in paginations.items()},
        ))
        _set_pagination_headers(response, default_limit, default_offset, {})
        for prefix, state in paginations.items():
            response.headers[f"X-Limit-{prefix.replace('_', '-').title()}"] = str(state["limit"])
            response.headers[f"X-Offset-{prefix.replace('_', '-').title()}"] = str(state["offset"])
            response.headers[f"X-Total-Count-{prefix.replace('_', '-').title()}"] = str(state["total"])
        return response

    return app


app = create_app()
