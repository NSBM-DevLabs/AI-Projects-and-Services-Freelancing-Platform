from werkzeug.security import check_password_hash, generate_password_hash

import db


VALID_PROFICIENCY_LEVELS = ("Beginner", "Intermediate", "Advanced", "Expert")
VALID_CLIENT_TYPES = ("Individual", "Organization")


def get_user_by_id(user_id):
    """Fetch an active or existing user with role and profile IDs."""
    return db.fetch_one(
        """
        SELECT
            u.UserID,
            u.RoleID,
            r.RoleName,
            u.FirstName,
            u.LastName,
            CONCAT(u.FirstName, N' ', u.LastName) AS FullName,
            u.Email,
            u.PhoneNumber,
            u.Country,
            u.ProfileImageURL,
            u.Status,
            u.LastLoginAt,
            f.FreelancerID,
            c.ClientID
        FROM dbo.UserAccount AS u
        INNER JOIN dbo.Role AS r
            ON r.RoleID = u.RoleID
        LEFT JOIN dbo.Freelancer AS f
            ON f.UserID = u.UserID
        LEFT JOIN dbo.Client AS c
            ON c.UserID = u.UserID
        WHERE u.UserID = ?;
        """,
        user_id,
    )


def authenticate_user(email, password):
    """Verify credentials and active status, updating LastLoginAt on success."""
    normalized_email = email.strip().casefold()
    account = db.fetch_one(
        """
        SELECT
            u.UserID,
            u.PasswordHash,
            u.Status,
            r.RoleName
        FROM dbo.UserAccount AS u
        INNER JOIN dbo.Role AS r
            ON r.RoleID = u.RoleID
        WHERE LOWER(u.Email) = ?;
        """,
        normalized_email,
    )

    if not account or not check_password_hash(account["PasswordHash"], password):
        return None, "Check your email and password and try again."

    if account["Status"] != "Active":
        return None, f"Your account is currently {account['Status'].lower()}. Contact an administrator."

    def record_login(cursor):
        cursor.execute(
            """
            DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
            UPDATE dbo.UserAccount
            SET
                LastLoginAt = @Now,
                UpdatedAt = @Now
            WHERE UserID = ?;
            """,
            account["UserID"],
        )

    db.run_transaction(record_login)
    return get_user_by_id(account["UserID"]), None


def register_user(
    role_name,
    first_name,
    last_name,
    email,
    password,
    country=None,
    phone_number=None,
    client_type="Individual",
    organization_name=None,
    industry=None,
    professional_title=None,
):
    """Create a UserAccount and its Freelancer or Client profile in one transaction."""
    if role_name not in ("Client", "Freelancer"):
        raise ValueError("Unsupported registration role.")

    normalized_email = email.strip().casefold()
    password_hash = generate_password_hash(password)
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
        clean_title = (
            professional_title.strip()
            if professional_title and professional_title.strip()
            else None
        )

    def insert_account(cursor):
        cursor.execute(
            "SELECT 1 FROM dbo.UserAccount WHERE LOWER(Email) = ?;",
            normalized_email,
        )
        if cursor.fetchone() is not None:
            raise db.DatabaseError("This email already has an account. Please log in.")

        cursor.execute(
            "SELECT RoleID FROM dbo.Role WHERE RoleName = ?;",
            role_name,
        )
        role_row = cursor.fetchone()
        if role_row is None:
            raise db.DatabaseError("Account role is not configured in the database.")
        role_id = role_row[0]

        user_id = db.fetch_scalar(
            cursor,
            """
            SET NOCOUNT ON;
            DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
            INSERT INTO dbo.UserAccount (
                RoleID,
                FirstName,
                LastName,
                Email,
                PasswordHash,
                PhoneNumber,
                Country,
                Status,
                CreatedAt,
                UpdatedAt,
                LastLoginAt
            )
            VALUES (?, ?, ?, ?, ?, ?, ?, 'Active', @Now, @Now, @Now);
            SELECT CONVERT(INT, SCOPE_IDENTITY());
            """,
            role_id,
            first_name.strip(),
            last_name.strip(),
            normalized_email,
            password_hash,
            clean_phone,
            clean_country,
        )

        if role_name == "Freelancer":
            cursor.execute(
                """
                DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
                INSERT INTO dbo.Freelancer (
                    UserID,
                    ProfessionalTitle,
                    YearsOfExperience,
                    IsAvailable,
                    CreatedAt,
                    UpdatedAt
                )
                VALUES (?, ?, 0, 1, @Now, @Now);
                """,
                user_id,
                clean_title,
            )
        else:
            cursor.execute(
                """
                DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
                INSERT INTO dbo.Client (
                    UserID,
                    ClientType,
                    OrganizationName,
                    Industry,
                    CreatedAt,
                    UpdatedAt
                )
                VALUES (?, ?, ?, ?, @Now, @Now);
                """,
                user_id,
                client_type,
                clean_org,
                clean_industry,
            )

        return user_id

    new_user_id = db.run_transaction(insert_account)
    return get_user_by_id(new_user_id)


def get_freelancer_profile(freelancer_id):
    """Fetch public freelancer profile details including computed rating."""
    return db.fetch_one(
        """
        SELECT
            f.FreelancerID,
            f.UserID,
            u.FirstName,
            u.LastName,
            CONCAT(u.FirstName, N' ', u.LastName) AS FullName,
            u.Country,
            u.Status AS AccountStatus,
            f.ProfessionalTitle,
            f.Biography,
            f.YearsOfExperience,
            f.PortfolioURL,
            f.IsAvailable,
            dbo.fn_CalculateFreelancerRating(f.FreelancerID) AS AverageRating
        FROM dbo.Freelancer AS f
        INNER JOIN dbo.UserAccount AS u
            ON u.UserID = f.UserID
        WHERE f.FreelancerID = ?;
        """,
        freelancer_id,
    )


def list_freelancer_skills(freelancer_id):
    """List AI skills attached to a freelancer profile."""
    return db.fetch_all(
        """
        SELECT
            fs.SkillID,
            s.SkillName,
            c.CategoryName,
            fs.ProficiencyLevel,
            fs.YearsOfExperience
        FROM dbo.FreelancerSkill AS fs
        INNER JOIN dbo.AISkill AS s
            ON s.SkillID = fs.SkillID
        INNER JOIN dbo.AICategory AS c
            ON c.CategoryID = s.CategoryID
        WHERE fs.FreelancerID = ?
        ORDER BY c.CategoryName, s.SkillName;
        """,
        freelancer_id,
    )


def list_freelancer_reviews(freelancer_id):
    """List client reviews for completed assignments of a freelancer."""
    return db.fetch_all(
        """
        SELECT
            r.ReviewID,
            r.Rating,
            r.Comment,
            r.CreatedAt,
            p.Title AS ProjectTitle,
            CONCAT(cu.FirstName, N' ', cu.LastName) AS ReviewerName
        FROM dbo.Review AS r
        INNER JOIN dbo.Assignment AS a
            ON a.AssignmentID = r.AssignmentID
        INNER JOIN dbo.Project AS p
            ON p.ProjectID = a.ProjectID
        INNER JOIN dbo.Client AS c
            ON c.ClientID = p.ClientID
        INNER JOIN dbo.UserAccount AS cu
            ON cu.UserID = c.UserID
        WHERE a.FreelancerID = ?
            AND a.Status = 'Completed'
            AND r.ReviewerUserID = c.UserID
        ORDER BY r.CreatedAt DESC;
        """,
        freelancer_id,
    )


def update_freelancer_profile(
    user_id,
    freelancer_id,
    first_name,
    last_name,
    country,
    phone_number,
    professional_title,
    biography,
    years_of_experience,
    portfolio_url,
    is_available,
):
    """Update UserAccount and Freelancer profile fields in one transaction."""
    def save_profile(cursor):
        cursor.execute(
            """
            DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
            UPDATE dbo.UserAccount
            SET
                FirstName = ?,
                LastName = ?,
                Country = ?,
                PhoneNumber = ?,
                UpdatedAt = @Now
            WHERE UserID = ?;

            UPDATE dbo.Freelancer
            SET
                ProfessionalTitle = ?,
                Biography = ?,
                YearsOfExperience = ?,
                PortfolioURL = ?,
                IsAvailable = ?,
                UpdatedAt = @Now
            WHERE FreelancerID = ? AND UserID = ?;
            """,
            first_name.strip(),
            last_name.strip(),
            country.strip() or None,
            phone_number.strip() or None,
            user_id,
            professional_title.strip() or None,
            biography.strip() or None,
            years_of_experience,
            portfolio_url.strip() or None,
            1 if is_available else 0,
            freelancer_id,
            user_id,
        )

    db.run_transaction(save_profile)


def upsert_freelancer_skill(freelancer_id, skill_id, proficiency_level, years_of_experience):
    """Add or update a skill on a freelancer profile."""
    if proficiency_level not in VALID_PROFICIENCY_LEVELS:
        raise ValueError("Choose a valid proficiency level.")

    def save_skill(cursor):
        cursor.execute(
            """
            SELECT 1 FROM dbo.AISkill WHERE SkillID = ? AND IsActive = 1;
            """,
            skill_id,
        )
        if cursor.fetchone() is None:
            raise db.DatabaseError("Selected skill is not available.")

        cursor.execute(
            """
            IF EXISTS (
                SELECT 1
                FROM dbo.FreelancerSkill
                WHERE FreelancerID = ? AND SkillID = ?
            )
                UPDATE dbo.FreelancerSkill
                SET
                    ProficiencyLevel = ?,
                    YearsOfExperience = ?
                WHERE FreelancerID = ? AND SkillID = ?;
            ELSE
                INSERT INTO dbo.FreelancerSkill (
                    FreelancerID,
                    SkillID,
                    ProficiencyLevel,
                    YearsOfExperience,
                    AddedAt
                )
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
    """Remove a skill from a freelancer profile."""
    def delete_skill(cursor):
        cursor.execute(
            "DELETE FROM dbo.FreelancerSkill WHERE FreelancerID = ? AND SkillID = ?;",
            freelancer_id,
            skill_id,
        )

    db.run_transaction(delete_skill)


def get_client_profile(user_id):
    """Fetch a client's profile details."""
    return db.fetch_one(
        """
        SELECT
            c.ClientID,
            c.UserID,
            u.FirstName,
            u.LastName,
            u.Country,
            u.PhoneNumber,
            c.ClientType,
            c.OrganizationName,
            c.Industry,
            c.WebsiteURL,
            c.Description
        FROM dbo.Client AS c
        INNER JOIN dbo.UserAccount AS u
            ON u.UserID = c.UserID
        WHERE c.UserID = ?;
        """,
        user_id,
    )


def update_client_profile(
    user_id,
    client_id,
    first_name,
    last_name,
    country,
    phone_number,
    client_type,
    organization_name,
    industry,
    website_url,
    description,
):
    """Update UserAccount and Client profile fields in one transaction."""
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
            SET
                FirstName = ?,
                LastName = ?,
                Country = ?,
                PhoneNumber = ?,
                UpdatedAt = @Now
            WHERE UserID = ?;

            UPDATE dbo.Client
            SET
                ClientType = ?,
                OrganizationName = ?,
                Industry = ?,
                WebsiteURL = ?,
                Description = ?,
                UpdatedAt = @Now
            WHERE ClientID = ? AND UserID = ?;
            """,
            first_name.strip(),
            last_name.strip(),
            country.strip() or None,
            phone_number.strip() or None,
            user_id,
            client_type,
            clean_org,
            industry.strip() or None,
            website_url.strip() or None,
            description.strip() or None,
            client_id,
            user_id,
        )

    db.run_transaction(save_profile)
