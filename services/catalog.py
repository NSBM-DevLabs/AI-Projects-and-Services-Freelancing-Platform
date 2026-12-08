import db


def list_categories(active_only=True, *, limit=None, offset=0):
    """Return AI categories ordered by name."""
    where_clause = "WHERE IsActive = 1" if active_only else ""
    return db.fetch_all(
        f"""
        SELECT
            CategoryID,
            CategoryName,
            Description,
            IsActive
        FROM dbo.AICategory
        {where_clause}
        ORDER BY CategoryName, CategoryID
        {"OFFSET ? ROWS FETCH NEXT ? ROWS ONLY" if limit is not None else ""};
        """
        , *([offset, limit] if limit is not None else [])
    )


def count_categories(active_only=True):
    where_clause = "WHERE IsActive = 1" if active_only else ""
    row = db.fetch_one(f"SELECT COUNT_BIG(*) AS TotalCount FROM dbo.AICategory {where_clause};")
    return row["TotalCount"]


def list_skills(active_only=True, *, limit=None, offset=0):
    """Return AI skills with category names."""
    where_clause = "WHERE s.IsActive = 1 AND c.IsActive = 1" if active_only else ""
    return db.fetch_all(
        f"""
        SELECT
            s.SkillID,
            s.CategoryID,
            c.CategoryName,
            s.SkillName,
            s.Description,
            s.IsActive
        FROM dbo.AISkill AS s
        INNER JOIN dbo.AICategory AS c
            ON c.CategoryID = s.CategoryID
        {where_clause}
        ORDER BY c.CategoryName, s.SkillName, s.SkillID
        {"OFFSET ? ROWS FETCH NEXT ? ROWS ONLY" if limit is not None else ""};
        """
        , *([offset, limit] if limit is not None else [])
    )


def count_skills(active_only=True):
    where_clause = "WHERE s.IsActive = 1 AND c.IsActive = 1" if active_only else ""
    row = db.fetch_one(
        f"""
        SELECT COUNT_BIG(*) AS TotalCount
        FROM dbo.AISkill AS s
        INNER JOIN dbo.AICategory AS c ON c.CategoryID = s.CategoryID
        {where_clause};
        """,
    )
    return row["TotalCount"]


def list_services(category_id=None, search=None, freelancer_id=None, active_only=True, *, limit=None, offset=0):
    """List AI services with optional category, keyword, and freelancer filters."""
    conditions = []
    params = []

    if active_only:
        conditions.append("s.Status = 'Active'")
        conditions.append("u.Status = 'Active'")
        conditions.append("c.IsActive = 1")
    if category_id is not None:
        conditions.append("s.CategoryID = ?")
        params.append(category_id)
    if freelancer_id is not None:
        conditions.append("s.FreelancerID = ?")
        params.append(freelancer_id)
    if search:
        like_value = f"%{search.strip()}%"
        conditions.append("(s.Title LIKE ? OR s.Description LIKE ? OR c.CategoryName LIKE ?)")
        params.extend([like_value, like_value, like_value])

    where_sql = f"WHERE {' AND '.join(conditions)}" if conditions else ""
    page_sql = "OFFSET ? ROWS FETCH NEXT ? ROWS ONLY" if limit is not None else ""
    if limit is not None:
        params.extend([offset, limit])

    return db.fetch_all(
        f"""
        SELECT
            s.ServiceID,
            s.FreelancerID,
            s.CategoryID,
            c.CategoryName,
            s.Title,
            s.Description,
            s.Price,
            s.DeliveryDays,
            s.ImageURL,
            s.Status,
            s.CreatedAt,
            CONCAT(u.FirstName, N' ', u.LastName) AS FreelancerName,
            f.ProfessionalTitle,
            f.IsAvailable,
            dbo.fn_CalculateFreelancerRating(f.FreelancerID) AS AverageRating
        FROM dbo.AIService AS s
        INNER JOIN dbo.Freelancer AS f
            ON f.FreelancerID = s.FreelancerID
        INNER JOIN dbo.UserAccount AS u
            ON u.UserID = f.UserID
        INNER JOIN dbo.AICategory AS c
            ON c.CategoryID = s.CategoryID
        {where_sql}
        ORDER BY s.CreatedAt DESC, s.ServiceID DESC
        {page_sql};
        """,
        *params,
    )


def count_services(category_id=None, search=None, freelancer_id=None, active_only=True):
    conditions = []
    params = []
    if active_only:
        conditions.extend(["s.Status = 'Active'", "u.Status = 'Active'", "c.IsActive = 1"])
    if category_id is not None:
        conditions.append("s.CategoryID = ?")
        params.append(category_id)
    if freelancer_id is not None:
        conditions.append("s.FreelancerID = ?")
        params.append(freelancer_id)
    if search:
        like_value = f"%{search.strip()}%"
        conditions.append("(s.Title LIKE ? OR s.Description LIKE ? OR c.CategoryName LIKE ?)")
        params.extend([like_value, like_value, like_value])
    where_sql = f"WHERE {' AND '.join(conditions)}" if conditions else ""
    row = db.fetch_one(
        f"""
        SELECT COUNT_BIG(*) AS TotalCount
        FROM dbo.AIService AS s
        INNER JOIN dbo.Freelancer AS f ON f.FreelancerID = s.FreelancerID
        INNER JOIN dbo.UserAccount AS u ON u.UserID = f.UserID
        INNER JOIN dbo.AICategory AS c ON c.CategoryID = s.CategoryID
        {where_sql};
        """,
        *params,
    )
    return row["TotalCount"]


def get_service(service_id):
    """Fetch one AI service with freelancer and category details."""
    return db.fetch_one(
        """
        SELECT
            s.ServiceID,
            s.FreelancerID,
            f.UserID AS FreelancerUserID,
            s.CategoryID,
            c.CategoryName,
            s.Title,
            s.Description,
            s.Price,
            s.DeliveryDays,
            s.ImageURL,
            s.Status,
            s.CreatedAt,
            CONCAT(u.FirstName, N' ', u.LastName) AS FreelancerName,
            u.Status AS FreelancerAccountStatus,
            f.ProfessionalTitle,
            f.IsAvailable,
            dbo.fn_CalculateFreelancerRating(f.FreelancerID) AS AverageRating
        FROM dbo.AIService AS s
        INNER JOIN dbo.Freelancer AS f
            ON f.FreelancerID = s.FreelancerID
        INNER JOIN dbo.UserAccount AS u
            ON u.UserID = f.UserID
        INNER JOIN dbo.AICategory AS c
            ON c.CategoryID = s.CategoryID
        WHERE s.ServiceID = ?;
        """,
        service_id,
    )


def create_service(freelancer_id, category_id, title, description, price, delivery_days, image_url=None):
    """Publish a new AI service listing with one price and delivery duration."""
    clean_image = image_url.strip() if image_url and image_url.strip() else None

    def insert_service(cursor):
        cursor.execute(
            "SELECT 1 FROM dbo.AICategory WHERE CategoryID = ? AND IsActive = 1;",
            category_id,
        )
        if cursor.fetchone() is None:
            raise db.DatabaseError("Selected AI category is not active.")

        return db.fetch_scalar(
            cursor,
            """
            SET NOCOUNT ON;
            DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
            INSERT INTO dbo.AIService (
                FreelancerID,
                CategoryID,
                Title,
                Description,
                Price,
                DeliveryDays,
                ImageURL,
                Status,
                CreatedAt,
                UpdatedAt
            )
            VALUES (?, ?, ?, ?, ?, ?, ?, 'Active', @Now, @Now);
            SELECT CONVERT(INT, SCOPE_IDENTITY());
            """,
            freelancer_id,
            category_id,
            title.strip(),
            description.strip(),
            price,
            delivery_days,
            clean_image,
        )

    return db.run_transaction(insert_service)


def update_service(
    service_id,
    freelancer_id,
    category_id,
    title,
    description,
    price,
    delivery_days,
    image_url=None,
):
    """Update an owned AI service listing."""
    clean_image = image_url.strip() if image_url and image_url.strip() else None

    def save_service(cursor):
        cursor.execute(
            "SELECT 1 FROM dbo.AICategory WHERE CategoryID = ? AND IsActive = 1;",
            category_id,
        )
        if cursor.fetchone() is None:
            raise db.DatabaseError("Selected AI category is not active.")

        cursor.execute(
            """
            UPDATE dbo.AIService
            SET
                CategoryID = ?,
                Title = ?,
                Description = ?,
                Price = ?,
                DeliveryDays = ?,
                ImageURL = ?,
                UpdatedAt = SYSUTCDATETIME()
            WHERE ServiceID = ? AND FreelancerID = ?;
            """,
            category_id,
            title.strip(),
            description.strip(),
            price,
            delivery_days,
            clean_image,
            service_id,
            freelancer_id,
        )
        if cursor.rowcount == 0:
            raise db.DatabaseError("Service listing not found for this freelancer.")

    db.run_transaction(save_service)


def set_service_status(service_id, freelancer_id, new_status):
    """Toggle an owned AI service between Active and Inactive."""
    if new_status not in ("Active", "Inactive"):
        raise ValueError("Unsupported service status.")

    def update_status(cursor):
        cursor.execute(
            """
            UPDATE dbo.AIService
            SET
                Status = ?,
                UpdatedAt = SYSUTCDATETIME()
            WHERE ServiceID = ? AND FreelancerID = ?;
            """,
            new_status,
            service_id,
            freelancer_id,
        )
        if cursor.rowcount == 0:
            raise db.DatabaseError("Service listing not found for this freelancer.")

    db.run_transaction(update_status)


def create_service_request(client_id, service_id, requirements, requested_amount, requested_delivery_days):
    """Submit a client service request for an active AI service."""
    def insert_request(cursor):
        cursor.execute(
            """
            SELECT
                s.Status,
                u.Status
            FROM dbo.AIService AS s
            INNER JOIN dbo.Freelancer AS f
                ON f.FreelancerID = s.FreelancerID
            INNER JOIN dbo.UserAccount AS u
                ON u.UserID = f.UserID
            WHERE s.ServiceID = ?;
            """,
            service_id,
        )
        service_row = cursor.fetchone()
        if service_row is None:
            raise db.DatabaseError("Service listing does not exist.")
        if service_row[0] != "Active" or service_row[1] != "Active":
            raise db.DatabaseError("This service is not currently accepting requests.")

        return db.fetch_scalar(
            cursor,
            """
            SET NOCOUNT ON;
            DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
            INSERT INTO dbo.ServiceRequest (
                ClientID,
                ServiceID,
                Requirements,
                RequestedAmount,
                RequestedDeliveryDays,
                Status,
                RequestedAt,
                UpdatedAt,
                DecisionAt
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
    """List incoming service requests for a freelancer's AI services."""
    return db.fetch_all(
        """
        SELECT
            sr.RequestID,
            sr.ServiceID,
            s.Title AS ServiceTitle,
            sr.Requirements,
            sr.RequestedAmount,
            sr.RequestedDeliveryDays,
            sr.Status,
            sr.RequestedAt,
            sr.DecisionAt,
            CONCAT(cu.FirstName, N' ', cu.LastName) AS ClientName,
            c.ClientType,
            c.OrganizationName,
            a.ProjectID
        FROM dbo.ServiceRequest AS sr
        INNER JOIN dbo.AIService AS s
            ON s.ServiceID = sr.ServiceID
        INNER JOIN dbo.Client AS c
            ON c.ClientID = sr.ClientID
        INNER JOIN dbo.UserAccount AS cu
            ON cu.UserID = c.UserID
        LEFT JOIN dbo.Assignment AS a
            ON a.RequestID = sr.RequestID
        WHERE s.FreelancerID = ?
        ORDER BY sr.RequestedAt DESC, sr.RequestID DESC;
        """,
        freelancer_id,
    )


def list_service_requests_for_client(client_id):
    """List outgoing service requests created by a client."""
    return db.fetch_all(
        """
        SELECT
            sr.RequestID,
            sr.ServiceID,
            s.Title AS ServiceTitle,
            s.FreelancerID,
            sr.Requirements,
            sr.RequestedAmount,
            sr.RequestedDeliveryDays,
            sr.Status,
            sr.RequestedAt,
            sr.DecisionAt,
            CONCAT(fu.FirstName, N' ', fu.LastName) AS FreelancerName,
            a.ProjectID
        FROM dbo.ServiceRequest AS sr
        INNER JOIN dbo.AIService AS s
            ON s.ServiceID = sr.ServiceID
        INNER JOIN dbo.Freelancer AS f
            ON f.FreelancerID = s.FreelancerID
        INNER JOIN dbo.UserAccount AS fu
            ON fu.UserID = f.UserID
        LEFT JOIN dbo.Assignment AS a
            ON a.RequestID = sr.RequestID
        WHERE sr.ClientID = ?
        ORDER BY sr.RequestedAt DESC, sr.RequestID DESC;
        """,
        client_id,
    )


def accept_service_request(request_id, freelancer_user_id):
    """Accept a pending service request through dbo.usp_AcceptServiceRequest."""
    def run_accept(cursor):
        return db.fetch_proc_one(
            cursor,
            "EXEC dbo.usp_AcceptServiceRequest @RequestID = ?, @FreelancerUserID = ?;",
            request_id,
            freelancer_user_id,
        )

    return db.run_transaction(run_accept)


def reject_service_request(request_id, freelancer_id):
    """Reject a pending service request owned by the freelancer."""
    def run_reject(cursor):
        updated = db.fetch_scalar(
            cursor,
            """
            SET NOCOUNT ON;
            DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
            UPDATE sr
            SET
                sr.Status = 'Rejected',
                sr.DecisionAt = @Now,
                sr.UpdatedAt = @Now
            FROM dbo.ServiceRequest AS sr
            INNER JOIN dbo.AIService AS s
                ON s.ServiceID = sr.ServiceID
            WHERE sr.RequestID = ?
                AND s.FreelancerID = ?
                AND sr.Status = 'Pending';
            SELECT @@ROWCOUNT;
            """,
            request_id,
            freelancer_id,
        )
        if not updated:
            raise db.DatabaseError("Only pending requests for your services can be rejected.")

    db.run_transaction(run_reject)


def cancel_service_request(request_id, client_id):
    """Cancel a pending service request created by the client."""
    def run_cancel(cursor):
        updated = db.fetch_scalar(
            cursor,
            """
            SET NOCOUNT ON;
            DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
            UPDATE dbo.ServiceRequest
            SET
                Status = 'Cancelled',
                DecisionAt = @Now,
                UpdatedAt = @Now
            WHERE RequestID = ?
                AND ClientID = ?
                AND Status = 'Pending';
            SELECT @@ROWCOUNT;
            """,
            request_id,
            client_id,
        )
        if not updated:
            raise db.DatabaseError("Only your pending service requests can be cancelled.")

    db.run_transaction(run_cancel)
