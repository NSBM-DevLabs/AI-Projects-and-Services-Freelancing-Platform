-- AI Projects and Services Freelancing Platform
-- Database creation and table definitions
-- PUSL2019 - Information Management & Retrieval

USE master;
GO

IF DB_ID(N'AIFreelanceDB') IS NULL
    CREATE DATABASE AIFreelanceDB;
GO

USE AIFreelanceDB;
GO

-- Accounts and user profiles

-- Role table

CREATE TABLE dbo.Role (
    RoleID INT IDENTITY(1,1) NOT NULL,
    RoleName VARCHAR(30) NOT NULL,
    Description NVARCHAR(250) NULL,

    CONSTRAINT PK_Role PRIMARY KEY (RoleID),
    CONSTRAINT UQ_Role_RoleName UNIQUE (RoleName),
    CONSTRAINT CK_Role_RoleName CHECK (
        RoleName IN ('Freelancer', 'Client', 'Administrator', 'Manager')
    )
);
GO

-- User account table

CREATE TABLE dbo.UserAccount (
    UserID INT IDENTITY(1,1) NOT NULL,
    RoleID INT NOT NULL,
    FirstName NVARCHAR(50) NOT NULL,
    LastName NVARCHAR(50) NOT NULL,
    Email NVARCHAR(254) NOT NULL,
    PasswordHash NVARCHAR(512) NOT NULL,
    PhoneNumber NVARCHAR(25) NULL,
    Country NVARCHAR(100) NULL,
    ProfileImageURL NVARCHAR(500) NULL,
    Status VARCHAR(20) NOT NULL
        CONSTRAINT DF_UserAccount_Status DEFAULT ('Active'),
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
        Status IN ('Active', 'Suspended', 'Inactive')
    ),
    CONSTRAINT CK_UserAccount_UpdatedAt CHECK (
        UpdatedAt >= CreatedAt
    ),
    CONSTRAINT CK_UserAccount_LastLoginAt CHECK (
        LastLoginAt IS NULL OR LastLoginAt >= CreatedAt
    )
);
GO

-- Freelancer profile table

CREATE TABLE dbo.Freelancer (
    FreelancerID INT IDENTITY(1,1) NOT NULL,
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
);
GO

-- Client profile table

CREATE TABLE dbo.Client (
    ClientID INT IDENTITY(1,1) NOT NULL,
    UserID INT NOT NULL,
    ClientType VARCHAR(20) NOT NULL
        CONSTRAINT DF_Client_ClientType DEFAULT ('Individual'),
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
        ClientType IN ('Individual', 'Organization')
    ),
    CONSTRAINT CK_Client_OrganizationName CHECK (
        ClientType = 'Individual'
        OR (
            OrganizationName IS NOT NULL
            AND LEN(TRIM(OrganizationName)) > 0
        )
    ),
    CONSTRAINT CK_Client_UpdatedAt CHECK (
        UpdatedAt >= CreatedAt
    )
);
GO

-- AI catalogue

-- AI category table

CREATE TABLE dbo.AICategory (
    CategoryID INT IDENTITY(1,1) NOT NULL,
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
);
GO

-- AI skill table

CREATE TABLE dbo.AISkill (
    SkillID INT IDENTITY(1,1) NOT NULL,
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
);
GO

-- Freelancer skill table

CREATE TABLE dbo.FreelancerSkill (
    FreelancerID INT NOT NULL,
    SkillID INT NOT NULL,
    ProficiencyLevel VARCHAR(20) NOT NULL
        CONSTRAINT DF_FreelancerSkill_ProficiencyLevel
        DEFAULT ('Beginner'),
    YearsOfExperience SMALLINT NOT NULL
        CONSTRAINT DF_FreelancerSkill_YearsOfExperience
        DEFAULT (0),
    AddedAt DATETIME2(0) NOT NULL
        CONSTRAINT DF_FreelancerSkill_AddedAt
        DEFAULT (SYSUTCDATETIME()),

    CONSTRAINT PK_FreelancerSkill
        PRIMARY KEY (FreelancerID, SkillID),

    CONSTRAINT FK_FreelancerSkill_Freelancer
        FOREIGN KEY (FreelancerID)
        REFERENCES dbo.Freelancer (FreelancerID),

    CONSTRAINT FK_FreelancerSkill_AISkill
        FOREIGN KEY (SkillID)
        REFERENCES dbo.AISkill (SkillID),

    CONSTRAINT CK_FreelancerSkill_ProficiencyLevel CHECK (
        ProficiencyLevel IN (
            'Beginner', 'Intermediate', 'Advanced', 'Expert'
        )
    ),

    CONSTRAINT CK_FreelancerSkill_YearsOfExperience CHECK (
        YearsOfExperience BETWEEN 0 AND 80
    )
);
GO

-- AI service table

CREATE TABLE dbo.AIService (
    ServiceID INT IDENTITY(1,1) NOT NULL,
    FreelancerID INT NOT NULL,
    CategoryID INT NOT NULL,
    Title NVARCHAR(200) NOT NULL,
    Description NVARCHAR(MAX) NOT NULL,
    Price DECIMAL(12,2) NOT NULL,
    DeliveryDays SMALLINT NOT NULL,
    ImageURL NVARCHAR(500) NULL,
    Status VARCHAR(20) NOT NULL
        CONSTRAINT DF_AIService_Status DEFAULT ('Active'),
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
        Status IN ('Active', 'Inactive')
    ),
    CONSTRAINT CK_AIService_UpdatedAt CHECK (
        UpdatedAt >= CreatedAt
    )
);
GO

-- Projects and proposals

-- Project table

CREATE TABLE dbo.Project (
    ProjectID INT IDENTITY(1,1) NOT NULL,
    ClientID INT NOT NULL,
    CategoryID INT NOT NULL,
    Title NVARCHAR(200) NOT NULL,
    Description NVARCHAR(MAX) NOT NULL,
    ProjectType VARCHAR(20) NOT NULL
        CONSTRAINT DF_Project_ProjectType DEFAULT ('Posted'),
    Budget DECIMAL(12,2) NOT NULL,
    Deadline DATETIME2(0) NOT NULL,
    Status VARCHAR(20) NOT NULL
        CONSTRAINT DF_Project_Status DEFAULT ('Open'),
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
        ProjectType IN ('Posted', 'Service')
    ),
    CONSTRAINT CK_Project_Budget CHECK (
        Budget > 0
    ),
    CONSTRAINT CK_Project_Deadline CHECK (
        Deadline > CreatedAt
    ),
    CONSTRAINT CK_Project_Status CHECK (
        Status IN (
            'Open', 'Assigned', 'InProgress',
            'Submitted', 'Completed', 'Cancelled'
        )
    ),
    CONSTRAINT CK_Project_UpdatedAt CHECK (
        UpdatedAt >= CreatedAt
    )
);
GO

-- Project requirement table

CREATE TABLE dbo.ProjectRequirement (
    RequirementID INT IDENTITY(1,1) NOT NULL,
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
);
GO

-- Project skill table

CREATE TABLE dbo.ProjectSkill (
    ProjectID INT NOT NULL,
    SkillID INT NOT NULL,
    MinimumProficiency VARCHAR(20) NOT NULL
        CONSTRAINT DF_ProjectSkill_MinimumProficiency
        DEFAULT ('Beginner'),
    IsMandatory BIT NOT NULL
        CONSTRAINT DF_ProjectSkill_IsMandatory
        DEFAULT (1),

    CONSTRAINT PK_ProjectSkill
        PRIMARY KEY (ProjectID, SkillID),

    CONSTRAINT FK_ProjectSkill_Project
        FOREIGN KEY (ProjectID)
        REFERENCES dbo.Project (ProjectID),

    CONSTRAINT FK_ProjectSkill_AISkill
        FOREIGN KEY (SkillID)
        REFERENCES dbo.AISkill (SkillID),

    CONSTRAINT CK_ProjectSkill_MinimumProficiency CHECK (
        MinimumProficiency IN (
            'Beginner', 'Intermediate',
            'Advanced', 'Expert'
        )
    )
);
GO

-- Project status history table

CREATE TABLE dbo.ProjectStatusHistory (
    HistoryID BIGINT IDENTITY(1,1) NOT NULL,
    ProjectID INT NOT NULL,
    PreviousStatus VARCHAR(20) NULL,
    NewStatus VARCHAR(20) NOT NULL,
    ChangedByUserID INT NULL,
    ChangedAt DATETIME2(0) NOT NULL
        CONSTRAINT DF_ProjectStatusHistory_ChangedAt
        DEFAULT SYSUTCDATETIME(),

    CONSTRAINT PK_ProjectStatusHistory
        PRIMARY KEY (HistoryID),

    CONSTRAINT FK_ProjectStatusHistory_Project
        FOREIGN KEY (ProjectID)
        REFERENCES dbo.Project (ProjectID),

    CONSTRAINT FK_ProjectStatusHistory_UserAccount
        FOREIGN KEY (ChangedByUserID)
        REFERENCES dbo.UserAccount (UserID),

    CONSTRAINT CK_ProjectStatusHistory_PreviousStatus CHECK (
        PreviousStatus IS NULL
        OR PreviousStatus IN (
            'Open', 'Assigned', 'InProgress',
            'Submitted', 'Completed', 'Cancelled'
        )
    ),

    CONSTRAINT CK_ProjectStatusHistory_NewStatus CHECK (
        NewStatus IN (
            'Open', 'Assigned', 'InProgress',
            'Submitted', 'Completed', 'Cancelled'
        )
    ),

    CONSTRAINT CK_ProjectStatusHistory_StatusChange CHECK (
        PreviousStatus IS NULL
        OR PreviousStatus <> NewStatus
    )
);
GO

-- Proposal table

CREATE TABLE dbo.Proposal (
    ProposalID INT IDENTITY(1,1) NOT NULL,
    ProjectID INT NOT NULL,
    FreelancerID INT NOT NULL,
    CoverLetter NVARCHAR(MAX) NOT NULL,
    ProposedAmount DECIMAL(12,2) NOT NULL,
    EstimatedDeliveryDays SMALLINT NOT NULL,
    Status VARCHAR(20) NOT NULL
        CONSTRAINT DF_Proposal_Status DEFAULT 'Pending',
    SubmittedAt DATETIME2(0) NOT NULL
        CONSTRAINT DF_Proposal_SubmittedAt DEFAULT SYSUTCDATETIME(),
    UpdatedAt DATETIME2(0) NOT NULL
        CONSTRAINT DF_Proposal_UpdatedAt DEFAULT SYSUTCDATETIME(),
    DecisionAt DATETIME2(0) NULL,

    CONSTRAINT PK_Proposal
        PRIMARY KEY (ProposalID),

    CONSTRAINT FK_Proposal_Project
        FOREIGN KEY (ProjectID)
        REFERENCES dbo.Project (ProjectID),

    CONSTRAINT FK_Proposal_Freelancer
        FOREIGN KEY (FreelancerID)
        REFERENCES dbo.Freelancer (FreelancerID),

    CONSTRAINT UQ_Proposal_Project_Freelancer
        UNIQUE (ProjectID, FreelancerID),

    CONSTRAINT UQ_Proposal_AssignmentReference
        UNIQUE (ProposalID, ProjectID, FreelancerID),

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
            'Pending', 'Accepted',
            'Rejected', 'Withdrawn'
        )
    ),

    CONSTRAINT CK_Proposal_DecisionAt CHECK (
        (Status = 'Pending' AND DecisionAt IS NULL)
        OR
        (
            Status IN ('Accepted', 'Rejected', 'Withdrawn')
            AND DecisionAt IS NOT NULL
            AND DecisionAt >= SubmittedAt
        )
    ),

    CONSTRAINT CK_Proposal_UpdatedAt CHECK (
        UpdatedAt >= SubmittedAt
    )
);
GO

-- Allow only one accepted proposal per project

CREATE UNIQUE INDEX IX_Proposal_OneAcceptedPerProject
ON dbo.Proposal (ProjectID)
WHERE Status = 'Accepted';
GO

-- Service request table

CREATE TABLE dbo.ServiceRequest (
    RequestID INT IDENTITY(1,1) NOT NULL,
    ClientID INT NOT NULL,
    ServiceID INT NOT NULL,
    Requirements NVARCHAR(MAX) NOT NULL,
    RequestedAmount DECIMAL(12,2) NOT NULL,
    RequestedDeliveryDays SMALLINT NOT NULL,
    Status VARCHAR(20) NOT NULL
        CONSTRAINT DF_ServiceRequest_Status DEFAULT 'Pending',
    RequestedAt DATETIME2(0) NOT NULL
        CONSTRAINT DF_ServiceRequest_RequestedAt DEFAULT SYSUTCDATETIME(),
    UpdatedAt DATETIME2(0) NOT NULL
        CONSTRAINT DF_ServiceRequest_UpdatedAt DEFAULT SYSUTCDATETIME(),
    DecisionAt DATETIME2(0) NULL,

    CONSTRAINT PK_ServiceRequest
        PRIMARY KEY (RequestID),

    CONSTRAINT FK_ServiceRequest_Client
        FOREIGN KEY (ClientID)
        REFERENCES dbo.Client (ClientID),

    CONSTRAINT FK_ServiceRequest_AIService
        FOREIGN KEY (ServiceID)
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
            'Pending', 'Accepted', 'Rejected', 'Cancelled'
        )
    ),

    CONSTRAINT CK_ServiceRequest_DecisionAt CHECK (
        (Status = 'Pending' AND DecisionAt IS NULL)
        OR
        (
            Status IN ('Accepted', 'Rejected', 'Cancelled')
            AND DecisionAt IS NOT NULL
            AND DecisionAt >= RequestedAt
            AND DecisionAt <= UpdatedAt
        )
    ),

    CONSTRAINT CK_ServiceRequest_UpdatedAt CHECK (
        UpdatedAt >= RequestedAt
    )
);
GO