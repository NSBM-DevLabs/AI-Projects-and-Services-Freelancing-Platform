import secrets

import db


VALID_PAYMENT_METHODS = ("Card", "BankTransfer", "DigitalWallet")


def update_project_status(project_id, acting_user_id, new_status):
    """Transition a project status via dbo.usp_UpdateProjectStatus."""
    def run_update(cursor):
        return db.fetch_proc_one(
            cursor,
            "EXEC dbo.usp_UpdateProjectStatus @ProjectID = ?, @ActingUserID = ?, @NewStatus = ?;",
            project_id,
            acting_user_id,
            new_status,
        )

    return db.run_transaction(run_update)


def get_project_payment_summary(project_id):
    """Fetch financial totals and stage progress from dbo.vw_ProjectPaymentSummary."""
    return db.fetch_one(
        """
        SELECT
            ProjectID,
            ProjectTitle,
            ProjectType,
            ProjectStatus,
            AssignmentID,
            AssignmentStatus,
            ClientID,
            FreelancerID,
            Budget,
            AgreedAmount,
            TotalPaid,
            PendingAmount,
            RefundedAmount,
            OutstandingBalance,
            PlatformCommission,
            FreelancerNetEarnings,
            StageProgressPercent,
            PaymentProgressPercent
        FROM dbo.vw_ProjectPaymentSummary
        WHERE ProjectID = ?;
        """,
        project_id,
    )


def list_assignment_payments(assignment_id):
    """List simulated payment records for an assignment."""
    return db.fetch_all(
        """
        SELECT
            PaymentID,
            AssignmentID,
            TransactionReference,
            Amount,
            PaymentMethod,
            Status,
            CreatedAt,
            PaidAt,
            RefundedAt
        FROM dbo.Payment
        WHERE AssignmentID = ?
        ORDER BY CreatedAt DESC, PaymentID DESC;
        """,
        assignment_id,
    )


def record_payment(assignment_id, client_user_id, amount, payment_method, transaction_reference=None):
    """Record a simulated payment via dbo.usp_RecordPayment."""
    if payment_method not in VALID_PAYMENT_METHODS:
        raise ValueError("Choose Card, BankTransfer, or DigitalWallet.")

    reference = (
        transaction_reference.strip()
        if transaction_reference and transaction_reference.strip()
        else f"SIM-{assignment_id}-{secrets.token_hex(4).upper()}"
    )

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
            reference,
        )

    return db.run_transaction(run_payment)


def get_assignment_participants(assignment_id):
    """Return assignment ownership and status details for access checks."""
    return db.fetch_one(
        """
        SELECT
            a.AssignmentID,
            a.ProjectID,
            a.Status AS AssignmentStatus,
            c.UserID AS ClientUserID,
            f.UserID AS FreelancerUserID
        FROM dbo.Assignment AS a
        INNER JOIN dbo.Project AS p
            ON p.ProjectID = a.ProjectID
        INNER JOIN dbo.Client AS c
            ON c.ClientID = p.ClientID
        INNER JOIN dbo.Freelancer AS f
            ON f.FreelancerID = a.FreelancerID
        WHERE a.AssignmentID = ?;
        """,
        assignment_id,
    )


def list_assignment_reviews(assignment_id):
    """List reviews submitted for an assignment."""
    return db.fetch_all(
        """
        SELECT
            r.ReviewID,
            r.AssignmentID,
            r.ReviewerUserID,
            r.Rating,
            r.Comment,
            r.CreatedAt,
            CONCAT(u.FirstName, N' ', u.LastName) AS ReviewerName,
            rl.RoleName AS ReviewerRole
        FROM dbo.Review AS r
        INNER JOIN dbo.UserAccount AS u
            ON u.UserID = r.ReviewerUserID
        INNER JOIN dbo.Role AS rl
            ON rl.RoleID = u.RoleID
        WHERE r.AssignmentID = ?
        ORDER BY r.CreatedAt DESC;
        """,
        assignment_id,
    )


def submit_review(assignment_id, reviewer_user_id, rating, comment=None):
    """Submit a review for a completed assignment by one of its participants."""
    if not 1 <= rating <= 5:
        raise ValueError("Rating must be between 1 and 5.")
    clean_comment = comment.strip() if comment and comment.strip() else None

    def insert_review(cursor):
        cursor.execute(
            """
            SELECT
                a.Status,
                c.UserID,
                f.UserID
            FROM dbo.Assignment AS a
            INNER JOIN dbo.Project AS p
                ON p.ProjectID = a.ProjectID
            INNER JOIN dbo.Client AS c
                ON c.ClientID = p.ClientID
            INNER JOIN dbo.Freelancer AS f
                ON f.FreelancerID = a.FreelancerID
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

        cursor.execute(
            "SELECT 1 FROM dbo.Review WHERE AssignmentID = ? AND ReviewerUserID = ?;",
            assignment_id,
            reviewer_user_id,
        )
        if cursor.fetchone() is not None:
            raise db.DatabaseError("You have already reviewed this assignment.")

        cursor.execute(
            """
            DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
            INSERT INTO dbo.Review (
                AssignmentID,
                ReviewerUserID,
                Rating,
                Comment,
                CreatedAt,
                UpdatedAt
            )
            VALUES (?, ?, ?, ?, @Now, @Now);
            """,
            assignment_id,
            reviewer_user_id,
            rating,
            clean_comment,
        )

    db.run_transaction(insert_review)


def list_assignment_disputes(assignment_id):
    """List disputes raised on an assignment."""
    return db.fetch_all(
        """
        SELECT
            d.DisputeID,
            d.AssignmentID,
            d.RaisedByUserID,
            d.HandledByUserID,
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
        INNER JOIN dbo.UserAccount AS ru
            ON ru.UserID = d.RaisedByUserID
        LEFT JOIN dbo.UserAccount AS hu
            ON hu.UserID = d.HandledByUserID
        WHERE d.AssignmentID = ?
        ORDER BY d.CreatedAt DESC, d.DisputeID DESC;
        """,
        assignment_id,
    )


def create_dispute(assignment_id, raised_by_user_id, subject, description):
    """Raise a dispute for an assignment by one of its participants."""
    def insert_dispute(cursor):
        cursor.execute(
            """
            SELECT c.UserID, f.UserID
            FROM dbo.Assignment AS a
            INNER JOIN dbo.Project AS p
                ON p.ProjectID = a.ProjectID
            INNER JOIN dbo.Client AS c
                ON c.ClientID = p.ClientID
            INNER JOIN dbo.Freelancer AS f
                ON f.FreelancerID = a.FreelancerID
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
                AssignmentID,
                RaisedByUserID,
                HandledByUserID,
                Subject,
                Description,
                Status,
                ResolutionNotes,
                CreatedAt,
                UpdatedAt,
                ResolvedAt
            )
            VALUES (?, ?, NULL, ?, ?, 'Open', NULL, @Now, @Now, NULL);
            """,
            assignment_id,
            raised_by_user_id,
            subject.strip(),
            description.strip(),
        )

    db.run_transaction(insert_dispute)
