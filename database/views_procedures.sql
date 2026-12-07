-- AI Projects and Services Freelancing Platform
-- PUSL2019 - Information Management & Retrieval
-- Database views and stored procedures

USE AIFreelanceDB;
GO

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

-- View 01: Project payment summary
CREATE OR ALTER VIEW dbo.vw_ProjectPaymentSummary
AS
WITH PaymentTotals AS
(
    SELECT
        AssignmentID,
        SUM(CASE WHEN Status = 'Pending' THEN Amount ELSE 0.00 END) AS PendingAmount,
        SUM(CASE WHEN Status = 'Refunded' THEN Amount ELSE 0.00 END) AS RefundedAmount,
        SUM(CASE WHEN Status = 'Completed' THEN ROUND(Amount * 0.10, 2) ELSE 0.00 END) AS PlatformCommission
    FROM dbo.Payment
    GROUP BY AssignmentID
),
ProjectFinancials AS
(
    SELECT
        p.ProjectID,
        p.Title AS ProjectTitle,
        p.ProjectType,
        p.Status AS ProjectStatus,
        a.AssignmentID,
        a.Status AS AssignmentStatus,
        p.ClientID,
        a.FreelancerID,
        p.Budget,
        a.AgreedAmount,
        dbo.fn_CalculateTotalPaid(a.AssignmentID) AS TotalPaid,
        CASE WHEN a.AssignmentID IS NOT NULL THEN COALESCE(pt.PendingAmount, 0.00) END AS PendingAmount,
        CASE WHEN a.AssignmentID IS NOT NULL THEN COALESCE(pt.RefundedAmount, 0.00) END AS RefundedAmount,
        dbo.fn_CalculateOutstandingBalance(a.AssignmentID) AS OutstandingBalance,
        CASE WHEN a.AssignmentID IS NOT NULL THEN COALESCE(pt.PlatformCommission, 0.00) END AS PlatformCommission
    FROM dbo.Project AS p
    LEFT JOIN dbo.Assignment AS a
        ON a.ProjectID = p.ProjectID
    LEFT JOIN PaymentTotals AS pt
        ON pt.AssignmentID = a.AssignmentID
)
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
    CAST(PendingAmount AS DECIMAL(38, 2)) AS PendingAmount,
    CAST(RefundedAmount AS DECIMAL(38, 2)) AS RefundedAmount,
    OutstandingBalance,
    CAST(PlatformCommission AS DECIMAL(12, 2)) AS PlatformCommission,
    CAST(TotalPaid - CAST(PlatformCommission AS DECIMAL(12, 2)) AS DECIMAL(12, 2)) AS FreelancerNetEarnings,
    -- Workflow milestones, not measured task completion.
    CASE ProjectStatus
        WHEN 'Open' THEN 0
        WHEN 'Assigned' THEN 25
        WHEN 'InProgress' THEN 50
        WHEN 'Submitted' THEN 75
        WHEN 'Completed' THEN 100
        ELSE NULL
    END AS StageProgressPercent,
    CAST(TotalPaid * 100.00 / NULLIF(AgreedAmount, 0) AS DECIMAL(5, 2)) AS PaymentProgressPercent
FROM ProjectFinancials;
GO

-- View 02: Platform analytics
CREATE OR ALTER VIEW dbo.vw_PlatformAnalytics
AS
SELECT
    (SELECT COUNT_BIG(*) FROM dbo.UserAccount) AS TotalUsers,
    (SELECT COUNT_BIG(*) FROM dbo.UserAccount WHERE Status = 'Active') AS ActiveUsers,
    (SELECT COUNT_BIG(*) FROM dbo.Freelancer) AS TotalFreelancers,
    (SELECT COUNT_BIG(*) FROM dbo.Freelancer AS f
     JOIN dbo.UserAccount AS u
         ON u.UserID = f.UserID
     WHERE f.IsAvailable = 1 AND u.Status = 'Active') AS AvailableFreelancers,
    (SELECT COUNT_BIG(*) FROM dbo.Client) AS TotalClients,
    (SELECT COUNT_BIG(*) FROM dbo.AIService) AS TotalServices,
    (SELECT COUNT_BIG(*) FROM dbo.AIService WHERE Status = 'Active') AS ActiveServices,
    (SELECT COUNT_BIG(*) FROM dbo.Project) AS TotalProjects,
    (SELECT COUNT_BIG(*) FROM dbo.Project WHERE Status = 'Open') AS OpenProjects,
    (SELECT COUNT_BIG(*) FROM dbo.Project WHERE Status = 'Assigned') AS AssignedProjects,
    (SELECT COUNT_BIG(*) FROM dbo.Project WHERE Status = 'InProgress') AS InProgressProjects,
    (SELECT COUNT_BIG(*) FROM dbo.Project WHERE Status = 'Submitted') AS SubmittedProjects,
    (SELECT COUNT_BIG(*) FROM dbo.Project WHERE Status = 'Completed') AS CompletedProjects,
    (SELECT COUNT_BIG(*) FROM dbo.Project WHERE Status = 'Cancelled') AS CancelledProjects,
    (SELECT COUNT_BIG(*) FROM dbo.Proposal) AS TotalProposals,
    (SELECT COUNT_BIG(*) FROM dbo.Proposal WHERE Status = 'Pending') AS PendingProposals,
    (SELECT COUNT_BIG(*) FROM dbo.Proposal WHERE Status = 'Accepted') AS AcceptedProposals,
    -- Financial totals exclude refunded payments from current revenue.
    (SELECT COALESCE(SUM(Amount), 0.00) FROM dbo.Payment
     WHERE Status = 'Completed') AS TotalPaid,
    (SELECT COALESCE(SUM(Amount), 0.00) FROM dbo.Payment
     WHERE Status = 'Pending') AS PendingAmount,
    (SELECT COALESCE(SUM(Amount), 0.00) FROM dbo.Payment
     WHERE Status = 'Refunded') AS RefundedAmount,
    (SELECT COALESCE(SUM(OutstandingBalance), 0.00)
     FROM dbo.vw_ProjectPaymentSummary) AS OutstandingBalance,
    (SELECT COALESCE(SUM(ROUND(Amount * 0.10, 2)), 0.00)
     FROM dbo.Payment
     WHERE Status = 'Completed') AS PlatformRevenue,
    (SELECT COALESCE(SUM(Amount - ROUND(Amount * 0.10, 2)), 0.00)
     FROM dbo.Payment
     WHERE Status = 'Completed') AS FreelancerNetEarnings,
    (SELECT COUNT_BIG(*) FROM dbo.Dispute) AS TotalDisputes,
    (SELECT COUNT_BIG(*) FROM dbo.Dispute
     WHERE Status IN ('Open', 'UnderReview')) AS UnresolvedDisputes;
GO

-- View 03: Freelancer project summary
CREATE OR ALTER VIEW dbo.vw_FreelancerProjectSummary
AS
WITH SkillTotals AS
(
    SELECT
        FreelancerID,
        COUNT_BIG(*) AS TotalSkills
    FROM dbo.FreelancerSkill
    GROUP BY FreelancerID
),
ServiceTotals AS
(
    SELECT
        FreelancerID,
        COUNT_BIG(*) AS TotalServices,
        COUNT_BIG(CASE WHEN Status = 'Active' THEN 1 END) AS ActiveServices
    FROM dbo.AIService
    GROUP BY FreelancerID
),
ProposalTotals AS
(
    SELECT
        FreelancerID,
        COUNT_BIG(*) AS TotalProposals,
        COUNT_BIG(CASE WHEN Status = 'Pending' THEN 1 END) AS PendingProposals,
        COUNT_BIG(CASE WHEN Status = 'Accepted' THEN 1 END) AS AcceptedProposals
    FROM dbo.Proposal
    GROUP BY FreelancerID
),
ProjectTotals AS
(
    SELECT
        FreelancerID,
        COUNT_BIG(*) AS TotalProjects,
        COUNT_BIG(CASE WHEN ProjectStatus = 'Assigned' THEN 1 END) AS AssignedProjects,
        COUNT_BIG(CASE WHEN ProjectStatus = 'InProgress' THEN 1 END) AS InProgressProjects,
        COUNT_BIG(CASE WHEN ProjectStatus = 'Submitted' THEN 1 END) AS SubmittedProjects,
        COUNT_BIG(CASE WHEN ProjectStatus = 'Completed' THEN 1 END) AS CompletedProjects,
        COUNT_BIG(CASE WHEN ProjectStatus = 'Cancelled' THEN 1 END) AS CancelledProjects,
        SUM(TotalPaid) AS TotalPaid,
        SUM(PlatformCommission) AS PlatformCommission,
        SUM(FreelancerNetEarnings) AS NetEarnings,
        SUM(OutstandingBalance) AS OutstandingBalance
    FROM dbo.vw_ProjectPaymentSummary
    WHERE AssignmentID IS NOT NULL
    GROUP BY FreelancerID
),
ReviewTotals AS
(
    SELECT
        a.FreelancerID,
        COUNT_BIG(*) AS TotalReviews
    FROM dbo.Assignment AS a
    INNER JOIN dbo.Project AS p
        ON p.ProjectID = a.ProjectID
    INNER JOIN dbo.Client AS c
        ON c.ClientID = p.ClientID
    INNER JOIN dbo.Review AS r
        ON r.AssignmentID = a.AssignmentID
        AND r.ReviewerUserID = c.UserID
    WHERE a.Status = 'Completed'
    GROUP BY a.FreelancerID
)
SELECT
    f.FreelancerID,
    f.UserID,
    CONCAT(u.FirstName, N' ', u.LastName) AS FreelancerName,
    f.ProfessionalTitle,
    u.Status AS AccountStatus,
    f.IsAvailable,
    COALESCE(s.TotalSkills, 0) AS TotalSkills,
    COALESCE(g.TotalServices, 0) AS TotalServices,
    COALESCE(g.ActiveServices, 0) AS ActiveServices,
    COALESCE(pr.TotalProposals, 0) AS TotalProposals,
    COALESCE(pr.PendingProposals, 0) AS PendingProposals,
    COALESCE(pr.AcceptedProposals, 0) AS AcceptedProposals,
    COALESCE(p.TotalProjects, 0) AS TotalProjects,
    COALESCE(p.AssignedProjects, 0) AS AssignedProjects,
    COALESCE(p.InProgressProjects, 0) AS InProgressProjects,
    COALESCE(p.SubmittedProjects, 0) AS SubmittedProjects,
    COALESCE(p.CompletedProjects, 0) AS CompletedProjects,
    COALESCE(p.CancelledProjects, 0) AS CancelledProjects,
    COALESCE(p.TotalPaid, 0.00) AS TotalPaid,
    COALESCE(p.PlatformCommission, 0.00) AS PlatformCommission,
    COALESCE(p.NetEarnings, 0.00) AS NetEarnings,
    COALESCE(p.OutstandingBalance, 0.00) AS OutstandingBalance,
    dbo.fn_CalculateFreelancerRating(f.FreelancerID) AS AverageRating,
    COALESCE(r.TotalReviews, 0) AS TotalReviews,
    -- Cancelled projects remain in the completion-rate denominator.
    CAST(p.CompletedProjects * 100.00 / NULLIF(p.TotalProjects, 0)
        AS DECIMAL(5, 2)) AS CompletionRate
FROM dbo.Freelancer AS f
INNER JOIN dbo.UserAccount AS u
    ON u.UserID = f.UserID
LEFT JOIN SkillTotals AS s
    ON s.FreelancerID = f.FreelancerID
LEFT JOIN ServiceTotals AS g
    ON g.FreelancerID = f.FreelancerID
LEFT JOIN ProposalTotals AS pr
    ON pr.FreelancerID = f.FreelancerID
LEFT JOIN ProjectTotals AS p
    ON p.FreelancerID = f.FreelancerID
LEFT JOIN ReviewTotals AS r
    ON r.FreelancerID = f.FreelancerID;
GO

-- View 04: Client project summary
CREATE OR ALTER VIEW dbo.vw_ClientProjectSummary
AS
WITH ProjectTotals AS
(
    SELECT
        ClientID,
        COUNT_BIG(*) AS TotalProjects,
        COUNT_BIG(CASE WHEN ProjectStatus = 'Open' THEN 1 END) AS OpenProjects,
        COUNT_BIG(CASE WHEN ProjectStatus = 'Assigned' THEN 1 END) AS AssignedProjects,
        COUNT_BIG(CASE WHEN ProjectStatus = 'InProgress' THEN 1 END) AS InProgressProjects,
        COUNT_BIG(CASE WHEN ProjectStatus = 'Submitted' THEN 1 END) AS SubmittedProjects,
        COUNT_BIG(CASE WHEN ProjectStatus = 'Completed' THEN 1 END) AS CompletedProjects,
        COUNT_BIG(CASE WHEN ProjectStatus = 'Cancelled' THEN 1 END) AS CancelledProjects,
        SUM(TotalPaid) AS TotalSpending,
        SUM(RefundedAmount) AS RefundedAmount,
        SUM(PendingAmount) AS PendingAmount,
        SUM(OutstandingBalance) AS OutstandingBalance,
        -- Average workflow stage; cancelled projects have NULL progress.
        AVG(CAST(StageProgressPercent AS DECIMAL(5, 2))) AS AverageStageProgress
    FROM dbo.vw_ProjectPaymentSummary
    GROUP BY ClientID
),
ProposalTotals AS
(
    SELECT
        p.ClientID,
        COUNT_BIG(*) AS TotalProposals,
        COUNT_BIG(CASE WHEN pr.Status = 'Pending' THEN 1 END) AS PendingProposals,
        COUNT_BIG(CASE WHEN pr.Status = 'Accepted' THEN 1 END) AS AcceptedProposals
    FROM dbo.Proposal AS pr
    INNER JOIN dbo.Project AS p
        ON p.ProjectID = pr.ProjectID
    GROUP BY p.ClientID
),
RequestTotals AS
(
    SELECT
        ClientID,
        COUNT_BIG(*) AS TotalServiceRequests,
        COUNT_BIG(CASE WHEN Status = 'Pending' THEN 1 END) AS PendingServiceRequests,
        COUNT_BIG(CASE WHEN Status = 'Accepted' THEN 1 END) AS AcceptedServiceRequests
    FROM dbo.ServiceRequest
    GROUP BY ClientID
)
SELECT
    c.ClientID,
    c.UserID,
    CONCAT(u.FirstName, N' ', u.LastName) AS ClientName,
    u.Status AS AccountStatus,
    c.ClientType,
    c.OrganizationName,
    COALESCE(p.TotalProjects, 0) AS TotalProjects,
    COALESCE(p.OpenProjects, 0) AS OpenProjects,
    COALESCE(p.AssignedProjects, 0) AS AssignedProjects,
    COALESCE(p.InProgressProjects, 0) AS InProgressProjects,
    COALESCE(p.SubmittedProjects, 0) AS SubmittedProjects,
    COALESCE(p.CompletedProjects, 0) AS CompletedProjects,
    COALESCE(p.CancelledProjects, 0) AS CancelledProjects,
    COALESCE(pr.TotalProposals, 0) AS TotalProposals,
    COALESCE(pr.PendingProposals, 0) AS PendingProposals,
    COALESCE(pr.AcceptedProposals, 0) AS AcceptedProposals,
    COALESCE(r.TotalServiceRequests, 0) AS TotalServiceRequests,
    COALESCE(r.PendingServiceRequests, 0) AS PendingServiceRequests,
    COALESCE(r.AcceptedServiceRequests, 0) AS AcceptedServiceRequests,
    COALESCE(p.TotalSpending, 0.00) AS TotalSpending,
    COALESCE(p.RefundedAmount, 0.00) AS RefundedAmount,
    COALESCE(p.PendingAmount, 0.00) AS PendingAmount,
    COALESCE(p.OutstandingBalance, 0.00) AS OutstandingBalance,
    CAST(p.AverageStageProgress AS DECIMAL(5, 2)) AS AverageStageProgress,
    -- All projects, including cancelled projects, count in this rate.
    CAST(p.CompletedProjects * 100.00 / NULLIF(p.TotalProjects, 0)
        AS DECIMAL(5, 2)) AS CompletionRate
FROM dbo.Client AS c
INNER JOIN dbo.UserAccount AS u
    ON u.UserID = c.UserID
LEFT JOIN ProjectTotals AS p
    ON p.ClientID = c.ClientID
LEFT JOIN ProposalTotals AS pr
    ON pr.ClientID = c.ClientID
LEFT JOIN RequestTotals AS r
    ON r.ClientID = c.ClientID;
GO

-- Stored procedure 01: Accept a project proposal
CREATE OR ALTER PROCEDURE dbo.usp_AcceptProposal
    @ProposalID INT,
    @ClientUserID INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET IMPLICIT_TRANSACTIONS OFF;
    SET ANSI_WARNINGS ON;
    SET ANSI_PADDING ON;
    SET CONCAT_NULL_YIELDS_NULL ON;
    SET ARITHABORT ON;
    SET NUMERIC_ROUNDABORT OFF;

    DECLARE
        @EntryTranCount INT = @@TRANCOUNT,
        @SavepointCreated BIT = 0,
        @ContextChanged BIT = 0,
        @PreviousUser SQL_VARIANT = SESSION_CONTEXT(N'UserID'),
        @ProjectID INT,
        @OwnerUserID INT,
        @FreelancerID INT,
        @ProjectType VARCHAR(20),
        @ProjectStatus VARCHAR(20),
        @ProposalStatus VARCHAR(20),
        @Amount DECIMAL(12, 2),
        @DeliveryDays SMALLINT,
        @ProjectUpdatedAt DATETIME2(0),
        @Now DATETIME2(0),
        @DueAt DATETIME2(0),
        @AssignmentID INT;

    BEGIN TRY
        IF @ProposalID IS NULL OR @ProposalID <= 0
            OR @ClientUserID IS NULL OR @ClientUserID <= 0
            THROW 51001, 'Invalid input parameters.', 1;

        IF @EntryTranCount = 0
            BEGIN TRANSACTION;
        ELSE
        BEGIN
            SAVE TRANSACTION AcceptProposalSave;
            SET @SavepointCreated = 1;
        END;

        -- Locate the project, then serialize acceptance on its row.
        SELECT @ProjectID = ProjectID
        FROM dbo.Proposal
        WHERE ProposalID = @ProposalID;
        IF @ProjectID IS NULL
            THROW 51002, 'Proposal does not exist.', 1;

        SELECT
            @ProjectType = p.ProjectType,
            @ProjectStatus = p.Status,
            @ProjectUpdatedAt = p.UpdatedAt,
            @OwnerUserID = c.UserID
        FROM dbo.Project AS p WITH (UPDLOCK, HOLDLOCK)
        JOIN dbo.Client AS c WITH (HOLDLOCK)
            ON c.ClientID = p.ClientID
        WHERE p.ProjectID = @ProjectID;

        IF NOT EXISTS (
            SELECT 1
            FROM dbo.Client AS c WITH (HOLDLOCK)
            JOIN dbo.UserAccount AS u WITH (HOLDLOCK)
                ON u.UserID = c.UserID
            JOIN dbo.Role AS r WITH (HOLDLOCK)
                ON r.RoleID = u.RoleID
            WHERE u.UserID = @ClientUserID AND u.Status = 'Active'
                AND r.RoleName = 'Client'
        )
            THROW 51003, 'Invalid or inactive client account.', 1;

        IF @OwnerUserID IS NULL OR @OwnerUserID <> @ClientUserID
            THROW 51004, 'Client does not own the project.', 1;

        IF @ProjectType <> 'Posted'
            THROW 51005, 'Project is not a posted project.', 1;

        IF @ProjectStatus <> 'Open'
            THROW 51006, 'Project is not Open.', 1;

        -- Re-read the selected proposal under a transaction lock.
        SELECT
            @FreelancerID = FreelancerID,
            @ProposalStatus = Status,
            @Amount = ProposedAmount,
            @DeliveryDays = EstimatedDeliveryDays
        FROM dbo.Proposal WITH (UPDLOCK, HOLDLOCK)
        WHERE ProposalID = @ProposalID AND ProjectID = @ProjectID;
        IF @FreelancerID IS NULL
            THROW 51002, 'Proposal no longer belongs to the project.', 1;

        IF @ProposalStatus <> 'Pending'
            THROW 51007, 'Proposal is not Pending.', 1;

        IF NOT EXISTS (
            SELECT 1
            FROM dbo.Freelancer AS f WITH (HOLDLOCK)
            JOIN dbo.UserAccount AS u WITH (HOLDLOCK)
                ON u.UserID = f.UserID
            JOIN dbo.Role AS r WITH (HOLDLOCK)
                ON r.RoleID = u.RoleID
            WHERE f.FreelancerID = @FreelancerID AND u.Status = 'Active'
                AND r.RoleName = 'Freelancer'
        )
            THROW 51008, 'Invalid or inactive freelancer account.', 1;

        IF EXISTS (
            SELECT 1
            FROM dbo.Assignment WITH (UPDLOCK, HOLDLOCK)
            WHERE ProjectID = @ProjectID
        )
            THROW 51009, 'Project already has an assignment.', 1;

        IF EXISTS (
            SELECT 1
            FROM dbo.Proposal WITH (UPDLOCK, HOLDLOCK)
            WHERE ProjectID = @ProjectID AND Status = 'Accepted'
        )
            THROW 51010, 'Project already has an accepted proposal.', 1;

        SET @Now = SYSUTCDATETIME();
        IF @Now < @ProjectUpdatedAt OR EXISTS (
            SELECT 1
            FROM dbo.Proposal WITH (UPDLOCK, HOLDLOCK)
            WHERE ProjectID = @ProjectID AND Status = 'Pending'
                AND (SubmittedAt > @Now OR UpdatedAt > @Now)
        )
            THROW 51011, 'Invalid timestamp chronology.', 1;
        SET @DueAt = DATEADD(DAY, @DeliveryDays, @Now);

        EXEC sys.sp_set_session_context @key = N'UserID', @value = @ClientUserID;
        SET @ContextChanged = 1;

        -- The assignment trigger requires an accepted proposal and an Open project.
        UPDATE dbo.Proposal
        SET
            Status = 'Accepted',
            DecisionAt = @Now,
            UpdatedAt = @Now
        WHERE ProposalID = @ProposalID;

        UPDATE dbo.Proposal
        SET
            Status = 'Rejected',
            DecisionAt = @Now,
            UpdatedAt = @Now
        WHERE ProjectID = @ProjectID AND ProposalID <> @ProposalID
            AND Status = 'Pending';

        INSERT dbo.Assignment (ProjectID, FreelancerID, ProposalID, RequestID,
            AgreedAmount, AssignedAt, DueAt, Status, UpdatedAt)
        VALUES (@ProjectID, @FreelancerID, @ProposalID, NULL,
            @Amount, @Now, @DueAt, 'Active', @Now);
        SET @AssignmentID = CONVERT(INT, SCOPE_IDENTITY());

        EXEC sys.sp_set_session_context @key = N'UserID', @value = @PreviousUser;
        SET @ContextChanged = 0;
        IF @EntryTranCount = 0
            COMMIT TRANSACTION;

        SELECT
            @AssignmentID AS AssignmentID,
            @ProjectID AS ProjectID,
            @ProposalID AS ProposalID,
            @FreelancerID AS FreelancerID,
            @Amount AS AgreedAmount,
            @Now AS AssignedAt,
            @DueAt AS DueAt;
    END TRY
    BEGIN CATCH
        IF @EntryTranCount = 0 AND XACT_STATE() <> 0
            ROLLBACK TRANSACTION;
        ELSE IF @SavepointCreated = 1 AND XACT_STATE() = 1
            ROLLBACK TRANSACTION AcceptProposalSave;

        -- The caller must roll back an uncommittable transaction.
        IF @ContextChanged = 1
            EXEC sys.sp_set_session_context @key = N'UserID', @value = @PreviousUser;
        THROW;
    END CATCH;
END;
GO

-- Stored procedure 02: Accept a service request
CREATE OR ALTER PROCEDURE dbo.usp_AcceptServiceRequest
    @RequestID INT,
    @FreelancerUserID INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET IMPLICIT_TRANSACTIONS OFF;
    SET ANSI_WARNINGS ON;
    SET ANSI_PADDING ON;
    SET CONCAT_NULL_YIELDS_NULL ON;
    SET ARITHABORT ON;
    SET NUMERIC_ROUNDABORT OFF;

    DECLARE
        @EntryTranCount INT = @@TRANCOUNT,
        @SavepointCreated BIT = 0,
        @ContextChanged BIT = 0,
        @PreviousUser SQL_VARIANT = SESSION_CONTEXT(N'UserID'),
        @ClientID INT,
        @ServiceID INT,
        @FreelancerID INT,
        @OwnerUserID INT,
        @CategoryID INT,
        @Title NVARCHAR(200),
        @Requirements NVARCHAR(MAX),
        @RequestStatus VARCHAR(20),
        @ServiceStatus VARCHAR(20),
        @Amount DECIMAL(12, 2),
        @DeliveryDays SMALLINT,
        @RequestedAt DATETIME2(0),
        @RequestUpdatedAt DATETIME2(0),
        @Now DATETIME2(0),
        @DueAt DATETIME2(0),
        @ProjectID INT,
        @AssignmentID INT;

    BEGIN TRY
        IF @RequestID IS NULL OR @RequestID <= 0
            OR @FreelancerUserID IS NULL OR @FreelancerUserID <= 0
            THROW 51101, 'Invalid input parameters.', 1;

        IF @EntryTranCount = 0
            BEGIN TRANSACTION;
        ELSE
        BEGIN
            SAVE TRANSACTION AcceptRequestSave;
            SET @SavepointCreated = 1;
        END;

        -- Serialize competing acceptance attempts on the request row.
        SELECT
            @ClientID = ClientID,
            @ServiceID = ServiceID,
            @Requirements = Requirements,
            @Amount = RequestedAmount,
            @DeliveryDays = RequestedDeliveryDays,
            @RequestStatus = Status,
            @RequestedAt = RequestedAt,
            @RequestUpdatedAt = UpdatedAt
        FROM dbo.ServiceRequest WITH (UPDLOCK, HOLDLOCK)
        WHERE RequestID = @RequestID;
        IF @ServiceID IS NULL
            THROW 51102, 'Service request does not exist.', 1;

        SELECT
            @FreelancerID = s.FreelancerID,
            @CategoryID = s.CategoryID,
            @Title = s.Title,
            @ServiceStatus = s.Status,
            @OwnerUserID = f.UserID
        FROM dbo.AIService AS s WITH (HOLDLOCK)
        JOIN dbo.Freelancer AS f WITH (HOLDLOCK)
            ON f.FreelancerID = s.FreelancerID
        WHERE s.ServiceID = @ServiceID;
        IF NOT EXISTS (
            SELECT 1
            FROM dbo.Freelancer AS f WITH (HOLDLOCK)
            JOIN dbo.UserAccount AS u WITH (HOLDLOCK)
                ON u.UserID = f.UserID
            JOIN dbo.Role AS r WITH (HOLDLOCK)
                ON r.RoleID = u.RoleID
            WHERE u.UserID = @FreelancerUserID AND u.Status = 'Active'
                AND r.RoleName = 'Freelancer'
        )
            THROW 51103, 'Invalid or inactive freelancer account.', 1;

        IF @OwnerUserID IS NULL OR @OwnerUserID <> @FreelancerUserID
            THROW 51104, 'Freelancer does not own the service listing.', 1;

        IF @RequestStatus <> 'Pending'
            THROW 51105, 'Service request is not Pending.', 1;

        IF @ServiceStatus <> 'Active'
            THROW 51106, 'Service listing is not Active.', 1;

        IF NOT EXISTS (
            SELECT 1
            FROM dbo.Client AS c WITH (HOLDLOCK)
            JOIN dbo.UserAccount AS u WITH (HOLDLOCK)
                ON u.UserID = c.UserID
            JOIN dbo.Role AS r WITH (HOLDLOCK)
                ON r.RoleID = u.RoleID
            WHERE c.ClientID = @ClientID AND u.Status = 'Active'
                AND r.RoleName = 'Client'
        )
            THROW 51107, 'Invalid or inactive client account.', 1;

        IF EXISTS (
            SELECT 1
            FROM dbo.Assignment WITH (UPDLOCK, HOLDLOCK)
            WHERE RequestID = @RequestID
        )
            THROW 51108, 'Service request already has an assignment.', 1;

        SET @Now = SYSUTCDATETIME();
        IF @Now < @RequestedAt OR @Now < @RequestUpdatedAt
            THROW 51109, 'Invalid timestamp chronology.', 1;
        SET @DueAt = DATEADD(DAY, @DeliveryDays, @Now);
        EXEC sys.sp_set_session_context @key = N'UserID', @value = @FreelancerUserID;
        SET @ContextChanged = 1;

        -- Service projects begin as Assigned; use the requested terms.
        INSERT dbo.Project (ClientID, CategoryID, Title, Description, ProjectType,
            Budget, Deadline, Status, CreatedAt, UpdatedAt)
        VALUES (@ClientID, @CategoryID, @Title, @Requirements, 'Service',
            @Amount, @DueAt, 'Assigned', @Now, @Now);
        SET @ProjectID = CONVERT(INT, SCOPE_IDENTITY());

        UPDATE dbo.ServiceRequest
        SET
            Status = 'Accepted',
            DecisionAt = @Now,
            UpdatedAt = @Now
        WHERE RequestID = @RequestID;

        INSERT dbo.Assignment (ProjectID, FreelancerID, ProposalID, RequestID,
            AgreedAmount, AssignedAt, DueAt, Status, UpdatedAt)
        VALUES (@ProjectID, @FreelancerID, NULL, @RequestID,
            @Amount, @Now, @DueAt, 'Active', @Now);
        SET @AssignmentID = CONVERT(INT, SCOPE_IDENTITY());

        EXEC sys.sp_set_session_context @key = N'UserID', @value = @PreviousUser;
        SET @ContextChanged = 0;
        IF @EntryTranCount = 0
            COMMIT TRANSACTION;

        SELECT
            @AssignmentID AS AssignmentID,
            @ProjectID AS ProjectID,
            @RequestID AS RequestID,
            @FreelancerID AS FreelancerID,
            @Amount AS AgreedAmount,
            @Now AS AssignedAt,
            @DueAt AS DueAt;
    END TRY
    BEGIN CATCH
        IF @EntryTranCount = 0 AND XACT_STATE() <> 0
            ROLLBACK TRANSACTION;
        ELSE IF @SavepointCreated = 1 AND XACT_STATE() = 1
            ROLLBACK TRANSACTION AcceptRequestSave;

        -- The caller must roll back an uncommittable transaction.
        IF @ContextChanged = 1
            EXEC sys.sp_set_session_context @key = N'UserID', @value = @PreviousUser;
        THROW;
    END CATCH;
END;
GO

-- Stored procedure 03: Record a simulated project payment
CREATE OR ALTER PROCEDURE dbo.usp_RecordPayment
    @AssignmentID INT,
    @ClientUserID INT,
    @Amount DECIMAL(12, 2),
    @PaymentMethod VARCHAR(100),
    @TransactionReference NVARCHAR(4000)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET IMPLICIT_TRANSACTIONS OFF;
    SET ANSI_WARNINGS ON;
    SET ANSI_PADDING ON;
    SET CONCAT_NULL_YIELDS_NULL ON;
    SET ARITHABORT ON;
    SET NUMERIC_ROUNDABORT OFF;

    DECLARE
        @EntryTranCount INT = @@TRANCOUNT,
        @SavepointCreated BIT = 0,
        @ProjectID INT,
        @AssignmentStatus VARCHAR(20),
        @AssignedAt DATETIME2(0),
        @Reference NVARCHAR(100),
        @PaymentID INT,
        @ExistingAssignmentID INT,
        @ExistingAmount DECIMAL(12, 2),
        @ExistingMethod VARCHAR(30),
        @Status VARCHAR(20),
        @Balance DECIMAL(12, 2),
        @PaidAt DATETIME2(0),
        @Now DATETIME2(0),
        @IsReplay BIT = 0;

    BEGIN TRY
        IF @AssignmentID IS NULL OR @AssignmentID <= 0
            OR @ClientUserID IS NULL OR @ClientUserID <= 0
            OR @Amount IS NULL OR @Amount <= 0
            THROW 51201, 'Invalid assignment, client or payment amount.', 1;

        IF @PaymentMethod IS NULL OR @PaymentMethod NOT IN ('Card', 'BankTransfer', 'DigitalWallet')
            THROW 51202, 'Invalid payment method.', 1;

        IF @TransactionReference IS NULL OR LEN(TRIM(@TransactionReference)) = 0
            OR DATALENGTH(TRIM(@TransactionReference)) > 200
            THROW 51203, 'Invalid transaction reference.', 1;
        SET @Reference = TRIM(@TransactionReference);
        SET @PaymentMethod = CASE @PaymentMethod WHEN 'Card' THEN 'Card'
            WHEN 'BankTransfer' THEN 'BankTransfer' ELSE 'DigitalWallet' END;

        IF @EntryTranCount = 0
            BEGIN TRANSACTION;
        ELSE
        BEGIN
            SAVE TRANSACTION RecordPaymentSave;
            SET @SavepointCreated = 1;
        END;

        -- Serialize payment operations on the assignment before reading payments.
        SELECT
            @ProjectID = ProjectID,
            @AssignmentStatus = Status,
            @AssignedAt = AssignedAt
        FROM dbo.Assignment WITH (UPDLOCK, HOLDLOCK)
        WHERE AssignmentID = @AssignmentID;
        IF @ProjectID IS NULL
            THROW 51204, 'Assignment does not exist.', 1;

        IF NOT EXISTS (
            SELECT 1
            FROM dbo.Client AS c WITH (HOLDLOCK)
            JOIN dbo.UserAccount AS u WITH (HOLDLOCK)
                ON u.UserID = c.UserID
            JOIN dbo.Role AS r WITH (HOLDLOCK)
                ON r.RoleID = u.RoleID
            WHERE c.UserID = @ClientUserID AND u.Status = 'Active' AND r.RoleName = 'Client'
        )
            THROW 51205, 'Invalid or inactive client account.', 1;

        IF NOT EXISTS (
            SELECT 1
            FROM dbo.Project AS p WITH (HOLDLOCK)
            JOIN dbo.Client AS c WITH (HOLDLOCK)
                ON c.ClientID = p.ClientID
            WHERE p.ProjectID = @ProjectID AND c.UserID = @ClientUserID
        )
            THROW 51206, 'Client does not own the project.', 1;

        -- Lock the reference lookup to protect retries and cross-assignment collisions.
        SELECT
            @PaymentID = PaymentID,
            @ExistingAssignmentID = AssignmentID,
            @ExistingAmount = Amount,
            @ExistingMethod = PaymentMethod,
            @Status = Status,
            @PaidAt = PaidAt,
            @Reference = TransactionReference
        FROM dbo.Payment WITH (UPDLOCK, HOLDLOCK)
        WHERE TransactionReference = @Reference;
        IF @PaymentID IS NOT NULL
        BEGIN
            IF @ExistingAssignmentID <> @AssignmentID OR @ExistingAmount <> @Amount
                OR @ExistingMethod <> @PaymentMethod
                THROW 51207, 'Transaction reference already used with different payment details.', 1;
            SET @IsReplay = 1;
        END
        ELSE
        BEGIN
            IF @AssignmentStatus <> 'Active'
                THROW 51208, 'New payments require an active assignment.', 1;
            SET @Balance = dbo.fn_CalculateOutstandingBalance(@AssignmentID);
            IF @Balance IS NULL OR @Amount > @Balance
                THROW 51209, 'Payment exceeds the outstanding balance.', 1;
            SET @Now = SYSUTCDATETIME();
            IF @Now < @AssignedAt
                THROW 51210, 'Payment timestamp precedes assignment creation.', 1;

            INSERT dbo.Payment (AssignmentID, TransactionReference, Amount, PaymentMethod,
                Status, CreatedAt, PaidAt, UpdatedAt)
            VALUES (@AssignmentID, @Reference, @Amount, @PaymentMethod,
                'Completed', @Now, @Now, @Now);
            SET @PaymentID = CONVERT(INT, SCOPE_IDENTITY());
            SET @Status = 'Completed';
            SET @PaidAt = @Now;
        END;

        SET @Balance = dbo.fn_CalculateOutstandingBalance(@AssignmentID);
        -- No project change is made, so the caller's session context is untouched.
        IF @EntryTranCount = 0
            COMMIT TRANSACTION;

        SELECT
            @PaymentID AS PaymentID,
            @AssignmentID AS AssignmentID,
            @Reference AS TransactionReference,
            @Amount AS Amount,
            @Status AS PaymentStatus,
            @PaidAt AS PaidAt,
            @Balance AS OutstandingBalance,
            @IsReplay AS IsReplay;
    END TRY
    BEGIN CATCH
        IF @EntryTranCount = 0 AND XACT_STATE() <> 0
            ROLLBACK TRANSACTION;
        ELSE IF @SavepointCreated = 1 AND XACT_STATE() = 1
            ROLLBACK TRANSACTION RecordPaymentSave;
        -- An uncommittable caller transaction requires a full caller rollback.
        THROW;
    END CATCH;
END;
GO

-- Stored procedure 04: Update project status
CREATE OR ALTER PROCEDURE dbo.usp_UpdateProjectStatus
    @ProjectID INT,
    @ActingUserID INT,
    @NewStatus VARCHAR(30)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET IMPLICIT_TRANSACTIONS OFF;
    SET ANSI_WARNINGS ON;
    SET ANSI_PADDING ON;
    SET CONCAT_NULL_YIELDS_NULL ON;
    SET ARITHABORT ON;
    SET NUMERIC_ROUNDABORT OFF;

    DECLARE
        @EntryTranCount INT = @@TRANCOUNT,
        @SavepointCreated BIT = 0,
        @ContextChanged BIT = 0,
        @PreviousUser SQL_VARIANT = SESSION_CONTEXT(N'UserID'),
        @AssignmentID INT,
        @FreelancerUserID INT,
        @OwnerUserID INT,
        @AssignmentStatus VARCHAR(20),
        @OldStatus VARCHAR(20),
        @RoleName VARCHAR(30),
        @ProjectUpdatedAt DATETIME2(0),
        @AssignmentUpdatedAt DATETIME2(0),
        @AgreedAmount DECIMAL(12, 2),
        @TotalPaid DECIMAL(12, 2),
        @Now DATETIME2(0),
        @RequiredRole VARCHAR(30),
        @RequiredUserID INT;

    BEGIN TRY
        IF @ProjectID IS NULL OR @ProjectID <= 0
            OR @ActingUserID IS NULL OR @ActingUserID <= 0
            THROW 51301, 'Invalid project or acting user ID.', 1;

        IF @NewStatus IS NULL OR @NewStatus NOT IN ('InProgress', 'Submitted', 'Completed', 'Cancelled')
            THROW 51302, 'Unsupported target project status.', 1;
        SET @NewStatus = CASE @NewStatus WHEN 'InProgress' THEN 'InProgress'
            WHEN 'Submitted' THEN 'Submitted' WHEN 'Completed' THEN 'Completed' ELSE 'Cancelled' END;

        IF @EntryTranCount = 0
            BEGIN TRANSACTION;
        ELSE
        BEGIN
            SAVE TRANSACTION UpdateProjectSave;
            SET @SavepointCreated = 1;
        END;

        -- For assigned projects, follow the payment procedure's lock order.
        SELECT @AssignmentID = AssignmentID
        FROM dbo.Assignment
        WHERE ProjectID = @ProjectID;
        IF @AssignmentID IS NOT NULL
            SELECT
                @AssignmentStatus = a.Status,
                @AssignmentUpdatedAt = a.UpdatedAt,
                @AgreedAmount = a.AgreedAmount,
                @FreelancerUserID = f.UserID
            FROM dbo.Assignment AS a WITH (UPDLOCK, HOLDLOCK)
            JOIN dbo.Freelancer AS f WITH (HOLDLOCK)
                ON f.FreelancerID = a.FreelancerID
            WHERE a.AssignmentID = @AssignmentID AND a.ProjectID = @ProjectID;

        SELECT
            @OldStatus = p.Status,
            @ProjectUpdatedAt = p.UpdatedAt,
            @OwnerUserID = c.UserID
        FROM dbo.Project AS p WITH (UPDLOCK, HOLDLOCK)
        JOIN dbo.Client AS c WITH (HOLDLOCK)
            ON c.ClientID = p.ClientID
        WHERE p.ProjectID = @ProjectID;
        IF @OldStatus IS NULL
            THROW 51303, 'Project does not exist.', 1;
        -- If acceptance won the race before we locked the project, retry safely.
        IF (@AssignmentID IS NULL AND EXISTS (SELECT 1 FROM dbo.Assignment WITH (UPDLOCK, HOLDLOCK)
                WHERE ProjectID = @ProjectID))
            OR (@AssignmentID IS NOT NULL AND @AssignmentStatus IS NULL)
            THROW 51309, 'Project assignment changed; retry the operation.', 1;

        SELECT @RoleName = r.RoleName
        FROM dbo.UserAccount AS u WITH (HOLDLOCK)
        JOIN dbo.Role AS r WITH (HOLDLOCK)
            ON r.RoleID = u.RoleID
        WHERE u.UserID = @ActingUserID AND u.Status = 'Active';
        IF @RoleName IS NULL
            THROW 51304, 'Invalid or inactive acting account.', 1;

        -- Determine the permitted transition and its responsible actor.
        IF (@OldStatus = 'Assigned' AND @NewStatus = 'InProgress')
            OR (@OldStatus = 'InProgress' AND @NewStatus = 'Submitted')
            SELECT @RequiredRole = 'Freelancer', @RequiredUserID = @FreelancerUserID;
        ELSE IF (@OldStatus = 'Submitted' AND @NewStatus IN ('InProgress', 'Completed'))
            OR (@OldStatus IN ('Open', 'Assigned', 'InProgress', 'Submitted') AND @NewStatus = 'Cancelled')
            SELECT @RequiredRole = 'Client', @RequiredUserID = @OwnerUserID;
        ELSE
            THROW 51305, 'Invalid project status transition.', 1;

        IF @RequiredUserID IS NULL OR @RequiredUserID <> @ActingUserID OR @RoleName <> @RequiredRole
            THROW 51306, 'Acting user is not authorized for this transition.', 1;

        IF (@OldStatus = 'Open' AND @AssignmentID IS NOT NULL)
            OR (@OldStatus <> 'Open' AND (@AssignmentID IS NULL OR @AssignmentStatus <> 'Active'))
            THROW 51309, 'Project and assignment states are inconsistent.', 1;

        SET @Now = SYSUTCDATETIME();
        IF @Now < @ProjectUpdatedAt OR @Now < @AssignmentUpdatedAt
            THROW 51310, 'Invalid timestamp chronology.', 1;

        IF @NewStatus IN ('Completed', 'Cancelled') AND @AssignmentID IS NOT NULL
        BEGIN
            -- Use the existing function for early feedback; Trigger 02 also enforces these rules.
            SET @TotalPaid = dbo.fn_CalculateTotalPaid(@AssignmentID);
            IF @NewStatus = 'Completed' AND @TotalPaid <> @AgreedAmount
                THROW 51307, 'Full payment is required before project completion.', 1;

            IF @NewStatus = 'Cancelled' AND @TotalPaid <> 0
                THROW 51308, 'Completed payments must be refunded before cancellation.', 1;

            IF EXISTS (
                SELECT 1
                FROM dbo.Payment WITH (UPDLOCK, HOLDLOCK)
                WHERE AssignmentID = @AssignmentID AND Status = 'Pending' AND UpdatedAt > @Now
            )
                THROW 51310, 'Invalid pending payment timestamp.', 1;
        END;
        IF @OldStatus = 'Open'
        BEGIN
            IF EXISTS (
                SELECT 1
                FROM dbo.Proposal WITH (UPDLOCK, HOLDLOCK)
                WHERE ProjectID = @ProjectID AND Status = 'Accepted'
            )
                THROW 51309, 'Open project has an accepted proposal without an assignment.', 1;

            IF EXISTS (
                SELECT 1
                FROM dbo.Proposal WITH (UPDLOCK, HOLDLOCK)
                WHERE ProjectID = @ProjectID AND Status = 'Pending' AND UpdatedAt > @Now
            )
                THROW 51310, 'Invalid pending proposal timestamp.', 1;
        END;

        EXEC sys.sp_set_session_context @key = N'UserID', @value = @ActingUserID;
        SET @ContextChanged = 1;

        IF @AssignmentID IS NOT NULL AND @NewStatus IN ('Completed', 'Cancelled')
        BEGIN
            -- Trigger 02 synchronizes project status and cancels pending payments on cancellation.
            UPDATE dbo.Assignment
            SET
                Status = @NewStatus,
                UpdatedAt = @Now,
                CompletedAt = CASE WHEN @NewStatus = 'Completed' THEN @Now ELSE NULL END
            WHERE AssignmentID = @AssignmentID;
            -- A fully paid, completed assignment cannot accept further payments.
            IF @NewStatus = 'Completed'
                UPDATE dbo.Payment
                SET
                    Status = 'Cancelled',
                    UpdatedAt = @Now
                WHERE AssignmentID = @AssignmentID AND Status = 'Pending';
        END
        ELSE
        BEGIN
            IF @OldStatus = 'Open'
                UPDATE dbo.Proposal
                SET
                    Status = 'Rejected',
                    DecisionAt = @Now,
                    UpdatedAt = @Now
                WHERE ProjectID = @ProjectID AND Status = 'Pending';
            UPDATE dbo.Project
            SET
                Status = @NewStatus,
                UpdatedAt = @Now
            WHERE ProjectID = @ProjectID;
        END;

        SELECT @AssignmentStatus = Status
        FROM dbo.Assignment
        WHERE AssignmentID = @AssignmentID;
        EXEC sys.sp_set_session_context @key = N'UserID', @value = @PreviousUser;
        SET @ContextChanged = 0;
        IF @EntryTranCount = 0
            COMMIT TRANSACTION;
        SELECT
            @ProjectID AS ProjectID,
            @OldStatus AS PreviousStatus,
            @NewStatus AS ProjectStatus,
            @AssignmentID AS AssignmentID,
            @AssignmentStatus AS AssignmentStatus,
            @Now AS ActionAt;
    END TRY
    BEGIN CATCH
        IF @EntryTranCount = 0 AND XACT_STATE() <> 0
            ROLLBACK TRANSACTION;
        ELSE IF @SavepointCreated = 1 AND XACT_STATE() = 1
            ROLLBACK TRANSACTION UpdateProjectSave;
        -- The caller must roll back an uncommittable transaction.
        IF @ContextChanged = 1
            EXEC sys.sp_set_session_context @key = N'UserID', @value = @PreviousUser;
        THROW;
    END CATCH;
END;
GO

-- Stored procedure 05: Find matching freelancers
CREATE OR ALTER PROCEDURE dbo.usp_FindMatchingFreelancers
    @ProjectID INT
AS
BEGIN
    SET NOCOUNT ON;

    IF @ProjectID IS NULL OR @ProjectID <= 0
        THROW 51401, 'Invalid project ID.', 1;

    IF NOT EXISTS (
        SELECT 1
        FROM dbo.Project
        WHERE ProjectID = @ProjectID
    )
        THROW 51402, 'Project does not exist.', 1;

    IF NOT EXISTS (SELECT 1 FROM dbo.Project WHERE ProjectID = @ProjectID
                   AND ProjectType = 'Posted' AND Status = 'Open')
        THROW 51403, 'Matching requires an Open posted project.', 1;

    -- Convert proficiency labels to comparable numeric levels.
    ;WITH RequiredSkills AS
    (
        SELECT
            SkillID,
            IsMandatory,
            CASE MinimumProficiency
                WHEN 'Beginner' THEN 1
                WHEN 'Intermediate' THEN 2
                WHEN 'Advanced' THEN 3
                WHEN 'Expert' THEN 4
            END AS MinimumLevel
        FROM dbo.ProjectSkill
        WHERE ProjectID = @ProjectID
    ),
    SkillTotals AS
    (
        SELECT
            COUNT(*) AS TotalSkills,
            COUNT(CASE WHEN IsMandatory = 1 THEN 1 END) AS MandatorySkills
        FROM RequiredSkills
    ),
    Matches AS
    (
        SELECT
            fs.FreelancerID,
            COUNT(*) AS MatchedSkills,
            COUNT(CASE WHEN rs.IsMandatory = 1 THEN 1 END) AS MatchedMandatorySkills
        FROM RequiredSkills AS rs
        JOIN dbo.FreelancerSkill AS fs
            ON fs.SkillID = rs.SkillID
        WHERE CASE fs.ProficiencyLevel
                WHEN 'Beginner' THEN 1
                WHEN 'Intermediate' THEN 2
                WHEN 'Advanced' THEN 3
                WHEN 'Expert' THEN 4
            END >= rs.MinimumLevel
        GROUP BY fs.FreelancerID
    ),
    Eligible AS
    (
        SELECT
            f.FreelancerID,
            CONCAT(u.FirstName, N' ', u.LastName) AS FreelancerName,
            f.ProfessionalTitle,
            f.YearsOfExperience,
            st.TotalSkills,
            st.MandatorySkills,
            COALESCE(m.MatchedSkills, 0) AS MatchedSkills,
            COALESCE(m.MatchedMandatorySkills, 0) AS MatchedMandatorySkills,
            CAST(COALESCE(m.MatchedSkills, 0) * 100.00 / NULLIF(st.TotalSkills, 0)
                AS DECIMAL(5, 2)) AS SkillMatchPercent,
            dbo.fn_CalculateFreelancerRating(f.FreelancerID) AS AverageRating
        FROM dbo.Freelancer AS f
        JOIN dbo.UserAccount AS u
            ON u.UserID = f.UserID
        JOIN dbo.Role AS r
            ON r.RoleID = u.RoleID
        CROSS JOIN SkillTotals AS st
        LEFT JOIN Matches AS m
            ON m.FreelancerID = f.FreelancerID
        WHERE f.IsAvailable = 1 AND u.Status = 'Active' AND r.RoleName = 'Freelancer'
            AND COALESCE(m.MatchedMandatorySkills, 0) = st.MandatorySkills
    )
    SELECT
        ROW_NUMBER() OVER (ORDER BY MatchedSkills DESC, AverageRating DESC,
            FreelancerID ASC) AS MatchRank,
        FreelancerID,
        FreelancerName,
        ProfessionalTitle,
        YearsOfExperience,
        TotalSkills,
        MandatorySkills,
        MatchedSkills,
        MatchedMandatorySkills,
        SkillMatchPercent,
        AverageRating
    FROM Eligible
    ORDER BY MatchRank;
END;
GO

-- Stored procedure 06: Refund a simulated payment
CREATE OR ALTER PROCEDURE dbo.usp_RefundPayment
    @PaymentID INT,
    @AdministratorUserID INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET IMPLICIT_TRANSACTIONS OFF;
    SET ANSI_WARNINGS ON;
    SET ANSI_PADDING ON;
    SET CONCAT_NULL_YIELDS_NULL ON;
    SET ARITHABORT ON;
    SET NUMERIC_ROUNDABORT OFF;

    DECLARE
        @EntryTranCount INT = @@TRANCOUNT,
        @SavepointCreated BIT = 0,
        @AssignmentID INT,
        @AssignmentStatus VARCHAR(20),
        @Status VARCHAR(20),
        @Amount DECIMAL(12, 2),
        @UpdatedAt DATETIME2(0),
        @PaidAt DATETIME2(0),
        @Now DATETIME2(0),
        @Balance DECIMAL(12, 2);

    BEGIN TRY
        IF @PaymentID IS NULL OR @PaymentID <= 0
            OR @AdministratorUserID IS NULL OR @AdministratorUserID <= 0
            THROW 51501, 'Invalid payment or administrator ID.', 1;

        IF @EntryTranCount = 0
            BEGIN TRANSACTION;
        ELSE
        BEGIN
            SAVE TRANSACTION RefundPaymentSave;
            SET @SavepointCreated = 1;
        END;

        -- Locate the assignment, then lock it before changing payments.
        SELECT @AssignmentID = AssignmentID
        FROM dbo.Payment
        WHERE PaymentID = @PaymentID;
        IF @AssignmentID IS NULL
            THROW 51502, 'Payment does not exist.', 1;
        SELECT @AssignmentStatus = Status
        FROM dbo.Assignment WITH (UPDLOCK, HOLDLOCK)
        WHERE AssignmentID = @AssignmentID;

        IF NOT EXISTS (
            SELECT 1
            FROM dbo.UserAccount AS u WITH (HOLDLOCK)
            JOIN dbo.Role AS r WITH (HOLDLOCK)
                ON r.RoleID = u.RoleID
            WHERE u.UserID = @AdministratorUserID AND u.Status = 'Active'
                AND r.RoleName = 'Administrator'
        )
            THROW 51503, 'An active administrator is required.', 1;

        SELECT
            @Status = Status,
            @Amount = Amount,
            @UpdatedAt = UpdatedAt,
            @PaidAt = PaidAt
        FROM dbo.Payment WITH (UPDLOCK, HOLDLOCK)
        WHERE PaymentID = @PaymentID AND AssignmentID = @AssignmentID;
        IF @Status IS NULL
            THROW 51502, 'Payment does not exist.', 1;

        IF @Status <> 'Completed'
            THROW 51504, 'Only completed payments can be refunded.', 1;

        IF @AssignmentStatus IS NULL OR @AssignmentStatus <> 'Active'
            THROW 51505, 'Refunds require an active assignment.', 1;

        SET @Now = SYSUTCDATETIME();
        IF @Now < @UpdatedAt OR @Now < @PaidAt
            THROW 51506, 'Invalid refund timestamp chronology.', 1;
        UPDATE dbo.Payment
        SET
            Status = 'Refunded',
            RefundedAt = @Now,
            UpdatedAt = @Now
        WHERE PaymentID = @PaymentID;
        SET @Balance = dbo.fn_CalculateOutstandingBalance(@AssignmentID);

        IF @EntryTranCount = 0
            COMMIT TRANSACTION;
        -- No project status change; preserve the caller's session context.
        SELECT
            @PaymentID AS PaymentID,
            @AssignmentID AS AssignmentID,
            @Amount AS RefundedAmount,
            'Refunded' AS PaymentStatus,
            @Now AS RefundedAt,
            @Balance AS OutstandingBalance;
    END TRY
    BEGIN CATCH
        IF @EntryTranCount = 0 AND XACT_STATE() <> 0
            ROLLBACK TRANSACTION;
        ELSE IF @SavepointCreated = 1 AND XACT_STATE() = 1
            ROLLBACK TRANSACTION RefundPaymentSave;
        THROW;
    END CATCH;
END;
GO
