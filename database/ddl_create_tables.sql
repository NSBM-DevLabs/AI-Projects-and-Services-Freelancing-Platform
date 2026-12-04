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