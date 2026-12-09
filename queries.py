from contextlib import closing

from werkzeug.security import check_password_hash, generate_password_hash

import db

VALID_PROFICIENCY_LEVELS = ("Beginner", "Intermediate", "Advanced", "Expert")
VALID_CLIENT_TYPES = ("Individual", "Organization")
VALID_PAYMENT_METHODS = ("Card", "BankTransfer", "DigitalWallet")
VALID_USER_STATUSES = ("Active", "Suspended", "Inactive")
VALID_DISPUTE_STATUSES = ("UnderReview", "Resolved", "Rejected")


# Auth and profiles

def get_user_by_id(user_id):
    return db.fetch_one(
        """
        SELECT u.UserID, u.RoleID, r.RoleName, u.FirstName, u.LastName,
               CONCAT(u.FirstName, N' ', u.LastName) AS FullName,
               u.Email, u.PhoneNumber, u.Country, u.ProfileImageURL,
               u.Status, u.LastLoginAt, f.FreelancerID, c.ClientID
        FROM dbo.UserAccount AS u
        INNER JOIN dbo.Role AS r ON r.RoleID = u.RoleID
        LEFT JOIN dbo.Freelancer AS f ON f.UserID = u.UserID
        LEFT JOIN dbo.Client AS c ON c.UserID = u.UserID
        WHERE u.UserID = ?;
        """,
        user_id,
    )


def authenticate_user(email, password):
    clean_email = email.strip().casefold()
    account = db.fetch_one(
        """
        SELECT u.UserID, u.PasswordHash, u.Status, r.RoleName
        FROM dbo.UserAccount AS u
        INNER JOIN dbo.Role AS r ON r.RoleID = u.RoleID
        WHERE LOWER(u.Email) = ?;
        """,
        clean_email,
    )
    if not account or not check_password_hash(account["PasswordHash"], password):
        return None, "Check your email and password and try again."
    if account["Status"] != "Active":
        return None, f"Your account is currently {account['Status'].lower()}. Contact an administrator."

    def record_login(cursor):
        cursor.execute(
            "UPDATE dbo.UserAccount SET LastLoginAt = SYSUTCDATETIME(), UpdatedAt = SYSUTCDATETIME() WHERE UserID = ?;",
            account["UserID"],
        )

    db.run_transaction(record_login)
    return get_user_by_id(account["UserID"]), None


def register_user(
    role_name, first_name, last_name, email, password,
    country=None, phone_number=None, client_type="Individual",
    organization_name=None, industry=None, professional_title=None,
):
    if role_name not in ("Client", "Freelancer"):
        raise ValueError("Unsupported registration role.")

    clean_email = email.strip().casefold()
    pw_hash = generate_password_hash(password)
    clean_country = country.strip() if country and country.strip() else None
    clean_phone = phone_number.strip() if phone_number and phone_number.strip() else None

    if role_name == "Client":
        if client_type not in VALID_CLIENT_TYPES:
            raise ValueError("Choose Individual or Organization for client type.")
        clean_org = organization_name.strip() if organization_name and organization_name.strip() else None
        if client_type == "Organization" and not clean_org:
            raise ValueError("Organization name is required for organization accounts.")
        clean_industry = industry.strip() if industry and industry.strip() else None
    else:
        clean_title = professional_title.strip() if professional_title and professional_title.strip() else None

    def insert_account(cursor):
        cursor.execute("SELECT 1 FROM dbo.UserAccount WHERE LOWER(Email) = ?;", clean_email)
        if cursor.fetchone() is not None:
            raise db.DatabaseError("This email already has an account. Please log in.")
        cursor.execute("SELECT RoleID FROM dbo.Role WHERE RoleName = ?;", role_name)
        role_row = cursor.fetchone()
        if role_row is None:
            raise db.DatabaseError("Account role is not configured in the database.")

        user_id = db.fetch_scalar(
            cursor,
            """
            SET NOCOUNT ON;
            DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
            INSERT INTO dbo.UserAccount (
                RoleID, FirstName, LastName, Email, PasswordHash,
                PhoneNumber, Country, Status, CreatedAt, UpdatedAt, LastLoginAt
            )
            VALUES (?, ?, ?, ?, ?, ?, ?, 'Active', @Now, @Now, @Now);
            SELECT CONVERT(INT, SCOPE_IDENTITY());
            """,
            role_row[0], first_name.strip(), last_name.strip(), clean_email, pw_hash, clean_phone, clean_country,
        )

        if role_name == "Freelancer":
            cursor.execute(
                "INSERT INTO dbo.Freelancer (UserID, ProfessionalTitle, YearsOfExperience, IsAvailable, CreatedAt, UpdatedAt) "
                "VALUES (?, ?, 0, 1, SYSUTCDATETIME(), SYSUTCDATETIME());",
                user_id, clean_title,
            )
        else:
            cursor.execute(
                "INSERT INTO dbo.Client (UserID, ClientType, OrganizationName, Industry, CreatedAt, UpdatedAt) "
                "VALUES (?, ?, ?, ?, SYSUTCDATETIME(), SYSUTCDATETIME());",
                user_id, client_type, clean_org, clean_industry,
            )
        return user_id

    return get_user_by_id(db.run_transaction(insert_account))


def get_freelancer_profile(freelancer_id):
    return db.fetch_one(
        """
        SELECT f.FreelancerID, f.UserID, u.FirstName, u.LastName,
               CONCAT(u.FirstName, N' ', u.LastName) AS FullName,
               u.Country, u.PhoneNumber, u.Status AS AccountStatus, f.ProfessionalTitle,
               f.Biography, f.YearsOfExperience, f.PortfolioURL, f.IsAvailable,
               dbo.fn_CalculateFreelancerRating(f.FreelancerID) AS AverageRating
        FROM dbo.Freelancer AS f
        INNER JOIN dbo.UserAccount AS u ON u.UserID = f.UserID
        WHERE f.FreelancerID = ?;
        """,
        freelancer_id,
    )


def list_freelancer_skills(freelancer_id):
    return db.fetch_all(
        """
        SELECT fs.SkillID, s.SkillName, c.CategoryName, fs.ProficiencyLevel, fs.YearsOfExperience
        FROM dbo.FreelancerSkill AS fs
        INNER JOIN dbo.AISkill AS s ON s.SkillID = fs.SkillID
        INNER JOIN dbo.AICategory AS c ON c.CategoryID = s.CategoryID
        WHERE fs.FreelancerID = ?
        ORDER BY c.CategoryName, s.SkillName;
        """,
        freelancer_id,
    )


def list_freelancer_reviews(freelancer_id):
    return db.fetch_all(
        """
        SELECT r.ReviewID, r.Rating, r.Comment, r.CreatedAt, p.Title AS ProjectTitle,
               CONCAT(cu.FirstName, N' ', cu.LastName) AS ReviewerName
        FROM dbo.Review AS r
        INNER JOIN dbo.Assignment AS a ON a.AssignmentID = r.AssignmentID
        INNER JOIN dbo.Project AS p ON p.ProjectID = a.ProjectID
        INNER JOIN dbo.Client AS c ON c.ClientID = p.ClientID
        INNER JOIN dbo.UserAccount AS cu ON cu.UserID = c.UserID
        WHERE a.FreelancerID = ? AND a.Status = 'Completed' AND r.ReviewerUserID = c.UserID
        ORDER BY r.CreatedAt DESC;
        """,
        freelancer_id,
    )


def update_freelancer_profile(user_id, freelancer_id, first_name, last_name, country, phone_number,
                              professional_title, biography, years_of_experience, portfolio_url, is_available):
    def save_profile(cursor):
        cursor.execute(
            """
            DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
            UPDATE dbo.UserAccount
            SET FirstName = ?, LastName = ?, Country = ?, PhoneNumber = ?, UpdatedAt = @Now
            WHERE UserID = ?;
            UPDATE dbo.Freelancer
            SET ProfessionalTitle = ?, Biography = ?, YearsOfExperience = ?,
                PortfolioURL = ?, IsAvailable = ?, UpdatedAt = @Now
            WHERE FreelancerID = ? AND UserID = ?;
            """,
            first_name.strip(), last_name.strip(), country.strip() or None, phone_number.strip() or None, user_id,
            professional_title.strip() or None, biography.strip() or None, years_of_experience,
            portfolio_url.strip() or None, 1 if is_available else 0, freelancer_id, user_id,
        )

    db.run_transaction(save_profile)


def upsert_freelancer_skill(freelancer_id, skill_id, proficiency_level, years_of_experience):
    if proficiency_level not in VALID_PROFICIENCY_LEVELS:
        raise ValueError("Choose a valid proficiency level.")

    def save_skill(cursor):
        cursor.execute("SELECT 1 FROM dbo.AISkill AS s INNER JOIN dbo.AICategory AS c ON c.CategoryID = s.CategoryID "
        "WHERE s.SkillID = ? AND s.IsActive = 1 AND c.IsActive = 1;", skill_id)
        if cursor.fetchone() is None:
            raise db.DatabaseError("Selected skill is not available.")

        cursor.execute(
            """
            IF EXISTS (SELECT 1 FROM dbo.FreelancerSkill WHERE FreelancerID = ? AND SkillID = ?)
                UPDATE dbo.FreelancerSkill
                SET ProficiencyLevel = ?, YearsOfExperience = ?
                WHERE FreelancerID = ? AND SkillID = ?;
            ELSE
                INSERT INTO dbo.FreelancerSkill (FreelancerID, SkillID, ProficiencyLevel, YearsOfExperience, AddedAt)
                VALUES (?, ?, ?, ?, SYSUTCDATETIME());
            """,
            freelancer_id,
            skill_id,
            proficiency_level,
            years_of_experience,
            freelancer_id,
            skill_id,
            freelancer_id,
            skill_id,
            proficiency_level,
            years_of_experience,
        )

    db.run_transaction(save_skill)


def remove_freelancer_skill(freelancer_id, skill_id):
    db.run_transaction(
        lambda c: c.execute("DELETE FROM dbo.FreelancerSkill WHERE FreelancerID = ? AND SkillID = ?;", freelancer_id, skill_id)
    )


def get_client_profile(user_id):
    return db.fetch_one(
        """
        SELECT c.ClientID, c.UserID, u.FirstName, u.LastName, u.Country, u.PhoneNumber,
               c.ClientType, c.OrganizationName, c.Industry, c.WebsiteURL, c.Description
        FROM dbo.Client AS c
        INNER JOIN dbo.UserAccount AS u ON u.UserID = c.UserID
        WHERE c.UserID = ?;
        """,
        user_id,
    )


def update_client_profile(user_id, client_id, first_name, last_name, country, phone_number,
                          client_type, organization_name, industry, website_url, description):
    if client_type not in VALID_CLIENT_TYPES:
        raise ValueError("Choose Individual or Organization for client type.")
    clean_org = organization_name.strip() if organization_name and organization_name.strip() else None
    if client_type == "Organization" and not clean_org:
        raise ValueError("Organization name is required for organization accounts.")

    def save_profile(cursor):
        cursor.execute(
            """
            DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
            UPDATE dbo.UserAccount
            SET FirstName = ?, LastName = ?, Country = ?, PhoneNumber = ?, UpdatedAt = @Now
            WHERE UserID = ?;
            UPDATE dbo.Client
            SET ClientType = ?, OrganizationName = ?, Industry = ?, WebsiteURL = ?, Description = ?, UpdatedAt = @Now
            WHERE ClientID = ? AND UserID = ?;
            """,
            first_name.strip(), last_name.strip(), country.strip() or None, phone_number.strip() or None, user_id,
            client_type, clean_org, industry.strip() or None, website_url.strip() or None, description.strip() or None,
            client_id, user_id,
        )

    db.run_transaction(save_profile)


# Catalog and services

def list_categories(active_only=True, limit=None, offset=0):
    where = "WHERE IsActive = 1" if active_only else ""
    page = "OFFSET ? ROWS FETCH NEXT ? ROWS ONLY" if limit is not None else ""
    params = [offset, limit] if limit is not None else []
    return db.fetch_all(
        f"SELECT CategoryID, CategoryName, Description, IsActive FROM dbo.AICategory {where} ORDER BY CategoryName, CategoryID {page};",
        *params,
    )


def count_categories(active_only=True):
    where = "WHERE IsActive = 1" if active_only else ""
    return db.fetch_one(f"SELECT COUNT_BIG(*) AS TotalCount FROM dbo.AICategory {where};")["TotalCount"]


def list_skills(active_only=True, limit=None, offset=0):
    where = "WHERE s.IsActive = 1 AND c.IsActive = 1" if active_only else ""
    page = "OFFSET ? ROWS FETCH NEXT ? ROWS ONLY" if limit is not None else ""
    params = [offset, limit] if limit is not None else []
    return db.fetch_all(
        f"""
        SELECT s.SkillID, s.CategoryID, c.CategoryName, s.SkillName, s.Description, s.IsActive
        FROM dbo.AISkill AS s
        INNER JOIN dbo.AICategory AS c ON c.CategoryID = s.CategoryID
        {where}
        ORDER BY c.CategoryName, s.SkillName, s.SkillID
        {page};
        """,
        *params,
    )


def count_skills(active_only=True):
    where = "WHERE s.IsActive = 1 AND c.IsActive = 1" if active_only else ""
    return db.fetch_one(
        f"SELECT COUNT_BIG(*) AS TotalCount FROM dbo.AISkill AS s INNER JOIN dbo.AICategory AS c ON c.CategoryID = s.CategoryID {where};"
    )["TotalCount"]


def _service_filters(category_id=None, search=None, freelancer_id=None, active_only=True):
    conds, params = [], []
    if active_only:
        conds.extend(["s.Status = 'Active'", "u.Status = 'Active'", "c.IsActive = 1"])
    if category_id is not None:
        conds.append("s.CategoryID = ?")
        params.append(category_id)
    if freelancer_id is not None:
        conds.append("s.FreelancerID = ?")
        params.append(freelancer_id)
    if search:
        like = f"%{search.strip()}%"
        conds.append("(s.Title LIKE ? OR s.Description LIKE ? OR c.CategoryName LIKE ?)")
        params.extend([like, like, like])
    return (f"WHERE {' AND '.join(conds)}" if conds else ""), params


def list_services(category_id=None, search=None, freelancer_id=None, active_only=True, limit=None, offset=0):
    where, params = _service_filters(category_id, search, freelancer_id, active_only)
    page = "OFFSET ? ROWS FETCH NEXT ? ROWS ONLY" if limit is not None else ""
    if limit is not None:
        params.extend([offset, limit])
    return db.fetch_all(
        f"""
        SELECT s.ServiceID, s.FreelancerID, s.CategoryID, c.CategoryName,
               s.Title, s.Description, s.Price, s.DeliveryDays, s.ImageURL,
               s.Status, s.CreatedAt,
               CONCAT(u.FirstName, N' ', u.LastName) AS FreelancerName,
               f.ProfessionalTitle, f.IsAvailable,
               dbo.fn_CalculateFreelancerRating(f.FreelancerID) AS AverageRating
        FROM dbo.AIService AS s
        INNER JOIN dbo.Freelancer AS f ON f.FreelancerID = s.FreelancerID
        INNER JOIN dbo.UserAccount AS u ON u.UserID = f.UserID
        INNER JOIN dbo.AICategory AS c ON c.CategoryID = s.CategoryID
        {where}
        ORDER BY s.CreatedAt DESC, s.ServiceID DESC
        {page};
        """,
        *params,
    )


def count_services(category_id=None, search=None, freelancer_id=None, active_only=True):
    where, params = _service_filters(category_id, search, freelancer_id, active_only)
    return db.fetch_one(
        f"""
        SELECT COUNT_BIG(*) AS TotalCount
        FROM dbo.AIService AS s
        INNER JOIN dbo.Freelancer AS f ON f.FreelancerID = s.FreelancerID
        INNER JOIN dbo.UserAccount AS u ON u.UserID = f.UserID
        INNER JOIN dbo.AICategory AS c ON c.CategoryID = s.CategoryID
        {where};
        """,
        *params,
    )["TotalCount"]


def get_service(service_id):
    return db.fetch_one(
        """
        SELECT s.ServiceID, s.FreelancerID, f.UserID AS FreelancerUserID,
               s.CategoryID, c.CategoryName, c.IsActive AS CategoryIsActive, s.Title, s.Description,
               s.Price, s.DeliveryDays, s.ImageURL, s.Status, s.CreatedAt,
               CONCAT(u.FirstName, N' ', u.LastName) AS FreelancerName,
               u.Status AS FreelancerAccountStatus, f.ProfessionalTitle, f.IsAvailable,
               dbo.fn_CalculateFreelancerRating(f.FreelancerID) AS AverageRating
        FROM dbo.AIService AS s
        INNER JOIN dbo.Freelancer AS f ON f.FreelancerID = s.FreelancerID
        INNER JOIN dbo.UserAccount AS u ON u.UserID = f.UserID
        INNER JOIN dbo.AICategory AS c ON c.CategoryID = s.CategoryID
        WHERE s.ServiceID = ?;
        """,
        service_id,
    )


def create_service(freelancer_id, category_id, title, description, price, delivery_days):
    def insert_service(cursor):
        cursor.execute("SELECT 1 FROM dbo.AICategory WHERE CategoryID = ? AND IsActive = 1;", category_id)
        if cursor.fetchone() is None:
            raise db.DatabaseError("Selected AI category is not active.")
        return db.fetch_scalar(
            cursor,
            """
            SET NOCOUNT ON;
            DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
            INSERT INTO dbo.AIService (
                FreelancerID, CategoryID, Title, Description, Price,
                DeliveryDays, Status, CreatedAt, UpdatedAt
            )
            VALUES (?, ?, ?, ?, ?, ?, 'Active', @Now, @Now);
            SELECT CONVERT(INT, SCOPE_IDENTITY());
            """,
            freelancer_id,
            category_id,
            title.strip(),
            description.strip(),
            price,
            delivery_days,
        )

    return db.run_transaction(insert_service)


def update_service(service_id, freelancer_id, category_id, title, description, price, delivery_days):
    def save_service(cursor):
        cursor.execute("SELECT 1 FROM dbo.AICategory WHERE CategoryID = ? AND IsActive = 1;", category_id)
        if cursor.fetchone() is None:
            raise db.DatabaseError("Selected AI category is not active.")
        cursor.execute(
            """
            UPDATE dbo.AIService
            SET CategoryID = ?, Title = ?, Description = ?, Price = ?,
                DeliveryDays = ?, UpdatedAt = SYSUTCDATETIME()
            WHERE ServiceID = ? AND FreelancerID = ?;
            """,
            category_id,
            title.strip(),
            description.strip(),
            price,
            delivery_days,
            service_id,
            freelancer_id,
        )
        if cursor.rowcount == 0:
            raise db.DatabaseError("Service listing not found for this freelancer.")

    db.run_transaction(save_service)


def set_service_status(service_id, freelancer_id, new_status):
    if new_status not in ("Active", "Inactive"):
        raise ValueError("Unsupported service status.")

    def update_status(cursor):
        cursor.execute(
            "UPDATE dbo.AIService SET Status = ?, UpdatedAt = SYSUTCDATETIME() WHERE ServiceID = ? AND FreelancerID = ?;",
            new_status, service_id, freelancer_id,
        )
        if cursor.rowcount == 0:
            raise db.DatabaseError("Service listing not found for this freelancer.")

    db.run_transaction(update_status)


def create_service_request(client_id, service_id, requirements, requested_amount, requested_delivery_days):
    def insert_request(cursor):
        cursor.execute(
            """
            SELECT s.Status, u.Status, c.IsActive
            FROM dbo.AIService AS s WITH (HOLDLOCK)
            INNER JOIN dbo.Freelancer AS f ON f.FreelancerID = s.FreelancerID
            INNER JOIN dbo.UserAccount AS u WITH (HOLDLOCK) ON u.UserID = f.UserID
            INNER JOIN dbo.AICategory AS c WITH (HOLDLOCK) ON c.CategoryID = s.CategoryID
            WHERE s.ServiceID = ?;
            """,
            service_id,
        )
        row = cursor.fetchone()
        if row is None:
            raise db.DatabaseError("Service listing does not exist.")
        if row[0] != "Active" or row[1] != "Active" or not row[2]:
            raise db.DatabaseError("This service is not currently accepting requests.")

        return db.fetch_scalar(
            cursor,
            """
            SET NOCOUNT ON;
            DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
            INSERT INTO dbo.ServiceRequest (
                ClientID, ServiceID, Requirements, RequestedAmount,
                RequestedDeliveryDays, Status, RequestedAt, UpdatedAt, DecisionAt
            )
            VALUES (?, ?, ?, ?, ?, 'Pending', @Now, @Now, NULL);
            SELECT CONVERT(INT, SCOPE_IDENTITY());
            """,
            client_id,
            service_id,
            requirements.strip(),
            requested_amount,
            requested_delivery_days,
        )

    return db.run_transaction(insert_request)


def list_service_requests_for_freelancer(freelancer_id):
    return db.fetch_all(
        """
        SELECT sr.RequestID, sr.ServiceID, s.Title AS ServiceTitle,
               sr.Requirements, sr.RequestedAmount, sr.RequestedDeliveryDays,
               sr.Status, sr.RequestedAt, sr.DecisionAt,
               CONCAT(cu.FirstName, N' ', cu.LastName) AS ClientName,
               c.ClientType, c.OrganizationName, a.ProjectID,
               cu.Status AS ClientAccountStatus, s.Status AS ServiceStatus
        FROM dbo.ServiceRequest AS sr
        INNER JOIN dbo.AIService AS s ON s.ServiceID = sr.ServiceID
        INNER JOIN dbo.Client AS c ON c.ClientID = sr.ClientID
        INNER JOIN dbo.UserAccount AS cu ON cu.UserID = c.UserID
        LEFT JOIN dbo.Assignment AS a ON a.RequestID = sr.RequestID
        WHERE s.FreelancerID = ?
        ORDER BY sr.RequestedAt DESC, sr.RequestID DESC;
        """,
        freelancer_id,
    )


def list_service_requests_for_client(client_id):
    return db.fetch_all(
        """
        SELECT sr.RequestID, sr.ServiceID, s.Title AS ServiceTitle, s.FreelancerID,
               sr.Requirements, sr.RequestedAmount, sr.RequestedDeliveryDays,
               sr.Status, sr.RequestedAt, sr.DecisionAt,
               CONCAT(fu.FirstName, N' ', fu.LastName) AS FreelancerName, a.ProjectID,
               CASE WHEN s.Status = 'Active' AND fu.Status = 'Active' AND cat.IsActive = 1
                    THEN 1 ELSE 0 END AS IsPublic
        FROM dbo.ServiceRequest AS sr
        INNER JOIN dbo.AIService AS s ON s.ServiceID = sr.ServiceID
        INNER JOIN dbo.Freelancer AS f ON f.FreelancerID = s.FreelancerID
        INNER JOIN dbo.UserAccount AS fu ON fu.UserID = f.UserID
        INNER JOIN dbo.AICategory AS cat ON cat.CategoryID = s.CategoryID
        LEFT JOIN dbo.Assignment AS a ON a.RequestID = sr.RequestID
        WHERE sr.ClientID = ?
        ORDER BY sr.RequestedAt DESC, sr.RequestID DESC;
        """,
        client_id,
    )


def accept_service_request(request_id, freelancer_user_id):
    return db.run_transaction(
        lambda c: db.fetch_proc_one(
            c, "EXEC dbo.usp_AcceptServiceRequest @RequestID = ?, @FreelancerUserID = ?;", request_id, freelancer_user_id
        )
    )


def reject_service_request(request_id, freelancer_id):
    def run_reject(cursor):
        updated = db.fetch_scalar(
            cursor,
            """
            SET NOCOUNT ON;
            DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
            UPDATE sr SET sr.Status = 'Rejected', sr.DecisionAt = @Now, sr.UpdatedAt = @Now
            FROM dbo.ServiceRequest AS sr
            INNER JOIN dbo.AIService AS s ON s.ServiceID = sr.ServiceID
            WHERE sr.RequestID = ? AND s.FreelancerID = ? AND sr.Status = 'Pending';
            SELECT @@ROWCOUNT;
            """,
            request_id, freelancer_id,
        )
        if not updated:
            raise db.DatabaseError("Only pending requests for your services can be rejected.")

    db.run_transaction(run_reject)


def cancel_service_request(request_id, client_id):
    def run_cancel(cursor):
        updated = db.fetch_scalar(
            cursor,
            """
            SET NOCOUNT ON;
            DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
            UPDATE dbo.ServiceRequest SET Status = 'Cancelled', DecisionAt = @Now, UpdatedAt = @Now
            WHERE RequestID = ? AND ClientID = ? AND Status = 'Pending';
            SELECT @@ROWCOUNT;
            """,
            request_id, client_id,
        )
        if not updated:
            raise db.DatabaseError("Only your pending service requests can be cancelled.")

    db.run_transaction(run_cancel)


# Projects and proposals

def _open_project_filters(category_id=None, search=None):
    conds = ["p.ProjectType = 'Posted'", "p.Status = 'Open'", "cu.Status = 'Active'", "c.IsActive = 1"]
    params = []
    if category_id is not None:
        conds.append("p.CategoryID = ?")
        params.append(category_id)
    if search:
        like = f"%{search.strip()}%"
        conds.append("(p.Title LIKE ? OR p.Description LIKE ? OR c.CategoryName LIKE ?)")
        params.extend([like, like, like])
    return " AND ".join(conds), params


def list_open_projects(category_id=None, search=None, limit=None, offset=0):
    where, params = _open_project_filters(category_id, search)
    page = "OFFSET ? ROWS FETCH NEXT ? ROWS ONLY" if limit is not None else ""
    if limit is not None:
        params.extend([offset, limit])
    return db.fetch_all(
        f"""
        SELECT p.ProjectID, p.ClientID, p.CategoryID, c.CategoryName,
               p.Title, p.Description, p.Budget, p.Deadline, p.Status, p.CreatedAt,
               CONCAT(cu.FirstName, N' ', cu.LastName) AS ClientName,
               cl.ClientType, cl.OrganizationName,
               (SELECT COUNT(*) FROM dbo.Proposal AS pr WHERE pr.ProjectID = p.ProjectID) AS ProposalCount
        FROM dbo.Project AS p
        INNER JOIN dbo.Client AS cl ON cl.ClientID = p.ClientID
        INNER JOIN dbo.UserAccount AS cu ON cu.UserID = cl.UserID
        INNER JOIN dbo.AICategory AS c ON c.CategoryID = p.CategoryID
        WHERE {where}
        ORDER BY p.CreatedAt DESC, p.ProjectID DESC
        {page};
        """,
        *params,
    )


def count_open_projects(category_id=None, search=None):
    where, params = _open_project_filters(category_id, search)
    return db.fetch_one(
        f"""
        SELECT COUNT_BIG(*) AS TotalCount
        FROM dbo.Project AS p
        INNER JOIN dbo.Client AS cl ON cl.ClientID = p.ClientID
        INNER JOIN dbo.UserAccount AS cu ON cu.UserID = cl.UserID
        INNER JOIN dbo.AICategory AS c ON c.CategoryID = p.CategoryID
        WHERE {where};
        """,
        *params,
    )["TotalCount"]


def list_client_projects(client_id):
    return db.fetch_all(
        """
        SELECT vps.ProjectID, vps.ProjectTitle, vps.ProjectType, vps.ProjectStatus,
               vps.AssignmentID, vps.AssignmentStatus, vps.Budget, vps.AgreedAmount,
               vps.TotalPaid, vps.OutstandingBalance, vps.StageProgressPercent,
               p.Deadline, p.CreatedAt, c.CategoryName, f.FreelancerID,
               CASE WHEN fu.UserID IS NOT NULL THEN CONCAT(fu.FirstName, N' ', fu.LastName) END AS FreelancerName,
               (SELECT COUNT(*) FROM dbo.Proposal AS pr WHERE pr.ProjectID = p.ProjectID AND pr.Status = 'Pending') AS PendingProposals
        FROM dbo.vw_ProjectPaymentSummary AS vps
        INNER JOIN dbo.Project AS p ON p.ProjectID = vps.ProjectID
        INNER JOIN dbo.AICategory AS c ON c.CategoryID = p.CategoryID
        LEFT JOIN dbo.Freelancer AS f ON f.FreelancerID = vps.FreelancerID
        LEFT JOIN dbo.UserAccount AS fu ON fu.UserID = f.UserID
        WHERE vps.ClientID = ?
        ORDER BY p.CreatedAt DESC, p.ProjectID DESC;
        """,
        client_id,
    )


def list_freelancer_assignments(freelancer_id):
    return db.fetch_all(
        """
        SELECT vps.ProjectID, vps.ProjectTitle, vps.ProjectType, vps.ProjectStatus,
               vps.AssignmentID, vps.AssignmentStatus, vps.AgreedAmount, vps.TotalPaid,
               vps.FreelancerNetEarnings, vps.OutstandingBalance, vps.StageProgressPercent,
               a.AssignedAt, a.DueAt, a.CompletedAt, c.CategoryName,
               CONCAT(cu.FirstName, N' ', cu.LastName) AS ClientName, cl.OrganizationName
        FROM dbo.vw_ProjectPaymentSummary AS vps
        INNER JOIN dbo.Assignment AS a ON a.AssignmentID = vps.AssignmentID
        INNER JOIN dbo.Project AS p ON p.ProjectID = vps.ProjectID
        INNER JOIN dbo.AICategory AS c ON c.CategoryID = p.CategoryID
        INNER JOIN dbo.Client AS cl ON cl.ClientID = vps.ClientID
        INNER JOIN dbo.UserAccount AS cu ON cu.UserID = cl.UserID
        WHERE vps.FreelancerID = ?
        ORDER BY a.AssignedAt DESC, a.AssignmentID DESC;
        """,
        freelancer_id,
    )


def list_freelancer_proposals(freelancer_id):
    return db.fetch_all(
        """
        SELECT pr.ProposalID, pr.ProjectID, p.Title AS ProjectTitle, p.Status AS ProjectStatus,
               p.Budget AS ProjectBudget, pr.CoverLetter, pr.ProposedAmount,
               pr.EstimatedDeliveryDays, pr.Status, pr.SubmittedAt, pr.DecisionAt,
               CONCAT(cu.FirstName, N' ', cu.LastName) AS ClientName,
               CASE WHEN p.ProjectType = 'Posted' AND p.Status = 'Open'
                         AND cu.Status = 'Active' AND c.IsActive = 1
                    THEN 1 ELSE 0 END AS IsPublic,
               CASE WHEN a.AssignmentID IS NOT NULL THEN 1 ELSE 0 END AS IsAssigned
        FROM dbo.Proposal AS pr
        INNER JOIN dbo.Project AS p ON p.ProjectID = pr.ProjectID
        INNER JOIN dbo.Client AS cl ON cl.ClientID = p.ClientID
        INNER JOIN dbo.UserAccount AS cu ON cu.UserID = cl.UserID
        INNER JOIN dbo.AICategory AS c ON c.CategoryID = p.CategoryID
        LEFT JOIN dbo.Assignment AS a ON a.ProjectID = p.ProjectID AND a.FreelancerID = pr.FreelancerID
        WHERE pr.FreelancerID = ?
        ORDER BY pr.SubmittedAt DESC, pr.ProposalID DESC;
        """,
        freelancer_id,
    )


def get_project_detail(project_id):
    return db.fetch_one(
        """
        SELECT p.ProjectID, p.ClientID, cl.UserID AS ClientUserID, p.CategoryID, c.CategoryName,
               p.Title, p.Description, p.ProjectType, p.Budget, p.Deadline, p.Status,
               p.CreatedAt, p.UpdatedAt, cu.Status AS ClientAccountStatus,
               c.IsActive AS CategoryIsActive, fu.Status AS AssignedFreelancerAccountStatus,
               CONCAT(cu.FirstName, N' ', cu.LastName) AS ClientName,
               cl.ClientType, cl.OrganizationName, a.AssignmentID, a.FreelancerID,
               f.UserID AS FreelancerUserID,
               CASE WHEN fu.UserID IS NOT NULL THEN CONCAT(fu.FirstName, N' ', fu.LastName) END AS FreelancerName,
               a.AgreedAmount, a.AssignedAt, a.DueAt, a.CompletedAt,
               a.Status AS AssignmentStatus, a.ProposalID, a.RequestID
        FROM dbo.Project AS p
        INNER JOIN dbo.Client AS cl ON cl.ClientID = p.ClientID
        INNER JOIN dbo.UserAccount AS cu ON cu.UserID = cl.UserID
        INNER JOIN dbo.AICategory AS c ON c.CategoryID = p.CategoryID
        LEFT JOIN dbo.Assignment AS a ON a.ProjectID = p.ProjectID
        LEFT JOIN dbo.Freelancer AS f ON f.FreelancerID = a.FreelancerID
        LEFT JOIN dbo.UserAccount AS fu ON fu.UserID = f.UserID
        WHERE p.ProjectID = ?;
        """,
        project_id,
    )


def list_project_requirements(project_id):
    return db.fetch_all(
        "SELECT RequirementID, RequirementTitle, Description, IsMandatory FROM dbo.ProjectRequirement WHERE ProjectID = ? ORDER BY IsMandatory DESC, RequirementID ASC;",
        project_id,
    )


def list_project_skills(project_id):
    return db.fetch_all(
        """
        SELECT ps.SkillID, s.SkillName, c.CategoryName, ps.MinimumProficiency, ps.IsMandatory
        FROM dbo.ProjectSkill AS ps
        INNER JOIN dbo.AISkill AS s ON s.SkillID = ps.SkillID
        INNER JOIN dbo.AICategory AS c ON c.CategoryID = s.CategoryID
        WHERE ps.ProjectID = ?
        ORDER BY ps.IsMandatory DESC, s.SkillName ASC;
        """,
        project_id,
    )


def list_project_proposals(project_id):
    return db.fetch_all(
        """
        SELECT pr.ProposalID, pr.ProjectID, pr.FreelancerID, pr.CoverLetter,
               pr.ProposedAmount, pr.EstimatedDeliveryDays, pr.Status,
               pr.SubmittedAt, pr.DecisionAt,
               CONCAT(fu.FirstName, N' ', fu.LastName) AS FreelancerName,
               f.ProfessionalTitle, f.YearsOfExperience, fu.Status AS FreelancerAccountStatus,
               dbo.fn_CalculateFreelancerRating(f.FreelancerID) AS AverageRating
        FROM dbo.Proposal AS pr
        INNER JOIN dbo.Freelancer AS f ON f.FreelancerID = pr.FreelancerID
        INNER JOIN dbo.UserAccount AS fu ON fu.UserID = f.UserID
        WHERE pr.ProjectID = ?
        ORDER BY CASE pr.Status WHEN 'Accepted' THEN 0 WHEN 'Pending' THEN 1 ELSE 2 END,
                 pr.SubmittedAt DESC;
        """,
        project_id,
    )


def list_project_status_history(project_id):
    return db.fetch_all(
        """
        SELECT h.HistoryID, h.PreviousStatus, h.NewStatus, h.ChangedAt,
               CASE WHEN u.UserID IS NOT NULL THEN CONCAT(u.FirstName, N' ', u.LastName) END AS ChangedByName
        FROM dbo.ProjectStatusHistory AS h
        LEFT JOIN dbo.UserAccount AS u ON u.UserID = h.ChangedByUserID
        WHERE h.ProjectID = ?
        ORDER BY h.ChangedAt ASC, h.HistoryID ASC;
        """,
        project_id,
    )


def create_posted_project(
    client_id,
    acting_user_id,
    category_id,
    title,
    description,
    budget,
    deadline,
    requirements=None,
    skills=None,
):
    requirements = requirements or []
    skills = skills or []

    for skill in skills:
        if skill["minimum_proficiency"] not in VALID_PROFICIENCY_LEVELS:
            raise ValueError("Choose a valid minimum proficiency level.")

    def insert_project(cursor):
        cursor.execute("SELECT 1 FROM dbo.AICategory WHERE CategoryID = ? AND IsActive = 1;", category_id)
        if cursor.fetchone() is None:
            raise db.DatabaseError("Selected AI category is not active.")

        project_id = db.fetch_scalar(
            cursor,
            """
            SET NOCOUNT ON;
            DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
            IF ? <= @Now
                THROW 51901, 'Project deadline must be in the future.', 1;

            INSERT INTO dbo.Project (
                ClientID, CategoryID, Title, Description, ProjectType,
                Budget, Deadline, Status, CreatedAt, UpdatedAt
            )
            VALUES (?, ?, ?, ?, 'Posted', ?, ?, 'Open', @Now, @Now);
            SELECT CONVERT(INT, SCOPE_IDENTITY());
            """,
            deadline,
            client_id,
            category_id,
            title.strip(),
            description.strip(),
            budget,
            deadline,
        )

        for req in requirements:
            cursor.execute(
                """
                DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
                INSERT INTO dbo.ProjectRequirement (
                    ProjectID, RequirementTitle, Description, IsMandatory, CreatedAt, UpdatedAt
                )
                VALUES (?, ?, ?, ?, @Now, @Now);
                """,
                project_id,
                req["title"].strip(),
                req["description"].strip(),
                1 if req.get("is_mandatory", True) else 0,
            )

        seen_skills = set()
        for skill in skills:
            skill_id = skill["skill_id"]
            if skill_id in seen_skills:
                raise ValueError("Choose each required skill only once.")
            seen_skills.add(skill_id)
            cursor.execute("SELECT 1 FROM dbo.AISkill AS s INNER JOIN dbo.AICategory AS c ON c.CategoryID = s.CategoryID "
            "WHERE s.SkillID = ? AND s.IsActive = 1 AND c.IsActive = 1;", skill_id)
            if cursor.fetchone() is None:
                raise db.DatabaseError("One of the selected AI skills is not active.")
            cursor.execute(
                "INSERT INTO dbo.ProjectSkill (ProjectID, SkillID, MinimumProficiency, IsMandatory) VALUES (?, ?, ?, ?);",
                project_id,
                skill_id,
                skill["minimum_proficiency"],
                1 if skill.get("is_mandatory", True) else 0,
            )

        return project_id

    return db.run_transaction(insert_project, session_user_id=acting_user_id)


def find_matching_freelancers(project_id):
    conn = db.get_db_or_raise()
    with closing(conn.cursor()) as cursor:
        try:
            return db.fetch_proc_all(cursor, "EXEC dbo.usp_FindMatchingFreelancers @ProjectID = ?;", project_id)
        except Exception as exc:
            if db.is_db_error(exc):
                raise db.DatabaseError(db.format_db_error(exc))
            raise


def submit_proposal(project_id, freelancer_id, cover_letter, proposed_amount, estimated_delivery_days):
    def insert_proposal(cursor):
        cursor.execute(
            """
            SELECT p.ProjectType, p.Status, u.Status, c.IsActive
            FROM dbo.Project AS p WITH (UPDLOCK, HOLDLOCK)
            INNER JOIN dbo.Client AS cl ON cl.ClientID = p.ClientID
            INNER JOIN dbo.UserAccount AS u WITH (HOLDLOCK) ON u.UserID = cl.UserID
            INNER JOIN dbo.AICategory AS c WITH (HOLDLOCK) ON c.CategoryID = p.CategoryID
            WHERE p.ProjectID = ?;
            """,
            project_id,
        )
        project_row = cursor.fetchone()
        if project_row is None:
            raise db.DatabaseError("Project does not exist.")
        if project_row[0] != "Posted" or project_row[1] != "Open":
            raise db.DatabaseError("Proposals can only be submitted to Open posted projects.")
        if project_row[2] != "Active" or not project_row[3]:
            raise db.DatabaseError("This project is not currently accepting proposals.")

        cursor.execute(
            "SELECT 1 FROM dbo.Proposal WHERE ProjectID = ? AND FreelancerID = ?;",
            project_id,
            freelancer_id,
        )
        if cursor.fetchone() is not None:
            raise db.DatabaseError("You have already submitted a proposal for this project.")

        return db.fetch_scalar(
            cursor,
            """
            SET NOCOUNT ON;
            DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
            INSERT INTO dbo.Proposal (
                ProjectID, FreelancerID, CoverLetter, ProposedAmount,
                EstimatedDeliveryDays, Status, SubmittedAt, UpdatedAt, DecisionAt
            )
            VALUES (?, ?, ?, ?, ?, 'Pending', @Now, @Now, NULL);
            SELECT CONVERT(INT, SCOPE_IDENTITY());
            """,
            project_id,
            freelancer_id,
            cover_letter.strip(),
            proposed_amount,
            estimated_delivery_days,
        )

    return db.run_transaction(insert_proposal)


def accept_proposal(proposal_id, client_user_id):
    return db.run_transaction(
        lambda c: db.fetch_proc_one(
            c, "EXEC dbo.usp_AcceptProposal @ProposalID = ?, @ClientUserID = ?;", proposal_id, client_user_id
        )
    )


def reject_proposal(proposal_id, client_id):
    def run_reject(cursor):
        updated = db.fetch_scalar(
            cursor,
            """
            SET NOCOUNT ON;
            DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
            UPDATE pr SET pr.Status = 'Rejected', pr.DecisionAt = @Now, pr.UpdatedAt = @Now
            FROM dbo.Proposal AS pr
            INNER JOIN dbo.Project AS p ON p.ProjectID = pr.ProjectID
            WHERE pr.ProposalID = ? AND p.ClientID = ? AND p.Status = 'Open' AND pr.Status = 'Pending';
            SELECT @@ROWCOUNT;
            """,
            proposal_id, client_id,
        )
        if not updated:
            raise db.DatabaseError("Only pending proposals on your Open projects can be rejected.")

    db.run_transaction(run_reject)


def withdraw_proposal(proposal_id, freelancer_id):
    def run_withdraw(cursor):
        updated = db.fetch_scalar(
            cursor,
            """
            SET NOCOUNT ON;
            DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
            UPDATE dbo.Proposal SET Status = 'Withdrawn', DecisionAt = @Now, UpdatedAt = @Now
            WHERE ProposalID = ? AND FreelancerID = ? AND Status = 'Pending';
            SELECT @@ROWCOUNT;
            """,
            proposal_id, freelancer_id,
        )
        if not updated:
            raise db.DatabaseError("Only your pending proposals can be withdrawn.")

    db.run_transaction(run_withdraw)


# Assignments, payments, reviews, and disputes

def update_project_status(project_id, acting_user_id, new_status):
    return db.run_transaction(
        lambda c: db.fetch_proc_one(
            c, "EXEC dbo.usp_UpdateProjectStatus @ProjectID = ?, @ActingUserID = ?, @NewStatus = ?;",
            project_id, acting_user_id, new_status,
        )
    )


def get_project_payment_summary(project_id):
    return db.fetch_one("SELECT * FROM dbo.vw_ProjectPaymentSummary WHERE ProjectID = ?;", project_id)


def list_assignment_payments(assignment_id):
    return db.fetch_all(
        "SELECT PaymentID, AssignmentID, TransactionReference, Amount, PaymentMethod, Status, CreatedAt, PaidAt, RefundedAt "
        "FROM dbo.Payment WHERE AssignmentID = ? ORDER BY CreatedAt DESC, PaymentID DESC;",
        assignment_id,
    )


def record_payment(assignment_id, client_user_id, amount, payment_method, transaction_reference):
    if payment_method not in VALID_PAYMENT_METHODS:
        raise ValueError("Choose Card, BankTransfer, or DigitalWallet.")

    ref = (transaction_reference or "").strip()
    if not ref or len(ref.encode("utf-16-le")) // 2 > 100:
        raise ValueError("A valid transaction reference is required.")

    def run_payment(cursor):
        return db.fetch_proc_one(
            cursor,
            """
            EXEC dbo.usp_RecordPayment
                @AssignmentID = ?,
                @ClientUserID = ?,
                @Amount = ?,
                @PaymentMethod = ?,
                @TransactionReference = ?;
            """,
            assignment_id,
            client_user_id,
            amount,
            payment_method,
            ref,
        )

    return db.run_transaction(run_payment)


def get_assignment_participants(assignment_id):
    return db.fetch_one(
        """
        SELECT a.AssignmentID, a.ProjectID, a.Status AS AssignmentStatus,
               c.UserID AS ClientUserID, f.UserID AS FreelancerUserID
        FROM dbo.Assignment AS a
        INNER JOIN dbo.Project AS p ON p.ProjectID = a.ProjectID
        INNER JOIN dbo.Client AS c ON c.ClientID = p.ClientID
        INNER JOIN dbo.Freelancer AS f ON f.FreelancerID = a.FreelancerID
        WHERE a.AssignmentID = ?;
        """,
        assignment_id,
    )


def list_assignment_reviews(assignment_id):
    return db.fetch_all(
        """
        SELECT r.ReviewID, r.AssignmentID, r.ReviewerUserID, r.Rating, r.Comment, r.CreatedAt,
               CONCAT(u.FirstName, N' ', u.LastName) AS ReviewerName, rl.RoleName AS ReviewerRole
        FROM dbo.Review AS r
        INNER JOIN dbo.UserAccount AS u ON u.UserID = r.ReviewerUserID
        INNER JOIN dbo.Role AS rl ON rl.RoleID = u.RoleID
        WHERE r.AssignmentID = ?
        ORDER BY r.CreatedAt DESC;
        """,
        assignment_id,
    )


def submit_review(assignment_id, reviewer_user_id, rating, comment=None):
    if not 1 <= rating <= 5:
        raise ValueError("Rating must be between 1 and 5.")
    clean_comment = comment.strip() if comment and comment.strip() else None

    def insert_review(cursor):
        cursor.execute(
            """
            SELECT a.Status, c.UserID, f.UserID
            FROM dbo.Assignment AS a
            INNER JOIN dbo.Project AS p ON p.ProjectID = a.ProjectID
            INNER JOIN dbo.Client AS c ON c.ClientID = p.ClientID
            INNER JOIN dbo.Freelancer AS f ON f.FreelancerID = a.FreelancerID
            WHERE a.AssignmentID = ?;
            """,
            assignment_id,
        )
        row = cursor.fetchone()
        if row is None:
            raise db.DatabaseError("Assignment does not exist.")
        if row[0] != "Completed":
            raise db.DatabaseError("Reviews can only be submitted after the assignment is completed.")
        if reviewer_user_id not in (row[1], row[2]):
            raise db.DatabaseError("Only assignment participants can submit a review.")
        cursor.execute("SELECT 1 FROM dbo.Review WHERE AssignmentID = ? AND ReviewerUserID = ?;", assignment_id, reviewer_user_id)
        if cursor.fetchone() is not None:
            raise db.DatabaseError("You have already reviewed this assignment.")
        cursor.execute(
            "INSERT INTO dbo.Review (AssignmentID, ReviewerUserID, Rating, Comment, CreatedAt, UpdatedAt) "
            "VALUES (?, ?, ?, ?, SYSUTCDATETIME(), SYSUTCDATETIME());",
            assignment_id, reviewer_user_id, rating, clean_comment,
        )

    db.run_transaction(insert_review)


def list_assignment_disputes(assignment_id):
    return db.fetch_all(
        """
        SELECT d.DisputeID, d.AssignmentID, d.RaisedByUserID, d.HandledByUserID,
               d.Subject, d.Description, d.Status, d.ResolutionNotes, d.CreatedAt, d.ResolvedAt,
               CONCAT(ru.FirstName, N' ', ru.LastName) AS RaisedByName,
               CASE WHEN hu.UserID IS NOT NULL THEN CONCAT(hu.FirstName, N' ', hu.LastName) END AS HandledByName
        FROM dbo.Dispute AS d
        INNER JOIN dbo.UserAccount AS ru ON ru.UserID = d.RaisedByUserID
        LEFT JOIN dbo.UserAccount AS hu ON hu.UserID = d.HandledByUserID
        WHERE d.AssignmentID = ?
        ORDER BY d.CreatedAt DESC, d.DisputeID DESC;
        """,
        assignment_id,
    )


def create_dispute(assignment_id, raised_by_user_id, subject, description):
    def insert_dispute(cursor):
        cursor.execute(
            """
            SELECT c.UserID, f.UserID
            FROM dbo.Assignment AS a
            INNER JOIN dbo.Project AS p ON p.ProjectID = a.ProjectID
            INNER JOIN dbo.Client AS c ON c.ClientID = p.ClientID
            INNER JOIN dbo.Freelancer AS f ON f.FreelancerID = a.FreelancerID
            WHERE a.AssignmentID = ?;
            """,
            assignment_id,
        )
        row = cursor.fetchone()
        if row is None:
            raise db.DatabaseError("Assignment does not exist.")
        if raised_by_user_id not in (row[0], row[1]):
            raise db.DatabaseError("Only assignment participants can raise a dispute.")
        cursor.execute(
            """
            DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
            INSERT INTO dbo.Dispute (
                AssignmentID, RaisedByUserID, HandledByUserID, Subject, Description,
                Status, ResolutionNotes, CreatedAt, UpdatedAt, ResolvedAt
            )
            VALUES (?, ?, NULL, ?, ?, 'Open', NULL, @Now, @Now, NULL);
            """,
            assignment_id, raised_by_user_id, subject.strip(), description.strip(),
        )

    db.run_transaction(insert_dispute)


# Admin and manager reports

def get_platform_analytics():
    return db.fetch_one("SELECT * FROM dbo.vw_PlatformAnalytics;")


def list_monthly_trends():
    return db.fetch_all(
        """
        WITH Months AS (
            SELECT CAST(DATEADD(MONTH, DATEDIFF(MONTH, 0, SYSUTCDATETIME())
                                - n.MonthOffset, 0) AS date) AS MonthStart
            FROM (VALUES (0), (1), (2), (3), (4), (5),
                         (6), (7), (8), (9), (10), (11)) AS n(MonthOffset)
        )
        SELECT m.MonthStart,
               (SELECT COUNT_BIG(*) FROM dbo.Project AS p
                WHERE p.CreatedAt >= m.MonthStart
                  AND p.CreatedAt < DATEADD(MONTH, 1, m.MonthStart)) AS ProjectsCreated,
               (SELECT COALESCE(SUM(ROUND(py.Amount * 0.10, 2)), 0.00)
                FROM dbo.Payment AS py
                WHERE py.Status = 'Completed'
                  AND py.PaidAt >= m.MonthStart
                  AND py.PaidAt < DATEADD(MONTH, 1, m.MonthStart)) AS PlatformRevenue
        FROM Months AS m
        ORDER BY m.MonthStart;
        """
    )


def list_service_category_summaries():
    return db.fetch_all(
        """
        SELECT c.CategoryName, COUNT_BIG(s.ServiceID) AS TotalServices,
               COUNT_BIG(CASE WHEN s.Status = 'Active' THEN 1 END) AS ActiveServices
        FROM dbo.AICategory AS c
        LEFT JOIN dbo.AIService AS s ON s.CategoryID = c.CategoryID
        GROUP BY c.CategoryID, c.CategoryName
        ORDER BY c.CategoryName, c.CategoryID;
        """
    )


def list_freelancer_summaries(limit=None, offset=0):
    page = "OFFSET ? ROWS FETCH NEXT ? ROWS ONLY" if limit is not None else ""
    params = [offset, limit] if limit is not None else []
    return db.fetch_all(
        f"SELECT * FROM dbo.vw_FreelancerProjectSummary ORDER BY NetEarnings DESC, CompletedProjects DESC, FreelancerName ASC, FreelancerID ASC {page};",
        *params,
    )


def list_client_summaries(limit=None, offset=0):
    page = "OFFSET ? ROWS FETCH NEXT ? ROWS ONLY" if limit is not None else ""
    params = [offset, limit] if limit is not None else []
    return db.fetch_all(
        f"SELECT * FROM dbo.vw_ClientProjectSummary ORDER BY TotalSpending DESC, TotalProjects DESC, ClientName ASC, ClientID ASC {page};",
        *params,
    )


def list_project_payment_summaries(limit=None, offset=0):
    page = "OFFSET ? ROWS FETCH NEXT ? ROWS ONLY" if limit is not None else ""
    params = [offset, limit] if limit is not None else []
    return db.fetch_all(
        f"SELECT * FROM dbo.vw_ProjectPaymentSummary ORDER BY ProjectID DESC {page};",
        *params,
    )


def list_users(limit=None, offset=0):
    page = "OFFSET ? ROWS FETCH NEXT ? ROWS ONLY" if limit is not None else ""
    params = [offset, limit] if limit is not None else []
    return db.fetch_all(
        f"""
        SELECT u.UserID, r.RoleName, u.FirstName, u.LastName,
               CONCAT(u.FirstName, N' ', u.LastName) AS FullName,
               u.Email, u.Country, u.Status, u.CreatedAt, u.LastLoginAt
        FROM dbo.UserAccount AS u
        INNER JOIN dbo.Role AS r ON r.RoleID = u.RoleID
        ORDER BY u.UserID ASC
        {page};
        """,
        *params,
    )


def count_users():
    return db.fetch_one("SELECT COUNT_BIG(*) AS TotalCount FROM dbo.UserAccount;")["TotalCount"]


def count_freelancer_summaries():
    return db.fetch_one("SELECT COUNT_BIG(*) AS TotalCount FROM dbo.Freelancer;")["TotalCount"]


def count_client_summaries():
    return db.fetch_one("SELECT COUNT_BIG(*) AS TotalCount FROM dbo.Client;")["TotalCount"]


def count_project_payment_summaries():
    return db.fetch_one("SELECT COUNT_BIG(*) AS TotalCount FROM dbo.Project;")["TotalCount"]


def update_user_status(target_user_id, acting_admin_user_id, new_status):
    if new_status not in VALID_USER_STATUSES:
        raise ValueError("Choose Active, Suspended, or Inactive.")
    if target_user_id == acting_admin_user_id:
        raise db.DatabaseError("You cannot change the status of your own administrator account.")

    def save_status(cursor):
        cursor.execute("UPDATE dbo.UserAccount SET Status = ?, UpdatedAt = SYSUTCDATETIME() WHERE UserID = ?;", new_status, target_user_id)
        if cursor.rowcount == 0:
            raise db.DatabaseError("User account not found.")

    db.run_transaction(save_status)


def create_category(name, description=None):
    clean_desc = description.strip() if description and description.strip() else None
    db.run_transaction(
        lambda c: c.execute(
            "INSERT INTO dbo.AICategory (CategoryName, Description, IsActive, CreatedAt, UpdatedAt) "
            "VALUES (?, ?, 1, SYSUTCDATETIME(), SYSUTCDATETIME());",
            name.strip(), clean_desc,
        )
    )


def toggle_category(category_id, is_active):
    def save_category(cursor):
        cursor.execute("UPDATE dbo.AICategory SET IsActive = ?, UpdatedAt = SYSUTCDATETIME() WHERE CategoryID = ?;", 1 if is_active else 0, category_id)
        if cursor.rowcount == 0:
            raise db.DatabaseError("AI category not found.")

    db.run_transaction(save_category)


def create_skill(category_id, name, description=None):
    clean_desc = description.strip() if description and description.strip() else None

    def insert_skill(cursor):
        cursor.execute("SELECT 1 FROM dbo.AICategory WHERE CategoryID = ?;", category_id)
        if cursor.fetchone() is None:
            raise db.DatabaseError("Selected AI category does not exist.")
        cursor.execute(
            "INSERT INTO dbo.AISkill (CategoryID, SkillName, Description, IsActive, CreatedAt) VALUES (?, ?, ?, 1, SYSUTCDATETIME());",
            category_id, name.strip(), clean_desc,
        )

    db.run_transaction(insert_skill)


def toggle_skill(skill_id, is_active):
    def save_skill(cursor):
        cursor.execute("UPDATE dbo.AISkill SET IsActive = ? WHERE SkillID = ?;", 1 if is_active else 0, skill_id)
        if cursor.rowcount == 0:
            raise db.DatabaseError("AI skill not found.")

    db.run_transaction(save_skill)


def admin_set_service_status(service_id, new_status):
    if new_status not in ("Active", "Inactive"):
        raise ValueError("Unsupported service status.")

    def save_service(cursor):
        cursor.execute("UPDATE dbo.AIService SET Status = ?, UpdatedAt = SYSUTCDATETIME() WHERE ServiceID = ?;", new_status, service_id)
        if cursor.rowcount == 0:
            raise db.DatabaseError("AI service not found.")

    db.run_transaction(save_service)


def list_disputes(limit=None, offset=0):
    page = "OFFSET ? ROWS FETCH NEXT ? ROWS ONLY" if limit is not None else ""
    params = [offset, limit] if limit is not None else []
    return db.fetch_all(
        f"""
        SELECT d.DisputeID, d.AssignmentID, a.ProjectID, p.Title AS ProjectTitle,
               d.Subject, d.Description, d.Status, d.ResolutionNotes, d.CreatedAt, d.ResolvedAt,
               CONCAT(ru.FirstName, N' ', ru.LastName) AS RaisedByName,
               CASE WHEN hu.UserID IS NOT NULL THEN CONCAT(hu.FirstName, N' ', hu.LastName) END AS HandledByName
        FROM dbo.Dispute AS d
        INNER JOIN dbo.Assignment AS a ON a.AssignmentID = d.AssignmentID
        INNER JOIN dbo.Project AS p ON p.ProjectID = a.ProjectID
        INNER JOIN dbo.UserAccount AS ru ON ru.UserID = d.RaisedByUserID
        LEFT JOIN dbo.UserAccount AS hu ON hu.UserID = d.HandledByUserID
        ORDER BY CASE d.Status WHEN 'Open' THEN 0 WHEN 'UnderReview' THEN 1 ELSE 2 END, d.CreatedAt DESC, d.DisputeID DESC
        {page};
        """,
        *params,
    )


def count_disputes():
    return db.fetch_one("SELECT COUNT_BIG(*) AS TotalCount FROM dbo.Dispute;")["TotalCount"]


def update_dispute(dispute_id, admin_user_id, new_status, resolution_notes=None):
    if new_status not in VALID_DISPUTE_STATUSES:
        raise ValueError("Choose UnderReview, Resolved, or Rejected.")
    clean_notes = resolution_notes.strip() if resolution_notes and resolution_notes.strip() else None
    if new_status in ("Resolved", "Rejected") and not clean_notes:
        raise ValueError("Resolution notes are required when resolving or rejecting a dispute.")

    def save_dispute(cursor):
        updated = db.fetch_scalar(
            cursor,
            """
            SET NOCOUNT ON;
            DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
            UPDATE dbo.Dispute
            SET Status = ?, HandledByUserID = ?,
                ResolutionNotes = CASE WHEN ? IS NOT NULL THEN ? ELSE ResolutionNotes END,
                UpdatedAt = @Now,
                ResolvedAt = CASE WHEN ? IN ('Resolved', 'Rejected') THEN @Now ELSE NULL END
            WHERE DisputeID = ? AND Status IN ('Open', 'UnderReview');
            SELECT @@ROWCOUNT;
            """,
            new_status, admin_user_id, clean_notes, clean_notes, new_status, dispute_id,
        )
        if not updated:
            raise db.DatabaseError("Only open or under-review disputes can be updated.")

    db.run_transaction(save_dispute)


def list_refundable_payments(limit=None, offset=0):
    page = "OFFSET ? ROWS FETCH NEXT ? ROWS ONLY" if limit is not None else ""
    params = [offset, limit] if limit is not None else []
    return db.fetch_all(
        f"""
        SELECT py.PaymentID, py.AssignmentID, a.ProjectID, p.Title AS ProjectTitle,
               py.TransactionReference, py.Amount, py.PaymentMethod,
               py.Status AS PaymentStatus, py.PaidAt, a.Status AS AssignmentStatus,
               CONCAT(cu.FirstName, N' ', cu.LastName) AS ClientName
        FROM dbo.Payment AS py
        INNER JOIN dbo.Assignment AS a ON a.AssignmentID = py.AssignmentID
        INNER JOIN dbo.Project AS p ON p.ProjectID = a.ProjectID
        INNER JOIN dbo.Client AS c ON c.ClientID = p.ClientID
        INNER JOIN dbo.UserAccount AS cu ON cu.UserID = c.UserID
        WHERE py.Status = 'Completed' AND a.Status = 'Active'
        ORDER BY py.PaidAt DESC, py.PaymentID DESC
        {page};
        """,
        *params,
    )


def count_refundable_payments():
    return db.fetch_one(
        """
        SELECT COUNT_BIG(*) AS TotalCount
        FROM dbo.Payment AS py
        INNER JOIN dbo.Assignment AS a ON a.AssignmentID = py.AssignmentID
        WHERE py.Status = 'Completed' AND a.Status = 'Active';
        """
    )["TotalCount"]


def refund_payment(payment_id, administrator_user_id):
    return db.run_transaction(
        lambda c: db.fetch_proc_one(
            c, "EXEC dbo.usp_RefundPayment @PaymentID = ?, @AdministratorUserID = ?;", payment_id, administrator_user_id
        )
    )
