from contextlib import ExitStack
import unittest
from urllib.parse import parse_qs, urlparse
from unittest.mock import patch

import app as application
from services import admin, catalog, projects
from flask.signals import template_rendered


class PaginationRouteTests(unittest.TestCase):
    def setUp(self):
        self.app = application.create_app()
        self.app.config.update(TESTING=True, SECRET_KEY="test-secret")
        self.client = self.app.test_client()

    def _request(self, path, role=None, user_id=None, total=0):
        route = path.split("?", 1)[0]
        stack = ExitStack()
        self.addCleanup(stack.close)
        methods = {
            "/services": [
                "catalog.list_categories", "catalog.list_services", "catalog.count_services",
            ],
            "/projects": [
                "catalog.list_categories", "projects.list_open_projects", "projects.count_open_projects",
            ],
            "/admin": [
                "admin.count_users", "catalog.count_categories", "catalog.count_skills",
                "catalog.count_services", "admin.count_disputes", "admin.count_refundable_payments",
                "admin.list_users", "catalog.list_categories", "catalog.list_skills",
                "catalog.list_services", "admin.list_disputes", "admin.list_refundable_payments",
            ],
            "/manager": [
                "admin.count_freelancer_summaries", "admin.count_client_summaries",
                "admin.count_project_payment_summaries", "admin.get_platform_analytics",
                "admin.list_freelancer_summaries", "admin.list_client_summaries",
                "admin.list_project_payment_summaries",
            ],
        }[route]
        mocks = {}
        for name in methods:
            target = application
            parts = name.split(".")
            if len(parts) == 2:
                target = {"catalog": application.catalog_service,
                          "projects": application.project_service,
                          "admin": application.admin_service}[parts[0]]
                attr = parts[1]
            else:
                attr = name
            result = [] if attr.startswith("list_") else None if attr == "get_platform_analytics" else total
            mocks[name] = stack.enter_context(patch.object(target, attr, return_value=result))

        if role:
            stack.enter_context(patch.object(
                application.auth_service,
                "get_user_by_id",
                return_value={"UserID": user_id, "Status": "Active", "RoleName": role},
            ))
            with self.client.session_transaction() as session:
                session["user_id"] = user_id
        else:
            with self.client.session_transaction() as session:
                session.clear()

        response = self.client.get(path)
        return response, mocks

    def test_all_list_routes_use_default_page(self):
        for path, role in ("/services", None), ("/projects", None), ("/admin", "Administrator"), ("/manager", "Manager"):
            with self.subTest(path=path):
                response, mocks = self._request(path, role=role, user_id=77)
                self.assertEqual(response.status_code, 200)
                self.assertEqual(response.headers["X-Limit"], "5")
                self.assertEqual(response.headers["X-Offset"], "0")
                primary = next(mock for key, mock in mocks.items() if key.endswith(
                    ("list_services", "list_open_projects", "list_users", "list_freelancer_summaries")
                ))
                self.assertEqual(primary.call_args.args[:2], (5, 0)) if path in ("/admin", "/manager") else self.assertEqual(
                    primary.call_args.kwargs["limit"], 5
                )

    def test_all_list_routes_accept_custom_page(self):
        for path, role in ("/services", None), ("/projects", None), ("/admin", "Administrator"), ("/manager", "Manager"):
            with self.subTest(path=path):
                response, mocks = self._request(path + "?limit=7&offset=14", role=role, user_id=78, total=45)
                self.assertEqual(response.status_code, 200)
                self.assertEqual((response.headers["X-Limit"], response.headers["X-Offset"]), ("7", "14"))
                primary = next(mock for key, mock in mocks.items() if key.endswith(
                    ("list_services", "list_open_projects", "list_users", "list_freelancer_summaries")
                ))
                if path in ("/admin", "/manager"):
                    self.assertEqual(primary.call_args.args[:2], (7, 14))
                else:
                    self.assertEqual((primary.call_args.kwargs["limit"], primary.call_args.kwargs["offset"]), (7, 14))

    def test_maximum_page_size_is_accepted(self):
        response, _ = self._request("/services?limit=100")
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.headers["X-Limit"], "100")

    def test_page_context_and_out_of_range_offset_are_clamped(self):
        rendered = []
        receiver = lambda sender, template, context: rendered.append((template.name, dict(context)))
        template_rendered.connect(receiver, self.app, weak=False)
        self.addCleanup(template_rendered.disconnect, receiver, self.app)
        response, mocks = self._request("/services?q=AI&category=2&limit=10&offset=99", total=45)
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.headers["X-Offset"], "40")
        self.assertEqual(response.headers["X-Total-Count"], "45")
        self.assertEqual(mocks["catalog.list_services"].call_args.kwargs["offset"], 40)
        self.assertIn(b"Page 5 of 5", response.data)
        self.assertIn(b"Showing 41-45 of 45", response.data)
        context = next(context for name, context in rendered if name == "services.html")
        self.assertEqual(
            {key: context["services_pagination"][key] for key in (
                "total", "limit", "offset", "page", "page_count", "has_prev", "has_next"
            )},
            {"total": 45, "limit": 10, "offset": 40, "page": 5, "page_count": 5,
             "has_prev": True, "has_next": False},
        )

    def test_independent_admin_and_manager_list_parameters(self):
        response, admin_mocks = self._request(
            "/admin?users_limit=8&users_offset=16&disputes_limit=5&disputes_offset=10&status=Open",
            role="Administrator", user_id=79, total=45,
        )
        self.assertEqual(response.status_code, 200)
        self.assertEqual(admin_mocks["admin.list_users"].call_args.args[:2], (8, 16))
        self.assertEqual(admin_mocks["admin.list_disputes"].call_args.args[:2], (5, 10))

        response, manager_mocks = self._request(
            "/manager?freelancer_summaries_limit=4&freelancer_summaries_offset=8&client_summaries_offset=20",
            role="Manager", user_id=80, total=45,
        )
        self.assertEqual(response.status_code, 200)
        self.assertEqual(manager_mocks["admin.list_freelancer_summaries"].call_args.args[:2], (4, 8))
        self.assertEqual(manager_mocks["admin.list_client_summaries"].call_args.args[:2], (5, 20))

    def test_pagination_partial_renders_on_all_four_pages(self):
        page_labels = {
            "/services": (b"Services pagination",),
            "/projects": (b"Projects pagination",),
            "/admin": (
                b"Disputes pagination", b"Refundable payments pagination", b"Users pagination",
                b"Categories pagination", b"Skills pagination", b"Services pagination",
            ),
            "/manager": (
                b"Freelancers pagination", b"Clients pagination", b"Project payments pagination",
            ),
        }
        for path, role in ("/services", None), ("/projects", None), ("/admin", "Administrator"), ("/manager", "Manager"):
            with self.subTest(path=path):
                response, _ = self._request(path, role=role, user_id=81, total=45)
                self.assertEqual(response.status_code, 200)
                for label in page_labels[path]:
                    self.assertIn(label, response.data)
                self.assertIn(b'aria-current="page"', response.data)
                self.assertIn(b'aria-disabled="true"', response.data)

    def test_admin_and_manager_contexts_keep_each_list_page_state(self):
        rendered = []
        receiver = lambda sender, template, context: rendered.append((template.name, dict(context)))
        template_rendered.connect(receiver, self.app, weak=False)
        self.addCleanup(template_rendered.disconnect, receiver, self.app)

        response, _ = self._request(
            "/admin?users_limit=8&users_offset=16&disputes_limit=5&disputes_offset=10",
            role="Administrator", user_id=82, total=45,
        )
        self.assertEqual(response.status_code, 200)
        admin_context = next(context for name, context in rendered if name == "admin.html")
        self.assertEqual(admin_context["users_pagination"]["page"], 3)
        self.assertEqual(admin_context["disputes_pagination"]["page"], 3)
        self.assertEqual(admin_context["disputes_pagination"]["limit"], 5)

        response, _ = self._request(
            "/manager?freelancer_summaries_limit=4&freelancer_summaries_offset=8&client_summaries_offset=20",
            role="Manager", user_id=83, total=45,
        )
        self.assertEqual(response.status_code, 200)
        manager_context = next(context for name, context in rendered if name == "manager.html")
        self.assertEqual(manager_context["freelancer_summaries_pagination"]["page"], 3)
        self.assertEqual(manager_context["client_summaries_pagination"]["page"], 5)
        self.assertEqual(manager_context["project_payments_pagination"]["offset"], 0)

    def test_all_list_routes_reject_invalid_and_over_maximum_values(self):
        for path, role in ("/services", None), ("/projects", None), ("/admin", "Administrator"), ("/manager", "Manager"):
            for query in "limit=101", "limit=abc", "offset=-1", "offset=nope":
                with self.subTest(path=path, query=query):
                    request_path = path + "?" + query
                    response, _ = self._request(request_path, role=role, user_id=78)
                    self.assertEqual(response.status_code, 400)
                    self.assertIn(b"Invalid request", response.data)

    def test_empty_results_include_zero_totals(self):
        for path, role in ("/services", None), ("/projects", None), ("/admin", "Administrator"), ("/manager", "Manager"):
            with self.subTest(path=path):
                response, _ = self._request(path, role=role, user_id=78)
                self.assertEqual(response.status_code, 200)
                total_header = {
                    "/services": "X-Total-Count",
                    "/projects": "X-Total-Count",
                    "/admin": "X-Total-Count-Users",
                    "/manager": "X-Total-Count-Freelancer-Summaries",
                }[path]
                self.assertEqual(response.headers.get(total_header), "0")

    def test_empty_out_of_range_page_has_return_link(self):
        response, _ = self._request("/services?limit=10&offset=30", total=0)
        self.assertEqual(response.status_code, 200)
        self.assertIn(b"No services found.", response.data)
        self.assertIn(b"Back to first page", response.data)
        self.assertIn(b"offset=0", response.data)


class PaginationQueryTests(unittest.TestCase):
    def setUp(self):
        self.app = application.create_app()

    def test_pagination_links_preserve_filters_and_other_list_positions(self):
        with self.app.test_request_context(
            "/services?q=AI+%26+ML&category=2&limit=10&offset=20"
        ):
            link = application._pagination_url("services", "limit", "offset", 10, 30)
        query = parse_qs(urlparse(link).query)
        self.assertEqual(query["q"], ["AI & ML"])
        self.assertEqual(query["category"], ["2"])
        self.assertEqual(query["offset"], ["30"])

        with self.app.test_request_context(
            "/admin?users_limit=10&users_offset=20&disputes_offset=5&status=Open"
        ):
            link = application._pagination_url(
                "admin_dashboard", "users_limit", "users_offset", 10, 30
            )
        query = parse_qs(urlparse(link).query)
        self.assertEqual(query["users_offset"], ["30"])
        self.assertEqual(query["disputes_offset"], ["5"])
        self.assertEqual(query["status"], ["Open"])

    def test_paged_queries_have_stable_ordering_and_limits(self):
        cases = (
            (catalog, "list_services", ()),
            (catalog, "list_categories", ()),
            (catalog, "list_skills", ()),
            (projects, "list_open_projects", ()),
            (admin, "list_users", ()),
            (admin, "list_disputes", ()),
            (admin, "list_refundable_payments", ()),
            (admin, "list_freelancer_summaries", ()),
            (admin, "list_client_summaries", ()),
            (admin, "list_project_payment_summaries", ()),
        )
        for module, method, args in cases:
            with self.subTest(method=method):
                with patch.object(module.db, "fetch_all", return_value=[]) as fetch:
                    if module is catalog:
                        if method in ("list_categories", "list_skills"):
                            getattr(module, method)(active_only=False, limit=20, offset=0)
                        else:
                            getattr(module, method)(limit=20, offset=0)
                    elif module is projects:
                        getattr(module, method)(limit=20, offset=0)
                    else:
                        getattr(module, method)(20, 0)
                    sql = fetch.call_args.args[0]
                    self.assertIn("ORDER BY", sql.upper())
                    self.assertIn("OFFSET ? ROWS FETCH NEXT ? ROWS ONLY", sql)
                    self.assertEqual(fetch.call_args.args[1:], (0, 20))
                    tie_breakers = {
                        "list_services": "s.ServiceID DESC",
                        "list_categories": "CategoryID",
                        "list_skills": "s.SkillID",
                        "list_open_projects": "p.ProjectID DESC",
                        "list_users": "u.UserID ASC",
                        "list_disputes": "d.DisputeID DESC",
                        "list_refundable_payments": "py.PaymentID DESC",
                        "list_freelancer_summaries": "FreelancerID ASC",
                        "list_client_summaries": "ClientID ASC",
                        "list_project_payment_summaries": "ProjectID DESC",
                    }
                    self.assertIn(tie_breakers[method], sql)


if __name__ == "__main__":
    unittest.main()
