-- AI Projects and Services Freelancing Platform
-- PUSL2019 - Information Management & Retrieval
-- Complete database installation and demonstration data
-- Requires SQL Server 2017 or later; target: SQL Server 2025 Express.
-- Run once in a new query window. Existing databases are not replaced.
-- Demo accounts use the README demo password; never use it for real accounts.

USE master;
GO

SET NOCOUNT ON;
SET IMPLICIT_TRANSACTIONS OFF;
SET XACT_ABORT ON;

IF DB_NAME() <> N'master' OR @@TRANCOUNT <> 0
    OR SESSION_CONTEXT(N'UserID') IS NOT NULL
    THROW 51950, 'Use a clean query window connected to master.', 1;

IF DB_ID(N'AIFreelanceDB') IS NOT NULL
    THROW 51951, 'Installation stopped: the target database already exists.', 1;

-- Keep every installation step in one batch so errors stop the workflow.
-- Each original SQL batch runs in the new database through sp_executesql.
DECLARE @InstallBatch NVARCHAR(MAX) =
    N'EXEC [AIFreelanceDB].sys.sp_executesql @Statement;';

SET ANSI_NULLS ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET ARITHABORT ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET QUOTED_IDENTIFIER ON;
SET NUMERIC_ROUNDABORT OFF;

BEGIN TRY
    EXEC (N'CREATE DATABASE [AIFreelanceDB];');

    -- Install the schema as one transaction.
    BEGIN TRANSACTION;

    -- 1. Tables and indexes
    EXEC sys.sp_executesql @InstallBatch, N'@Statement NVARCHAR(MAX)',
        @Statement = N'-- 1. Accounts and user profiles

-- Role table
CREATE TABLE dbo.Role (
    RoleID INT IDENTITY(1, 1) NOT NULL,
    RoleName VARCHAR(30) NOT NULL,
    Description NVARCHAR(250) NULL,

    CONSTRAINT PK_Role PRIMARY KEY (RoleID),
    CONSTRAINT UQ_Role_RoleName UNIQUE (RoleName),

    CONSTRAINT CK_Role_RoleName CHECK (
        RoleName IN (''Freelancer'', ''Client'', ''Administrator'', ''Manager'')
    )
);';

    EXEC sys.sp_executesql @InstallBatch, N'@Statement NVARCHAR(MAX)',
        @Statement = N'-- User account table
CREATE TABLE dbo.UserAccount (
    UserID INT IDENTITY(1, 1) NOT NULL,
    RoleID INT NOT NULL,
    FirstName NVARCHAR(50) NOT NULL,
    LastName NVARCHAR(50) NOT NULL,
    Email NVARCHAR(254) NOT NULL,
    PasswordHash NVARCHAR(512) NOT NULL,
    PhoneNumber NVARCHAR(25) NULL,
    Country NVARCHAR(100) NULL,
    ProfileImageURL NVARCHAR(500) NULL,
    Status VARCHAR(20) NOT NULL
        CONSTRAINT DF_UserAccount_Status DEFAULT (''Active''),
    CreatedAt DATETIME2(0) NOT NULL
        CONSTRAINT DF_UserAccount_CreatedAt DEFAULT (SYSUTCDATETIME()),
    UpdatedAt DATETIME2(0) NOT NULL
        CONSTRAINT DF_UserAccount_UpdatedAt DEFAULT (SYSUTCDATETIME()),
    LastLoginAt DATETIME2(0) NULL,

    CONSTRAINT PK_UserAccount PRIMARY KEY (UserID),
    CONSTRAINT FK_UserAccount_Role FOREIGN KEY (RoleID)
        REFERENCES dbo.Role (RoleID),
    CONSTRAINT UQ_UserAccount_Email UNIQUE (Email),

    CONSTRAINT CK_UserAccount_FirstName CHECK (
        LEN(TRIM(FirstName)) > 0
    ),
    CONSTRAINT CK_UserAccount_LastName CHECK (
        LEN(TRIM(LastName)) > 0
    ),
    CONSTRAINT CK_UserAccount_Email CHECK (
        LEN(TRIM(Email)) > 0
    ),
    CONSTRAINT CK_UserAccount_PasswordHash CHECK (
        LEN(TRIM(PasswordHash)) > 0
    ),
    CONSTRAINT CK_UserAccount_Status CHECK (
        Status IN (''Active'', ''Suspended'', ''Inactive'')
    ),
    CONSTRAINT CK_UserAccount_UpdatedAt CHECK (
        UpdatedAt >= CreatedAt
    ),
    CONSTRAINT CK_UserAccount_LastLoginAt CHECK (
        LastLoginAt IS NULL OR LastLoginAt >= CreatedAt
    )
);';

    EXEC sys.sp_executesql @InstallBatch, N'@Statement NVARCHAR(MAX)',
        @Statement = N'-- Freelancer profile table
CREATE TABLE dbo.Freelancer (
    FreelancerID INT IDENTITY(1, 1) NOT NULL,
    UserID INT NOT NULL,
    ProfessionalTitle NVARCHAR(150) NULL,
    Biography NVARCHAR(MAX) NULL,
    YearsOfExperience SMALLINT NOT NULL
        CONSTRAINT DF_Freelancer_YearsOfExperience DEFAULT (0),
    PortfolioURL NVARCHAR(500) NULL,
    IsAvailable BIT NOT NULL
        CONSTRAINT DF_Freelancer_IsAvailable DEFAULT (1),
    CreatedAt DATETIME2(0) NOT NULL
        CONSTRAINT DF_Freelancer_CreatedAt DEFAULT (SYSUTCDATETIME()),
    UpdatedAt DATETIME2(0) NOT NULL
        CONSTRAINT DF_Freelancer_UpdatedAt DEFAULT (SYSUTCDATETIME()),

    CONSTRAINT PK_Freelancer PRIMARY KEY (FreelancerID),
    CONSTRAINT FK_Freelancer_UserAccount FOREIGN KEY (UserID)
        REFERENCES dbo.UserAccount (UserID),
    CONSTRAINT UQ_Freelancer_UserID UNIQUE (UserID),

    CONSTRAINT CK_Freelancer_YearsOfExperience CHECK (
        YearsOfExperience BETWEEN 0 AND 80
    ),
    CONSTRAINT CK_Freelancer_UpdatedAt CHECK (
        UpdatedAt >= CreatedAt
    )
);';

    EXEC sys.sp_executesql @InstallBatch, N'@Statement NVARCHAR(MAX)',
        @Statement = N'-- Client profile table
CREATE TABLE dbo.Client (
    ClientID INT IDENTITY(1, 1) NOT NULL,
    UserID INT NOT NULL,
    ClientType VARCHAR(20) NOT NULL
        CONSTRAINT DF_Client_ClientType DEFAULT (''Individual''),
    OrganizationName NVARCHAR(150) NULL,
    Industry NVARCHAR(100) NULL,
    WebsiteURL NVARCHAR(500) NULL,
    Description NVARCHAR(MAX) NULL,
    CreatedAt DATETIME2(0) NOT NULL
        CONSTRAINT DF_Client_CreatedAt DEFAULT (SYSUTCDATETIME()),
    UpdatedAt DATETIME2(0) NOT NULL
        CONSTRAINT DF_Client_UpdatedAt DEFAULT (SYSUTCDATETIME()),

    CONSTRAINT PK_Client PRIMARY KEY (ClientID),
    CONSTRAINT FK_Client_UserAccount FOREIGN KEY (UserID)
        REFERENCES dbo.UserAccount (UserID),
    CONSTRAINT UQ_Client_UserID UNIQUE (UserID),

    CONSTRAINT CK_Client_ClientType CHECK (
        ClientType IN (''Individual'', ''Organization'')
    ),
    CONSTRAINT CK_Client_OrganizationName CHECK (
        ClientType = ''Individual''
        OR (
            OrganizationName IS NOT NULL
            AND LEN(TRIM(OrganizationName)) > 0
        )
    ),
    CONSTRAINT CK_Client_UpdatedAt CHECK (
        UpdatedAt >= CreatedAt
    )
);';

    EXEC sys.sp_executesql @InstallBatch, N'@Statement NVARCHAR(MAX)',
        @Statement = N'-- 2. AI catalogue

-- AI category table
CREATE TABLE dbo.AICategory (
    CategoryID INT IDENTITY(1, 1) NOT NULL,
    CategoryName NVARCHAR(100) NOT NULL,
    Description NVARCHAR(500) NULL,
    IsActive BIT NOT NULL
        CONSTRAINT DF_AICategory_IsActive DEFAULT (1),
    CreatedAt DATETIME2(0) NOT NULL
        CONSTRAINT DF_AICategory_CreatedAt DEFAULT (SYSUTCDATETIME()),
    UpdatedAt DATETIME2(0) NOT NULL
        CONSTRAINT DF_AICategory_UpdatedAt DEFAULT (SYSUTCDATETIME()),

    CONSTRAINT PK_AICategory PRIMARY KEY (CategoryID),
    CONSTRAINT UQ_AICategory_CategoryName UNIQUE (CategoryName),

    CONSTRAINT CK_AICategory_CategoryName CHECK (
        LEN(TRIM(CategoryName)) > 0
    ),
    CONSTRAINT CK_AICategory_UpdatedAt CHECK (
        UpdatedAt >= CreatedAt
    )
);';

    EXEC sys.sp_executesql @InstallBatch, N'@Statement NVARCHAR(MAX)',
        @Statement = N'-- AI skill table
CREATE TABLE dbo.AISkill (
    SkillID INT IDENTITY(1, 1) NOT NULL,
    CategoryID INT NOT NULL,
    SkillName NVARCHAR(100) NOT NULL,
    Description NVARCHAR(500) NULL,
    IsActive BIT NOT NULL
        CONSTRAINT DF_AISkill_IsActive DEFAULT (1),
    CreatedAt DATETIME2(0) NOT NULL
        CONSTRAINT DF_AISkill_CreatedAt DEFAULT (SYSUTCDATETIME()),

    CONSTRAINT PK_AISkill PRIMARY KEY (SkillID),
    CONSTRAINT FK_AISkill_AICategory FOREIGN KEY (CategoryID)
        REFERENCES dbo.AICategory (CategoryID),
    CONSTRAINT UQ_AISkill_SkillName UNIQUE (SkillName),

    CONSTRAINT CK_AISkill_SkillName CHECK (
        LEN(TRIM(SkillName)) > 0
    )
);';

    EXEC sys.sp_executesql @InstallBatch, N'@Statement NVARCHAR(MAX)',
        @Statement = N'-- Freelancer skill table
CREATE TABLE dbo.FreelancerSkill (
    FreelancerID INT NOT NULL,
    SkillID INT NOT NULL,
    ProficiencyLevel VARCHAR(20) NOT NULL
        CONSTRAINT DF_FreelancerSkill_ProficiencyLevel DEFAULT (''Beginner''),
    YearsOfExperience SMALLINT NOT NULL
        CONSTRAINT DF_FreelancerSkill_YearsOfExperience DEFAULT (0),
    AddedAt DATETIME2(0) NOT NULL
        CONSTRAINT DF_FreelancerSkill_AddedAt DEFAULT (SYSUTCDATETIME()),

    CONSTRAINT PK_FreelancerSkill PRIMARY KEY (FreelancerID, SkillID),
    CONSTRAINT FK_FreelancerSkill_Freelancer FOREIGN KEY (FreelancerID)
        REFERENCES dbo.Freelancer (FreelancerID),
    CONSTRAINT FK_FreelancerSkill_AISkill FOREIGN KEY (SkillID)
        REFERENCES dbo.AISkill (SkillID),

    CONSTRAINT CK_FreelancerSkill_ProficiencyLevel CHECK (
        ProficiencyLevel IN (
            ''Beginner'', ''Intermediate'', ''Advanced'', ''Expert''
        )
    ),
    CONSTRAINT CK_FreelancerSkill_YearsOfExperience CHECK (
        YearsOfExperience BETWEEN 0 AND 80
    )
);';

    EXEC sys.sp_executesql @InstallBatch, N'@Statement NVARCHAR(MAX)',
        @Statement = N'-- AI service table
CREATE TABLE dbo.AIService (
    ServiceID INT IDENTITY(1, 1) NOT NULL,
    FreelancerID INT NOT NULL,
    CategoryID INT NOT NULL,
    Title NVARCHAR(200) NOT NULL,
    Description NVARCHAR(MAX) NOT NULL,
    Price DECIMAL(12, 2) NOT NULL,
    DeliveryDays SMALLINT NOT NULL,
    ImageURL NVARCHAR(500) NULL,
    Status VARCHAR(20) NOT NULL
        CONSTRAINT DF_AIService_Status DEFAULT (''Active''),
    CreatedAt DATETIME2(0) NOT NULL
        CONSTRAINT DF_AIService_CreatedAt DEFAULT (SYSUTCDATETIME()),
    UpdatedAt DATETIME2(0) NOT NULL
        CONSTRAINT DF_AIService_UpdatedAt DEFAULT (SYSUTCDATETIME()),

    CONSTRAINT PK_AIService PRIMARY KEY (ServiceID),
    CONSTRAINT FK_AIService_Freelancer FOREIGN KEY (FreelancerID)
        REFERENCES dbo.Freelancer (FreelancerID),
    CONSTRAINT FK_AIService_AICategory FOREIGN KEY (CategoryID)
        REFERENCES dbo.AICategory (CategoryID),

    CONSTRAINT CK_AIService_Title CHECK (
        LEN(TRIM(Title)) > 0
    ),
    CONSTRAINT CK_AIService_Description CHECK (
        LEN(TRIM(Description)) > 0
    ),
    CONSTRAINT CK_AIService_Price CHECK (
        Price > 0
    ),
    CONSTRAINT CK_AIService_DeliveryDays CHECK (
        DeliveryDays > 0
    ),
    CONSTRAINT CK_AIService_Status CHECK (
        Status IN (''Active'', ''Inactive'')
    ),
    CONSTRAINT CK_AIService_UpdatedAt CHECK (
        UpdatedAt >= CreatedAt
    )
);';

    EXEC sys.sp_executesql @InstallBatch, N'@Statement NVARCHAR(MAX)',
        @Statement = N'-- 3. Projects and proposals

-- Project table
CREATE TABLE dbo.Project (
    ProjectID INT IDENTITY(1, 1) NOT NULL,
    ClientID INT NOT NULL,
    CategoryID INT NOT NULL,
    Title NVARCHAR(200) NOT NULL,
    Description NVARCHAR(MAX) NOT NULL,
    ProjectType VARCHAR(20) NOT NULL
        CONSTRAINT DF_Project_ProjectType DEFAULT (''Posted''),
    Budget DECIMAL(12, 2) NOT NULL,
    Deadline DATETIME2(0) NOT NULL,
    Status VARCHAR(20) NOT NULL
        CONSTRAINT DF_Project_Status DEFAULT (''Open''),
    CreatedAt DATETIME2(0) NOT NULL
        CONSTRAINT DF_Project_CreatedAt DEFAULT (SYSUTCDATETIME()),
    UpdatedAt DATETIME2(0) NOT NULL
        CONSTRAINT DF_Project_UpdatedAt DEFAULT (SYSUTCDATETIME()),

    CONSTRAINT PK_Project PRIMARY KEY (ProjectID),
    CONSTRAINT FK_Project_Client FOREIGN KEY (ClientID)
        REFERENCES dbo.Client (ClientID),
    CONSTRAINT FK_Project_AICategory FOREIGN KEY (CategoryID)
        REFERENCES dbo.AICategory (CategoryID),

    CONSTRAINT CK_Project_Title CHECK (
        LEN(TRIM(Title)) > 0
    ),
    CONSTRAINT CK_Project_Description CHECK (
        LEN(TRIM(Description)) > 0
    ),
    CONSTRAINT CK_Project_ProjectType CHECK (
        ProjectType IN (''Posted'', ''Service'')
    ),
    CONSTRAINT CK_Project_Budget CHECK (
        Budget > 0
    ),
    CONSTRAINT CK_Project_Deadline CHECK (
        Deadline > CreatedAt
    ),
    CONSTRAINT CK_Project_Status CHECK (
        Status IN (
            ''Open'', ''Assigned'', ''InProgress'',
            ''Submitted'', ''Completed'', ''Cancelled''
        )
    ),
    CONSTRAINT CK_Project_UpdatedAt CHECK (
        UpdatedAt >= CreatedAt
    )
);';

    EXEC sys.sp_executesql @InstallBatch, N'@Statement NVARCHAR(MAX)',
        @Statement = N'-- Project requirement table
CREATE TABLE dbo.ProjectRequirement (
    RequirementID INT IDENTITY(1, 1) NOT NULL,
    ProjectID INT NOT NULL,
    RequirementTitle NVARCHAR(200) NOT NULL,
    Description NVARCHAR(MAX) NOT NULL,
    IsMandatory BIT NOT NULL
        CONSTRAINT DF_ProjectRequirement_IsMandatory DEFAULT (1),
    CreatedAt DATETIME2(0) NOT NULL
        CONSTRAINT DF_ProjectRequirement_CreatedAt DEFAULT (SYSUTCDATETIME()),
    UpdatedAt DATETIME2(0) NOT NULL
        CONSTRAINT DF_ProjectRequirement_UpdatedAt DEFAULT (SYSUTCDATETIME()),

    CONSTRAINT PK_ProjectRequirement PRIMARY KEY (RequirementID),
    CONSTRAINT FK_ProjectRequirement_Project FOREIGN KEY (ProjectID)
        REFERENCES dbo.Project (ProjectID),

    CONSTRAINT CK_ProjectRequirement_RequirementTitle CHECK (
        LEN(TRIM(RequirementTitle)) > 0
    ),
    CONSTRAINT CK_ProjectRequirement_Description CHECK (
        LEN(TRIM(Description)) > 0
    ),
    CONSTRAINT CK_ProjectRequirement_UpdatedAt CHECK (
        UpdatedAt >= CreatedAt
    )
);';

    EXEC sys.sp_executesql @InstallBatch, N'@Statement NVARCHAR(MAX)',
        @Statement = N'-- Project skill table
CREATE TABLE dbo.ProjectSkill (
    ProjectID INT NOT NULL,
    SkillID INT NOT NULL,
    MinimumProficiency VARCHAR(20) NOT NULL
        CONSTRAINT DF_ProjectSkill_MinimumProficiency DEFAULT (''Beginner''),
    IsMandatory BIT NOT NULL
        CONSTRAINT DF_ProjectSkill_IsMandatory DEFAULT (1),

    CONSTRAINT PK_ProjectSkill PRIMARY KEY (ProjectID, SkillID),
    CONSTRAINT FK_ProjectSkill_Project FOREIGN KEY (ProjectID)
        REFERENCES dbo.Project (ProjectID),
    CONSTRAINT FK_ProjectSkill_AISkill FOREIGN KEY (SkillID)
        REFERENCES dbo.AISkill (SkillID),

    CONSTRAINT CK_ProjectSkill_MinimumProficiency CHECK (
        MinimumProficiency IN (
            ''Beginner'', ''Intermediate'',
            ''Advanced'', ''Expert''
        )
    )
);';

    EXEC sys.sp_executesql @InstallBatch, N'@Statement NVARCHAR(MAX)',
        @Statement = N'-- Project status history table
CREATE TABLE dbo.ProjectStatusHistory (
    HistoryID BIGINT IDENTITY(1, 1) NOT NULL,
    ProjectID INT NOT NULL,
    PreviousStatus VARCHAR(20) NULL,
    NewStatus VARCHAR(20) NOT NULL,
    ChangedByUserID INT NULL,
    ChangedAt DATETIME2(0) NOT NULL
        CONSTRAINT DF_ProjectStatusHistory_ChangedAt DEFAULT SYSUTCDATETIME(),

    CONSTRAINT PK_ProjectStatusHistory PRIMARY KEY (HistoryID),
    CONSTRAINT FK_ProjectStatusHistory_Project FOREIGN KEY (ProjectID)
        REFERENCES dbo.Project (ProjectID),
    CONSTRAINT FK_ProjectStatusHistory_UserAccount FOREIGN KEY (ChangedByUserID)
        REFERENCES dbo.UserAccount (UserID),

    CONSTRAINT CK_ProjectStatusHistory_PreviousStatus CHECK (
        PreviousStatus IS NULL
        OR PreviousStatus IN (
            ''Open'', ''Assigned'', ''InProgress'',
            ''Submitted'', ''Completed'', ''Cancelled''
        )
    ),
    CONSTRAINT CK_ProjectStatusHistory_NewStatus CHECK (
        NewStatus IN (
            ''Open'', ''Assigned'', ''InProgress'',
            ''Submitted'', ''Completed'', ''Cancelled''
        )
    ),
    CONSTRAINT CK_ProjectStatusHistory_StatusChange CHECK (
        PreviousStatus IS NULL
        OR PreviousStatus <> NewStatus
    )
);';

    EXEC sys.sp_executesql @InstallBatch, N'@Statement NVARCHAR(MAX)',
        @Statement = N'-- Proposal table
CREATE TABLE dbo.Proposal (
    ProposalID INT IDENTITY(1, 1) NOT NULL,
    ProjectID INT NOT NULL,
    FreelancerID INT NOT NULL,
    CoverLetter NVARCHAR(MAX) NOT NULL,
    ProposedAmount DECIMAL(12, 2) NOT NULL,
    EstimatedDeliveryDays SMALLINT NOT NULL,
    Status VARCHAR(20) NOT NULL
        CONSTRAINT DF_Proposal_Status DEFAULT ''Pending'',
    SubmittedAt DATETIME2(0) NOT NULL
        CONSTRAINT DF_Proposal_SubmittedAt DEFAULT SYSUTCDATETIME(),
    UpdatedAt DATETIME2(0) NOT NULL
        CONSTRAINT DF_Proposal_UpdatedAt DEFAULT SYSUTCDATETIME(),
    DecisionAt DATETIME2(0) NULL,

    CONSTRAINT PK_Proposal PRIMARY KEY (ProposalID),
    CONSTRAINT FK_Proposal_Project FOREIGN KEY (ProjectID)
        REFERENCES dbo.Project (ProjectID),
    CONSTRAINT FK_Proposal_Freelancer FOREIGN KEY (FreelancerID)
        REFERENCES dbo.Freelancer (FreelancerID),
    CONSTRAINT UQ_Proposal_Project_Freelancer UNIQUE (ProjectID, FreelancerID),
    CONSTRAINT UQ_Proposal_AssignmentReference UNIQUE (ProposalID, ProjectID, FreelancerID),

    CONSTRAINT CK_Proposal_CoverLetter CHECK (
        LEN(TRIM(CoverLetter)) > 0
    ),
    CONSTRAINT CK_Proposal_ProposedAmount CHECK (
        ProposedAmount > 0
    ),
    CONSTRAINT CK_Proposal_EstimatedDeliveryDays CHECK (
        EstimatedDeliveryDays > 0
    ),
    CONSTRAINT CK_Proposal_Status CHECK (
        Status IN (
            ''Pending'', ''Accepted'',
            ''Rejected'', ''Withdrawn''
        )
    ),
    CONSTRAINT CK_Proposal_DecisionAt CHECK (
        (Status = ''Pending'' AND DecisionAt IS NULL)
        OR
        (
            Status IN (''Accepted'', ''Rejected'', ''Withdrawn'')
            AND DecisionAt IS NOT NULL
            AND DecisionAt >= SubmittedAt
            AND DecisionAt <= UpdatedAt
        )
    ),
    CONSTRAINT CK_Proposal_UpdatedAt CHECK (
        UpdatedAt >= SubmittedAt
    )
);';

    EXEC sys.sp_executesql @InstallBatch, N'@Statement NVARCHAR(MAX)',
        @Statement = N'-- Allow only one accepted proposal per project
CREATE UNIQUE INDEX IX_Proposal_OneAcceptedPerProject
ON dbo.Proposal (ProjectID)
WHERE Status = ''Accepted'';';

    EXEC sys.sp_executesql @InstallBatch, N'@Statement NVARCHAR(MAX)',
        @Statement = N'-- Service request table
CREATE TABLE dbo.ServiceRequest (
    RequestID INT IDENTITY(1, 1) NOT NULL,
    ClientID INT NOT NULL,
    ServiceID INT NOT NULL,
    Requirements NVARCHAR(MAX) NOT NULL,
    RequestedAmount DECIMAL(12, 2) NOT NULL,
    RequestedDeliveryDays SMALLINT NOT NULL,
    Status VARCHAR(20) NOT NULL
        CONSTRAINT DF_ServiceRequest_Status DEFAULT ''Pending'',
    RequestedAt DATETIME2(0) NOT NULL
        CONSTRAINT DF_ServiceRequest_RequestedAt DEFAULT SYSUTCDATETIME(),
    UpdatedAt DATETIME2(0) NOT NULL
        CONSTRAINT DF_ServiceRequest_UpdatedAt DEFAULT SYSUTCDATETIME(),
    DecisionAt DATETIME2(0) NULL,

    CONSTRAINT PK_ServiceRequest PRIMARY KEY (RequestID),
    CONSTRAINT FK_ServiceRequest_Client FOREIGN KEY (ClientID)
        REFERENCES dbo.Client (ClientID),
    CONSTRAINT FK_ServiceRequest_AIService FOREIGN KEY (ServiceID)
        REFERENCES dbo.AIService (ServiceID),

    CONSTRAINT CK_ServiceRequest_Requirements CHECK (
        LEN(TRIM(Requirements)) > 0
    ),
    CONSTRAINT CK_ServiceRequest_RequestedAmount CHECK (
        RequestedAmount > 0
    ),
    CONSTRAINT CK_ServiceRequest_RequestedDeliveryDays CHECK (
        RequestedDeliveryDays > 0
    ),
    CONSTRAINT CK_ServiceRequest_Status CHECK (
        Status IN (
            ''Pending'', ''Accepted'', ''Rejected'', ''Cancelled''
        )
    ),
    CONSTRAINT CK_ServiceRequest_DecisionAt CHECK (
        (Status = ''Pending'' AND DecisionAt IS NULL)
        OR
        (
            Status IN (''Accepted'', ''Rejected'', ''Cancelled'')
            AND DecisionAt IS NOT NULL
            AND DecisionAt >= RequestedAt
            AND DecisionAt <= UpdatedAt
        )
    ),
    CONSTRAINT CK_ServiceRequest_UpdatedAt CHECK (
        UpdatedAt >= RequestedAt
    )
);';

    EXEC sys.sp_executesql @InstallBatch, N'@Statement NVARCHAR(MAX)',
        @Statement = N'-- 4. Assignments, payments, reviews and disputes

-- Assignment table
CREATE TABLE dbo.Assignment (
    AssignmentID INT IDENTITY(1, 1) NOT NULL,
    ProjectID INT NOT NULL,
    FreelancerID INT NOT NULL,
    ProposalID INT NULL,
    RequestID INT NULL,
    AgreedAmount DECIMAL(12, 2) NOT NULL,
    AssignedAt DATETIME2(0) NOT NULL
        CONSTRAINT DF_Assignment_AssignedAt DEFAULT (SYSUTCDATETIME()),
    DueAt DATETIME2(0) NOT NULL,
    CompletedAt DATETIME2(0) NULL,
    Status VARCHAR(20) NOT NULL
        CONSTRAINT DF_Assignment_Status DEFAULT (''Active''),
    UpdatedAt DATETIME2(0) NOT NULL
        CONSTRAINT DF_Assignment_UpdatedAt DEFAULT (SYSUTCDATETIME()),

    CONSTRAINT PK_Assignment PRIMARY KEY (AssignmentID),
    CONSTRAINT FK_Assignment_Project FOREIGN KEY (ProjectID)
        REFERENCES dbo.Project (ProjectID),
    CONSTRAINT FK_Assignment_Freelancer FOREIGN KEY (FreelancerID)
        REFERENCES dbo.Freelancer (FreelancerID),
    CONSTRAINT FK_Assignment_Proposal FOREIGN KEY (ProposalID, ProjectID, FreelancerID)
        REFERENCES dbo.Proposal
            (ProposalID, ProjectID, FreelancerID),
    CONSTRAINT FK_Assignment_ServiceRequest FOREIGN KEY (RequestID)
        REFERENCES dbo.ServiceRequest (RequestID),
    CONSTRAINT UQ_Assignment_ProjectID UNIQUE (ProjectID),

    CONSTRAINT CK_Assignment_Origin CHECK (
        (ProposalID IS NOT NULL AND RequestID IS NULL)
        OR
        (ProposalID IS NULL AND RequestID IS NOT NULL)
    ),
    CONSTRAINT CK_Assignment_AgreedAmount CHECK (
        AgreedAmount > 0
    ),
    CONSTRAINT CK_Assignment_DueAt CHECK (
        DueAt > AssignedAt
    ),
    CONSTRAINT CK_Assignment_Status CHECK (
        Status IN (''Active'', ''Completed'', ''Cancelled'')
    ),
    CONSTRAINT CK_Assignment_CompletedAt CHECK (
        (
            Status = ''Completed''
            AND CompletedAt IS NOT NULL
            AND CompletedAt >= AssignedAt
            AND CompletedAt <= UpdatedAt
        )
        OR
        (
            Status IN (''Active'', ''Cancelled'')
            AND CompletedAt IS NULL
        )
    ),
    CONSTRAINT CK_Assignment_UpdatedAt CHECK (
        UpdatedAt >= AssignedAt
    )
);';

    EXEC sys.sp_executesql @InstallBatch, N'@Statement NVARCHAR(MAX)',
        @Statement = N'-- Prevent reuse of a proposal
CREATE UNIQUE INDEX IX_Assignment_ProposalID
ON dbo.Assignment (ProposalID)
WHERE ProposalID IS NOT NULL;';

    EXEC sys.sp_executesql @InstallBatch, N'@Statement NVARCHAR(MAX)',
        @Statement = N'-- Prevent reuse of a service request
CREATE UNIQUE INDEX IX_Assignment_RequestID
ON dbo.Assignment (RequestID)
WHERE RequestID IS NOT NULL;';

    EXEC sys.sp_executesql @InstallBatch, N'@Statement NVARCHAR(MAX)',
        @Statement = N'-- Payment table
CREATE TABLE dbo.Payment (
    PaymentID INT IDENTITY(1, 1) NOT NULL,
    AssignmentID INT NOT NULL,
    TransactionReference NVARCHAR(100) NOT NULL,
    Amount DECIMAL(12, 2) NOT NULL,
    PaymentMethod VARCHAR(30) NOT NULL,
    Status VARCHAR(20) NOT NULL
        CONSTRAINT DF_Payment_Status DEFAULT (''Pending''),
    CreatedAt DATETIME2(0) NOT NULL
        CONSTRAINT DF_Payment_CreatedAt DEFAULT (SYSUTCDATETIME()),
    PaidAt DATETIME2(0) NULL,
    RefundedAt DATETIME2(0) NULL,
    UpdatedAt DATETIME2(0) NOT NULL
        CONSTRAINT DF_Payment_UpdatedAt DEFAULT (SYSUTCDATETIME()),

    CONSTRAINT PK_Payment PRIMARY KEY (PaymentID),
    CONSTRAINT FK_Payment_Assignment FOREIGN KEY (AssignmentID)
        REFERENCES dbo.Assignment (AssignmentID),
    CONSTRAINT UQ_Payment_TransactionReference UNIQUE (TransactionReference),

    CONSTRAINT CK_Payment_TransactionReference CHECK (
        LEN(TRIM(TransactionReference)) > 0
    ),
    CONSTRAINT CK_Payment_Amount CHECK (
        Amount > 0
    ),
    CONSTRAINT CK_Payment_PaymentMethod CHECK (
        PaymentMethod IN (
            ''Card'', ''BankTransfer'', ''DigitalWallet''
        )
    ),
    CONSTRAINT CK_Payment_Status CHECK (
        Status IN (
            ''Pending'', ''Completed'', ''Failed'',
            ''Cancelled'', ''Refunded''
        )
    ),
    CONSTRAINT CK_Payment_PaidAt CHECK (
        (
            Status IN (''Completed'', ''Refunded'')
            AND PaidAt IS NOT NULL
            AND PaidAt >= CreatedAt
            AND PaidAt <= UpdatedAt
        )
        OR
        (
            Status IN (''Pending'', ''Failed'', ''Cancelled'')
            AND PaidAt IS NULL
        )
    ),
    CONSTRAINT CK_Payment_RefundedAt CHECK (
        (
            Status = ''Refunded''
            AND RefundedAt IS NOT NULL
            AND PaidAt IS NOT NULL
            AND RefundedAt >= PaidAt
            AND RefundedAt <= UpdatedAt
        )
        OR
        (
            Status IN (
                ''Pending'', ''Completed'', ''Failed'', ''Cancelled''
            )
            AND RefundedAt IS NULL
        )
    ),
    CONSTRAINT CK_Payment_UpdatedAt CHECK (
        UpdatedAt >= CreatedAt
    )
);';

    EXEC sys.sp_executesql @InstallBatch, N'@Statement NVARCHAR(MAX)',
        @Statement = N'-- Review table
CREATE TABLE dbo.Review (
    ReviewID INT IDENTITY(1, 1) NOT NULL,
    AssignmentID INT NOT NULL,
    ReviewerUserID INT NOT NULL,
    Rating TINYINT NOT NULL,
    Comment NVARCHAR(2000) NULL,
    CreatedAt DATETIME2(0) NOT NULL
        CONSTRAINT DF_Review_CreatedAt DEFAULT (SYSUTCDATETIME()),
    UpdatedAt DATETIME2(0) NOT NULL
        CONSTRAINT DF_Review_UpdatedAt DEFAULT (SYSUTCDATETIME()),

    CONSTRAINT PK_Review PRIMARY KEY (ReviewID),
    CONSTRAINT FK_Review_Assignment FOREIGN KEY (AssignmentID)
        REFERENCES dbo.Assignment (AssignmentID),
    CONSTRAINT FK_Review_Reviewer FOREIGN KEY (ReviewerUserID)
        REFERENCES dbo.UserAccount (UserID),
    CONSTRAINT UQ_Review_Assignment_Reviewer UNIQUE (AssignmentID, ReviewerUserID),

    CONSTRAINT CK_Review_Rating CHECK (
        Rating BETWEEN 1 AND 5
    ),
    CONSTRAINT CK_Review_UpdatedAt CHECK (
        UpdatedAt >= CreatedAt
    )
);';

    EXEC sys.sp_executesql @InstallBatch, N'@Statement NVARCHAR(MAX)',
        @Statement = N'-- Dispute table
CREATE TABLE dbo.Dispute (
    DisputeID INT IDENTITY(1, 1) NOT NULL,
    AssignmentID INT NOT NULL,
    RaisedByUserID INT NOT NULL,
    HandledByUserID INT NULL,
    Subject NVARCHAR(200) NOT NULL,
    Description NVARCHAR(MAX) NOT NULL,
    Status VARCHAR(20) NOT NULL
        CONSTRAINT DF_Dispute_Status DEFAULT (''Open''),
    ResolutionNotes NVARCHAR(MAX) NULL,
    CreatedAt DATETIME2(0) NOT NULL
        CONSTRAINT DF_Dispute_CreatedAt DEFAULT (SYSUTCDATETIME()),
    UpdatedAt DATETIME2(0) NOT NULL
        CONSTRAINT DF_Dispute_UpdatedAt DEFAULT (SYSUTCDATETIME()),
    ResolvedAt DATETIME2(0) NULL,

    CONSTRAINT PK_Dispute PRIMARY KEY (DisputeID),
    CONSTRAINT FK_Dispute_Assignment FOREIGN KEY (AssignmentID)
        REFERENCES dbo.Assignment (AssignmentID),
    CONSTRAINT FK_Dispute_RaisedBy FOREIGN KEY (RaisedByUserID)
        REFERENCES dbo.UserAccount (UserID),
    CONSTRAINT FK_Dispute_HandledBy FOREIGN KEY (HandledByUserID)
        REFERENCES dbo.UserAccount (UserID),

    CONSTRAINT CK_Dispute_Subject CHECK (
        LEN(TRIM(Subject)) > 0
    ),
    CONSTRAINT CK_Dispute_Description CHECK (
        LEN(TRIM(Description)) > 0
    ),
    CONSTRAINT CK_Dispute_Status CHECK (
        Status IN (''Open'', ''UnderReview'', ''Resolved'', ''Rejected'')
    ),
    CONSTRAINT CK_Dispute_ResolutionNotes CHECK (
        (
            Status IN (''Resolved'', ''Rejected'')
            AND ResolutionNotes IS NOT NULL
            AND LEN(TRIM(ResolutionNotes)) > 0
        )
        OR
        (
            Status IN (''Open'', ''UnderReview'')
        )
    ),
    CONSTRAINT CK_Dispute_ResolvedAt CHECK (
        (
            Status IN (''Resolved'', ''Rejected'')
            AND ResolvedAt IS NOT NULL
            AND ResolvedAt >= CreatedAt
            AND ResolvedAt <= UpdatedAt
        )
        OR
        (
            Status IN (''Open'', ''UnderReview'')
            AND ResolvedAt IS NULL
        )
    ),
    CONSTRAINT CK_Dispute_UpdatedAt CHECK (
        UpdatedAt >= CreatedAt
    )
);';

    EXEC sys.sp_executesql @InstallBatch, N'@Statement NVARCHAR(MAX)',
        @Statement = N'-- 5. Supporting indexes

CREATE NONCLUSTERED INDEX IX_AISkill_CategoryID
ON dbo.AISkill (CategoryID);';

    EXEC sys.sp_executesql @InstallBatch, N'@Statement NVARCHAR(MAX)',
        @Statement = N'CREATE NONCLUSTERED INDEX IX_FreelancerSkill_SkillID
ON dbo.FreelancerSkill (SkillID);';

    EXEC sys.sp_executesql @InstallBatch, N'@Statement NVARCHAR(MAX)',
        @Statement = N'CREATE NONCLUSTERED INDEX IX_AIService_FreelancerID
ON dbo.AIService (FreelancerID);';

    EXEC sys.sp_executesql @InstallBatch, N'@Statement NVARCHAR(MAX)',
        @Statement = N'CREATE NONCLUSTERED INDEX IX_AIService_CategoryID_Status
ON dbo.AIService (CategoryID, Status);';

    EXEC sys.sp_executesql @InstallBatch, N'@Statement NVARCHAR(MAX)',
        @Statement = N'CREATE NONCLUSTERED INDEX IX_Project_ClientID_Status
ON dbo.Project (ClientID, Status);';

    EXEC sys.sp_executesql @InstallBatch, N'@Statement NVARCHAR(MAX)',
        @Statement = N'CREATE NONCLUSTERED INDEX IX_Project_CategoryID_Status
ON dbo.Project (CategoryID, Status);';

    EXEC sys.sp_executesql @InstallBatch, N'@Statement NVARCHAR(MAX)',
        @Statement = N'CREATE NONCLUSTERED INDEX IX_ProjectRequirement_ProjectID
ON dbo.ProjectRequirement (ProjectID);';

    EXEC sys.sp_executesql @InstallBatch, N'@Statement NVARCHAR(MAX)',
        @Statement = N'CREATE NONCLUSTERED INDEX IX_ProjectSkill_SkillID
ON dbo.ProjectSkill (SkillID);';

    EXEC sys.sp_executesql @InstallBatch, N'@Statement NVARCHAR(MAX)',
        @Statement = N'CREATE NONCLUSTERED INDEX IX_ProjectStatusHistory_ProjectID_ChangedAt
ON dbo.ProjectStatusHistory (ProjectID, ChangedAt);';

    EXEC sys.sp_executesql @InstallBatch, N'@Statement NVARCHAR(MAX)',
        @Statement = N'CREATE NONCLUSTERED INDEX IX_Proposal_FreelancerID_Status
ON dbo.Proposal (FreelancerID, Status);';

    EXEC sys.sp_executesql @InstallBatch, N'@Statement NVARCHAR(MAX)',
        @Statement = N'CREATE NONCLUSTERED INDEX IX_ServiceRequest_ClientID_Status
ON dbo.ServiceRequest (ClientID, Status);';

    EXEC sys.sp_executesql @InstallBatch, N'@Statement NVARCHAR(MAX)',
        @Statement = N'CREATE NONCLUSTERED INDEX IX_ServiceRequest_ServiceID_Status
ON dbo.ServiceRequest (ServiceID, Status);';

    EXEC sys.sp_executesql @InstallBatch, N'@Statement NVARCHAR(MAX)',
        @Statement = N'CREATE NONCLUSTERED INDEX IX_Assignment_FreelancerID_Status
ON dbo.Assignment (FreelancerID, Status);';

    EXEC sys.sp_executesql @InstallBatch, N'@Statement NVARCHAR(MAX)',
        @Statement = N'CREATE NONCLUSTERED INDEX IX_Payment_AssignmentID_Status
ON dbo.Payment (AssignmentID, Status)
INCLUDE (Amount);';

    EXEC sys.sp_executesql @InstallBatch, N'@Statement NVARCHAR(MAX)',
        @Statement = N'CREATE NONCLUSTERED INDEX IX_Review_ReviewerUserID
ON dbo.Review (ReviewerUserID);';

    EXEC sys.sp_executesql @InstallBatch, N'@Statement NVARCHAR(MAX)',
        @Statement = N'CREATE NONCLUSTERED INDEX IX_Dispute_AssignmentID
ON dbo.Dispute (AssignmentID);';

    EXEC sys.sp_executesql @InstallBatch, N'@Statement NVARCHAR(MAX)',
        @Statement = N'CREATE NONCLUSTERED INDEX IX_Dispute_Status_HandledByUserID
ON dbo.Dispute (Status, HandledByUserID);';

    -- 2. Triggers and functions
    EXEC sys.sp_executesql @InstallBatch, N'@Statement NVARCHAR(MAX)',
        @Statement = N'-- Trigger 01: Record project status history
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
        SESSION_CONTEXT(N''UserID'');

    DECLARE @UserID INT =
        TRY_CAST(@SessionUser AS INT);

    DECLARE @ChangedAt DATETIME2(0) =
        SYSUTCDATETIME();

    -- Validate the supplied user identity
    IF @SessionUser IS NOT NULL
    BEGIN
        IF @UserID IS NULL
            THROW 50001, ''Invalid session UserID.'', 1;

        IF NOT EXISTS (
            SELECT 1
            FROM dbo.UserAccount
            WHERE UserID = @UserID
        )
            THROW 50002, ''Session user does not exist.'', 1;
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
END;';

    EXEC sys.sp_executesql @InstallBatch, N'@Statement NVARCHAR(MAX)',
        @Statement = N'-- Trigger 02: Validate assignments and synchronize project status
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
            AND i.Status <> ''Active''
    )
        THROW 50003, ''New assignments must have Active status.'', 1;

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
        THROW 50004, ''Assignment ownership, origin and agreed amount cannot be changed.'', 1;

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
                p.ProjectType <> ''Posted''
                OR pr.ProposalID IS NULL
                OR pr.Status <> ''Accepted''
            )
    )
        THROW 50005, ''Assignment requires an accepted proposal for a posted project.'', 1;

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
                p.ProjectType <> ''Service''
                OR sr.RequestID IS NULL
                OR sr.Status <> ''Accepted''
                OR sr.ClientID <> p.ClientID
                OR s.ServiceID IS NULL
                OR s.FreelancerID <> i.FreelancerID
            )
    )
        THROW 50006, ''Assignment requires a valid accepted service request.'', 1;

    -- Prevent invalid assignment status transitions
    IF EXISTS (
        SELECT 1
        FROM inserted AS i
        INNER JOIN deleted AS d
            ON i.AssignmentID = d.AssignmentID
        WHERE i.Status <> d.Status
            AND NOT (
                d.Status = ''Active''
                AND i.Status IN (''Completed'', ''Cancelled'')
            )
    )
        THROW 50007, ''Invalid assignment status transition.'', 1;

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
                    (p.ProjectType = ''Posted''
                        AND p.Status = ''Open'')
                    OR
                    (p.ProjectType = ''Service''
                        AND p.Status = ''Assigned'')
                )
            )
            OR
            (
                d.AssignmentID IS NOT NULL
                AND i.Status = ''Active''
                AND p.Status NOT IN (
                    ''Assigned'', ''InProgress'', ''Submitted''
                )
            )
            OR
            (
                d.Status = ''Active''
                AND i.Status = ''Completed''
                AND p.Status <> ''Submitted''
            )
            OR
            (
                d.Status = ''Active''
                AND i.Status = ''Cancelled''
                AND p.Status NOT IN (
                    ''Assigned'', ''InProgress'', ''Submitted''
                )
            )
            OR
            (
                d.Status = ''Completed''
                AND i.Status = ''Completed''
                AND p.Status <> ''Completed''
            )
            OR
            (
                d.Status = ''Cancelled''
                AND i.Status = ''Cancelled''
                AND p.Status <> ''Cancelled''
            )
    )
        THROW 50008, ''Assignment operation conflicts with the current project status.'', 1;

    -- Require full payment before completing an assignment
    IF EXISTS (
        SELECT 1
        FROM inserted AS i
        INNER JOIN deleted AS d
            ON i.AssignmentID = d.AssignmentID
        WHERE d.Status = ''Active''
            AND i.Status = ''Completed''
            AND i.AgreedAmount <> (
                SELECT COALESCE(SUM(p.Amount), 0)
                FROM dbo.Payment AS p
                    WITH (UPDLOCK, HOLDLOCK)
                WHERE p.AssignmentID = i.AssignmentID
                    AND p.Status = ''Completed''
            )
    )
        THROW 50009, ''Assignment cannot be completed until full payment is received.'', 1;

    -- Prevent cancellation while completed payments remain
    IF EXISTS (
        SELECT 1
        FROM inserted AS i
        INNER JOIN deleted AS d
            ON i.AssignmentID = d.AssignmentID
        WHERE d.Status = ''Active''
            AND i.Status = ''Cancelled''
            AND EXISTS (
                SELECT 1
                FROM dbo.Payment AS p
                    WITH (UPDLOCK, HOLDLOCK)
                WHERE p.AssignmentID = i.AssignmentID
                    AND p.Status = ''Completed''
            )
    )
        THROW 50010, ''Completed payments must be refunded before cancellation.'', 1;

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
            WHEN d.AssignmentID IS NULL THEN ''Assigned''
            WHEN i.Status = ''Completed'' THEN ''Completed''
            WHEN i.Status = ''Cancelled'' THEN ''Cancelled''
        END
    FROM inserted AS i
    LEFT JOIN deleted AS d
        ON i.AssignmentID = d.AssignmentID
    INNER JOIN dbo.Project AS p
        ON i.ProjectID = p.ProjectID
    WHERE
        (
            d.AssignmentID IS NULL
            AND p.ProjectType = ''Posted''
            AND p.Status = ''Open''
        )
        OR
        (
            d.Status = ''Active''
            AND i.Status IN (''Completed'', ''Cancelled'')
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
        THROW 50011, ''Project status change has an invalid timestamp.'', 1;

    -- Validate pending payment timestamps before cancellation
    IF EXISTS (
        SELECT 1
        FROM dbo.Payment AS p
            WITH (UPDLOCK, HOLDLOCK)
        INNER JOIN inserted AS i
            ON p.AssignmentID = i.AssignmentID
        INNER JOIN deleted AS d
            ON i.AssignmentID = d.AssignmentID
        WHERE d.Status = ''Active''
            AND i.Status = ''Cancelled''
            AND p.Status = ''Pending''
            AND (
                @Now < p.CreatedAt
                OR @Now < p.UpdatedAt
            )
    )
        THROW 50012, ''Payment cancellation has an invalid timestamp.'', 1;

    -- Cancel pending payments when an assignment is cancelled
    UPDATE p
    SET
        p.Status = ''Cancelled'',
        p.UpdatedAt = @Now
    FROM dbo.Payment AS p
    INNER JOIN inserted AS i
        ON p.AssignmentID = i.AssignmentID
    INNER JOIN deleted AS d
        ON i.AssignmentID = d.AssignmentID
    WHERE d.Status = ''Active''
        AND i.Status = ''Cancelled''
        AND p.Status = ''Pending'';

    -- Synchronize project status and record history through Trigger 01
    UPDATE p
    SET
        p.Status = pc.NewStatus,
        p.UpdatedAt = @Now
    FROM dbo.Project AS p
    INNER JOIN @ProjectChanges AS pc
        ON p.ProjectID = pc.ProjectID
    WHERE p.Status <> pc.NewStatus;
END;';

    EXEC sys.sp_executesql @InstallBatch, N'@Statement NVARCHAR(MAX)',
        @Statement = N'-- Trigger 03: Validate payments and prevent overpayment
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
        THROW 50013, ''Payment records cannot be deleted.'', 1;

    IF NOT EXISTS (SELECT 1 FROM inserted)
        RETURN;

    -- Validate initial payment status
    IF EXISTS (
        SELECT 1
        FROM inserted AS i
        LEFT JOIN deleted AS d
            ON i.PaymentID = d.PaymentID
        WHERE d.PaymentID IS NULL
            AND i.Status NOT IN (''Pending'', ''Completed'')
    )
        THROW 50014, ''New payments must be Pending or Completed.'', 1;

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
        THROW 50015, ''Original payment details cannot be changed.'', 1;

    -- Validate payment status transitions
    IF EXISTS (
        SELECT 1
        FROM inserted AS i
        INNER JOIN deleted AS d
            ON i.PaymentID = d.PaymentID
        WHERE i.Status <> d.Status
            AND NOT (
                (
                    d.Status = ''Pending''
                    AND i.Status IN (
                        ''Completed'', ''Failed'', ''Cancelled''
                    )
                )
                OR
                (
                    d.Status = ''Completed''
                    AND i.Status = ''Refunded''
                )
            )
    )
        THROW 50016, ''Invalid payment status transition.'', 1;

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
        THROW 50017, ''Existing payment timestamps cannot be changed or moved backwards.'', 1;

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
            AND a.AssignmentStatus <> ''Active''
    )
        THROW 50018, ''New payments require an active assignment.'', 1;

    -- Require active assignments when completing payments
    IF EXISTS (
        SELECT 1
        FROM inserted AS i
        INNER JOIN deleted AS d
            ON i.PaymentID = d.PaymentID
        INNER JOIN @LockedAssignments AS a
            ON i.AssignmentID = a.AssignmentID
        WHERE d.Status <> ''Completed''
            AND i.Status = ''Completed''
            AND a.AssignmentStatus <> ''Active''
    )
        THROW 50019, ''Payment completion requires an active assignment.'', 1;

    -- Refunds are permitted only while the assignment is active.
    IF EXISTS (
        SELECT 1
        FROM inserted AS i
        JOIN deleted AS d
            ON d.PaymentID = i.PaymentID
        JOIN @LockedAssignments AS a
            ON a.AssignmentID = i.AssignmentID
        WHERE d.Status = ''Completed'' AND i.Status = ''Refunded''
            AND a.AssignmentStatus <> ''Active''
    )
        THROW 50022, ''Refunds require an active assignment.'', 1;

    -- Prevent pending or completed payments on cancelled assignments
    IF EXISTS (
        SELECT 1
        FROM @LockedAssignments AS a
        INNER JOIN dbo.Payment AS p
            WITH (UPDLOCK, HOLDLOCK)
            ON a.AssignmentID = p.AssignmentID
        WHERE a.AssignmentStatus = ''Cancelled''
            AND p.Status IN (''Pending'', ''Completed'')
    )
        THROW 50020, ''Cancelled assignments cannot have pending or completed payments.'', 1;

    -- Prevent total completed payments from exceeding the agreed amount
    IF EXISTS (
        SELECT 1
        FROM @LockedAssignments AS a
        CROSS APPLY (
            SELECT COALESCE(SUM(p.Amount), 0) AS TotalPaid
            FROM dbo.Payment AS p
                WITH (UPDLOCK, HOLDLOCK)
            WHERE p.AssignmentID = a.AssignmentID
                AND p.Status = ''Completed''
        ) AS totals
        WHERE totals.TotalPaid > a.AgreedAmount
    )
        THROW 50021, ''Total completed payments cannot exceed the agreed assignment amount.'', 1;
END;';

    EXEC sys.sp_executesql @InstallBatch, N'@Statement NVARCHAR(MAX)',
        @Statement = N'-- Trigger 04: Validate review eligibility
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
        WHERE a.Status <> ''Completed''
    )
        THROW 50023, ''Reviews require a completed assignment.'', 1;

    -- Only the project''s client and assigned freelancer may review it.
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
        THROW 50024, ''Only assignment participants may submit reviews.'', 1;
END;';

    EXEC sys.sp_executesql @InstallBatch, N'@Statement NVARCHAR(MAX)',
        @Statement = N'-- Function 01: Calculate total paid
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
        AND Status = ''Completed'';

    RETURN @TotalPaid;
END;';

    EXEC sys.sp_executesql @InstallBatch, N'@Statement NVARCHAR(MAX)',
        @Statement = N'-- Function 02: Calculate outstanding balance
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
    IF @Status IN (''Completed'', ''Cancelled'')
        RETURN 0.00;

    -- Reuse Function 01 to exclude unsuccessful and refunded payments.
    RETURN @AgreedAmount - dbo.fn_CalculateTotalPaid(@AssignmentID);
END;';

    EXEC sys.sp_executesql @InstallBatch, N'@Statement NVARCHAR(MAX)',
        @Statement = N'-- Function 03: Calculate freelancer rating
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
        AND a.Status = ''Completed'';

    -- AVG returns NULL when no qualifying reviews exist.
    RETURN @AverageRating;
END;';

    -- 3. Views and stored procedures
    EXEC sys.sp_executesql @InstallBatch, N'@Statement NVARCHAR(MAX)',
        @Statement = N'-- View 01: Project payment summary
CREATE OR ALTER VIEW dbo.vw_ProjectPaymentSummary
AS
WITH PaymentTotals AS
(
    SELECT
        AssignmentID,
        SUM(CASE WHEN Status = ''Pending'' THEN Amount ELSE 0.00 END) AS PendingAmount,
        SUM(CASE WHEN Status = ''Refunded'' THEN Amount ELSE 0.00 END) AS RefundedAmount,
        SUM(CASE WHEN Status = ''Completed'' THEN ROUND(Amount * 0.10, 2) ELSE 0.00 END) AS PlatformCommission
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
        WHEN ''Open'' THEN 0
        WHEN ''Assigned'' THEN 25
        WHEN ''InProgress'' THEN 50
        WHEN ''Submitted'' THEN 75
        WHEN ''Completed'' THEN 100
        ELSE NULL
    END AS StageProgressPercent,
    CAST(TotalPaid * 100.00 / NULLIF(AgreedAmount, 0) AS DECIMAL(5, 2)) AS PaymentProgressPercent
FROM ProjectFinancials;';

    EXEC sys.sp_executesql @InstallBatch, N'@Statement NVARCHAR(MAX)',
        @Statement = N'-- View 02: Platform analytics
CREATE OR ALTER VIEW dbo.vw_PlatformAnalytics
AS
SELECT
    (SELECT COUNT_BIG(*) FROM dbo.UserAccount) AS TotalUsers,
    (SELECT COUNT_BIG(*) FROM dbo.UserAccount WHERE Status = ''Active'') AS ActiveUsers,
    (SELECT COUNT_BIG(*) FROM dbo.Freelancer) AS TotalFreelancers,
    (SELECT COUNT_BIG(*) FROM dbo.Freelancer AS f
     JOIN dbo.UserAccount AS u
         ON u.UserID = f.UserID
     WHERE f.IsAvailable = 1 AND u.Status = ''Active'') AS AvailableFreelancers,
    (SELECT COUNT_BIG(*) FROM dbo.Client) AS TotalClients,
    (SELECT COUNT_BIG(*) FROM dbo.AIService) AS TotalServices,
    (SELECT COUNT_BIG(*) FROM dbo.AIService WHERE Status = ''Active'') AS ActiveServices,
    (SELECT COUNT_BIG(*) FROM dbo.Project) AS TotalProjects,
    (SELECT COUNT_BIG(*) FROM dbo.Project WHERE Status = ''Open'') AS OpenProjects,
    (SELECT COUNT_BIG(*) FROM dbo.Project WHERE Status = ''Assigned'') AS AssignedProjects,
    (SELECT COUNT_BIG(*) FROM dbo.Project WHERE Status = ''InProgress'') AS InProgressProjects,
    (SELECT COUNT_BIG(*) FROM dbo.Project WHERE Status = ''Submitted'') AS SubmittedProjects,
    (SELECT COUNT_BIG(*) FROM dbo.Project WHERE Status = ''Completed'') AS CompletedProjects,
    (SELECT COUNT_BIG(*) FROM dbo.Project WHERE Status = ''Cancelled'') AS CancelledProjects,
    (SELECT COUNT_BIG(*) FROM dbo.Proposal) AS TotalProposals,
    (SELECT COUNT_BIG(*) FROM dbo.Proposal WHERE Status = ''Pending'') AS PendingProposals,
    (SELECT COUNT_BIG(*) FROM dbo.Proposal WHERE Status = ''Accepted'') AS AcceptedProposals,
    -- Financial totals exclude refunded payments from current revenue.
    (SELECT COALESCE(SUM(Amount), 0.00) FROM dbo.Payment
     WHERE Status = ''Completed'') AS TotalPaid,
    (SELECT COALESCE(SUM(Amount), 0.00) FROM dbo.Payment
     WHERE Status = ''Pending'') AS PendingAmount,
    (SELECT COALESCE(SUM(Amount), 0.00) FROM dbo.Payment
     WHERE Status = ''Refunded'') AS RefundedAmount,
    (SELECT COALESCE(SUM(OutstandingBalance), 0.00)
     FROM dbo.vw_ProjectPaymentSummary) AS OutstandingBalance,
    (SELECT COALESCE(SUM(ROUND(Amount * 0.10, 2)), 0.00)
     FROM dbo.Payment
     WHERE Status = ''Completed'') AS PlatformRevenue,
    (SELECT COALESCE(SUM(Amount - ROUND(Amount * 0.10, 2)), 0.00)
     FROM dbo.Payment
     WHERE Status = ''Completed'') AS FreelancerNetEarnings,
    (SELECT COUNT_BIG(*) FROM dbo.Dispute) AS TotalDisputes,
    (SELECT COUNT_BIG(*) FROM dbo.Dispute
     WHERE Status IN (''Open'', ''UnderReview'')) AS UnresolvedDisputes;';

    EXEC sys.sp_executesql @InstallBatch, N'@Statement NVARCHAR(MAX)',
        @Statement = N'-- View 03: Freelancer project summary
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
        COUNT_BIG(CASE WHEN Status = ''Active'' THEN 1 END) AS ActiveServices
    FROM dbo.AIService
    GROUP BY FreelancerID
),
ProposalTotals AS
(
    SELECT
        FreelancerID,
        COUNT_BIG(*) AS TotalProposals,
        COUNT_BIG(CASE WHEN Status = ''Pending'' THEN 1 END) AS PendingProposals,
        COUNT_BIG(CASE WHEN Status = ''Accepted'' THEN 1 END) AS AcceptedProposals
    FROM dbo.Proposal
    GROUP BY FreelancerID
),
ProjectTotals AS
(
    SELECT
        FreelancerID,
        COUNT_BIG(*) AS TotalProjects,
        COUNT_BIG(CASE WHEN ProjectStatus = ''Assigned'' THEN 1 END) AS AssignedProjects,
        COUNT_BIG(CASE WHEN ProjectStatus = ''InProgress'' THEN 1 END) AS InProgressProjects,
        COUNT_BIG(CASE WHEN ProjectStatus = ''Submitted'' THEN 1 END) AS SubmittedProjects,
        COUNT_BIG(CASE WHEN ProjectStatus = ''Completed'' THEN 1 END) AS CompletedProjects,
        COUNT_BIG(CASE WHEN ProjectStatus = ''Cancelled'' THEN 1 END) AS CancelledProjects,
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
    WHERE a.Status = ''Completed''
    GROUP BY a.FreelancerID
)
SELECT
    f.FreelancerID,
    f.UserID,
    CONCAT(u.FirstName, N'' '', u.LastName) AS FreelancerName,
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
    ON r.FreelancerID = f.FreelancerID;';

    EXEC sys.sp_executesql @InstallBatch, N'@Statement NVARCHAR(MAX)',
        @Statement = N'-- View 04: Client project summary
CREATE OR ALTER VIEW dbo.vw_ClientProjectSummary
AS
WITH ProjectTotals AS
(
    SELECT
        ClientID,
        COUNT_BIG(*) AS TotalProjects,
        COUNT_BIG(CASE WHEN ProjectStatus = ''Open'' THEN 1 END) AS OpenProjects,
        COUNT_BIG(CASE WHEN ProjectStatus = ''Assigned'' THEN 1 END) AS AssignedProjects,
        COUNT_BIG(CASE WHEN ProjectStatus = ''InProgress'' THEN 1 END) AS InProgressProjects,
        COUNT_BIG(CASE WHEN ProjectStatus = ''Submitted'' THEN 1 END) AS SubmittedProjects,
        COUNT_BIG(CASE WHEN ProjectStatus = ''Completed'' THEN 1 END) AS CompletedProjects,
        COUNT_BIG(CASE WHEN ProjectStatus = ''Cancelled'' THEN 1 END) AS CancelledProjects,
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
        COUNT_BIG(CASE WHEN pr.Status = ''Pending'' THEN 1 END) AS PendingProposals,
        COUNT_BIG(CASE WHEN pr.Status = ''Accepted'' THEN 1 END) AS AcceptedProposals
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
        COUNT_BIG(CASE WHEN Status = ''Pending'' THEN 1 END) AS PendingServiceRequests,
        COUNT_BIG(CASE WHEN Status = ''Accepted'' THEN 1 END) AS AcceptedServiceRequests
    FROM dbo.ServiceRequest
    GROUP BY ClientID
)
SELECT
    c.ClientID,
    c.UserID,
    CONCAT(u.FirstName, N'' '', u.LastName) AS ClientName,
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
    ON r.ClientID = c.ClientID;';

    EXEC sys.sp_executesql @InstallBatch, N'@Statement NVARCHAR(MAX)',
        @Statement = N'-- Stored procedure 01: Accept a project proposal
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
        @PreviousUser SQL_VARIANT = SESSION_CONTEXT(N''UserID''),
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
            THROW 51001, ''Invalid input parameters.'', 1;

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
            THROW 51002, ''Proposal does not exist.'', 1;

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
            WHERE u.UserID = @ClientUserID AND u.Status = ''Active''
                AND r.RoleName = ''Client''
        )
            THROW 51003, ''Invalid or inactive client account.'', 1;

        IF @OwnerUserID IS NULL OR @OwnerUserID <> @ClientUserID
            THROW 51004, ''Client does not own the project.'', 1;

        IF @ProjectType <> ''Posted''
            THROW 51005, ''Project is not a posted project.'', 1;

        IF @ProjectStatus <> ''Open''
            THROW 51006, ''Project is not Open.'', 1;

        -- Re-read the selected proposal under a transaction lock.
        SELECT
            @FreelancerID = FreelancerID,
            @ProposalStatus = Status,
            @Amount = ProposedAmount,
            @DeliveryDays = EstimatedDeliveryDays
        FROM dbo.Proposal WITH (UPDLOCK, HOLDLOCK)
        WHERE ProposalID = @ProposalID AND ProjectID = @ProjectID;
        IF @FreelancerID IS NULL
            THROW 51002, ''Proposal no longer belongs to the project.'', 1;

        IF @ProposalStatus <> ''Pending''
            THROW 51007, ''Proposal is not Pending.'', 1;

        IF NOT EXISTS (
            SELECT 1
            FROM dbo.Freelancer AS f WITH (HOLDLOCK)
            JOIN dbo.UserAccount AS u WITH (HOLDLOCK)
                ON u.UserID = f.UserID
            JOIN dbo.Role AS r WITH (HOLDLOCK)
                ON r.RoleID = u.RoleID
            WHERE f.FreelancerID = @FreelancerID AND u.Status = ''Active''
                AND r.RoleName = ''Freelancer''
        )
            THROW 51008, ''Invalid or inactive freelancer account.'', 1;

        IF EXISTS (
            SELECT 1
            FROM dbo.Assignment WITH (UPDLOCK, HOLDLOCK)
            WHERE ProjectID = @ProjectID
        )
            THROW 51009, ''Project already has an assignment.'', 1;

        IF EXISTS (
            SELECT 1
            FROM dbo.Proposal WITH (UPDLOCK, HOLDLOCK)
            WHERE ProjectID = @ProjectID AND Status = ''Accepted''
        )
            THROW 51010, ''Project already has an accepted proposal.'', 1;

        SET @Now = SYSUTCDATETIME();
        IF @Now < @ProjectUpdatedAt OR EXISTS (
            SELECT 1
            FROM dbo.Proposal WITH (UPDLOCK, HOLDLOCK)
            WHERE ProjectID = @ProjectID AND Status = ''Pending''
                AND (SubmittedAt > @Now OR UpdatedAt > @Now)
        )
            THROW 51011, ''Invalid timestamp chronology.'', 1;
        SET @DueAt = DATEADD(DAY, @DeliveryDays, @Now);

        EXEC sys.sp_set_session_context @key = N''UserID'', @value = @ClientUserID;
        SET @ContextChanged = 1;

        -- The assignment trigger requires an accepted proposal and an Open project.
        UPDATE dbo.Proposal
        SET
            Status = ''Accepted'',
            DecisionAt = @Now,
            UpdatedAt = @Now
        WHERE ProposalID = @ProposalID;

        UPDATE dbo.Proposal
        SET
            Status = ''Rejected'',
            DecisionAt = @Now,
            UpdatedAt = @Now
        WHERE ProjectID = @ProjectID AND ProposalID <> @ProposalID
            AND Status = ''Pending'';

        INSERT dbo.Assignment (ProjectID, FreelancerID, ProposalID, RequestID,
            AgreedAmount, AssignedAt, DueAt, Status, UpdatedAt)
        VALUES (@ProjectID, @FreelancerID, @ProposalID, NULL,
            @Amount, @Now, @DueAt, ''Active'', @Now);
        SET @AssignmentID = CONVERT(INT, SCOPE_IDENTITY());

        EXEC sys.sp_set_session_context @key = N''UserID'', @value = @PreviousUser;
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
            EXEC sys.sp_set_session_context @key = N''UserID'', @value = @PreviousUser;
        THROW;
    END CATCH;
END;';

    EXEC sys.sp_executesql @InstallBatch, N'@Statement NVARCHAR(MAX)',
        @Statement = N'-- Stored procedure 02: Accept a service request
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
        @PreviousUser SQL_VARIANT = SESSION_CONTEXT(N''UserID''),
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
            THROW 51101, ''Invalid input parameters.'', 1;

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
            THROW 51102, ''Service request does not exist.'', 1;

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
            WHERE u.UserID = @FreelancerUserID AND u.Status = ''Active''
                AND r.RoleName = ''Freelancer''
        )
            THROW 51103, ''Invalid or inactive freelancer account.'', 1;

        IF @OwnerUserID IS NULL OR @OwnerUserID <> @FreelancerUserID
            THROW 51104, ''Freelancer does not own the service listing.'', 1;

        IF @RequestStatus <> ''Pending''
            THROW 51105, ''Service request is not Pending.'', 1;

        IF @ServiceStatus <> ''Active''
            THROW 51106, ''Service listing is not Active.'', 1;

        IF NOT EXISTS (
            SELECT 1
            FROM dbo.Client AS c WITH (HOLDLOCK)
            JOIN dbo.UserAccount AS u WITH (HOLDLOCK)
                ON u.UserID = c.UserID
            JOIN dbo.Role AS r WITH (HOLDLOCK)
                ON r.RoleID = u.RoleID
            WHERE c.ClientID = @ClientID AND u.Status = ''Active''
                AND r.RoleName = ''Client''
        )
            THROW 51107, ''Invalid or inactive client account.'', 1;

        IF EXISTS (
            SELECT 1
            FROM dbo.Assignment WITH (UPDLOCK, HOLDLOCK)
            WHERE RequestID = @RequestID
        )
            THROW 51108, ''Service request already has an assignment.'', 1;

        SET @Now = SYSUTCDATETIME();
        IF @Now < @RequestedAt OR @Now < @RequestUpdatedAt
            THROW 51109, ''Invalid timestamp chronology.'', 1;
        SET @DueAt = DATEADD(DAY, @DeliveryDays, @Now);
        EXEC sys.sp_set_session_context @key = N''UserID'', @value = @FreelancerUserID;
        SET @ContextChanged = 1;

        -- Service projects begin as Assigned; use the requested terms.
        INSERT dbo.Project (ClientID, CategoryID, Title, Description, ProjectType,
            Budget, Deadline, Status, CreatedAt, UpdatedAt)
        VALUES (@ClientID, @CategoryID, @Title, @Requirements, ''Service'',
            @Amount, @DueAt, ''Assigned'', @Now, @Now);
        SET @ProjectID = CONVERT(INT, SCOPE_IDENTITY());

        UPDATE dbo.ServiceRequest
        SET
            Status = ''Accepted'',
            DecisionAt = @Now,
            UpdatedAt = @Now
        WHERE RequestID = @RequestID;

        INSERT dbo.Assignment (ProjectID, FreelancerID, ProposalID, RequestID,
            AgreedAmount, AssignedAt, DueAt, Status, UpdatedAt)
        VALUES (@ProjectID, @FreelancerID, NULL, @RequestID,
            @Amount, @Now, @DueAt, ''Active'', @Now);
        SET @AssignmentID = CONVERT(INT, SCOPE_IDENTITY());

        EXEC sys.sp_set_session_context @key = N''UserID'', @value = @PreviousUser;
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
            EXEC sys.sp_set_session_context @key = N''UserID'', @value = @PreviousUser;
        THROW;
    END CATCH;
END;';

    EXEC sys.sp_executesql @InstallBatch, N'@Statement NVARCHAR(MAX)',
        @Statement = N'-- Stored procedure 03: Record a simulated project payment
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
            THROW 51201, ''Invalid assignment, client or payment amount.'', 1;

        IF @PaymentMethod IS NULL OR @PaymentMethod NOT IN (''Card'', ''BankTransfer'', ''DigitalWallet'')
            THROW 51202, ''Invalid payment method.'', 1;

        IF @TransactionReference IS NULL OR LEN(TRIM(@TransactionReference)) = 0
            OR DATALENGTH(TRIM(@TransactionReference)) > 200
            THROW 51203, ''Invalid transaction reference.'', 1;
        SET @Reference = TRIM(@TransactionReference);
        SET @PaymentMethod = CASE @PaymentMethod WHEN ''Card'' THEN ''Card''
            WHEN ''BankTransfer'' THEN ''BankTransfer'' ELSE ''DigitalWallet'' END;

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
            THROW 51204, ''Assignment does not exist.'', 1;

        IF NOT EXISTS (
            SELECT 1
            FROM dbo.Client AS c WITH (HOLDLOCK)
            JOIN dbo.UserAccount AS u WITH (HOLDLOCK)
                ON u.UserID = c.UserID
            JOIN dbo.Role AS r WITH (HOLDLOCK)
                ON r.RoleID = u.RoleID
            WHERE c.UserID = @ClientUserID AND u.Status = ''Active'' AND r.RoleName = ''Client''
        )
            THROW 51205, ''Invalid or inactive client account.'', 1;

        IF NOT EXISTS (
            SELECT 1
            FROM dbo.Project AS p WITH (HOLDLOCK)
            JOIN dbo.Client AS c WITH (HOLDLOCK)
                ON c.ClientID = p.ClientID
            WHERE p.ProjectID = @ProjectID AND c.UserID = @ClientUserID
        )
            THROW 51206, ''Client does not own the project.'', 1;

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
                THROW 51207, ''Transaction reference already used with different payment details.'', 1;
            SET @IsReplay = 1;
        END
        ELSE
        BEGIN
            IF @AssignmentStatus <> ''Active''
                THROW 51208, ''New payments require an active assignment.'', 1;
            SET @Balance = dbo.fn_CalculateOutstandingBalance(@AssignmentID);
            IF @Balance IS NULL OR @Amount > @Balance
                THROW 51209, ''Payment exceeds the outstanding balance.'', 1;
            SET @Now = SYSUTCDATETIME();
            IF @Now < @AssignedAt
                THROW 51210, ''Payment timestamp precedes assignment creation.'', 1;

            INSERT dbo.Payment (AssignmentID, TransactionReference, Amount, PaymentMethod,
                Status, CreatedAt, PaidAt, UpdatedAt)
            VALUES (@AssignmentID, @Reference, @Amount, @PaymentMethod,
                ''Completed'', @Now, @Now, @Now);
            SET @PaymentID = CONVERT(INT, SCOPE_IDENTITY());
            SET @Status = ''Completed'';
            SET @PaidAt = @Now;
        END;

        SET @Balance = dbo.fn_CalculateOutstandingBalance(@AssignmentID);
        -- No project change is made, so the caller''s session context is untouched.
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
END;';

    EXEC sys.sp_executesql @InstallBatch, N'@Statement NVARCHAR(MAX)',
        @Statement = N'-- Stored procedure 04: Update project status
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
        @PreviousUser SQL_VARIANT = SESSION_CONTEXT(N''UserID''),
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
            THROW 51301, ''Invalid project or acting user ID.'', 1;

        IF @NewStatus IS NULL OR @NewStatus NOT IN (''InProgress'', ''Submitted'', ''Completed'', ''Cancelled'')
            THROW 51302, ''Unsupported target project status.'', 1;
        SET @NewStatus = CASE @NewStatus WHEN ''InProgress'' THEN ''InProgress''
            WHEN ''Submitted'' THEN ''Submitted'' WHEN ''Completed'' THEN ''Completed'' ELSE ''Cancelled'' END;

        IF @EntryTranCount = 0
            BEGIN TRANSACTION;
        ELSE
        BEGIN
            SAVE TRANSACTION UpdateProjectSave;
            SET @SavepointCreated = 1;
        END;

        -- For assigned projects, follow the payment procedure''s lock order.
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
            THROW 51303, ''Project does not exist.'', 1;
        -- If acceptance won the race before we locked the project, retry safely.
        IF (@AssignmentID IS NULL AND EXISTS (SELECT 1 FROM dbo.Assignment WITH (UPDLOCK, HOLDLOCK)
                WHERE ProjectID = @ProjectID))
            OR (@AssignmentID IS NOT NULL AND @AssignmentStatus IS NULL)
            THROW 51309, ''Project assignment changed; retry the operation.'', 1;

        SELECT @RoleName = r.RoleName
        FROM dbo.UserAccount AS u WITH (HOLDLOCK)
        JOIN dbo.Role AS r WITH (HOLDLOCK)
            ON r.RoleID = u.RoleID
        WHERE u.UserID = @ActingUserID AND u.Status = ''Active'';
        IF @RoleName IS NULL
            THROW 51304, ''Invalid or inactive acting account.'', 1;

        -- Determine the permitted transition and its responsible actor.
        IF (@OldStatus = ''Assigned'' AND @NewStatus = ''InProgress'')
            OR (@OldStatus = ''InProgress'' AND @NewStatus = ''Submitted'')
            SELECT @RequiredRole = ''Freelancer'', @RequiredUserID = @FreelancerUserID;
        ELSE IF (@OldStatus = ''Submitted'' AND @NewStatus IN (''InProgress'', ''Completed''))
            OR (@OldStatus IN (''Open'', ''Assigned'', ''InProgress'', ''Submitted'') AND @NewStatus = ''Cancelled'')
            SELECT @RequiredRole = ''Client'', @RequiredUserID = @OwnerUserID;
        ELSE
            THROW 51305, ''Invalid project status transition.'', 1;

        IF @RequiredUserID IS NULL OR @RequiredUserID <> @ActingUserID OR @RoleName <> @RequiredRole
            THROW 51306, ''Acting user is not authorized for this transition.'', 1;

        IF (@OldStatus = ''Open'' AND @AssignmentID IS NOT NULL)
            OR (@OldStatus <> ''Open'' AND (@AssignmentID IS NULL OR @AssignmentStatus <> ''Active''))
            THROW 51309, ''Project and assignment states are inconsistent.'', 1;

        SET @Now = SYSUTCDATETIME();
        IF @Now < @ProjectUpdatedAt OR @Now < @AssignmentUpdatedAt
            THROW 51310, ''Invalid timestamp chronology.'', 1;

        IF @NewStatus IN (''Completed'', ''Cancelled'') AND @AssignmentID IS NOT NULL
        BEGIN
            -- Use the existing function for early feedback; Trigger 02 also enforces these rules.
            SET @TotalPaid = dbo.fn_CalculateTotalPaid(@AssignmentID);
            IF @NewStatus = ''Completed'' AND @TotalPaid <> @AgreedAmount
                THROW 51307, ''Full payment is required before project completion.'', 1;

            IF @NewStatus = ''Cancelled'' AND @TotalPaid <> 0
                THROW 51308, ''Completed payments must be refunded before cancellation.'', 1;

            IF EXISTS (
                SELECT 1
                FROM dbo.Payment WITH (UPDLOCK, HOLDLOCK)
                WHERE AssignmentID = @AssignmentID AND Status = ''Pending'' AND UpdatedAt > @Now
            )
                THROW 51310, ''Invalid pending payment timestamp.'', 1;
        END;
        IF @OldStatus = ''Open''
        BEGIN
            IF EXISTS (
                SELECT 1
                FROM dbo.Proposal WITH (UPDLOCK, HOLDLOCK)
                WHERE ProjectID = @ProjectID AND Status = ''Accepted''
            )
                THROW 51309, ''Open project has an accepted proposal without an assignment.'', 1;

            IF EXISTS (
                SELECT 1
                FROM dbo.Proposal WITH (UPDLOCK, HOLDLOCK)
                WHERE ProjectID = @ProjectID AND Status = ''Pending'' AND UpdatedAt > @Now
            )
                THROW 51310, ''Invalid pending proposal timestamp.'', 1;
        END;

        EXEC sys.sp_set_session_context @key = N''UserID'', @value = @ActingUserID;
        SET @ContextChanged = 1;

        IF @AssignmentID IS NOT NULL AND @NewStatus IN (''Completed'', ''Cancelled'')
        BEGIN
            -- Trigger 02 synchronizes project status and cancels pending payments on cancellation.
            UPDATE dbo.Assignment
            SET
                Status = @NewStatus,
                UpdatedAt = @Now,
                CompletedAt = CASE WHEN @NewStatus = ''Completed'' THEN @Now ELSE NULL END
            WHERE AssignmentID = @AssignmentID;
            -- A fully paid, completed assignment cannot accept further payments.
            IF @NewStatus = ''Completed''
                UPDATE dbo.Payment
                SET
                    Status = ''Cancelled'',
                    UpdatedAt = @Now
                WHERE AssignmentID = @AssignmentID AND Status = ''Pending'';
        END
        ELSE
        BEGIN
            IF @OldStatus = ''Open''
                UPDATE dbo.Proposal
                SET
                    Status = ''Rejected'',
                    DecisionAt = @Now,
                    UpdatedAt = @Now
                WHERE ProjectID = @ProjectID AND Status = ''Pending'';
            UPDATE dbo.Project
            SET
                Status = @NewStatus,
                UpdatedAt = @Now
            WHERE ProjectID = @ProjectID;
        END;

        SELECT @AssignmentStatus = Status
        FROM dbo.Assignment
        WHERE AssignmentID = @AssignmentID;
        EXEC sys.sp_set_session_context @key = N''UserID'', @value = @PreviousUser;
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
            EXEC sys.sp_set_session_context @key = N''UserID'', @value = @PreviousUser;
        THROW;
    END CATCH;
END;';

    EXEC sys.sp_executesql @InstallBatch, N'@Statement NVARCHAR(MAX)',
        @Statement = N'-- Stored procedure 05: Find matching freelancers
CREATE OR ALTER PROCEDURE dbo.usp_FindMatchingFreelancers
    @ProjectID INT
AS
BEGIN
    SET NOCOUNT ON;

    IF @ProjectID IS NULL OR @ProjectID <= 0
        THROW 51401, ''Invalid project ID.'', 1;

    IF NOT EXISTS (
        SELECT 1
        FROM dbo.Project
        WHERE ProjectID = @ProjectID
    )
        THROW 51402, ''Project does not exist.'', 1;

    IF NOT EXISTS (SELECT 1 FROM dbo.Project WHERE ProjectID = @ProjectID
                   AND ProjectType = ''Posted'' AND Status = ''Open'')
        THROW 51403, ''Matching requires an Open posted project.'', 1;

    -- Convert proficiency labels to comparable numeric levels.
    ;WITH RequiredSkills AS
    (
        SELECT
            SkillID,
            IsMandatory,
            CASE MinimumProficiency
                WHEN ''Beginner'' THEN 1
                WHEN ''Intermediate'' THEN 2
                WHEN ''Advanced'' THEN 3
                WHEN ''Expert'' THEN 4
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
                WHEN ''Beginner'' THEN 1
                WHEN ''Intermediate'' THEN 2
                WHEN ''Advanced'' THEN 3
                WHEN ''Expert'' THEN 4
            END >= rs.MinimumLevel
        GROUP BY fs.FreelancerID
    ),
    Eligible AS
    (
        SELECT
            f.FreelancerID,
            CONCAT(u.FirstName, N'' '', u.LastName) AS FreelancerName,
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
        WHERE f.IsAvailable = 1 AND u.Status = ''Active'' AND r.RoleName = ''Freelancer''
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
END;';

    EXEC sys.sp_executesql @InstallBatch, N'@Statement NVARCHAR(MAX)',
        @Statement = N'-- Stored procedure 06: Refund a simulated payment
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
            THROW 51501, ''Invalid payment or administrator ID.'', 1;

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
            THROW 51502, ''Payment does not exist.'', 1;
        SELECT @AssignmentStatus = Status
        FROM dbo.Assignment WITH (UPDLOCK, HOLDLOCK)
        WHERE AssignmentID = @AssignmentID;

        IF NOT EXISTS (
            SELECT 1
            FROM dbo.UserAccount AS u WITH (HOLDLOCK)
            JOIN dbo.Role AS r WITH (HOLDLOCK)
                ON r.RoleID = u.RoleID
            WHERE u.UserID = @AdministratorUserID AND u.Status = ''Active''
                AND r.RoleName = ''Administrator''
        )
            THROW 51503, ''An active administrator is required.'', 1;

        SELECT
            @Status = Status,
            @Amount = Amount,
            @UpdatedAt = UpdatedAt,
            @PaidAt = PaidAt
        FROM dbo.Payment WITH (UPDLOCK, HOLDLOCK)
        WHERE PaymentID = @PaymentID AND AssignmentID = @AssignmentID;
        IF @Status IS NULL
            THROW 51502, ''Payment does not exist.'', 1;

        IF @Status <> ''Completed''
            THROW 51504, ''Only completed payments can be refunded.'', 1;

        IF @AssignmentStatus IS NULL OR @AssignmentStatus <> ''Active''
            THROW 51505, ''Refunds require an active assignment.'', 1;

        SET @Now = SYSUTCDATETIME();
        IF @Now < @UpdatedAt OR @Now < @PaidAt
            THROW 51506, ''Invalid refund timestamp chronology.'', 1;
        UPDATE dbo.Payment
        SET
            Status = ''Refunded'',
            RefundedAt = @Now,
            UpdatedAt = @Now
        WHERE PaymentID = @PaymentID;
        SET @Balance = dbo.fn_CalculateOutstandingBalance(@AssignmentID);

        IF @EntryTranCount = 0
            COMMIT TRANSACTION;
        -- No project status change; preserve the caller''s session context.
        SELECT
            @PaymentID AS PaymentID,
            @AssignmentID AS AssignmentID,
            @Amount AS RefundedAmount,
            ''Refunded'' AS PaymentStatus,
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
END;';

    -- Verify the schema before loading records.
    EXEC sys.sp_executesql @InstallBatch, N'@Statement NVARCHAR(MAX)',
        @Statement = N'IF DB_NAME() <> N''AIFreelanceDB''
            THROW 51925, ''Unexpected installation database.'', 1;
        IF (SELECT COUNT(*) FROM sys.tables WHERE is_ms_shipped = 0) <> 18
            OR (SELECT COUNT(*) FROM sys.triggers WHERE parent_class = 1 AND is_ms_shipped = 0 AND is_disabled = 0) <> 4
            OR (SELECT COUNT(*) FROM sys.objects WHERE type = ''FN'' AND is_ms_shipped = 0) <> 3
            OR (SELECT COUNT(*) FROM sys.views WHERE is_ms_shipped = 0) <> 4
            OR (SELECT COUNT(*) FROM sys.procedures WHERE is_ms_shipped = 0) <> 6
            OR (SELECT COUNT(*) FROM sys.foreign_keys WHERE is_disabled = 0 AND is_not_trusted = 0) <> 29
            OR (SELECT COUNT(*) FROM sys.check_constraints WHERE is_disabled = 0 AND is_not_trusted = 0) <> 71
            THROW 51926, ''Test installation object counts do not match the finalized schema.'', 1;';

    COMMIT TRANSACTION;

    -- 4. Demonstration data
    -- The data script owns its transaction and rolls back on error.
    EXEC sys.sp_executesql @InstallBatch, N'@Statement NVARCHAR(MAX)',
        @Statement = N'SET NOCOUNT ON;
SET IMPLICIT_TRANSACTIONS OFF;
SET XACT_ABORT ON;
SET ANSI_NULLS ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET ARITHABORT ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET QUOTED_IDENTIFIER ON;
SET NUMERIC_ROUNDABORT OFF;

IF DB_NAME() <> N''AIFreelanceDB''
    THROW 51930, ''Incorrect database for the sample data script.'', 1;
IF @@TRANCOUNT <> 0 OR SESSION_CONTEXT(N''UserID'') IS NOT NULL
    THROW 51931, ''Use a new query window with no transaction or session user.'', 1;
-- Refuse to load over any existing application records.
IF EXISTS (SELECT 1 FROM dbo.Role)
    OR EXISTS (SELECT 1 FROM dbo.UserAccount)
    OR EXISTS (SELECT 1 FROM dbo.Freelancer)
    OR EXISTS (SELECT 1 FROM dbo.Client)
    OR EXISTS (SELECT 1 FROM dbo.AICategory)
    OR EXISTS (SELECT 1 FROM dbo.AISkill)
    OR EXISTS (SELECT 1 FROM dbo.FreelancerSkill)
    OR EXISTS (SELECT 1 FROM dbo.AIService)
    OR EXISTS (SELECT 1 FROM dbo.Project)
    OR EXISTS (SELECT 1 FROM dbo.ProjectRequirement)
    OR EXISTS (SELECT 1 FROM dbo.ProjectSkill)
    OR EXISTS (SELECT 1 FROM dbo.ProjectStatusHistory)
    OR EXISTS (SELECT 1 FROM dbo.Proposal)
    OR EXISTS (SELECT 1 FROM dbo.ServiceRequest)
    OR EXISTS (SELECT 1 FROM dbo.Assignment)
    OR EXISTS (SELECT 1 FROM dbo.Payment)
    OR EXISTS (SELECT 1 FROM dbo.Review)
    OR EXISTS (SELECT 1 FROM dbo.Dispute)
    THROW 51932, ''Application tables must be empty before loading sample data.'', 1;
DECLARE @DemoPasswordHash NVARCHAR(512) =
    N''scrypt:32768:8:1$HFMWlLN6w0OpWOIY$08603dfd0fc352525289b6d654605dd893b7fb5521ad9466cd7a15266d5e9562e3d24e6b59c0e86ec2839de52d7c60457cebd3a17436f1cd5dd9293e5e2eac62'';
DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
DECLARE @AdministratorID INT;
DECLARE @ProjectID INT, @ClientUserID INT, @FreelancerUserID INT;
DECLARE @ProposalID INT, @RequestID INT, @AssignmentID INT, @PaymentID INT;
DECLARE @Amount DECIMAL(12, 2), @FirstAmount DECIMAL(12, 2);
DECLARE @Reference NVARCHAR(100), @Method VARCHAR(30);
DECLARE @Sequence INT;

-- Capture procedure results without producing dozens of separate result grids.
DECLARE @Accepted TABLE (
    AssignmentID INT, ProjectID INT, OriginID INT, FreelancerID INT,
    AgreedAmount DECIMAL(12, 2), AssignedAt DATETIME2(0), DueAt DATETIME2(0)
);
DECLARE @PaymentResult TABLE (
    PaymentID INT, AssignmentID INT, TransactionReference NVARCHAR(100),
    Amount DECIMAL(12, 2), PaymentStatus VARCHAR(20), PaidAt DATETIME2(0),
    OutstandingBalance DECIMAL(12, 2), IsReplay BIT
);
DECLARE @StatusResult TABLE (
    ProjectID INT, PreviousStatus VARCHAR(20), ProjectStatus VARCHAR(20),
    AssignmentID INT, AssignmentStatus VARCHAR(20), ActionAt DATETIME2(0)
);
DECLARE @RefundResult TABLE (
    PaymentID INT, AssignmentID INT, RefundedAmount DECIMAL(12, 2),
    PaymentStatus VARCHAR(20), RefundedAt DATETIME2(0), OutstandingBalance DECIMAL(12, 2)
);

BEGIN TRY
    BEGIN TRANSACTION;

    -- 1. Accounts and AI catalogue
    INSERT dbo.Role (RoleName, Description)
    VALUES
        (''Freelancer'', N''Offers AI services and delivers projects''),
        (''Client'', N''Posts projects and purchases AI services''),
        (''Administrator'', N''Manages accounts, disputes and platform operations''),
        (''Manager'', N''Monitors platform performance and reports'');

    DECLARE @People TABLE (
        PersonKey VARCHAR(4) PRIMARY KEY, RoleName VARCHAR(30),
        FirstName NVARCHAR(50), LastName NVARCHAR(50), Email NVARCHAR(254),
        Country NVARCHAR(100), Status VARCHAR(20)
    );
    INSERT @People VALUES
        (N''F01'', N''Freelancer'', N''Maya'', N''Chen'', N''maya@demo.example'', N''Singapore'', N''Active''),
        (N''F02'', N''Freelancer'', N''Nimal'', N''Perera'', N''nimal@demo.example'', N''Sri Lanka'', N''Active''),
        (N''F03'', N''Freelancer'', N''Aisha'', N''Rahman'', N''aisha@demo.example'', N''Malaysia'', N''Active''),
        (N''F04'', N''Freelancer'', N''Leo'', N''Martinez'', N''leo@demo.example'', N''Spain'', N''Active''),
        (N''F05'', N''Freelancer'', N''Anika'', N''Patel'', N''anika@demo.example'', N''India'', N''Active''),
        (N''F06'', N''Freelancer'', N''Noah'', N''Wilson'', N''noah@demo.example'', N''Canada'', N''Active''),
        (N''F07'', N''Freelancer'', N''Sofia'', N''Rossi'', N''sofia@demo.example'', N''Italy'', N''Active''),
        (N''F08'', N''Freelancer'', N''Daniel'', N''Kim'', N''daniel@demo.example'', N''South Korea'', N''Active''),
        (N''F09'', N''Freelancer'', N''Amara'', N''Okafor'', N''amara@demo.example'', N''Nigeria'', N''Active''),
        (N''F10'', N''Freelancer'', N''Jamie'', N''Silva'', N''jamie@demo.example'', N''Sri Lanka'', N''Active''),
        (N''C01'', N''Client'', N''Alex'', N''Morgan'', N''alex@demo.example'', N''United Kingdom'', N''Active''),
        (N''C02'', N''Client'', N''Tharushi'', N''Fernando'', N''tharushi@demo.example'', N''Sri Lanka'', N''Active''),
        (N''C03'', N''Client'', N''Omar'', N''Hassan'', N''omar@demo.example'', N''United Arab Emirates'', N''Active''),
        (N''C04'', N''Client'', N''Elena'', N''Garcia'', N''elena@demo.example'', N''Spain'', N''Active''),
        (N''C05'', N''Client'', N''Priya'', N''Sharma'', N''priya@demo.example'', N''India'', N''Active''),
        (N''C06'', N''Client'', N''Ethan'', N''Brooks'', N''ethan@demo.example'', N''Australia'', N''Active''),
        (N''C07'', N''Client'', N''Lina'', N''Tan'', N''lina@demo.example'', N''Singapore'', N''Active''),
        (N''C08'', N''Client'', N''Kavindi'', N''Jayasinghe'', N''kavindi@demo.example'', N''Sri Lanka'', N''Active''),
        (N''C09'', N''Client'', N''Hannah'', N''Miller'', N''hannah@demo.example'', N''Germany'', N''Active''),
        (N''C10'', N''Client'', N''Ravi'', N''Iyer'', N''ravi@demo.example'', N''India'', N''Active''),
        (N''A01'', N''Administrator'', N''Sam'', N''Lee'', N''admin@demo.example'', N''Sri Lanka'', N''Active''),
        (N''A02'', N''Administrator'', N''Nora'', N''Reed'', N''admin2@demo.example'', N''Canada'', N''Inactive''),
        (N''M01'', N''Manager'', N''Ivy'', N''Park'', N''manager@demo.example'', N''Singapore'', N''Active''),
        (N''M02'', N''Manager'', N''Ben'', N''Clarke'', N''manager2@demo.example'', N''United Kingdom'', N''Suspended'');
    INSERT dbo.UserAccount (RoleID, FirstName, LastName, Email, PasswordHash,
        Country, Status, CreatedAt, UpdatedAt)
    SELECT r.RoleID, p.FirstName, p.LastName, p.Email, @DemoPasswordHash,
        p.Country, p.Status, @Now, @Now
    FROM @People AS p
    INNER JOIN dbo.Role AS r ON r.RoleName = p.RoleName;

    DECLARE @Users TABLE (PersonKey VARCHAR(4) PRIMARY KEY, UserID INT);
    INSERT @Users
    SELECT p.PersonKey, u.UserID
    FROM @People AS p INNER JOIN dbo.UserAccount AS u ON u.Email = p.Email;
    SELECT @AdministratorID = UserID FROM @Users WHERE PersonKey = ''A01'';

    DECLARE @FreelancerProfiles TABLE (
        PersonKey VARCHAR(4) PRIMARY KEY, ProfessionalTitle NVARCHAR(150),
        Biography NVARCHAR(MAX), Experience SMALLINT, Available BIT
    );
    INSERT @FreelancerProfiles VALUES
        (N''F01'', N''Machine learning engineer'', N''Builds forecasting and classification models for small businesses.'', 5, 1),
        (N''F02'', N''NLP engineer'', N''Develops multilingual document and text processing systems.'', 4, 1),
        (N''F03'', N''Computer vision engineer'', N''Creates image inspection and object detection tools.'', 6, 1),
        (N''F04'', N''Data scientist'', N''Specializes in clean datasets and actionable visual reports.'', 5, 1),
        (N''F05'', N''Conversational AI developer'', N''Builds grounded support assistants and knowledge search.'', 4, 1),
        (N''F06'', N''Generative AI engineer'', N''Designs practical content generation and evaluation pipelines.'', 6, 1),
        (N''F07'', N''Automation developer'', N''Automates repetitive business operations and approvals.'', 3, 1),
        (N''F08'', N''MLOps engineer'', N''Deploys models and monitors their operational health.'', 7, 1),
        (N''F09'', N''Responsible AI specialist'', N''Evaluates models for fairness, reliability and privacy.'', 5, 0),
        (N''F10'', N''AI integration developer'', N''Connects AI APIs to existing business applications.'', 4, 1);
    INSERT dbo.Freelancer (UserID, ProfessionalTitle, Biography, YearsOfExperience,
        IsAvailable, CreatedAt, UpdatedAt)
    SELECT u.UserID, f.ProfessionalTitle, f.Biography, f.Experience,
        f.Available, @Now, @Now
    FROM @FreelancerProfiles AS f
    INNER JOIN @Users AS u ON u.PersonKey = f.PersonKey;

    DECLARE @ClientProfiles TABLE (
        PersonKey VARCHAR(4) PRIMARY KEY, ClientType VARCHAR(20),
        OrganizationName NVARCHAR(150), Industry NVARCHAR(100), Description NVARCHAR(MAX)
    );
    INSERT @ClientProfiles VALUES
        (N''C01'', N''Organization'', N''Northstar Retail'', N''Retail'', N''Needs demand planning and reporting tools.''),
        (N''C02'', N''Organization'', N''Lotus Learning'', N''Education'', N''Develops accessible digital learning products.''),
        (N''C03'', N''Organization'', N''Harbor Logistics'', N''Logistics'', N''Improves warehouse operations with data tools.''),
        (N''C04'', N''Individual'', NULL, N''Research'', N''Works on community survey analysis.''),
        (N''C05'', N''Organization'', N''Greenfield Support'', N''Customer service'', N''Improves customer support response times.''),
        (N''C06'', N''Individual'', NULL, N''Creative services'', N''Builds tools for independent content production.''),
        (N''C07'', N''Organization'', N''Cedar Finance Lab'', N''Finance'', N''Explores internal workflow automation.''),
        (N''C08'', N''Organization'', N''Brightline Labs'', N''Technology'', N''Maintains small machine learning applications.''),
        (N''C09'', N''Individual'', NULL, N''Consulting'', N''Evaluates model quality and accessibility.''),
        (N''C10'', N''Organization'', N''Orchard Systems'', N''Software'', N''Integrates business systems with AI tools.'');
    INSERT dbo.Client (UserID, ClientType, OrganizationName, Industry, Description,
        CreatedAt, UpdatedAt)
    SELECT u.UserID, c.ClientType, c.OrganizationName, c.Industry, c.Description, @Now, @Now
    FROM @ClientProfiles AS c
    INNER JOIN @Users AS u ON u.PersonKey = c.PersonKey;

    DECLARE @Freelancers TABLE (SeedNo INT PRIMARY KEY, FreelancerID INT, UserID INT);
    DECLARE @Clients TABLE (SeedNo INT PRIMARY KEY, ClientID INT, UserID INT);
    INSERT @Freelancers
    SELECT CONVERT(INT, RIGHT(u.PersonKey, 2)), f.FreelancerID, u.UserID
    FROM @Users AS u INNER JOIN dbo.Freelancer AS f ON f.UserID = u.UserID;
    INSERT @Clients
    SELECT CONVERT(INT, RIGHT(u.PersonKey, 2)), c.ClientID, u.UserID
    FROM @Users AS u INNER JOIN dbo.Client AS c ON c.UserID = u.UserID;

    DECLARE @CategorySeed TABLE (
        SeedNo INT PRIMARY KEY, CategoryName NVARCHAR(100), Description NVARCHAR(500)
    );
    INSERT @CategorySeed VALUES
        (1, N''Machine Learning'', N''Predictive modelling and classification''),
        (2, N''Natural Language Processing'', N''Text understanding and document processing''),
        (3, N''Computer Vision'', N''Image processing and visual recognition''),
        (4, N''Data Analytics'', N''Data preparation and business insights''),
        (5, N''Conversational AI'', N''Chatbots and knowledge assistants''),
        (6, N''Generative AI'', N''Content generation and output evaluation''),
        (7, N''Intelligent Automation'', N''Workflow and process automation''),
        (8, N''MLOps'', N''Model deployment and monitoring''),
        (9, N''Responsible AI'', N''Model risk and fairness assessment''),
        (10, N''AI Integration'', N''Application and API integration'');
    INSERT dbo.AICategory (CategoryName, Description, CreatedAt, UpdatedAt)
    SELECT CategoryName, Description, @Now, @Now FROM @CategorySeed;

    DECLARE @Categories TABLE (SeedNo INT PRIMARY KEY, CategoryID INT);
    INSERT @Categories
    SELECT s.SeedNo, c.CategoryID FROM @CategorySeed AS s
    INNER JOIN dbo.AICategory AS c ON c.CategoryName = s.CategoryName;

    DECLARE @SkillSeed TABLE (
        CategoryNo INT, SkillNo INT, SkillName NVARCHAR(100),
        PRIMARY KEY (CategoryNo, SkillNo)
    );
    INSERT @SkillSeed VALUES
        (1, 1, N''Scikit-learn''),
        (1, 2, N''Time Series Forecasting''),
        (2, 1, N''Text Classification''),
        (2, 2, N''Named Entity Recognition''),
        (3, 1, N''OpenCV''),
        (3, 2, N''Object Detection''),
        (4, 1, N''Pandas''),
        (4, 2, N''Data Visualization''),
        (5, 1, N''Retrieval Augmented Generation''),
        (5, 2, N''Prompt Engineering''),
        (6, 1, N''LLM Evaluation''),
        (6, 2, N''Text Generation''),
        (7, 1, N''Python Automation''),
        (7, 2, N''Workflow Orchestration''),
        (8, 1, N''Docker''),
        (8, 2, N''Model Monitoring''),
        (9, 1, N''Bias Evaluation''),
        (9, 2, N''Explainable AI''),
        (10, 1, N''REST APIs''),
        (10, 2, N''Flask'');
    INSERT dbo.AISkill (CategoryID, SkillName, CreatedAt)
    SELECT c.CategoryID, s.SkillName, @Now FROM @SkillSeed AS s
    INNER JOIN @Categories AS c ON c.SeedNo = s.CategoryNo;

    DECLARE @Skills TABLE (CategoryNo INT, SkillNo INT, SkillID INT,
        PRIMARY KEY (CategoryNo, SkillNo));
    INSERT @Skills
    SELECT s.CategoryNo, s.SkillNo, k.SkillID FROM @SkillSeed AS s
    INNER JOIN dbo.AISkill AS k ON k.SkillName = s.SkillName;

    -- Each freelancer has two primary skills and two complementary skills.
    INSERT dbo.FreelancerSkill (FreelancerID, SkillID, ProficiencyLevel,
        YearsOfExperience, AddedAt)
    SELECT f.FreelancerID, s.SkillID,
        CASE WHEN s.CategoryNo = f.SeedNo THEN ''Expert'' ELSE ''Advanced'' END,
        CASE WHEN s.CategoryNo = f.SeedNo THEN 3 ELSE 2 END, @Now
    FROM @Freelancers AS f
    INNER JOIN @Skills AS s ON s.CategoryNo IN (f.SeedNo, f.SeedNo % 10 + 1);

    DECLARE @ServiceSeed TABLE (
        SeedNo INT PRIMARY KEY, FreelancerNo INT, Title NVARCHAR(200),
        Description NVARCHAR(MAX), Price DECIMAL(12, 2), Days SMALLINT, Status VARCHAR(20)
    );
    INSERT @ServiceSeed VALUES
        (1, 1, N''Demand forecast starter'', N''Train a baseline forecast and supply a notebook with validation metrics.'', 350, 9, N''Active''),
        (2, 2, N''Document classification setup'', N''Build a text classifier and provide a labelled example dataset.'', 425, 11, N''Active''),
        (3, 3, N''Image inspection prototype'', N''Create an image inspection demo with annotated test images.'', 500, 13, N''Active''),
        (4, 4, N''Business insights dashboard'', N''Prepare a clean dataset and an interactive reporting prototype.'', 575, 15, N''Active''),
        (5, 5, N''Knowledge base chatbot'', N''Build a retrieval-based assistant using approved reference documents.'', 650, 7, N''Active''),
        (6, 6, N''Content generation pilot'', N''Create a controlled text generation pipeline with review checkpoints.'', 725, 9, N''Active''),
        (7, 7, N''Invoice workflow automation'', N''Automate invoice extraction and routing to a review queue.'', 800, 11, N''Active''),
        (8, 8, N''Model deployment starter'', N''Package a trained model for repeatable local deployment.'', 875, 13, N''Active''),
        (9, 9, N''Model fairness assessment'', N''Evaluate performance across relevant groups and document limitations.'', 950, 15, N''Active''),
        (10, 10, N''AI API integration'', N''Connect an AI endpoint to a small web application.'', 1025, 7, N''Active''),
        (11, 1, N''Classification model tuning'', N''Compare model settings and report validation performance.'', 450, 9, N''Active''),
        (12, 2, N''Entity extraction toolkit'', N''Extract named entities from a supplied document collection.'', 525, 11, N''Active''),
        (13, 3, N''Object detection evaluation'', N''Measure detection accuracy and inspect representative errors.'', 600, 13, N''Active''),
        (14, 4, N''Data quality audit'', N''Find missing values, duplicates and inconsistent data formats.'', 675, 15, N''Active''),
        (15, 5, N''Customer assistant evaluation'', N''Test response grounding and build a small evaluation set.'', 750, 7, N''Active''),
        (16, 6, N''Prompt evaluation pack'', N''Compare text generation outputs against agreed scoring criteria.'', 825, 9, N''Active''),
        (17, 7, N''Report generation workflow'', N''Automate a recurring report from approved input files.'', 900, 11, N''Active''),
        (18, 8, N''Model monitoring setup'', N''Build simple health checks and monitoring metrics.'', 975, 13, N''Active''),
        (19, 9, N''Explainability report'', N''Summarize feature contributions and model limitations.'', 1050, 15, N''Active''),
        (20, 10, N''Flask integration consultation'', N''Review an existing Flask application and recommend integration steps.'', 1125, 7, N''Inactive'');
    INSERT dbo.AIService (FreelancerID, CategoryID, Title, Description, Price,
        DeliveryDays, Status, CreatedAt, UpdatedAt)
    SELECT f.FreelancerID, c.CategoryID, s.Title, s.Description, s.Price,
        s.Days, s.Status, @Now, @Now
    FROM @ServiceSeed AS s
    INNER JOIN @Freelancers AS f ON f.SeedNo = s.FreelancerNo
    INNER JOIN @Categories AS c ON c.SeedNo = s.FreelancerNo;

    DECLARE @Services TABLE (SeedNo INT PRIMARY KEY, ServiceID INT);
    INSERT @Services
    SELECT s.SeedNo, a.ServiceID FROM @ServiceSeed AS s
    INNER JOIN dbo.AIService AS a ON a.Title = s.Title;

    -- 2. Posted projects, requirements and hiring
    DECLARE @ProjectSeed TABLE (
        SeedNo INT PRIMARY KEY, ClientNo INT, CategoryNo INT, Title NVARCHAR(200),
        Description NVARCHAR(MAX), Budget DECIMAL(12, 2),
        RequirementOne NVARCHAR(500), RequirementTwo NVARCHAR(500)
    );
    INSERT @ProjectSeed VALUES
        (1, 1, 1, N''Retail demand forecasting'', N''Predict weekly unit demand for a small product range.'', 900, N''Compare against a seasonal baseline.'', N''Deliver a notebook and forecast CSV.''),
        (2, 2, 2, N''Learning resource classification'', N''Classify educational resources into topic groups.'', 1000, N''Evaluate against labelled examples.'', N''Provide a reusable classification script.''),
        (3, 3, 3, N''Warehouse parcel detection'', N''Identify parcels in warehouse sample images.'', 1100, N''Evaluate precision and recall.'', N''Supply annotated prediction examples.''),
        (4, 4, 4, N''Community survey dashboard'', N''Summarize anonymized community survey results.'', 1200, N''Validate missing-value handling.'', N''Deliver charts and an interpretation guide.''),
        (5, 5, 5, N''Support ticket knowledge assistant'', N''Answer common customer questions from internal FAQs.'', 1300, N''Cite approved reference documents.'', N''Include fallback for unknown answers.''),
        (6, 6, 6, N''Product copy evaluation'', N''Generate and evaluate sample product descriptions.'', 1400, N''Check generated claims against source facts.'', N''Provide an output evaluation checklist.''),
        (7, 7, 7, N''Expense approval automation'', N''Automate routing of internal expense requests.'', 1500, N''Preserve manual approval checkpoints.'', N''Provide workflow configuration and documentation.''),
        (8, 8, 8, N''Model API deployment'', N''Deploy a trained model behind a small API.'', 1600, N''Package dependencies reproducibly.'', N''Include health checks and usage examples.''),
        (9, 9, 9, N''Model bias review'', N''Evaluate a classification model on approved evaluation groups.'', 1700, N''Report group-level performance differences.'', N''Document limitations and mitigation ideas.''),
        (10, 10, 10, N''Inventory system AI connector'', N''Connect a stock system to an AI classification endpoint.'', 1800, N''Validate input and output schemas.'', N''Provide retry and error handling examples.''),
        (11, 1, 1, N''Seasonal sales prediction'', N''Forecast sales for a seasonal product collection.'', 1100, N''Use chronological validation.'', N''Provide uncertainty notes and forecast export.''),
        (12, 2, 2, N''Multilingual feedback analysis'', N''Classify feedback written in English and Sinhala.'', 1200, N''Measure accuracy separately by language.'', N''Document low-confidence examples.''),
        (13, 3, 3, N''Shelf image analysis'', N''Detect products in sample shelf photographs.'', 1300, N''Use labelled test photographs.'', N''Provide visual examples of missed detections.''),
        (14, 4, 4, N''Workshop attendance insights'', N''Analyze attendance and participation data.'', 1400, N''Remove duplicate attendance records.'', N''Provide a summary dashboard.''),
        (15, 5, 5, N''Student help assistant'', N''Create a grounded assistant for course information.'', 1500, N''Use approved course documents only.'', N''Return helpful responses to unsupported questions.''),
        (16, 6, 6, N''Creative brief generation'', N''Generate draft creative briefs from structured inputs.'', 1600, N''Keep supplied factual details unchanged.'', N''Provide a human review checklist.''),
        (17, 7, 7, N''Document routing workflow'', N''Route internal documents according to their type.'', 1700, N''Support manual override.'', N''Log routing decisions for review.''),
        (18, 8, 8, N''Model performance monitoring'', N''Monitor prediction quality on an evaluation dataset.'', 1800, N''Define performance alert thresholds.'', N''Provide deployment instructions.''),
        (19, 9, 9, N''Explainable scoring prototype'', N''Explore explanations for a model scoring workflow.'', 1900, N''Include representative explanation examples.'', N''Document model assumptions.''),
        (20, 10, 10, N''Application integration pilot'', N''Prototype an AI endpoint integration for a web tool.'', 2000, N''Use parameterized API calls.'', N''Document error recovery behaviour.'');
    INSERT dbo.Project (ClientID, CategoryID, Title, Description, Budget, Deadline,
        ProjectType, Status, CreatedAt, UpdatedAt)
    SELECT c.ClientID, k.CategoryID, p.Title, p.Description, p.Budget,
        DATEADD(DAY, 30, @Now), ''Posted'', ''Open'', @Now, @Now
    FROM @ProjectSeed AS p
    INNER JOIN @Clients AS c ON c.SeedNo = p.ClientNo
    INNER JOIN @Categories AS k ON k.SeedNo = p.CategoryNo;

    DECLARE @Projects TABLE (SeedNo INT PRIMARY KEY, ProjectID INT);
    INSERT @Projects
    SELECT s.SeedNo, p.ProjectID FROM @ProjectSeed AS s
    INNER JOIN dbo.Project AS p ON p.Title = s.Title;

    INSERT dbo.ProjectRequirement (ProjectID, RequirementTitle, Description, IsMandatory,
        CreatedAt, UpdatedAt)
    SELECT p.ProjectID, r.Title, r.Description, r.IsMandatory, @Now, @Now
    FROM @Projects AS p INNER JOIN @ProjectSeed AS s ON s.SeedNo = p.SeedNo
    CROSS APPLY (VALUES
        (N''Core acceptance criteria'', s.RequirementOne, 1),
        (N''Delivery documentation'', s.RequirementTwo, 1)
    ) AS r (Title, Description, IsMandatory);

    INSERT dbo.ProjectSkill (ProjectID, SkillID, MinimumProficiency, IsMandatory)
    SELECT p.ProjectID, k.SkillID,
        CASE WHEN k.SkillNo = 1 THEN ''Advanced'' ELSE ''Intermediate'' END,
        CASE WHEN k.SkillNo = 1 THEN 1 ELSE 0 END
    FROM @Projects AS p INNER JOIN @ProjectSeed AS s ON s.SeedNo = p.SeedNo
    INNER JOIN @Skills AS k ON k.CategoryNo = s.CategoryNo;

    -- One proposal for each posted project, plus ten competing offers.
    INSERT dbo.Proposal (ProjectID, FreelancerID, CoverLetter, ProposedAmount,
        EstimatedDeliveryDays, Status, SubmittedAt, UpdatedAt, DecisionAt)
    SELECT p.ProjectID, f.FreelancerID,
        CONCAT(N''I can deliver '', LOWER(s.Title), N'' with documented validation and a handover guide.''),
        s.Budget - 100, 14, CASE WHEN s.SeedNo = 18 THEN ''Withdrawn'' ELSE ''Pending'' END,
        @Now, @Now, CASE WHEN s.SeedNo = 18 THEN @Now ELSE NULL END
    FROM @Projects AS p INNER JOIN @ProjectSeed AS s ON s.SeedNo = p.SeedNo
    INNER JOIN @Freelancers AS f ON f.SeedNo = s.CategoryNo;

    INSERT dbo.Proposal (ProjectID, FreelancerID, CoverLetter, ProposedAmount,
        EstimatedDeliveryDays, SubmittedAt, UpdatedAt)
    SELECT p.ProjectID, f.FreelancerID,
        CONCAT(N''For '', LOWER(s.Title), N'', I propose a prototype with a review before final delivery.''),
        s.Budget + 50, 18, @Now, @Now
    FROM @Projects AS p INNER JOIN @ProjectSeed AS s ON s.SeedNo = p.SeedNo
    INNER JOIN @Freelancers AS f ON f.SeedNo = (s.CategoryNo + 8) % 10 + 1
    WHERE p.SeedNo BETWEEN 1 AND 10;

    -- Service requests retain the quoted amount and delivery duration.
    DECLARE @RequestSeed TABLE (
        SeedNo INT PRIMARY KEY, ClientNo INT, ServiceNo INT,
        Requirements NVARCHAR(MAX), Status VARCHAR(20)
    );
    INSERT @RequestSeed VALUES
        (1, 1, 1, N''Forecast weekly orders using supplied sales samples.'', N''Pending''),
        (2, 2, 2, N''Classify a set of anonymized course descriptions.'', N''Pending''),
        (3, 3, 3, N''Inspect sample photos of warehouse labels.'', N''Pending''),
        (4, 4, 4, N''Summarize survey results and share a chart export.'', N''Pending''),
        (5, 5, 5, N''Create an assistant for the internal help centre.'', N''Pending''),
        (6, 6, 6, N''Evaluate generated marketing drafts for factual accuracy.'', N''Pending''),
        (7, 7, 7, N''Route sample invoices to a manual review queue.'', N''Pending''),
        (8, 8, 8, N''Package a model for a staging environment.'', N''Pending''),
        (9, 9, 9, N''Compare group-level performance on synthetic data.'', N''Pending''),
        (10, 10, 10, N''Connect an AI service to a small inventory prototype.'', N''Pending''),
        (11, 1, 11, N''Tune a classification baseline with held-out data.'', N''Rejected''),
        (12, 2, 12, N''Extract organization and location names from sample text.'', N''Rejected''),
        (13, 3, 13, N''Review object detection errors on the supplied images.'', N''Rejected''),
        (14, 4, 14, N''Check data quality in a spreadsheet extract.'', N''Cancelled''),
        (15, 5, 15, N''Evaluate example chatbot responses against an FAQ.'', N''Cancelled'');
    DECLARE @Requests TABLE (SeedNo INT PRIMARY KEY, RequestID INT);
    INSERT dbo.ServiceRequest (ClientID, ServiceID, Requirements, RequestedAmount,
        RequestedDeliveryDays, Status, RequestedAt, UpdatedAt, DecisionAt)
    SELECT c.ClientID, a.ServiceID, r.Requirements, a.Price, a.DeliveryDays,
        r.Status, @Now, @Now, CASE WHEN r.Status = ''Pending'' THEN NULL ELSE @Now END
    FROM @RequestSeed AS r
    INNER JOIN @Clients AS c ON c.SeedNo = r.ClientNo
    INNER JOIN @Services AS s ON s.SeedNo = r.ServiceNo
    INNER JOIN dbo.AIService AS a ON a.ServiceID = s.ServiceID;
    INSERT @Requests
    SELECT s.SeedNo, r.RequestID FROM @RequestSeed AS s
    INNER JOIN dbo.ServiceRequest AS r ON r.Requirements = s.Requirements;

    -- Accept ten posted project proposals using the real workflow.
    SET @Sequence = 1;
    WHILE @Sequence <= 10
    BEGIN
        SELECT @ProjectID = p.ProjectID, @ClientUserID = c.UserID,
            @ProposalID = pr.ProposalID
        FROM @Projects AS p INNER JOIN @ProjectSeed AS s ON s.SeedNo = p.SeedNo
        INNER JOIN @Clients AS c ON c.SeedNo = s.ClientNo
        INNER JOIN @Freelancers AS f ON f.SeedNo = s.CategoryNo
        INNER JOIN dbo.Proposal AS pr ON pr.ProjectID = p.ProjectID
            AND pr.FreelancerID = f.FreelancerID
        WHERE p.SeedNo = @Sequence;
        INSERT @Accepted EXEC dbo.usp_AcceptProposal @ProposalID, @ClientUserID;
        SET @Sequence += 1;
    END;

    -- Accept five service requests; the procedure creates their projects.
    SET @Sequence = 1;
    WHILE @Sequence <= 5
    BEGIN
        SELECT @RequestID = r.RequestID, @FreelancerUserID = f.UserID
        FROM @Requests AS r INNER JOIN @RequestSeed AS rs ON rs.SeedNo = r.SeedNo
        INNER JOIN @ServiceSeed AS s ON s.SeedNo = rs.ServiceNo
        INNER JOIN @Freelancers AS f ON f.SeedNo = s.FreelancerNo
        WHERE r.SeedNo = @Sequence;
        INSERT @Accepted EXEC dbo.usp_AcceptServiceRequest @RequestID, @FreelancerUserID;
        SET @Sequence += 1;
    END;

    -- Cancel two unassigned projects and reject their pending proposals.
    SET @Sequence = 19;
    WHILE @Sequence <= 20
    BEGIN
        SELECT @ProjectID = p.ProjectID, @ClientUserID = c.UserID
        FROM @Projects AS p INNER JOIN @ProjectSeed AS s ON s.SeedNo = p.SeedNo
        INNER JOIN @Clients AS c ON c.SeedNo = s.ClientNo
        WHERE p.SeedNo = @Sequence;
        INSERT @StatusResult EXEC dbo.usp_UpdateProjectStatus @ProjectID, @ClientUserID, ''Cancelled'';
        SET @Sequence += 1;
    END;

    -- 3. Contract lifecycle, simulated payments, reviews and disputes
    DECLARE @Contracts TABLE (
        SeedNo INT PRIMARY KEY, AssignmentID INT, ProjectID INT,
        ClientUserID INT, FreelancerUserID INT, AgreedAmount DECIMAL(12, 2),
        FinalStatus VARCHAR(20)
    );
    INSERT @Contracts
    SELECT p.SeedNo, a.AssignmentID, a.ProjectID, c.UserID, f.UserID, a.AgreedAmount,
        CASE WHEN p.SeedNo <= 7 THEN ''Completed'' WHEN p.SeedNo = 8 THEN ''Assigned''
            WHEN p.SeedNo = 9 THEN ''InProgress'' ELSE ''Cancelled'' END
    FROM @Projects AS p INNER JOIN dbo.Assignment AS a ON a.ProjectID = p.ProjectID
    INNER JOIN dbo.Project AS pr ON pr.ProjectID = a.ProjectID
    INNER JOIN dbo.Client AS c ON c.ClientID = pr.ClientID
    INNER JOIN dbo.Freelancer AS f ON f.FreelancerID = a.FreelancerID;
    INSERT @Contracts
    SELECT r.SeedNo + 10, a.AssignmentID, a.ProjectID, c.UserID, f.UserID, a.AgreedAmount,
        CASE WHEN r.SeedNo <= 3 THEN ''Completed'' WHEN r.SeedNo = 4 THEN ''Submitted''
            ELSE ''Cancelled'' END
    FROM @Requests AS r INNER JOIN dbo.Assignment AS a ON a.RequestID = r.RequestID
    INNER JOIN dbo.Project AS pr ON pr.ProjectID = a.ProjectID
    INNER JOIN dbo.Client AS c ON c.ClientID = pr.ClientID
    INNER JOIN dbo.Freelancer AS f ON f.FreelancerID = a.FreelancerID;

    DECLARE @FinalStatus VARCHAR(20);
    SET @Sequence = 1;
    WHILE @Sequence <= 15
    BEGIN
        SELECT @AssignmentID = AssignmentID, @ProjectID = ProjectID,
            @ClientUserID = ClientUserID, @FreelancerUserID = FreelancerUserID,
            @Amount = AgreedAmount, @FinalStatus = FinalStatus
        FROM @Contracts WHERE SeedNo = @Sequence;
        SET @Method = CASE @Sequence % 3 WHEN 0 THEN ''BankTransfer''
            WHEN 1 THEN ''Card'' ELSE ''DigitalWallet'' END;
        SET @Reference = CONCAT(N''DEMO-'', @Sequence, N''-01'');

        IF @FinalStatus = ''Completed''
        BEGIN
            -- Eight contracts use two instalments; two use one full payment.
            SET @FirstAmount = CASE WHEN @Sequence IN (12, 13) THEN @Amount
                ELSE ROUND(@Amount * 0.40, 2) END;
            INSERT @PaymentResult EXEC dbo.usp_RecordPayment
                @AssignmentID, @ClientUserID, @FirstAmount, @Method, @Reference;
            IF @FirstAmount < @Amount
            BEGIN
                SET @FirstAmount = @Amount - @FirstAmount;
                SET @Reference = CONCAT(N''DEMO-'', @Sequence, N''-02'');
                INSERT @PaymentResult EXEC dbo.usp_RecordPayment
                    @AssignmentID, @ClientUserID, @FirstAmount, @Method, @Reference;
            END;
        END
        ELSE IF @Sequence IN (8, 9, 14, 10)
        BEGIN
            SET @FirstAmount = CASE WHEN @Sequence = 8 THEN @Amount
                ELSE ROUND(@Amount * 0.30, 2) END;
            INSERT @PaymentResult EXEC dbo.usp_RecordPayment
                @AssignmentID, @ClientUserID, @FirstAmount, @Method, @Reference;
            IF @Sequence = 10
            BEGIN
                -- Refund while the assignment is Active, before cancellation.
                SELECT @PaymentID = PaymentID FROM dbo.Payment WHERE TransactionReference = @Reference;
                INSERT @RefundResult EXEC dbo.usp_RefundPayment @PaymentID, @AdministratorID;
            END;
        END;

        IF @Sequence IN (9, 14, 15)
        BEGIN
            -- Demonstrate a failed attempt, a pending payment and a cancelled payment.
            SET @Reference = CONCAT(N''DEMO-'', @Sequence, N''-PENDING'');
            SET @FirstAmount = ROUND(@Amount * 0.20, 2);
            SET @Now = SYSUTCDATETIME();
            INSERT dbo.Payment (AssignmentID, TransactionReference, Amount, PaymentMethod,
                Status, CreatedAt, UpdatedAt)
            VALUES (@AssignmentID, @Reference, @FirstAmount, @Method, ''Pending'', @Now, @Now);
            IF @Sequence = 9
                UPDATE dbo.Payment SET Status = ''Failed'', UpdatedAt = SYSUTCDATETIME()
                WHERE TransactionReference = @Reference;
        END;

        IF @FinalStatus IN (''InProgress'', ''Submitted'', ''Completed'')
            INSERT @StatusResult EXEC dbo.usp_UpdateProjectStatus @ProjectID, @FreelancerUserID, ''InProgress'';
        IF @FinalStatus IN (''Submitted'', ''Completed'')
            INSERT @StatusResult EXEC dbo.usp_UpdateProjectStatus @ProjectID, @FreelancerUserID, ''Submitted'';
        IF @FinalStatus IN (''Completed'', ''Cancelled'')
            INSERT @StatusResult EXEC dbo.usp_UpdateProjectStatus @ProjectID, @ClientUserID, @FinalStatus;
        SET @Sequence += 1;
    END;

    -- Reviews are written only by the two participants after completion.
    DECLARE @ReviewSeed TABLE (
        SeedNo INT PRIMARY KEY, ClientRating TINYINT, ClientComment NVARCHAR(2000),
        FreelancerRating TINYINT, FreelancerComment NVARCHAR(2000)
    );
    INSERT @ReviewSeed VALUES
        (1, 5, N''The forecast and validation notebook were clear and useful.'', 5, N''Clean sales data and quick feedback.''),
        (2, 4, N''Resource classification met the agreed categories.'', 5, N''The client provided helpful labelled examples.''),
        (3, 5, N''Inspection prototype included useful error examples.'', 4, N''Image samples were organized well.''),
        (4, 4, N''The dashboard made survey findings easy to interpret.'', 5, N''Requirements were clear and realistic.''),
        (5, 5, N''The assistant used the approved FAQ references reliably.'', 5, N''Feedback on the knowledge base was prompt.''),
        (6, 4, N''The evaluation checklist made draft review easier.'', 4, N''The scoring criteria were helpful.''),
        (7, 5, N''Approval routing retained all manual checks.'', 5, N''The client clarified the workflow early.''),
        (11, 5, N''Starter forecast was straightforward to reproduce.'', 4, N''The supplied sales sample was sufficient.''),
        (12, 4, N''The classifier was delivered with useful examples.'', 5, N''The client was responsive during validation.''),
        (13, 5, N''The image demo matched the supplied test cases.'', 5, N''Clear scope and timely acceptance.'');
    SET @Now = SYSUTCDATETIME();
    INSERT dbo.Review (AssignmentID, ReviewerUserID, Rating, Comment, CreatedAt, UpdatedAt)
    SELECT c.AssignmentID, r.ReviewerID, r.Rating, r.Comment, @Now, @Now
    FROM @Contracts AS c INNER JOIN @ReviewSeed AS s ON s.SeedNo = c.SeedNo
    CROSS APPLY (VALUES
        (c.ClientUserID, s.ClientRating, s.ClientComment),
        (c.FreelancerUserID, s.FreelancerRating, s.FreelancerComment)
    ) AS r (ReviewerID, Rating, Comment);

    -- Disputes illustrate pending cases and historical resolutions.
    DECLARE @DisputeSeed TABLE (
        ContractNo INT PRIMARY KEY, RaisedBy VARCHAR(20), Subject NVARCHAR(200),
        Description NVARCHAR(MAX), Status VARCHAR(20), Resolution NVARCHAR(MAX)
    );
    INSERT @DisputeSeed VALUES
        (1, N''Client'', N''Forecast export clarification'', N''The client requested clarification on the CSV format.'', N''Resolved'', N''Freelancer supplied the agreed export format.''),
        (2, N''Freelancer'', N''Dataset scope clarification'', N''Additional labels were requested outside the agreed scope.'', N''Resolved'', N''Both parties agreed to keep the original scope.''),
        (3, N''Client'', N''Image annotation concern'', N''A sample annotation was questioned during review.'', N''Rejected'', N''The supplied evidence matched the agreed criteria.''),
        (4, N''Client'', N''Chart definition question'', N''A chart metric required clarification before sign-off.'', N''Resolved'', N''Metric definitions were included in the handover.''),
        (8, N''Freelancer'', N''Missing input documents'', N''The contract is funded but the required documents have not arrived.'', N''Open'', NULL),
        (9, N''Client'', N''Progress communication'', N''The client requested an update on the current evaluation.'', N''UnderReview'', NULL),
        (10, N''Client'', N''Integration scope cancelled'', N''The planned integration was no longer required.'', N''Resolved'', N''Completed payment refunded before contract cancellation.''),
        (12, N''Freelancer'', N''Delivery format complaint'', N''The expected output format was discussed after delivery.'', N''Rejected'', N''The delivery met the documented requirements.''),
        (14, N''Client'', N''Submitted dashboard revision'', N''The client requested clarification of the submitted metrics.'', N''Open'', NULL),
        (15, N''Client'', N''Service request cancellation'', N''The client cancelled the support assistant service before work began.'', N''Resolved'', N''Pending payment cancelled without a completed charge.'');
    INSERT dbo.Dispute (AssignmentID, RaisedByUserID, HandledByUserID, Subject,
        Description, Status, ResolutionNotes, CreatedAt, UpdatedAt, ResolvedAt)
    SELECT c.AssignmentID,
        CASE WHEN d.RaisedBy = ''Client'' THEN c.ClientUserID ELSE c.FreelancerUserID END,
        CASE WHEN d.Status = ''Open'' THEN NULL ELSE @AdministratorID END,
        d.Subject, d.Description, d.Status, d.Resolution, @Now, @Now,
        CASE WHEN d.Status IN (''Resolved'', ''Rejected'') THEN @Now ELSE NULL END
    FROM @DisputeSeed AS d INNER JOIN @Contracts AS c ON c.SeedNo = d.ContractNo;

    -- Check the planned distribution before committing the load.
    DECLARE @Counts TABLE (TableName SYSNAME, ExpectedRows BIGINT, ActualRows BIGINT);
    INSERT @Counts
    SELECT N''Role'', 4, COUNT_BIG(*) FROM dbo.Role
    UNION ALL
    SELECT N''UserAccount'', 24, COUNT_BIG(*) FROM dbo.UserAccount
    UNION ALL
    SELECT N''Freelancer'', 10, COUNT_BIG(*) FROM dbo.Freelancer
    UNION ALL
    SELECT N''Client'', 10, COUNT_BIG(*) FROM dbo.Client
    UNION ALL
    SELECT N''AICategory'', 10, COUNT_BIG(*) FROM dbo.AICategory
    UNION ALL
    SELECT N''AISkill'', 20, COUNT_BIG(*) FROM dbo.AISkill
    UNION ALL
    SELECT N''FreelancerSkill'', 40, COUNT_BIG(*) FROM dbo.FreelancerSkill
    UNION ALL
    SELECT N''AIService'', 20, COUNT_BIG(*) FROM dbo.AIService
    UNION ALL
    SELECT N''Project'', 25, COUNT_BIG(*) FROM dbo.Project
    UNION ALL
    SELECT N''ProjectRequirement'', 40, COUNT_BIG(*) FROM dbo.ProjectRequirement
    UNION ALL
    SELECT N''ProjectSkill'', 40, COUNT_BIG(*) FROM dbo.ProjectSkill
    UNION ALL
    SELECT N''ProjectStatusHistory'', 72, COUNT_BIG(*) FROM dbo.ProjectStatusHistory
    UNION ALL
    SELECT N''Proposal'', 30, COUNT_BIG(*) FROM dbo.Proposal
    UNION ALL
    SELECT N''ServiceRequest'', 15, COUNT_BIG(*) FROM dbo.ServiceRequest
    UNION ALL
    SELECT N''Assignment'', 15, COUNT_BIG(*) FROM dbo.Assignment
    UNION ALL
    SELECT N''Payment'', 25, COUNT_BIG(*) FROM dbo.Payment
    UNION ALL
    SELECT N''Review'', 20, COUNT_BIG(*) FROM dbo.Review
    UNION ALL
    SELECT N''Dispute'', 10, COUNT_BIG(*) FROM dbo.Dispute;
    IF EXISTS (SELECT 1 FROM @Counts WHERE ExpectedRows <> ActualRows)
        THROW 51933, ''Sample data row counts differ from the planned distribution.'', 1;

    IF (SELECT COUNT(*) FROM dbo.Project WHERE Status = ''Open'') <> 8
        OR (SELECT COUNT(*) FROM dbo.Project WHERE Status = ''Assigned'') <> 1
        OR (SELECT COUNT(*) FROM dbo.Project WHERE Status = ''InProgress'') <> 1
        OR (SELECT COUNT(*) FROM dbo.Project WHERE Status = ''Submitted'') <> 1
        OR (SELECT COUNT(*) FROM dbo.Project WHERE Status = ''Completed'') <> 10
        OR (SELECT COUNT(*) FROM dbo.Project WHERE Status = ''Cancelled'') <> 4
        OR (SELECT COUNT(*) FROM dbo.Assignment WHERE Status = ''Active'') <> 3
        OR (SELECT COUNT(*) FROM dbo.Assignment WHERE Status = ''Completed'') <> 10
        OR (SELECT COUNT(*) FROM dbo.Assignment WHERE Status = ''Cancelled'') <> 2
        OR (SELECT COUNT(DISTINCT Status) FROM dbo.Payment) <> 5
        OR (SELECT COUNT(DISTINCT Status) FROM dbo.Proposal) <> 4
        OR (SELECT COUNT(DISTINCT Status) FROM dbo.ServiceRequest) <> 4
        OR (SELECT COUNT(DISTINCT Status) FROM dbo.Dispute) <> 4
        THROW 51934, ''Sample data status distribution is incomplete.'', 1;

    IF @@TRANCOUNT <> 1 OR XACT_STATE() <> 1 OR SESSION_CONTEXT(N''UserID'') IS NOT NULL
        THROW 51935, ''Unexpected transaction or session context before commit.'', 1;

    COMMIT TRANSACTION;

    SELECT TableName, ExpectedRows, ActualRows,
        CASE WHEN ExpectedRows = ActualRows THEN ''PASS'' ELSE ''FAIL'' END AS Result
    FROM @Counts ORDER BY TableName;
    SELECT SUM(ActualRows) AS TotalApplicationRows,
        SUM(CASE WHEN TableName <> N''ProjectStatusHistory'' THEN ActualRows ELSE 0 END) AS RowsExcludingHistory,
        SUM(CASE WHEN TableName = N''ProjectStatusHistory'' THEN ActualRows ELSE 0 END) AS HistoryRows
    FROM @Counts;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    EXEC sys.sp_set_session_context @key = N''UserID'', @value = NULL;
    THROW;
END CATCH;

SELECT DB_NAME() AS DatabaseName, @@TRANCOUNT AS ActiveTransactions,
    SESSION_CONTEXT(N''UserID'') AS SessionUserID;';

    -- 5. Installation verification
    EXEC sys.sp_executesql @InstallBatch, N'@Statement NVARCHAR(MAX)',
        @Statement = N'SET NOCOUNT ON;
SET IMPLICIT_TRANSACTIONS OFF;

IF @@TRANCOUNT <> 0 OR SESSION_CONTEXT(N''UserID'') IS NOT NULL
    THROW 51940, ''Use a clean query session for the audit.'', 1;

DECLARE @Results TABLE (
    TestNo INT PRIMARY KEY,
    AuditCheck NVARCHAR(100),
    Expected DECIMAL(19, 2),
    Actual DECIMAL(19, 2)
);

-- Database structure and registered application objects
INSERT @Results VALUES
    (1, N''Application tables'', 18, (SELECT COUNT(*) FROM sys.tables
        WHERE is_ms_shipped = 0 AND name <> N''sysdiagrams'')),
    (2, N''Enabled application triggers'', 4, (SELECT COUNT(*) FROM sys.triggers
        WHERE parent_class = 1 AND is_ms_shipped = 0 AND is_disabled = 0)),
    (3, N''Application scalar functions'', 3, (SELECT COUNT(*) FROM sys.objects
        WHERE type = ''FN'' AND is_ms_shipped = 0 AND name LIKE N''fn[_]Calculate%'')),
    (4, N''Application views'', 4, (SELECT COUNT(*) FROM sys.views
        WHERE is_ms_shipped = 0 AND name LIKE N''vw[_]%'')),
    (5, N''Application stored procedures'', 6, (SELECT COUNT(*) FROM sys.procedures
        WHERE is_ms_shipped = 0 AND name LIKE N''usp[_]%'')),
    (6, N''Enabled and trusted foreign keys'', 29, (SELECT COUNT(*) FROM sys.foreign_keys
        WHERE is_disabled = 0 AND is_not_trusted = 0)),
    (7, N''Enabled and trusted check constraints'', 71, (SELECT COUNT(*) FROM sys.check_constraints
        WHERE is_disabled = 0 AND is_not_trusted = 0)),
    (8, N''Disabled or untrusted foreign keys and checks'', 0,
        (SELECT COUNT(*) FROM sys.foreign_keys WHERE is_disabled = 1 OR is_not_trusted = 1)
        + (SELECT COUNT(*) FROM sys.check_constraints WHERE is_disabled = 1 OR is_not_trusted = 1));

-- Verify the planned record counts with exact COUNT_BIG queries.
DECLARE @Counts TABLE (TableName SYSNAME, ExpectedRows BIGINT, ActualRows BIGINT);
INSERT @Counts
SELECT N''Role'', 4, COUNT_BIG(*) FROM dbo.Role UNION ALL
SELECT N''UserAccount'', 24, COUNT_BIG(*) FROM dbo.UserAccount UNION ALL
SELECT N''Freelancer'', 10, COUNT_BIG(*) FROM dbo.Freelancer UNION ALL
SELECT N''Client'', 10, COUNT_BIG(*) FROM dbo.Client UNION ALL
SELECT N''AICategory'', 10, COUNT_BIG(*) FROM dbo.AICategory UNION ALL
SELECT N''AISkill'', 20, COUNT_BIG(*) FROM dbo.AISkill UNION ALL
SELECT N''FreelancerSkill'', 40, COUNT_BIG(*) FROM dbo.FreelancerSkill UNION ALL
SELECT N''AIService'', 20, COUNT_BIG(*) FROM dbo.AIService UNION ALL
SELECT N''Project'', 25, COUNT_BIG(*) FROM dbo.Project UNION ALL
SELECT N''ProjectRequirement'', 40, COUNT_BIG(*) FROM dbo.ProjectRequirement UNION ALL
SELECT N''ProjectSkill'', 40, COUNT_BIG(*) FROM dbo.ProjectSkill UNION ALL
SELECT N''ProjectStatusHistory'', 72, COUNT_BIG(*) FROM dbo.ProjectStatusHistory UNION ALL
SELECT N''Proposal'', 30, COUNT_BIG(*) FROM dbo.Proposal UNION ALL
SELECT N''ServiceRequest'', 15, COUNT_BIG(*) FROM dbo.ServiceRequest UNION ALL
SELECT N''Assignment'', 15, COUNT_BIG(*) FROM dbo.Assignment UNION ALL
SELECT N''Payment'', 25, COUNT_BIG(*) FROM dbo.Payment UNION ALL
SELECT N''Review'', 20, COUNT_BIG(*) FROM dbo.Review UNION ALL
SELECT N''Dispute'', 10, COUNT_BIG(*) FROM dbo.Dispute;

INSERT @Results VALUES
    (9, N''Tables matching planned record counts'', 18,
        (SELECT COUNT(*) FROM @Counts WHERE ExpectedRows = ActualRows)),
    (10, N''Total application records'', 430, (SELECT SUM(ActualRows) FROM @Counts)),
    (11, N''Trigger-generated history records'', 72,
        (SELECT COUNT(*) FROM dbo.ProjectStatusHistory));

-- Confirm project and assignment states and their accepted origins.
INSERT @Results VALUES
    (12, N''Projects with expected type and status distribution'', 1,
        CASE WHEN (SELECT COUNT(*) FROM dbo.Project WHERE ProjectType = ''Posted'') = 20
            AND (SELECT COUNT(*) FROM dbo.Project WHERE ProjectType = ''Service'') = 5
            AND (SELECT COUNT(*) FROM dbo.Project WHERE Status = ''Open'') = 8
            AND (SELECT COUNT(*) FROM dbo.Project WHERE Status = ''Assigned'') = 1
            AND (SELECT COUNT(*) FROM dbo.Project WHERE Status = ''InProgress'') = 1
            AND (SELECT COUNT(*) FROM dbo.Project WHERE Status = ''Submitted'') = 1
            AND (SELECT COUNT(*) FROM dbo.Project WHERE Status = ''Completed'') = 10
            AND (SELECT COUNT(*) FROM dbo.Project WHERE Status = ''Cancelled'') = 4
            THEN 1 ELSE 0 END),
    (13, N''Assignments with expected status distribution'', 1,
        CASE WHEN (SELECT COUNT(*) FROM dbo.Assignment WHERE Status = ''Completed'') = 10
            AND (SELECT COUNT(*) FROM dbo.Assignment WHERE Status = ''Active'') = 3
            AND (SELECT COUNT(*) FROM dbo.Assignment WHERE Status = ''Cancelled'') = 2
            THEN 1 ELSE 0 END),
    (14, N''Proposal-origin assignments'', 10,
        (SELECT COUNT(*) FROM dbo.Assignment WHERE ProposalID IS NOT NULL AND RequestID IS NULL)),
    (15, N''Service-request-origin assignments'', 5,
        (SELECT COUNT(*) FROM dbo.Assignment WHERE RequestID IS NOT NULL AND ProposalID IS NULL)),
    (16, N''Project and assignment state inconsistencies'', 0,
        (SELECT COUNT(*) FROM dbo.Project AS p
         LEFT JOIN dbo.Assignment AS a ON a.ProjectID = p.ProjectID
         WHERE (p.Status = ''Open'' AND a.AssignmentID IS NOT NULL)
            OR (p.Status IN (''Assigned'', ''InProgress'', ''Submitted'')
                AND (a.AssignmentID IS NULL OR a.Status <> ''Active''))
            OR (p.Status = ''Completed'' AND (a.AssignmentID IS NULL OR a.Status <> ''Completed''))
            OR (p.Status = ''Cancelled'' AND a.AssignmentID IS NOT NULL AND a.Status <> ''Cancelled'')
            OR (p.ProjectType = ''Service'' AND a.AssignmentID IS NULL))),
    (17, N''Invalid assignment origins or accepted terms'', 0,
        (SELECT COUNT(*) FROM dbo.Assignment AS a
         JOIN dbo.Project AS p ON p.ProjectID = a.ProjectID
         LEFT JOIN dbo.Proposal AS pr ON pr.ProposalID = a.ProposalID
         LEFT JOIN dbo.ServiceRequest AS sr ON sr.RequestID = a.RequestID
         LEFT JOIN dbo.AIService AS s ON s.ServiceID = sr.ServiceID
         WHERE (a.ProposalID IS NOT NULL AND (pr.ProposalID IS NULL OR pr.Status <> ''Accepted''
                    OR pr.ProjectID <> a.ProjectID OR pr.FreelancerID <> a.FreelancerID
                    OR pr.ProposedAmount <> a.AgreedAmount OR p.ProjectType <> ''Posted''))
            OR (a.RequestID IS NOT NULL AND (sr.RequestID IS NULL OR sr.Status <> ''Accepted''
                    OR sr.ClientID <> p.ClientID OR s.FreelancerID <> a.FreelancerID
                    OR sr.RequestedAmount <> a.AgreedAmount OR p.ProjectType <> ''Service'')))),
    (18, N''Accepted proposals or requests without assignments'', 0,
        (SELECT COUNT(*) FROM dbo.Proposal AS pr WHERE pr.Status = ''Accepted''
            AND NOT EXISTS (SELECT 1 FROM dbo.Assignment AS a WHERE a.ProposalID = pr.ProposalID))
        + (SELECT COUNT(*) FROM dbo.ServiceRequest AS sr WHERE sr.Status = ''Accepted''
            AND NOT EXISTS (SELECT 1 FROM dbo.Assignment AS a WHERE a.RequestID = sr.RequestID)));

-- Check payment integrity independently of the reporting functions.
;WITH ContractPayments AS (
    SELECT a.AssignmentID, a.Status, a.AgreedAmount,
        COALESCE(SUM(CASE WHEN p.Status = ''Completed'' THEN p.Amount ELSE 0 END), 0) AS Paid,
        COUNT(CASE WHEN p.Status = ''Pending'' THEN 1 END) AS PendingCount
    FROM dbo.Assignment AS a
    LEFT JOIN dbo.Payment AS p ON p.AssignmentID = a.AssignmentID
    GROUP BY a.AssignmentID, a.Status, a.AgreedAmount
)
INSERT @Results
SELECT 19, N''Invalid contract payment balances'', 0, COUNT(*)
FROM ContractPayments
WHERE Paid > AgreedAmount OR (Status = ''Completed'' AND Paid <> AgreedAmount)
    OR (Status = ''Cancelled'' AND Paid <> 0)
    OR (Status IN (''Completed'', ''Cancelled'') AND PendingCount <> 0);

INSERT @Results VALUES
    (20, N''Payment status coverage'', 5, (SELECT COUNT(DISTINCT Status) FROM dbo.Payment)),
    (21, N''Proposal status coverage'', 4, (SELECT COUNT(DISTINCT Status) FROM dbo.Proposal)),
    (22, N''Service request status coverage'', 4, (SELECT COUNT(DISTINCT Status) FROM dbo.ServiceRequest)),
    (23, N''Dispute status coverage'', 4, (SELECT COUNT(DISTINCT Status) FROM dbo.Dispute)),
    (24, N''Completed assignments without two reviews'', 0,
        (SELECT COUNT(*) FROM dbo.Assignment AS a WHERE a.Status = ''Completed''
         AND (SELECT COUNT(*) FROM dbo.Review AS r WHERE r.AssignmentID = a.AssignmentID) <> 2)),
    (25, N''Ineligible review records'', 0,
        (SELECT COUNT(*) FROM dbo.Review AS r
         JOIN dbo.Assignment AS a ON a.AssignmentID = r.AssignmentID
         JOIN dbo.Project AS p ON p.ProjectID = a.ProjectID
         JOIN dbo.Client AS c ON c.ClientID = p.ClientID
         JOIN dbo.Freelancer AS f ON f.FreelancerID = a.FreelancerID
         WHERE a.Status <> ''Completed'' OR r.ReviewerUserID NOT IN (c.UserID, f.UserID)
            OR r.CreatedAt < a.CompletedAt)),
    (26, N''Invalid dispute participants or handlers'', 0,
        (SELECT COUNT(*) FROM dbo.Dispute AS d
         JOIN dbo.Assignment AS a ON a.AssignmentID = d.AssignmentID
         JOIN dbo.Project AS p ON p.ProjectID = a.ProjectID
         JOIN dbo.Client AS c ON c.ClientID = p.ClientID
         JOIN dbo.Freelancer AS f ON f.FreelancerID = a.FreelancerID
         LEFT JOIN dbo.UserAccount AS u ON u.UserID = d.HandledByUserID
         LEFT JOIN dbo.Role AS ro ON ro.RoleID = u.RoleID
         WHERE d.RaisedByUserID NOT IN (c.UserID, f.UserID)
            OR (d.HandledByUserID IS NOT NULL AND (ro.RoleName IS NULL OR ro.RoleName <> ''Administrator''))));

-- Check the history chain using identity order, including equal timestamps.
;WITH HistoryChain AS (
    SELECT ProjectID, PreviousStatus, NewStatus, ChangedAt,
        ROW_NUMBER() OVER (PARTITION BY ProjectID ORDER BY HistoryID) AS FirstRank,
        ROW_NUMBER() OVER (PARTITION BY ProjectID ORDER BY HistoryID DESC) AS LastRank,
        LAG(NewStatus) OVER (PARTITION BY ProjectID ORDER BY HistoryID) AS PriorStatus,
        LAG(ChangedAt) OVER (PARTITION BY ProjectID ORDER BY HistoryID) AS PriorTime
    FROM dbo.ProjectStatusHistory
)
INSERT @Results
SELECT 27, N''Broken project history chains'', 0, COUNT(*)
FROM HistoryChain AS h
JOIN dbo.Project AS p ON p.ProjectID = h.ProjectID
WHERE (h.FirstRank = 1 AND (h.PreviousStatus IS NOT NULL
        OR h.NewStatus <> CASE p.ProjectType WHEN ''Posted'' THEN ''Open'' ELSE ''Assigned'' END))
    OR (h.FirstRank > 1 AND (h.PreviousStatus IS NULL OR h.PreviousStatus <> h.PriorStatus
        OR h.ChangedAt < h.PriorTime))
    OR (h.LastRank = 1 AND h.NewStatus <> p.Status);

INSERT @Results VALUES
    (28, N''Projects without history'', 0,
        (SELECT COUNT(*) FROM dbo.Project AS p WHERE NOT EXISTS
            (SELECT 1 FROM dbo.ProjectStatusHistory AS h WHERE h.ProjectID = p.ProjectID)));

-- Reconcile reporting views with the known sample totals (USD).
INSERT @Results VALUES
    (29, N''Project payment summary rows'', 25, (SELECT COUNT(*) FROM dbo.vw_ProjectPaymentSummary)),
    (30, N''Freelancer summary rows'', 10, (SELECT COUNT(*) FROM dbo.vw_FreelancerProjectSummary)),
    (31, N''Client summary rows'', 10, (SELECT COUNT(*) FROM dbo.vw_ClientProjectSummary)),
    (32, N''Platform analytics rows'', 1, (SELECT COUNT(*) FROM dbo.vw_PlatformAnalytics)),
    (33, N''Completed payments total'', 11127.50, (SELECT SUM(Amount) FROM dbo.Payment WHERE Status = ''Completed'')),
    (34, N''Platform analytics total paid'', 11127.50, (SELECT SUM(TotalPaid) FROM dbo.vw_PlatformAnalytics)),
    (35, N''Platform analytics pending amount'', 115.00, (SELECT SUM(PendingAmount) FROM dbo.vw_PlatformAnalytics)),
    (36, N''Platform analytics refunded amount'', 510.00, (SELECT SUM(RefundedAmount) FROM dbo.vw_PlatformAnalytics)),
    (37, N''Platform analytics outstanding balance'', 1522.50, (SELECT SUM(OutstandingBalance) FROM dbo.vw_PlatformAnalytics)),
    (38, N''Platform commission'', 1112.75, (SELECT SUM(PlatformRevenue) FROM dbo.vw_PlatformAnalytics)),
    (39, N''Freelancer net earnings'', 10014.75, (SELECT SUM(FreelancerNetEarnings) FROM dbo.vw_PlatformAnalytics)),
    (40, N''Client spending reconciled'', 11127.50, (SELECT SUM(TotalSpending) FROM dbo.vw_ClientProjectSummary)),
    (41, N''Freelancer payments reconciled'', 11127.50, (SELECT SUM(TotalPaid) FROM dbo.vw_FreelancerProjectSummary)),
    (42, N''Unresolved disputes'', 3, (SELECT SUM(UnresolvedDisputes) FROM dbo.vw_PlatformAnalytics));

-- Capture session diagnostics before writing the final results.
DECLARE @TranCount INT, @Context SQL_VARIANT;
SET @TranCount = @@TRANCOUNT;
SET @Context = SESSION_CONTEXT(N''UserID'');
INSERT @Results VALUES
    (43, N''Active user transactions'', 0, @TranCount),
    (44, N''Session user context is clear'', 1, CASE WHEN @Context IS NULL THEN 1 ELSE 0 END);

SELECT TestNo, AuditCheck, Expected, Actual,
    CASE WHEN Expected = Actual THEN ''PASS'' ELSE ''FAIL'' END AS Result
FROM @Results ORDER BY TestNo;

SELECT COUNT(*) AS TotalChecks,
    SUM(CASE WHEN Expected = Actual THEN 1 ELSE 0 END) AS Passed,
    SUM(CASE WHEN Expected = Actual THEN 0 ELSE 1 END) AS Failed
FROM @Results;

SELECT DB_NAME() AS DatabaseName, SUM(ActualRows) AS TotalApplicationRows,
    @TranCount AS ActiveTransactions, @Context AS SessionUserID
FROM @Counts;

IF EXISTS (SELECT 1 FROM @Results WHERE Actual IS NULL OR Expected <> Actual)
    THROW 51954, ''Installation audit failed. Inspect the results before using the database.'', 1;';

    PRINT 'Database installation and verification completed successfully.';
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0
        ROLLBACK TRANSACTION;
    -- Do not drop the database automatically; preserve it for diagnosis.
    THROW;
END CATCH;
