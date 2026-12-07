-- AI Projects and Services Freelancing Platform
-- PUSL2019 - Information Management & Retrieval
-- Database triggers and user-defined functions

USE AIFreelanceDB;
GO

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

-- Trigger 01: Record project status history
CREATE OR ALTER TRIGGER dbo.TR_Project_StatusHistory
ON dbo.Project
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    -- Ignore operations that do not change project status
    IF NOT EXISTS (
        SELECT 1
        FROM inserted AS i
        LEFT JOIN deleted AS d
            ON i.ProjectID = d.ProjectID
        WHERE d.ProjectID IS NULL
            OR d.Status <> i.Status
    )
        RETURN;

    DECLARE @SessionUser SQL_VARIANT =
        SESSION_CONTEXT(N'UserID');

    DECLARE @UserID INT =
        TRY_CAST(@SessionUser AS INT);

    DECLARE @ChangedAt DATETIME2(0) =
        SYSUTCDATETIME();

    -- Validate the supplied user identity
    IF @SessionUser IS NOT NULL
    BEGIN
        IF @UserID IS NULL
            THROW 50001, 'Invalid session UserID.', 1;

        IF NOT EXISTS (
            SELECT 1
            FROM dbo.UserAccount
            WHERE UserID = @UserID
        )
            THROW 50002, 'Session user does not exist.', 1;
    END;

    -- Record initial statuses and genuine status changes
    INSERT INTO dbo.ProjectStatusHistory (
        ProjectID,
        PreviousStatus,
        NewStatus,
        ChangedByUserID,
        ChangedAt
    )
    SELECT
        i.ProjectID,
        d.Status,
        i.Status,
        @UserID,
        @ChangedAt
    FROM inserted AS i
    LEFT JOIN deleted AS d
        ON i.ProjectID = d.ProjectID
    WHERE d.ProjectID IS NULL
        OR d.Status <> i.Status;
END;
GO

-- Trigger 02: Validate assignments and synchronize project status
CREATE OR ALTER TRIGGER dbo.TR_Assignment_UpdateProjectStatus
ON dbo.Assignment
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();

    -- Require new assignments to start as Active
    IF EXISTS (
        SELECT 1
        FROM inserted AS i
        LEFT JOIN deleted AS d
            ON i.AssignmentID = d.AssignmentID
        WHERE d.AssignmentID IS NULL
            AND i.Status <> 'Active'
    )
        THROW 50003, 'New assignments must have Active status.', 1;

    -- Prevent changes to assignment ownership, origin and amount
    IF EXISTS (
        SELECT 1
        FROM inserted AS i
        INNER JOIN deleted AS d
            ON i.AssignmentID = d.AssignmentID
        WHERE i.ProjectID <> d.ProjectID
            OR i.FreelancerID <> d.FreelancerID
            OR ISNULL(i.ProposalID, -1) <> ISNULL(d.ProposalID, -1)
            OR ISNULL(i.RequestID, -1) <> ISNULL(d.RequestID, -1)
            OR i.AgreedAmount <> d.AgreedAmount
    )
        THROW 50004, 'Assignment ownership, origin and agreed amount cannot be changed.', 1;

    -- Validate proposal-origin assignments
    IF EXISTS (
        SELECT 1
        FROM inserted AS i
        INNER JOIN dbo.Project AS p
            ON i.ProjectID = p.ProjectID
        LEFT JOIN dbo.Proposal AS pr
            ON i.ProposalID = pr.ProposalID
        WHERE i.ProposalID IS NOT NULL
            AND (
                p.ProjectType <> 'Posted'
                OR pr.ProposalID IS NULL
                OR pr.Status <> 'Accepted'
            )
    )
        THROW 50005, 'Assignment requires an accepted proposal for a posted project.', 1;

    -- Validate service-request-origin assignments
    IF EXISTS (
        SELECT 1
        FROM inserted AS i
        INNER JOIN dbo.Project AS p
            ON i.ProjectID = p.ProjectID
        LEFT JOIN dbo.ServiceRequest AS sr
            ON i.RequestID = sr.RequestID
        LEFT JOIN dbo.AIService AS s
            ON sr.ServiceID = s.ServiceID
        WHERE i.RequestID IS NOT NULL
            AND (
                p.ProjectType <> 'Service'
                OR sr.RequestID IS NULL
                OR sr.Status <> 'Accepted'
                OR sr.ClientID <> p.ClientID
                OR s.ServiceID IS NULL
                OR s.FreelancerID <> i.FreelancerID
            )
    )
        THROW 50006, 'Assignment requires a valid accepted service request.', 1;

    -- Prevent invalid assignment status transitions
    IF EXISTS (
        SELECT 1
        FROM inserted AS i
        INNER JOIN deleted AS d
            ON i.AssignmentID = d.AssignmentID
        WHERE i.Status <> d.Status
            AND NOT (
                d.Status = 'Active'
                AND i.Status IN ('Completed', 'Cancelled')
            )
    )
        THROW 50007, 'Invalid assignment status transition.', 1;

    -- Validate corresponding project status
    IF EXISTS (
        SELECT 1
        FROM inserted AS i
        LEFT JOIN deleted AS d
            ON i.AssignmentID = d.AssignmentID
        INNER JOIN dbo.Project AS p
            WITH (UPDLOCK, HOLDLOCK)
            ON i.ProjectID = p.ProjectID
        WHERE
            (
                d.AssignmentID IS NULL
                AND NOT (
                    (p.ProjectType = 'Posted'
                        AND p.Status = 'Open')
                    OR
                    (p.ProjectType = 'Service'
                        AND p.Status = 'Assigned')
                )
            )
            OR
            (
                d.AssignmentID IS NOT NULL
                AND i.Status = 'Active'
                AND p.Status NOT IN (
                    'Assigned', 'InProgress', 'Submitted'
                )
            )
            OR
            (
                d.Status = 'Active'
                AND i.Status = 'Completed'
                AND p.Status <> 'Submitted'
            )
            OR
            (
                d.Status = 'Active'
                AND i.Status = 'Cancelled'
                AND p.Status NOT IN (
                    'Assigned', 'InProgress', 'Submitted'
                )
            )
            OR
            (
                d.Status = 'Completed'
                AND i.Status = 'Completed'
                AND p.Status <> 'Completed'
            )
            OR
            (
                d.Status = 'Cancelled'
                AND i.Status = 'Cancelled'
                AND p.Status <> 'Cancelled'
            )
    )
        THROW 50008, 'Assignment operation conflicts with the current project status.', 1;

    -- Require full payment before completing an assignment
    IF EXISTS (
        SELECT 1
        FROM inserted AS i
        INNER JOIN deleted AS d
            ON i.AssignmentID = d.AssignmentID
        WHERE d.Status = 'Active'
            AND i.Status = 'Completed'
            AND i.AgreedAmount <> (
                SELECT COALESCE(SUM(p.Amount), 0)
                FROM dbo.Payment AS p
                    WITH (UPDLOCK, HOLDLOCK)
                WHERE p.AssignmentID = i.AssignmentID
                    AND p.Status = 'Completed'
            )
    )
        THROW 50009, 'Assignment cannot be completed until full payment is received.', 1;

    -- Prevent cancellation while completed payments remain
    IF EXISTS (
        SELECT 1
        FROM inserted AS i
        INNER JOIN deleted AS d
            ON i.AssignmentID = d.AssignmentID
        WHERE d.Status = 'Active'
            AND i.Status = 'Cancelled'
            AND EXISTS (
                SELECT 1
                FROM dbo.Payment AS p
                    WITH (UPDLOCK, HOLDLOCK)
                WHERE p.AssignmentID = i.AssignmentID
                    AND p.Status = 'Completed'
            )
    )
        THROW 50010, 'Completed payments must be refunded before cancellation.', 1;

    -- Identify projects requiring a status change
    DECLARE @ProjectChanges TABLE (
        ProjectID INT PRIMARY KEY,
        NewStatus VARCHAR(20) NOT NULL
    );

    INSERT INTO @ProjectChanges (
        ProjectID,
        NewStatus
    )
    SELECT
        i.ProjectID,
        CASE
            WHEN d.AssignmentID IS NULL THEN 'Assigned'
            WHEN i.Status = 'Completed' THEN 'Completed'
            WHEN i.Status = 'Cancelled' THEN 'Cancelled'
        END
    FROM inserted AS i
    LEFT JOIN deleted AS d
        ON i.AssignmentID = d.AssignmentID
    INNER JOIN dbo.Project AS p
        ON i.ProjectID = p.ProjectID
    WHERE
        (
            d.AssignmentID IS NULL
            AND p.ProjectType = 'Posted'
            AND p.Status = 'Open'
        )
        OR
        (
            d.Status = 'Active'
            AND i.Status IN ('Completed', 'Cancelled')
        );

    -- Prevent inconsistent project timestamps
    IF EXISTS (
        SELECT 1
        FROM @ProjectChanges AS pc
        INNER JOIN dbo.Project AS p
            ON pc.ProjectID = p.ProjectID
        WHERE @Now < p.CreatedAt
            OR @Now < p.UpdatedAt
    )
        THROW 50011, 'Project status change has an invalid timestamp.', 1;

    -- Validate pending payment timestamps before cancellation
    IF EXISTS (
        SELECT 1
        FROM dbo.Payment AS p
            WITH (UPDLOCK, HOLDLOCK)
        INNER JOIN inserted AS i
            ON p.AssignmentID = i.AssignmentID
        INNER JOIN deleted AS d
            ON i.AssignmentID = d.AssignmentID
        WHERE d.Status = 'Active'
            AND i.Status = 'Cancelled'
            AND p.Status = 'Pending'
            AND (
                @Now < p.CreatedAt
                OR @Now < p.UpdatedAt
            )
    )
        THROW 50012, 'Payment cancellation has an invalid timestamp.', 1;

    -- Cancel pending payments when an assignment is cancelled
    UPDATE p
    SET
        p.Status = 'Cancelled',
        p.UpdatedAt = @Now
    FROM dbo.Payment AS p
    INNER JOIN inserted AS i
        ON p.AssignmentID = i.AssignmentID
    INNER JOIN deleted AS d
        ON i.AssignmentID = d.AssignmentID
    WHERE d.Status = 'Active'
        AND i.Status = 'Cancelled'
        AND p.Status = 'Pending';

    -- Synchronize project status and record history through Trigger 01
    UPDATE p
    SET
        p.Status = pc.NewStatus,
        p.UpdatedAt = @Now
    FROM dbo.Project AS p
    INNER JOIN @ProjectChanges AS pc
        ON p.ProjectID = pc.ProjectID
    WHERE p.Status <> pc.NewStatus;
END;
GO

-- Trigger 03: Validate payments and prevent overpayment
CREATE OR ALTER TRIGGER dbo.TR_Payment_ValidateAmount
ON dbo.Payment
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;

    -- Prevent deletion of payment records
    IF EXISTS (
        SELECT 1
        FROM deleted AS d
        LEFT JOIN inserted AS i
            ON d.PaymentID = i.PaymentID
        WHERE i.PaymentID IS NULL
    )
        THROW 50013, 'Payment records cannot be deleted.', 1;

    IF NOT EXISTS (SELECT 1 FROM inserted)
        RETURN;

    -- Validate initial payment status
    IF EXISTS (
        SELECT 1
        FROM inserted AS i
        LEFT JOIN deleted AS d
            ON i.PaymentID = d.PaymentID
        WHERE d.PaymentID IS NULL
            AND i.Status NOT IN ('Pending', 'Completed')
    )
        THROW 50014, 'New payments must be Pending or Completed.', 1;

    -- Protect original payment details
    IF EXISTS (
        SELECT 1
        FROM inserted AS i
        INNER JOIN deleted AS d
            ON i.PaymentID = d.PaymentID
        WHERE i.AssignmentID <> d.AssignmentID
            OR i.Amount <> d.Amount
            OR i.TransactionReference <> d.TransactionReference
            OR i.PaymentMethod <> d.PaymentMethod
            OR i.CreatedAt <> d.CreatedAt
    )
        THROW 50015, 'Original payment details cannot be changed.', 1;

    -- Validate payment status transitions
    IF EXISTS (
        SELECT 1
        FROM inserted AS i
        INNER JOIN deleted AS d
            ON i.PaymentID = d.PaymentID
        WHERE i.Status <> d.Status
            AND NOT (
                (
                    d.Status = 'Pending'
                    AND i.Status IN (
                        'Completed', 'Failed', 'Cancelled'
                    )
                )
                OR
                (
                    d.Status = 'Completed'
                    AND i.Status = 'Refunded'
                )
            )
    )
        THROW 50016, 'Invalid payment status transition.', 1;

    -- Protect recorded payment timestamps
    IF EXISTS (
        SELECT 1
        FROM inserted AS i
        INNER JOIN deleted AS d
            ON i.PaymentID = d.PaymentID
        WHERE i.UpdatedAt < d.UpdatedAt
            OR (
                d.PaidAt IS NOT NULL
                AND (
                    i.PaidAt IS NULL
                    OR i.PaidAt <> d.PaidAt
                )
            )
            OR (
                d.RefundedAt IS NOT NULL
                AND (
                    i.RefundedAt IS NULL
                    OR i.RefundedAt <> d.RefundedAt
                )
            )
    )
        THROW 50017, 'Existing payment timestamps cannot be changed or moved backwards.', 1;

    -- Identify affected assignments
    DECLARE @AffectedAssignments TABLE (
        AssignmentID INT PRIMARY KEY
    );

    INSERT INTO @AffectedAssignments (AssignmentID)
    SELECT DISTINCT AssignmentID
    FROM inserted;

    -- Lock affected assignments until the transaction ends
    DECLARE @LockedAssignments TABLE (
        AssignmentID INT PRIMARY KEY,
        AgreedAmount DECIMAL(12, 2) NOT NULL,
        AssignmentStatus VARCHAR(20) NOT NULL
    );

    INSERT INTO @LockedAssignments (
        AssignmentID,
        AgreedAmount,
        AssignmentStatus
    )
    SELECT
        a.AssignmentID,
        a.AgreedAmount,
        a.Status
    FROM dbo.Assignment AS a
        WITH (UPDLOCK, HOLDLOCK)
    INNER JOIN @AffectedAssignments AS aa
        ON a.AssignmentID = aa.AssignmentID;

    -- Require active assignments for new payments
    IF EXISTS (
        SELECT 1
        FROM inserted AS i
        LEFT JOIN deleted AS d
            ON i.PaymentID = d.PaymentID
        INNER JOIN @LockedAssignments AS a
            ON i.AssignmentID = a.AssignmentID
        WHERE d.PaymentID IS NULL
            AND a.AssignmentStatus <> 'Active'
    )
        THROW 50018, 'New payments require an active assignment.', 1;

    -- Require active assignments when completing payments
    IF EXISTS (
        SELECT 1
        FROM inserted AS i
        INNER JOIN deleted AS d
            ON i.PaymentID = d.PaymentID
        INNER JOIN @LockedAssignments AS a
            ON i.AssignmentID = a.AssignmentID
        WHERE d.Status <> 'Completed'
            AND i.Status = 'Completed'
            AND a.AssignmentStatus <> 'Active'
    )
        THROW 50019, 'Payment completion requires an active assignment.', 1;

    -- Refunds are permitted only while the assignment is active.
    IF EXISTS (
        SELECT 1
        FROM inserted AS i
        JOIN deleted AS d
            ON d.PaymentID = i.PaymentID
        JOIN @LockedAssignments AS a
            ON a.AssignmentID = i.AssignmentID
        WHERE d.Status = 'Completed' AND i.Status = 'Refunded'
            AND a.AssignmentStatus <> 'Active'
    )
        THROW 50022, 'Refunds require an active assignment.', 1;

    -- Prevent pending or completed payments on cancelled assignments
    IF EXISTS (
        SELECT 1
        FROM @LockedAssignments AS a
        INNER JOIN dbo.Payment AS p
            WITH (UPDLOCK, HOLDLOCK)
            ON a.AssignmentID = p.AssignmentID
        WHERE a.AssignmentStatus = 'Cancelled'
            AND p.Status IN ('Pending', 'Completed')
    )
        THROW 50020, 'Cancelled assignments cannot have pending or completed payments.', 1;

    -- Prevent total completed payments from exceeding the agreed amount
    IF EXISTS (
        SELECT 1
        FROM @LockedAssignments AS a
        CROSS APPLY (
            SELECT COALESCE(SUM(p.Amount), 0) AS TotalPaid
            FROM dbo.Payment AS p
                WITH (UPDLOCK, HOLDLOCK)
            WHERE p.AssignmentID = a.AssignmentID
                AND p.Status = 'Completed'
        ) AS totals
        WHERE totals.TotalPaid > a.AgreedAmount
    )
        THROW 50021, 'Total completed payments cannot exceed the agreed assignment amount.', 1;
END;
GO

-- Trigger 04: Validate review eligibility
CREATE OR ALTER TRIGGER dbo.TR_Review_ValidateEligibility
ON dbo.Review
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    -- Reviews are permitted only after the assignment is completed.
    IF EXISTS (
        SELECT 1
        FROM inserted AS i
        INNER JOIN dbo.Assignment AS a
            ON i.AssignmentID = a.AssignmentID
        WHERE a.Status <> 'Completed'
    )
        THROW 50023, 'Reviews require a completed assignment.', 1;

    -- Only the project's client and assigned freelancer may review it.
    IF EXISTS (
        SELECT 1
        FROM inserted AS i
        INNER JOIN dbo.Assignment AS a
            ON i.AssignmentID = a.AssignmentID
        INNER JOIN dbo.Project AS p
            ON a.ProjectID = p.ProjectID
        INNER JOIN dbo.Client AS c
            ON p.ClientID = c.ClientID
        INNER JOIN dbo.Freelancer AS f
            ON a.FreelancerID = f.FreelancerID
        WHERE i.ReviewerUserID NOT IN (c.UserID, f.UserID)
    )
        THROW 50024, 'Only assignment participants may submit reviews.', 1;
END;
GO

-- Function 01: Calculate total paid
CREATE OR ALTER FUNCTION dbo.fn_CalculateTotalPaid
(
    @AssignmentID INT
)
RETURNS DECIMAL(12, 2)
AS
BEGIN
    -- Return NULL if the assignment does not exist.
    IF NOT EXISTS (
        SELECT 1
        FROM dbo.Assignment
        WHERE AssignmentID = @AssignmentID
    )
        RETURN NULL;

    DECLARE @TotalPaid DECIMAL(12, 2);

    -- Calculate the total of completed payments.
    SELECT @TotalPaid = COALESCE(SUM(Amount), 0.00)
    FROM dbo.Payment
    WHERE AssignmentID = @AssignmentID
        AND Status = 'Completed';

    RETURN @TotalPaid;
END;
GO

-- Function 02: Calculate outstanding balance
CREATE OR ALTER FUNCTION dbo.fn_CalculateOutstandingBalance
(
    @AssignmentID INT
)
RETURNS DECIMAL(12, 2)
AS
BEGIN
    DECLARE @AgreedAmount DECIMAL(12, 2);
    DECLARE @Status VARCHAR(20);

    -- Retrieve the contract amount and assignment status.
    SELECT
        @AgreedAmount = AgreedAmount,
        @Status = Status
    FROM dbo.Assignment
    WHERE AssignmentID = @AssignmentID;

    -- Return NULL if the assignment does not exist.
    IF @AgreedAmount IS NULL
        RETURN NULL;

    -- Closed assignments have no outstanding payment obligation.
    IF @Status IN ('Completed', 'Cancelled')
        RETURN 0.00;

    -- Reuse Function 01 to exclude unsuccessful and refunded payments.
    RETURN @AgreedAmount - dbo.fn_CalculateTotalPaid(@AssignmentID);
END;
GO

-- Function 03: Calculate freelancer rating
CREATE OR ALTER FUNCTION dbo.fn_CalculateFreelancerRating
(
    @FreelancerID INT
)
RETURNS DECIMAL(3, 2)
AS
BEGIN
    DECLARE @AverageRating DECIMAL(3, 2);

    -- Include only client reviews of completed assignments.
    -- Convert ratings before averaging to preserve decimal values.
    SELECT @AverageRating = AVG(CAST(r.Rating AS DECIMAL(5, 2)))
    FROM dbo.Assignment AS a
    INNER JOIN dbo.Project AS p
        ON p.ProjectID = a.ProjectID
    INNER JOIN dbo.Client AS c
        ON c.ClientID = p.ClientID
    INNER JOIN dbo.Review AS r
        ON r.AssignmentID = a.AssignmentID
        AND r.ReviewerUserID = c.UserID
    WHERE a.FreelancerID = @FreelancerID
        AND a.Status = 'Completed';

    -- AVG returns NULL when no qualifying reviews exist.
    RETURN @AverageRating;
END;
GO
