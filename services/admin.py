import db


VALID_USER_STATUSES = ("Active", "Suspended", "Inactive")
VALID_DISPUTE_STATUSES = ("UnderReview", "Resolved", "Rejected")


def get_platform_analytics():
    """Fetch platform-wide metrics from dbo.vw_PlatformAnalytics."""
    return db.fetch_one("SELECT * FROM dbo.vw_PlatformAnalytics;")


def list_freelancer_summaries(limit=None, offset=0):
    """Fetch freelancer activity and revenue summaries."""
    return db.fetch_all(
        f"""
        SELECT *
        FROM dbo.vw_FreelancerProjectSummary
        ORDER BY NetEarnings DESC, CompletedProjects DESC, FreelancerName ASC, FreelancerID ASC
        {"OFFSET ? ROWS FETCH NEXT ? ROWS ONLY" if limit is not None else ""};
        """ , *([offset, limit] if limit is not None else [])
    )


def list_client_summaries(limit=None, offset=0):
    """Fetch client activity and spending summaries."""
    return db.fetch_all(
        f"""
        SELECT *
        FROM dbo.vw_ClientProjectSummary
        ORDER BY TotalSpending DESC, TotalProjects DESC, ClientName ASC, ClientID ASC
        {"OFFSET ? ROWS FETCH NEXT ? ROWS ONLY" if limit is not None else ""};
        """ , *([offset, limit] if limit is not None else [])
    )


def list_project_payment_summaries(limit=None, offset=0):
    """Fetch project payment and stage progress summaries."""
    return db.fetch_all(
        f"""
        SELECT *
        FROM dbo.vw_ProjectPaymentSummary
        ORDER BY ProjectID DESC
        {"OFFSET ? ROWS FETCH NEXT ? ROWS ONLY" if limit is not None else ""};
        """ , *([offset, limit] if limit is not None else [])
    )


def list_users(limit=None, offset=0):
    """List platform accounts with role details."""
    return db.fetch_all(
        f"""
        SELECT
            u.UserID,
            r.RoleName,
            u.FirstName,
            u.LastName,
            CONCAT(u.FirstName, N' ', u.LastName) AS FullName,
            u.Email,
            u.Country,
            u.Status,
            u.CreatedAt,
            u.LastLoginAt
        FROM dbo.UserAccount AS u
        INNER JOIN dbo.Role AS r
            ON r.RoleID = u.RoleID
        ORDER BY u.UserID ASC
        {"OFFSET ? ROWS FETCH NEXT ? ROWS ONLY" if limit is not None else ""};
        """ , *([offset, limit] if limit is not None else [])
    )


def _count_rows(sql):
    return db.fetch_one(sql)["TotalCount"]


def count_users():
    return _count_rows("SELECT COUNT_BIG(*) AS TotalCount FROM dbo.UserAccount;")


def count_freelancer_summaries():
    return _count_rows("SELECT COUNT_BIG(*) AS TotalCount FROM dbo.Freelancer;")


def count_client_summaries():
    return _count_rows("SELECT COUNT_BIG(*) AS TotalCount FROM dbo.Client;")


def count_project_payment_summaries():
    return _count_rows("SELECT COUNT_BIG(*) AS TotalCount FROM dbo.Project;")


def update_user_status(target_user_id, acting_admin_user_id, new_status):
    """Moderate a user account status without allowing self-deactivation."""
    if new_status not in VALID_USER_STATUSES:
        raise ValueError("Choose Active, Suspended, or Inactive.")
    if target_user_id == acting_admin_user_id:
        raise db.DatabaseError("You cannot change the status of your own administrator account.")

    def save_status(cursor):
        cursor.execute(
            """
            UPDATE dbo.UserAccount
            SET
                Status = ?,
                UpdatedAt = SYSUTCDATETIME()
            WHERE UserID = ?;
            """,
            new_status,
            target_user_id,
        )
        if cursor.rowcount == 0:
            raise db.DatabaseError("User account not found.")

    db.run_transaction(save_status)


def create_category(name, description=None):
    """Add a new AI category."""
    clean_desc = description.strip() if description and description.strip() else None

    def insert_category(cursor):
        cursor.execute(
            """
            DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
            INSERT INTO dbo.AICategory (
                CategoryName,
                Description,
                IsActive,
                CreatedAt,
                UpdatedAt
            )
            VALUES (?, ?, 1, @Now, @Now);
            """,
            name.strip(),
            clean_desc,
        )

    db.run_transaction(insert_category)


def toggle_category(category_id, is_active):
    """Activate or deactivate an AI category."""
    def save_category(cursor):
        cursor.execute(
            """
            UPDATE dbo.AICategory
            SET
                IsActive = ?,
                UpdatedAt = SYSUTCDATETIME()
            WHERE CategoryID = ?;
            """,
            1 if is_active else 0,
            category_id,
        )
        if cursor.rowcount == 0:
            raise db.DatabaseError("AI category not found.")

    db.run_transaction(save_category)


def create_skill(category_id, name, description=None):
    """Add a new AI skill under a category."""
    clean_desc = description.strip() if description and description.strip() else None

    def insert_skill(cursor):
        cursor.execute(
            "SELECT 1 FROM dbo.AICategory WHERE CategoryID = ?;",
            category_id,
        )
        if cursor.fetchone() is None:
            raise db.DatabaseError("Selected AI category does not exist.")

        cursor.execute(
            """
            INSERT INTO dbo.AISkill (
                CategoryID,
                SkillName,
                Description,
                IsActive,
                CreatedAt
            )
            VALUES (?, ?, ?, 1, SYSUTCDATETIME());
            """,
            category_id,
            name.strip(),
            clean_desc,
        )

    db.run_transaction(insert_skill)


def toggle_skill(skill_id, is_active):
    """Activate or deactivate an AI skill."""
    def save_skill(cursor):
        cursor.execute(
            """
            UPDATE dbo.AISkill
            SET IsActive = ?
            WHERE SkillID = ?;
            """,
            1 if is_active else 0,
            skill_id,
        )
        if cursor.rowcount == 0:
            raise db.DatabaseError("AI skill not found.")

    db.run_transaction(save_skill)


def admin_set_service_status(service_id, new_status):
    """Moderate any AI service listing status."""
    if new_status not in ("Active", "Inactive"):
        raise ValueError("Unsupported service status.")

    def save_service(cursor):
        cursor.execute(
            """
            UPDATE dbo.AIService
            SET
                Status = ?,
                UpdatedAt = SYSUTCDATETIME()
            WHERE ServiceID = ?;
            """,
            new_status,
            service_id,
        )
        if cursor.rowcount == 0:
            raise db.DatabaseError("AI service not found.")

    db.run_transaction(save_service)


def list_disputes(limit=None, offset=0):
    """List all platform disputes with project and participant names."""
    return db.fetch_all(
        f"""
        SELECT
            d.DisputeID,
            d.AssignmentID,
            a.ProjectID,
            p.Title AS ProjectTitle,
            d.Subject,
            d.Description,
            d.Status,
            d.ResolutionNotes,
            d.CreatedAt,
            d.ResolvedAt,
            CONCAT(ru.FirstName, N' ', ru.LastName) AS RaisedByName,
            CASE
                WHEN hu.UserID IS NOT NULL THEN CONCAT(hu.FirstName, N' ', hu.LastName)
            END AS HandledByName
        FROM dbo.Dispute AS d
        INNER JOIN dbo.Assignment AS a
            ON a.AssignmentID = d.AssignmentID
        INNER JOIN dbo.Project AS p
            ON p.ProjectID = a.ProjectID
        INNER JOIN dbo.UserAccount AS ru
            ON ru.UserID = d.RaisedByUserID
        LEFT JOIN dbo.UserAccount AS hu
            ON hu.UserID = d.HandledByUserID
        ORDER BY
            CASE d.Status
                WHEN 'Open' THEN 0
                WHEN 'UnderReview' THEN 1
                ELSE 2
            END,
            d.CreatedAt DESC,
            d.DisputeID DESC
        {"OFFSET ? ROWS FETCH NEXT ? ROWS ONLY" if limit is not None else ""};
        """ , *([offset, limit] if limit is not None else [])
    )


def count_disputes():
    return _count_rows("SELECT COUNT_BIG(*) AS TotalCount FROM dbo.Dispute;")


def update_dispute(dispute_id, admin_user_id, new_status, resolution_notes=None):
    """Update a dispute status and resolution notes as an administrator."""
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
            SET
                Status = ?,
                HandledByUserID = ?,
                ResolutionNotes = CASE
                    WHEN ? IS NOT NULL THEN ?
                    ELSE ResolutionNotes
                END,
                UpdatedAt = @Now,
                ResolvedAt = CASE
                    WHEN ? IN ('Resolved', 'Rejected') THEN @Now
                    ELSE NULL
                END
            WHERE DisputeID = ?
                AND Status IN ('Open', 'UnderReview');
            SELECT @@ROWCOUNT;
            """,
            new_status,
            admin_user_id,
            clean_notes,
            clean_notes,
            new_status,
            dispute_id,
        )
        if not updated:
            raise db.DatabaseError("Only open or under-review disputes can be updated.")

    db.run_transaction(save_dispute)


def list_refundable_payments(limit=None, offset=0):
    """List completed payments on active assignments eligible for admin refund."""
    return db.fetch_all(
        f"""
        SELECT
            py.PaymentID,
            py.AssignmentID,
            a.ProjectID,
            p.Title AS ProjectTitle,
            py.TransactionReference,
            py.Amount,
            py.PaymentMethod,
            py.Status AS PaymentStatus,
            py.PaidAt,
            a.Status AS AssignmentStatus,
            CONCAT(cu.FirstName, N' ', cu.LastName) AS ClientName
        FROM dbo.Payment AS py
        INNER JOIN dbo.Assignment AS a
            ON a.AssignmentID = py.AssignmentID
        INNER JOIN dbo.Project AS p
            ON p.ProjectID = a.ProjectID
        INNER JOIN dbo.Client AS c
            ON c.ClientID = p.ClientID
        INNER JOIN dbo.UserAccount AS cu
            ON cu.UserID = c.UserID
        WHERE py.Status = 'Completed'
            AND a.Status = 'Active'
        ORDER BY py.PaidAt DESC, py.PaymentID DESC
        {"OFFSET ? ROWS FETCH NEXT ? ROWS ONLY" if limit is not None else ""};
        """ , *([offset, limit] if limit is not None else [])
    )


def count_refundable_payments():
    return _count_rows(
        """
        SELECT COUNT_BIG(*) AS TotalCount
        FROM dbo.Payment AS py
        INNER JOIN dbo.Assignment AS a ON a.AssignmentID = py.AssignmentID
        WHERE py.Status = 'Completed' AND a.Status = 'Active';
        """
    )


def refund_payment(payment_id, administrator_user_id):
    """Refund a completed payment through dbo.usp_RefundPayment."""
    def run_refund(cursor):
        return db.fetch_proc_one(
            cursor,
            "EXEC dbo.usp_RefundPayment @PaymentID = ?, @AdministratorUserID = ?;",
            payment_id,
            administrator_user_id,
        )

    return db.run_transaction(run_refund)
