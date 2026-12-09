from contextlib import ExitStack
from datetime import datetime
from decimal import Decimal
import os
import re
import unittest
from unittest.mock import Mock, patch

from flask import g
from werkzeug.datastructures import MultiDict

import app
import db
import queries


class ValidationTests(unittest.TestCase):
    def test_money(self):
        for text in ('NaN', 'Infinity', '-Infinity', '0.001', '0', '-1', '1.005',
                     '10000000000.00', '1e3', '', '١٢'):
            with self.subTest(text=text), self.assertRaises(ValueError):
                app.parse_money(text, 'amount')
        for text in ('0.01', '20.45', '9999999999.99'):
            self.assertEqual(app.parse_money(text, 'amount'), Decimal(text))

    def test_urls(self):
        for text in ('javascript:alert(1)', 'data:text/html,test', 'https://',
                     '//example.com', 'https://example.com:65536', 'https://user@example.com',
                     'https://example.com\\test', 'https://example.com/\n'):
            with self.subTest(text=text):
                self.assertFalse(app.is_safe_url(text))
        self.assertTrue(app.is_safe_url('https://example.com/portfolio'))
        self.assertTrue(app.is_safe_url('http://example.com'))

    def test_invalid_requirements(self):
        for form in (MultiDict([('requirement_title', 'a'), ('requirement_title', 'b'), ('requirement_description', 'c')]),
                     MultiDict([('requirement_title', 'a'), ('requirement_description', '')])):
            with self.assertRaises(ValueError):
                app.read_requirements(form)

    def test_duplicate_skills(self):
        form = MultiDict([('skill_id', '1'), ('skill_id', '1'),
                          ('skill_proficiency', 'Beginner'), ('skill_proficiency', 'Expert')])
        with self.assertRaises(ValueError):
            app.read_skills(form)

    def test_valid_rows(self):
        form = MultiDict([('requirement_title', 'Scope'), ('requirement_description', 'Train model'),
                          ('requirement_mandatory', '0'), ('skill_id', '2'), ('skill_proficiency', 'Expert')])
        self.assertEqual(app.read_requirements(form), [{'title': 'Scope', 'description': 'Train model', 'is_mandatory': True}])
        self.assertEqual(app.read_skills(form), [{'skill_id': 2, 'minimum_proficiency': 'Expert', 'is_mandatory': False}])

    def test_local_and_hosted_config(self):
        with patch.dict(os.environ, {'SECRET_KEY': '', 'WEBSITE_SITE_NAME': '', 'APP_ENV': ''}):
            self.assertFalse(app.create_app().config['SESSION_COOKIE_SECURE'])
        with patch.dict(os.environ, {'SECRET_KEY': '', 'WEBSITE_SITE_NAME': 'test'}):
            with self.assertRaises(RuntimeError):
                app.create_app()
        with patch.dict(os.environ, {'SECRET_KEY': 'a'*64, 'WEBSITE_SITE_NAME': 'test'}):
            self.assertTrue(app.create_app().config['SESSION_COOKIE_SECURE'])


class RouteTests(unittest.TestCase):
    def setUp(self):
        self.app = app.create_app()
        self.app.config.update(TESTING=True, SECRET_KEY='test-secret')
        self.client = self.app.test_client()
        self.stack = ExitStack()
        self.addCleanup(self.stack.close)
        for name in dir(queries):
            if name.startswith('list_'):
                self.stack.enter_context(patch.object(queries, name, return_value=[]))
            elif name.startswith('count_'):
                self.stack.enter_context(patch.object(queries, name, return_value=0))
        self.stack.enter_context(patch.object(queries, 'list_categories', return_value=[{'CategoryID': 1, 'CategoryName': 'AI'}]))
        self.stack.enter_context(patch.object(queries, 'list_skills', return_value=[{'SkillID': 1, 'SkillName': 'ML', 'CategoryName': 'AI'}]))
        self.user = self.stack.enter_context(patch.object(queries, 'get_user_by_id'))
        self.sign_in()

    def sign_in(self, role=None):
        self.user.return_value = {'UserID': 1, 'Status': 'Active', 'RoleName': role, 'FullName': 'Test User',
                                  'FirstName': 'Test', 'LastName': 'User', 'FreelancerID': 1 if role == 'Freelancer' else None,
                                  'ClientID': 1 if role == 'Client' else None}
        with self.client.session_transaction() as session:
            session.clear()
            session['csrf_token'] = 'token'
            if role:
                session['user_id'] = 1

    def profile(self, **overrides):
        return dict({'FreelancerID': 1, 'UserID': 1, 'FirstName': 'Test', 'LastName': 'User', 'FullName': 'Test User',
                     'Country': 'LK', 'PhoneNumber': '0712345678', 'ProfessionalTitle': 'Developer', 'Biography': 'Bio',
                     'YearsOfExperience': 1, 'PortfolioURL': '', 'IsAvailable': True, 'AverageRating': None,
                     'AccountStatus': 'Active'}, **overrides)

    def service(self, **overrides):
        return dict({'ServiceID': 1, 'FreelancerID': 2, 'Title': 'Service', 'CategoryName': 'AI', 'Status': 'Active',
                     'FreelancerAccountStatus': 'Active', 'CategoryIsActive': True, 'FreelancerName': 'Test User',
                     'ProfessionalTitle': '', 'AverageRating': None, 'Description': 'Test', 'Price': Decimal('100'),
                     'DeliveryDays': 2}, **overrides)

    def project(self, **overrides):
        return dict({'ProjectID': 1, 'ClientID': 1, 'ClientUserID': 1, 'Title': 'Project', 'Description': 'Test',
                     'CategoryName': 'AI', 'ProjectType': 'Posted', 'Status': 'Open', 'Budget': Decimal('100'),
                     'ClientAccountStatus': 'Active', 'CategoryIsActive': True, 'ClientName': 'Test Client',
                     'Deadline': datetime(2030, 1, 1), 'AssignmentID': None, 'FreelancerID': None}, **overrides)

    def test_public_pages_and_csrf(self):
        for path in ('/', '/health', '/services', '/projects', '/login', '/signup/client', '/signup/freelancer'):
            self.assertEqual(self.client.get(path).status_code, 200, path)
        for data in ({}, {'csrf_token': 'é'}, {'csrf_token': 'wrong'}):
            self.assertEqual(self.client.post('/logout', data=data).status_code, 400)

    def test_role_restrictions(self):
        self.sign_in('Freelancer')
        self.assertEqual(self.client.get('/admin').status_code, 403)
        self.assertEqual(self.client.get('/manager').status_code, 403)
        self.assertEqual(self.client.get('/projects/new').status_code, 403)

    def test_phone_and_unsafe_url(self):
        self.sign_in('Freelancer')
        with patch.object(queries, 'get_freelancer_profile', return_value=self.profile()), \
             patch.object(queries, 'update_freelancer_profile') as update:
            response = self.client.get('/profile/edit')
            self.assertIn(b'value="0712345678"', response.data)
            data = {'csrf_token': 'token', 'first_name': 'Test', 'last_name': 'User', 'phone_number': '0712345678',
                    'years_of_experience': '1', 'biography': 'New Bio', 'portfolio_url': 'javascript:alert(1)'}
            self.assertEqual(self.client.post('/profile/edit', data=data).status_code, 200)
            update.assert_not_called()
            data['portfolio_url'] = 'https://example.com'
            self.assertEqual(self.client.post('/profile/edit', data=data).status_code, 302)
            self.assertEqual(update.call_args.kwargs['phone_number'], '0712345678')

    def test_stored_unsafe_url_and_suspension(self):
        with patch.object(queries, 'get_freelancer_profile', return_value=self.profile(PortfolioURL='javascript:alert(1)')):
            self.assertNotIn(b'href="javascript:', self.client.get('/freelancers/1').data)
        with patch.object(queries, 'get_freelancer_profile', return_value=self.profile(AccountStatus='Suspended')):
            self.assertEqual(self.client.get('/freelancers/1').status_code, 404)
            self.sign_in('Manager')
            self.assertEqual(self.client.get('/freelancers/1').status_code, 200)

    def test_ineligible_services(self):
        self.sign_in('Client')
        for service in (self.service(CategoryIsActive=False), self.service(FreelancerAccountStatus='Suspended')):
            with patch.object(queries, 'get_service', return_value=service), patch.object(queries, 'create_service_request') as create:
                self.assertEqual(self.client.get('/services/1').status_code, 404)
                self.assertEqual(self.client.post('/services/1', data={'csrf_token': 'token'}).status_code, 404)
                create.assert_not_called()

    def test_project_form_retains_values(self):
        self.sign_in('Client')
        data = MultiDict([('csrf_token', 'token'), ('title', 'Project'), ('description', 'Test'), ('category_id', '1'),
                          ('budget', '10'), ('deadline', '2000-01-01'), ('requirement_title', 'Important title'),
                          ('requirement_description', 'Important description'), ('skill_id', '1'), ('skill_proficiency', 'Expert')])
        with patch.object(queries, 'create_posted_project') as create:
            response = self.client.post('/projects/new', data=data)
            self.assertEqual(response.status_code, 200)
            self.assertIn(b'Important title', response.data)
            self.assertIn(b'Important description', response.data)
            self.assertIn(b'value="Expert" selected', response.data)
            create.assert_not_called()

    def test_failed_proposal_retains_values(self):
        self.sign_in('Freelancer')
        data = {'csrf_token': 'token', 'proposed_amount': '0',
                'estimated_delivery_days': '15', 'cover_letter': 'My detailed <approach>'}
        with patch.object(queries, 'get_project_detail', return_value=self.project()), \
             patch.object(queries, 'submit_proposal') as submit:
            response = self.client.post('/projects/1/proposals', data=data)
            self.assertEqual(response.status_code, 200)
            self.assertIn(b'value="0"', response.data)
            self.assertIn(b'value="15"', response.data)
            self.assertIn(b'My detailed &lt;approach&gt;</textarea>', response.data)
            submit.assert_not_called()
            data['proposed_amount'] = '100.50'
            submit.side_effect = db.DatabaseError('Submission failed')
            response = self.client.post('/projects/1/proposals', data=data)
            self.assertEqual(response.status_code, 200)
            self.assertIn(b'value="100.50"', response.data)
            self.assertIn(b'My detailed &lt;approach&gt;</textarea>', response.data)
            submit.side_effect = None
            response = self.client.post('/projects/1/proposals', data=data)
            self.assertEqual(response.status_code, 302)
            self.assertTrue(response.location.endswith('/projects/1'))

    def test_failed_proposal_to_closed_project_redirects(self):
        self.sign_in('Freelancer')
        with patch.object(queries, 'get_project_detail', return_value=self.project(Status='Assigned')), \
             patch.object(queries, 'submit_proposal', side_effect=db.DatabaseError('Project closed')):
            response = self.client.post('/projects/1/proposals', data={
                'csrf_token': 'token', 'cover_letter': 'Test', 'proposed_amount': '100',
                'estimated_delivery_days': '7'})
            self.assertEqual(response.status_code, 302)
            self.assertTrue(response.location.endswith('/dashboard'))

    def test_project_actions_follow_payment_rules(self):
        self.sign_in('Client')
        project = self.project(Status='Submitted', AssignmentID=1, FreelancerID=2,
                               FreelancerName='Test Freelancer', AssignmentStatus='Active',
                               AgreedAmount=Decimal('100'), AssignedFreelancerAccountStatus='Active')
        with patch.object(queries, 'get_project_detail', return_value=project), \
             patch.object(queries, 'get_project_payment_summary') as summary, \
             patch.object(queries, 'find_matching_freelancers', return_value=[]):
            for paid in (None, Decimal('0'), Decimal('50'), Decimal('100')):
                with self.subTest(paid=paid):
                    summary.return_value = None if paid is None else {
                        'AgreedAmount': Decimal('100'), 'TotalPaid': paid,
                        'OutstandingBalance': Decimal('100') - paid,
                        'PlatformCommission': paid * Decimal('0.1'), 'StageProgressPercent': 75}
                    response = self.client.get('/projects/1')
                    self.assertEqual(response.status_code, 200)
                    self.assertEqual(b'value="Completed"' in response.data, paid == Decimal('100'))
                    self.assertEqual(b'value="Cancelled"' in response.data, paid == Decimal('0'))
                    self.assertIn(b'Request revisions', response.data)
                    self.assertEqual(b'Record simulated payment' in response.data,
                                     paid is not None and paid < Decimal('100'))
            project.update(Status='InProgress')
            summary.return_value = {'AgreedAmount': Decimal('100'), 'TotalPaid': Decimal('0'),
                                    'OutstandingBalance': Decimal('100'), 'PlatformCommission': Decimal('0'),
                                    'StageProgressPercent': 50}
            response = self.client.get('/projects/1')
            self.assertNotIn(b'value="Completed"', response.data)
            self.assertNotIn(b'Request revisions', response.data)
            self.assertIn(b'value="Cancelled"', response.data)
            project.update(Status='Open', AssignmentID=None, FreelancerID=None)
            response = self.client.get('/projects/1')
            self.assertIn(b'Cancel open project', response.data)

    def test_ineligible_project_and_owner_access(self):
        self.sign_in('Freelancer')
        with patch.object(queries, 'get_project_detail', return_value=self.project(CategoryIsActive=False)):
            self.assertEqual(self.client.get('/projects/1').status_code, 403)
            self.sign_in('Client')
            self.assertEqual(self.client.get('/projects/1').status_code, 200)

    def test_service_request_money_validation(self):
        self.sign_in('Client')
        with patch.object(queries, 'get_service', return_value=self.service()), patch.object(queries, 'create_service_request') as create:
            response = self.client.post('/services/1', data={'csrf_token': 'token', 'requested_amount': 'NaN',
                                                            'requirements': 'Work', 'requested_delivery_days': '2'})
            self.assertEqual(response.status_code, 200)
            create.assert_not_called()

    def test_payment_reference_reused(self):
        self.sign_in('Client')
        with patch.object(queries, 'get_assignment_participants', return_value={'ClientUserID': 1, 'ProjectID': 1}), \
             patch.object(queries, 'record_payment', return_value={'IsReplay': False}) as pay:
            data = {'csrf_token': 'token', 'amount': '10', 'payment_method': 'Card', 'transaction_reference': 'SIM-1-example'}
            for _ in range(2):
                self.assertEqual(self.client.post('/assignments/1/pay', data=data).status_code, 302)
            self.assertEqual([c.kwargs['transaction_reference'] for c in pay.call_args_list], ['SIM-1-example']*2)
            data['transaction_reference'] = ''
            self.client.post('/assignments/1/pay', data=data)
            self.assertEqual(pay.call_count, 2)

    def test_admin_create_fields(self):
        self.sign_in('Administrator')
        with patch.object(queries, 'create_category') as category, patch.object(queries, 'create_skill') as skill:
            self.client.post('/admin/categories', data={'csrf_token': 'token', 'category_name': 'New category', 'description': 'D'})
            category.assert_called_once_with('New category', 'D')
            self.client.post('/admin/skills', data={'csrf_token': 'token', 'category_id': '1', 'skill_name': 'New skill', 'description': 'D'})
            skill.assert_called_once_with(1, 'New skill', 'D')

    def test_database_outage_preserves_session(self):
        self.sign_in('Client')
        self.user.side_effect = db.DatabaseError('Unavailable')
        self.assertEqual(self.client.get('/projects/new').status_code, 503)
        with self.client.session_transaction() as session:
            self.assertEqual(session['user_id'], 1)

    def test_matching_failure_message(self):
        self.sign_in('Client')
        with patch.object(queries, 'get_project_detail', return_value=self.project()), \
             patch.object(queries, 'find_matching_freelancers', side_effect=db.DatabaseError('Unavailable')):
            response = self.client.get('/projects/1')
            self.assertEqual(response.status_code, 200)
            self.assertIn(b'matching is temporarily unavailable', response.data.lower())


class DatabaseTests(unittest.TestCase):
    def test_phone_query(self):
        with patch.object(db, 'fetch_one') as fetch:
            queries.get_freelancer_profile(1)
            self.assertIn('u.PhoneNumber', fetch.call_args.args[0])

    def test_filters(self):
        self.assertIn('c.IsActive = 1', queries._open_project_filters()[0])
        self.assertIn('c.IsActive = 1', queries._service_filters()[0])

    def test_no_payment_reference_generation_on_post(self):
        with self.assertRaises(ValueError):
            queries.record_payment(1, 1, Decimal('1'), 'Card', '')

    def test_cursor_creation_failure_is_translated(self):
        class DriverError(Exception):
            pass

        driver = Mock(Error=DriverError, OperationalError=DriverError, InterfaceError=DriverError)
        for operation in (lambda: db.fetch_one('SELECT 1'), lambda: db.fetch_all('SELECT 1'),
                          lambda: db.run_transaction(Mock(), session_user_id=1)):
            with self.subTest(operation=operation), app.create_app().app_context(), patch.object(db, 'pyodbc', driver):
                connection = Mock()
                connection.cursor.side_effect = DriverError('cursor unavailable')
                g.db = connection
                with self.assertRaisesRegex(db.DatabaseError, 'Database connection is unavailable'):
                    operation()
                connection.commit.assert_not_called()
                connection.close.assert_called_once()
                self.assertNotIn('db', g)

    def test_read_cursor_close_failure_does_not_mask_error(self):
        with app.create_app().app_context():
            connection = Mock()
            g.db = connection
            cursor = connection.cursor.return_value
            cursor.execute.side_effect = db.DatabaseError('original read error')
            cursor.close.side_effect = RuntimeError('close failed')
            with self.assertRaisesRegex(db.DatabaseError, 'original read error'):
                db.fetch_one('SELECT 1')
            connection.close.assert_called_once()
            self.assertNotIn('db', g)

    def test_read_cursor_close_failure_preserves_result(self):
        with app.create_app().app_context():
            connection = Mock()
            g.db = connection
            cursor = connection.cursor.return_value
            cursor.description = [('Result',)]
            cursor.fetchall.return_value = [(1,)]
            cursor.close.side_effect = RuntimeError('close failed')
            self.assertEqual(db.fetch_all('SELECT 1'), [{'Result': 1}])
            connection.close.assert_called_once()
            self.assertNotIn('db', g)

    def test_transaction_cursor_close_failure_preserves_result(self):
        with app.create_app().app_context():
            connection = Mock()
            g.db = connection
            connection.cursor.return_value.close.side_effect = RuntimeError('close failed')
            self.assertEqual(db.run_transaction(Mock(return_value=42), session_user_id=1), 42)
            connection.commit.assert_called_once()
            connection.close.assert_called_once()
            self.assertNotIn('db', g)

    def test_transaction_cursor_close_failure_preserves_error(self):
        with app.create_app().app_context():
            connection = Mock()
            g.db = connection
            connection.cursor.return_value.close.side_effect = RuntimeError('close failed')
            with self.assertRaisesRegex(db.DatabaseError, 'original write error'):
                db.run_transaction(Mock(side_effect=db.DatabaseError('original write error')))
            connection.commit.assert_not_called()
            connection.close.assert_called_once()
            self.assertNotIn('db', g)

    def test_rollback_failure_discards_connection(self):
        with app.create_app().app_context():
            connection = Mock()
            g.db = connection
            connection.rollback.side_effect = RuntimeError('rollback failed')
            connection.close.side_effect = RuntimeError('close failed')
            with self.assertRaisesRegex(db.DatabaseError, 'original'):
                db.run_transaction(Mock(side_effect=db.DatabaseError('original')), session_user_id=1)
            connection.commit.assert_not_called()
            self.assertNotIn('db', g)

    def test_cleanup_preserves_error(self):
        with app.create_app().app_context():
            connection = Mock()
            g.db = connection
            connection.rollback.side_effect = RuntimeError('rollback failed')
            connection.close.side_effect = RuntimeError('close failed')
            db.close_db()
            self.assertNotIn('db', g)


if __name__ == '__main__':
    unittest.main()
