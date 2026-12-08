import db
from services.auth import VALID_PROFICIENCY_LEVELS


def list_open_projects(category_id=None, search=None, *, limit=None, offset=0):
    """List Open posted projects for freelancers to browse and bid on."""
    conditions = ["p.ProjectType = 'Posted'", "p.Status = 'Open'", "cu.Status = 'Active'"]
    params = []

    if category_id is not None:
        conditions.append("p.CategoryID = ?")
        params.append(category_id)
    if search:
        like_value = f"%{search.strip()}%"
        conditions.append("(p.Title LIKE ? OR p.Description LIKE ? OR c.CategoryName LIKE ?)")
        params.extend([like_value, like_value, like_value])

    where_sql = " AND ".join(conditions)
    page_sql = "OFFSET ? ROWS FETCH NEXT ? ROWS ONLY" if limit is not None else ""
    if limit is not None:
        params.extend([offset, limit])

    return db.fetch_all(
        f"""
        SELECT
            p.ProjectID,
            p.ClientID,
            p.CategoryID,
            c.CategoryName,
            p.Title,
            p.Description,
            p.Budget,
            p.Deadline,
            p.Status,
            p.CreatedAt,
            CONCAT(cu.FirstName, N' ', cu.LastName) AS ClientName,
            cl.ClientType,
            cl.OrganizationName,
            (
                SELECT COUNT(*)
                FROM dbo.Proposal AS pr
                WHERE pr.ProjectID = p.ProjectID
            ) AS ProposalCount
        FROM dbo.Project AS p
        INNER JOIN dbo.Client AS cl
            ON cl.ClientID = p.ClientID
        INNER JOIN dbo.UserAccount AS cu
            ON cu.UserID = cl.UserID
        INNER JOIN dbo.AICategory AS c
            ON c.CategoryID = p.CategoryID
        WHERE {where_sql}
        ORDER BY p.CreatedAt DESC, p.ProjectID DESC
        {page_sql};
        """,
        *params,
    )


def count_open_projects(category_id=None, search=None):
    conditions = ["p.ProjectType = 'Posted'", "p.Status = 'Open'", "cu.Status = 'Active'"]
    params = []
    if category_id is not None:
        conditions.append("p.CategoryID = ?")
        params.append(category_id)
    if search:
        like_value = f"%{search.strip()}%"
        conditions.append("(p.Title LIKE ? OR p.Description LIKE ? OR c.CategoryName LIKE ?)")
        params.extend([like_value, like_value, like_value])
    row = db.fetch_one(
        f"""
        SELECT COUNT_BIG(*) AS TotalCount
        FROM dbo.Project AS p
        INNER JOIN dbo.Client AS cl ON cl.ClientID = p.ClientID
        INNER JOIN dbo.UserAccount AS cu ON cu.UserID = cl.UserID
        INNER JOIN dbo.AICategory AS c ON c.CategoryID = p.CategoryID
        WHERE {' AND '.join(conditions)};
        """,
        *params,
    )
    return row["TotalCount"]


def list_client_projects(client_id):
    """List all projects owned by a client (both Posted and Service-origin)."""
    return db.fetch_all(
        """
        SELECT
            vps.ProjectID,
            vps.ProjectTitle,
            vps.ProjectType,
            vps.ProjectStatus,
            vps.AssignmentID,
            vps.AssignmentStatus,
            vps.Budget,
            vps.AgreedAmount,
            vps.TotalPaid,
            vps.OutstandingBalance,
            vps.StageProgressPercent,
            p.Deadline,
            p.CreatedAt,
            c.CategoryName,
            f.FreelancerID,
            CASE
                WHEN fu.UserID IS NOT NULL THEN CONCAT(fu.FirstName, N' ', fu.LastName)
            END AS FreelancerName,
            (
                SELECT COUNT(*)
                FROM dbo.Proposal AS pr
                WHERE pr.ProjectID = p.ProjectID AND pr.Status = 'Pending'
            ) AS PendingProposals
        FROM dbo.vw_ProjectPaymentSummary AS vps
        INNER JOIN dbo.Project AS p
            ON p.ProjectID = vps.ProjectID
        INNER JOIN dbo.AICategory AS c
            ON c.CategoryID = p.CategoryID
        LEFT JOIN dbo.Freelancer AS f
            ON f.FreelancerID = vps.FreelancerID
        LEFT JOIN dbo.UserAccount AS fu
            ON fu.UserID = f.UserID
        WHERE vps.ClientID = ?
        ORDER BY p.CreatedAt DESC, p.ProjectID DESC;
        """,
        client_id,
    )


def list_freelancer_assignments(freelancer_id):
    """List all assigned projects for a freelancer."""
    return db.fetch_all(
        """
        SELECT
            vps.ProjectID,
            vps.ProjectTitle,
            vps.ProjectType,
            vps.ProjectStatus,
            vps.AssignmentID,
            vps.AssignmentStatus,
            vps.AgreedAmount,
            vps.TotalPaid,
            vps.FreelancerNetEarnings,
            vps.OutstandingBalance,
            vps.StageProgressPercent,
            a.AssignedAt,
            a.DueAt,
            a.CompletedAt,
            c.CategoryName,
            CONCAT(cu.FirstName, N' ', cu.LastName) AS ClientName,
            cl.OrganizationName
        FROM dbo.vw_ProjectPaymentSummary AS vps
        INNER JOIN dbo.Assignment AS a
            ON a.AssignmentID = vps.AssignmentID
        INNER JOIN dbo.Project AS p
            ON p.ProjectID = vps.ProjectID
        INNER JOIN dbo.AICategory AS c
            ON c.CategoryID = p.CategoryID
        INNER JOIN dbo.Client AS cl
            ON cl.ClientID = vps.ClientID
        INNER JOIN dbo.UserAccount AS cu
            ON cu.UserID = cl.UserID
        WHERE vps.FreelancerID = ?
        ORDER BY a.AssignedAt DESC, a.AssignmentID DESC;
        """,
        freelancer_id,
    )


def list_freelancer_proposals(freelancer_id):
    """List proposals submitted by a freelancer."""
    return db.fetch_all(
        """
        SELECT
            pr.ProposalID,
            pr.ProjectID,
            p.Title AS ProjectTitle,
            p.Status AS ProjectStatus,
            p.Budget AS ProjectBudget,
            pr.CoverLetter,
            pr.ProposedAmount,
            pr.EstimatedDeliveryDays,
            pr.Status,
            pr.SubmittedAt,
            pr.DecisionAt,
            CONCAT(cu.FirstName, N' ', cu.LastName) AS ClientName
        FROM dbo.Proposal AS pr
        INNER JOIN dbo.Project AS p
            ON p.ProjectID = pr.ProjectID
        INNER JOIN dbo.Client AS cl
            ON cl.ClientID = p.ClientID
        INNER JOIN dbo.UserAccount AS cu
            ON cu.UserID = cl.UserID
        WHERE pr.FreelancerID = ?
        ORDER BY pr.SubmittedAt DESC, pr.ProposalID DESC;
        """,
        freelancer_id,
    )


def get_project_detail(project_id):
    """Fetch a project with client, category, and assignment metadata."""
    return db.fetch_one(
        """
        SELECT
            p.ProjectID,
            p.ClientID,
            cl.UserID AS ClientUserID,
            p.CategoryID,
            c.CategoryName,
            p.Title,
            p.Description,
            p.ProjectType,
            p.Budget,
            p.Deadline,
            p.Status,
            p.CreatedAt,
            p.UpdatedAt,
            CONCAT(cu.FirstName, N' ', cu.LastName) AS ClientName,
            cl.ClientType,
            cl.OrganizationName,
            a.AssignmentID,
            a.FreelancerID,
            f.UserID AS FreelancerUserID,
            CASE
                WHEN fu.UserID IS NOT NULL THEN CONCAT(fu.FirstName, N' ', fu.LastName)
            END AS FreelancerName,
            a.AgreedAmount,
            a.AssignedAt,
            a.DueAt,
            a.CompletedAt,
            a.Status AS AssignmentStatus,
            a.ProposalID,
            a.RequestID
        FROM dbo.Project AS p
        INNER JOIN dbo.Client AS cl
            ON cl.ClientID = p.ClientID
        INNER JOIN dbo.UserAccount AS cu
            ON cu.UserID = cl.UserID
        INNER JOIN dbo.AICategory AS c
            ON c.CategoryID = p.CategoryID
        LEFT JOIN dbo.Assignment AS a
            ON a.ProjectID = p.ProjectID
        LEFT JOIN dbo.Freelancer AS f
            ON f.FreelancerID = a.FreelancerID
        LEFT JOIN dbo.UserAccount AS fu
            ON fu.UserID = f.UserID
        WHERE p.ProjectID = ?;
        """,
        project_id,
    )


def list_project_requirements(project_id):
    """List structured requirements for a project."""
    return db.fetch_all(
        """
        SELECT
            RequirementID,
            RequirementTitle,
            Description,
            IsMandatory
        FROM dbo.ProjectRequirement
        WHERE ProjectID = ?
        ORDER BY IsMandatory DESC, RequirementID ASC;
        """,
        project_id,
    )


def list_project_skills(project_id):
    """List required AI skills for a project."""
    return db.fetch_all(
        """
        SELECT
            ps.SkillID,
            s.SkillName,
            c.CategoryName,
            ps.MinimumProficiency,
            ps.IsMandatory
        FROM dbo.ProjectSkill AS ps
        INNER JOIN dbo.AISkill AS s
            ON s.SkillID = ps.SkillID
        INNER JOIN dbo.AICategory AS c
            ON c.CategoryID = s.CategoryID
        WHERE ps.ProjectID = ?
        ORDER BY ps.IsMandatory DESC, s.SkillName ASC;
        """,
        project_id,
    )


def list_project_proposals(project_id):
    """List proposals submitted to a posted project."""
    return db.fetch_all(
        """
        SELECT
            pr.ProposalID,
            pr.ProjectID,
            pr.FreelancerID,
            pr.CoverLetter,
            pr.ProposedAmount,
            pr.EstimatedDeliveryDays,
            pr.Status,
            pr.SubmittedAt,
            pr.DecisionAt,
            CONCAT(fu.FirstName, N' ', fu.LastName) AS FreelancerName,
            f.ProfessionalTitle,
            f.YearsOfExperience,
            dbo.fn_CalculateFreelancerRating(f.FreelancerID) AS AverageRating
        FROM dbo.Proposal AS pr
        INNER JOIN dbo.Freelancer AS f
            ON f.FreelancerID = pr.FreelancerID
        INNER JOIN dbo.UserAccount AS fu
            ON fu.UserID = f.UserID
        WHERE pr.ProjectID = ?
        ORDER BY
            CASE pr.Status
                WHEN 'Accepted' THEN 0
                WHEN 'Pending' THEN 1
                ELSE 2
            END,
            pr.SubmittedAt DESC;
        """,
        project_id,
    )


def list_project_status_history(project_id):
    """List status transitions logged by TR_Project_StatusHistory."""
    return db.fetch_all(
        """
        SELECT
            h.HistoryID,
            h.PreviousStatus,
            h.NewStatus,
            h.ChangedAt,
            CASE
                WHEN u.UserID IS NOT NULL THEN CONCAT(u.FirstName, N' ', u.LastName)
            END AS ChangedByName
        FROM dbo.ProjectStatusHistory AS h
        LEFT JOIN dbo.UserAccount AS u
            ON u.UserID = h.ChangedByUserID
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
    """Create a Posted project with requirements and required skills in one transaction."""
    requirements = requirements or []
    skills = skills or []

    for skill in skills:
        if skill["minimum_proficiency"] not in VALID_PROFICIENCY_LEVELS:
            raise ValueError("Choose a valid minimum proficiency level.")

    def insert_project(cursor):
        cursor.execute(
            "SELECT 1 FROM dbo.AICategory WHERE CategoryID = ? AND IsActive = 1;",
            category_id,
        )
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
                ClientID,
                CategoryID,
                Title,
                Description,
                ProjectType,
                Budget,
                Deadline,
                Status,
                CreatedAt,
                UpdatedAt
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
                    ProjectID,
                    RequirementTitle,
                    Description,
                    IsMandatory,
                    CreatedAt,
                    UpdatedAt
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
                continue
            seen_skills.add(skill_id)
            cursor.execute(
                "SELECT 1 FROM dbo.AISkill WHERE SkillID = ? AND IsActive = 1;",
                skill_id,
            )
            if cursor.fetchone() is None:
                raise db.DatabaseError("One of the selected AI skills is not active.")
            cursor.execute(
                """
                INSERT INTO dbo.ProjectSkill (
                    ProjectID,
                    SkillID,
                    MinimumProficiency,
                    IsMandatory
                )
                VALUES (?, ?, ?, ?);
                """,
                project_id,
                skill_id,
                skill["minimum_proficiency"],
                1 if skill.get("is_mandatory", True) else 0,
            )

        return project_id

    return db.run_transaction(insert_project, session_user_id=acting_user_id)


def find_matching_freelancers(project_id):
    """Run dbo.usp_FindMatchingFreelancers for an Open posted project."""
    connection = db.get_db_or_raise()
    from contextlib import closing

    with closing(connection.cursor()) as cursor:
        try:
            return db.fetch_proc_all(
                cursor,
                "EXEC dbo.usp_FindMatchingFreelancers @ProjectID = ?;",
                project_id,
            )
        except Exception as exc:
            if db._is_pyodbc_error(exc):
                raise db.DatabaseError(db.extract_sql_error_message(exc)) from exc
            raise


def submit_proposal(project_id, freelancer_id, cover_letter, proposed_amount, estimated_delivery_days):
    """Submit a freelancer proposal on an Open posted project."""
    def insert_proposal(cursor):
        cursor.execute(
            """
            SELECT ProjectType, Status
            FROM dbo.Project
            WHERE ProjectID = ?;
            """,
            project_id,
        )
        project_row = cursor.fetchone()
        if project_row is None:
            raise db.DatabaseError("Project does not exist.")
        if project_row[0] != "Posted" or project_row[1] != "Open":
            raise db.DatabaseError("Proposals can only be submitted to Open posted projects.")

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
                ProjectID,
                FreelancerID,
                CoverLetter,
                ProposedAmount,
                EstimatedDeliveryDays,
                Status,
                SubmittedAt,
                UpdatedAt,
                DecisionAt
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
    """Accept a proposal atomically through dbo.usp_AcceptProposal."""
    def run_accept(cursor):
        return db.fetch_proc_one(
            cursor,
            "EXEC dbo.usp_AcceptProposal @ProposalID = ?, @ClientUserID = ?;",
            proposal_id,
            client_user_id,
        )

    return db.run_transaction(run_accept)


def reject_proposal(proposal_id, client_id):
    """Reject a pending proposal on an Open project owned by the client."""
    def run_reject(cursor):
        updated = db.fetch_scalar(
            cursor,
            """
            SET NOCOUNT ON;
            DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
            UPDATE pr
            SET
                pr.Status = 'Rejected',
                pr.DecisionAt = @Now,
                pr.UpdatedAt = @Now
            FROM dbo.Proposal AS pr
            INNER JOIN dbo.Project AS p
                ON p.ProjectID = pr.ProjectID
            WHERE pr.ProposalID = ?
                AND p.ClientID = ?
                AND p.Status = 'Open'
                AND pr.Status = 'Pending';
            SELECT @@ROWCOUNT;
            """,
            proposal_id,
            client_id,
        )
        if not updated:
            raise db.DatabaseError("Only pending proposals on your Open projects can be rejected.")

    db.run_transaction(run_reject)


def withdraw_proposal(proposal_id, freelancer_id):
    """Withdraw a freelancer's own pending proposal."""
    def run_withdraw(cursor):
        updated = db.fetch_scalar(
            cursor,
            """
            SET NOCOUNT ON;
            DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
            UPDATE dbo.Proposal
            SET
                Status = 'Withdrawn',
                DecisionAt = @Now,
                UpdatedAt = @Now
            WHERE ProposalID = ?
                AND FreelancerID = ?
                AND Status = 'Pending';
            SELECT @@ROWCOUNT;
            """,
            proposal_id,
            freelancer_id,
        )
        if not updated:
            raise db.DatabaseError("Only your pending proposals can be withdrawn.")

    db.run_transaction(run_withdraw)
