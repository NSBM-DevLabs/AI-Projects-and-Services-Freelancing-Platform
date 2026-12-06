-- AI Projects and Services Freelancing Platform
-- Database views and stored procedures
-- PUSL2019 - Information Management & Retrieval

USE AIFreelanceDB;
GO

-- View 01: Project payment summary
CREATE OR ALTER VIEW dbo.vw_ProjectPaymentSummary
AS
WITH PaymentTotals AS
(
    SELECT AssignmentID,
        SUM(CASE WHEN Status = 'Pending' THEN Amount ELSE 0.00 END) AS PendingAmount,
        SUM(CASE WHEN Status = 'Refunded' THEN Amount ELSE 0.00 END) AS RefundedAmount,
        SUM(CASE WHEN Status = 'Completed' THEN ROUND(Amount * 0.10, 2) ELSE 0.00 END) AS PlatformCommission
    FROM dbo.Payment
    GROUP BY AssignmentID
),
ProjectFinancials AS
(
    SELECT p.ProjectID, p.Title AS ProjectTitle, p.ProjectType,
        p.Status AS ProjectStatus, a.AssignmentID,
        a.Status AS AssignmentStatus, p.ClientID, a.FreelancerID,
        p.Budget, a.AgreedAmount,
        dbo.fn_CalculateTotalPaid(a.AssignmentID) AS TotalPaid,
        CASE WHEN a.AssignmentID IS NOT NULL THEN COALESCE(pt.PendingAmount, 0.00) END AS PendingAmount,
        CASE WHEN a.AssignmentID IS NOT NULL THEN COALESCE(pt.RefundedAmount, 0.00) END AS RefundedAmount,
        dbo.fn_CalculateOutstandingBalance(a.AssignmentID) AS OutstandingBalance,
        CASE WHEN a.AssignmentID IS NOT NULL THEN COALESCE(pt.PlatformCommission, 0.00) END AS PlatformCommission
    FROM dbo.Project AS p
    LEFT JOIN dbo.Assignment AS a ON a.ProjectID = p.ProjectID
    LEFT JOIN PaymentTotals AS pt ON pt.AssignmentID = a.AssignmentID
)
SELECT ProjectID, ProjectTitle, ProjectType, ProjectStatus,
    AssignmentID, AssignmentStatus, ClientID, FreelancerID,
    Budget, AgreedAmount, TotalPaid,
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
     JOIN dbo.UserAccount AS u ON u.UserID = f.UserID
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
     FROM dbo.Payment WHERE Status = 'Completed') AS PlatformRevenue,
    (SELECT COALESCE(SUM(Amount - ROUND(Amount * 0.10, 2)), 0.00)
     FROM dbo.Payment WHERE Status = 'Completed') AS FreelancerNetEarnings,
    (SELECT COUNT_BIG(*) FROM dbo.Dispute) AS TotalDisputes,
    (SELECT COUNT_BIG(*) FROM dbo.Dispute
     WHERE Status IN ('Open', 'UnderReview')) AS UnresolvedDisputes;
GO

-- View 03: Freelancer Project Summary

CREATE OR ALTER VIEW dbo.vw_FreelancerProjectSummary
AS
WITH SkillTotals AS
(
    SELECT FreelancerID, COUNT_BIG(*) AS TotalSkills
    FROM dbo.FreelancerSkill GROUP BY FreelancerID
),
ServiceTotals AS
(
    SELECT FreelancerID, COUNT_BIG(*) AS TotalServices,
        COUNT_BIG(CASE WHEN Status = 'Active' THEN 1 END) AS ActiveServices
    FROM dbo.AIService GROUP BY FreelancerID
),
ProposalTotals AS
(
    SELECT FreelancerID, COUNT_BIG(*) AS TotalProposals,
        COUNT_BIG(CASE WHEN Status = 'Pending' THEN 1 END) AS PendingProposals,
        COUNT_BIG(CASE WHEN Status = 'Accepted' THEN 1 END) AS AcceptedProposals
    FROM dbo.Proposal GROUP BY FreelancerID
),
ProjectTotals AS
(
    SELECT FreelancerID, COUNT_BIG(*) AS TotalProjects,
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
    SELECT a.FreelancerID, COUNT_BIG(*) AS TotalReviews
    FROM dbo.Assignment AS a
    INNER JOIN dbo.Project AS p ON p.ProjectID = a.ProjectID
    INNER JOIN dbo.Client AS c ON c.ClientID = p.ClientID
    INNER JOIN dbo.Review AS r ON r.AssignmentID = a.AssignmentID
        AND r.ReviewerUserID = c.UserID
    WHERE a.Status = 'Completed'
    GROUP BY a.FreelancerID
)
SELECT f.FreelancerID, f.UserID,
    CONCAT(u.FirstName, N' ', u.LastName) AS FreelancerName,
    f.ProfessionalTitle, u.Status AS AccountStatus, f.IsAvailable,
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
        AS DECIMAL(5,2)) AS CompletionRate
FROM dbo.Freelancer AS f
INNER JOIN dbo.UserAccount AS u ON u.UserID = f.UserID
LEFT JOIN SkillTotals AS s ON s.FreelancerID = f.FreelancerID
LEFT JOIN ServiceTotals AS g ON g.FreelancerID = f.FreelancerID
LEFT JOIN ProposalTotals AS pr ON pr.FreelancerID = f.FreelancerID
LEFT JOIN ProjectTotals AS p ON p.FreelancerID = f.FreelancerID
LEFT JOIN ReviewTotals AS r ON r.FreelancerID = f.FreelancerID;
GO

-- View 04: Client project summary

CREATE OR ALTER VIEW dbo.vw_ClientProjectSummary
AS
WITH ProjectTotals AS
(
    SELECT ClientID, COUNT_BIG(*) AS TotalProjects,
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
        AVG(CAST(StageProgressPercent AS DECIMAL(5,2))) AS AverageStageProgress
    FROM dbo.vw_ProjectPaymentSummary
    GROUP BY ClientID
),
ProposalTotals AS
(
    SELECT p.ClientID, COUNT_BIG(*) AS TotalProposals,
        COUNT_BIG(CASE WHEN pr.Status = 'Pending' THEN 1 END) AS PendingProposals,
        COUNT_BIG(CASE WHEN pr.Status = 'Accepted' THEN 1 END) AS AcceptedProposals
    FROM dbo.Proposal AS pr
    INNER JOIN dbo.Project AS p ON p.ProjectID = pr.ProjectID
    GROUP BY p.ClientID
),
RequestTotals AS
(
    SELECT ClientID, COUNT_BIG(*) AS TotalServiceRequests,
        COUNT_BIG(CASE WHEN Status = 'Pending' THEN 1 END) AS PendingServiceRequests,
        COUNT_BIG(CASE WHEN Status = 'Accepted' THEN 1 END) AS AcceptedServiceRequests
    FROM dbo.ServiceRequest
    GROUP BY ClientID
)
SELECT c.ClientID, c.UserID,
    CONCAT(u.FirstName, N' ', u.LastName) AS ClientName,
    u.Status AS AccountStatus, c.ClientType, c.OrganizationName,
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
    CAST(p.AverageStageProgress AS DECIMAL(5,2)) AS AverageStageProgress,
    -- All projects, including cancelled projects, count in this rate.
    CAST(p.CompletedProjects * 100.00 / NULLIF(p.TotalProjects, 0)
        AS DECIMAL(5,2)) AS CompletionRate
FROM dbo.Client AS c
INNER JOIN dbo.UserAccount AS u ON u.UserID = c.UserID
LEFT JOIN ProjectTotals AS p ON p.ClientID = c.ClientID
LEFT JOIN ProposalTotals AS pr ON pr.ClientID = c.ClientID
LEFT JOIN RequestTotals AS r ON r.ClientID = c.ClientID;
GO
