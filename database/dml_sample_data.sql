-- Permanent demonstration data
-- Run once after installing the tables, triggers, functions and procedures.
-- Demo accounts use the README demo password; never use it for real accounts.

USE AIFreelanceDB;
SET NOCOUNT ON;
SET IMPLICIT_TRANSACTIONS OFF;
SET XACT_ABORT ON;
SET ANSI_NULLS ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET ARITHABORT ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET QUOTED_IDENTIFIER ON;
SET NUMERIC_ROUNDABORT OFF;

IF DB_NAME() <> N'AIFreelanceDB'
    THROW 51930, 'Incorrect database for the sample data script.', 1;
IF @@TRANCOUNT <> 0 OR SESSION_CONTEXT(N'UserID') IS NOT NULL
    THROW 51931, 'Use a new query window with no transaction or session user.', 1;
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
    THROW 51932, 'Application tables must be empty before loading sample data.', 1;
DECLARE @DemoPasswordHash NVARCHAR(512) =
    N'scrypt:32768:8:1$HFMWlLN6w0OpWOIY$08603dfd0fc352525289b6d654605dd893b7fb5521ad9466cd7a15266d5e9562e3d24e6b59c0e86ec2839de52d7c60457cebd3a17436f1cd5dd9293e5e2eac62';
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
        ('Freelancer', N'Offers AI services and delivers projects'),
        ('Client', N'Posts projects and purchases AI services'),
        ('Administrator', N'Manages accounts, disputes and platform operations'),
        ('Manager', N'Monitors platform performance and reports');

    DECLARE @People TABLE (
        PersonKey VARCHAR(4) PRIMARY KEY, RoleName VARCHAR(30),
        FirstName NVARCHAR(50), LastName NVARCHAR(50), Email NVARCHAR(254),
        Country NVARCHAR(100), Status VARCHAR(20)
    );
    INSERT @People VALUES
        (N'F01', N'Freelancer', N'Kasun', N'Bandara', N'maya@demo.example', N'Sri Lanka', N'Active'),
        (N'F02', N'Freelancer', N'Nimal', N'Perera', N'nimal@demo.example', N'Sri Lanka', N'Active'),
        (N'F03', N'Freelancer', N'Sanduni', N'Wickramasinghe', N'aisha@demo.example', N'Sri Lanka', N'Active'),
        (N'F04', N'Freelancer', N'Chamath', N'Dissanayake', N'leo@demo.example', N'Sri Lanka', N'Active'),
        (N'F05', N'Freelancer', N'Dilani', N'Rajapaksa', N'anika@demo.example', N'Sri Lanka', N'Active'),
        (N'F06', N'Freelancer', N'Ravindu', N'Senanayake', N'noah@demo.example', N'Sri Lanka', N'Active'),
        (N'F07', N'Freelancer', N'Nethmi', N'Gunasekara', N'sofia@demo.example', N'Sri Lanka', N'Active'),
        (N'F08', N'Freelancer', N'Kavindu', N'Jayawardena', N'daniel@demo.example', N'Sri Lanka', N'Active'),
        (N'F09', N'Freelancer', N'Hiruni', N'Karunaratne', N'amara@demo.example', N'Sri Lanka', N'Active'),
        (N'F10', N'Freelancer', N'Jamie', N'Silva', N'jamie@demo.example', N'Sri Lanka', N'Active'),
        (N'C01', N'Client', N'Dulaj', N'Wijesinghe', N'alex@demo.example', N'Sri Lanka', N'Active'),
        (N'C02', N'Client', N'Tharushi', N'Fernando', N'tharushi@demo.example', N'Sri Lanka', N'Active'),
        (N'C03', N'Client', N'Malith', N'Ekanayake', N'omar@demo.example', N'Sri Lanka', N'Active'),
        (N'C04', N'Client', N'Sachini', N'Herath', N'elena@demo.example', N'Sri Lanka', N'Active'),
        (N'C05', N'Client', N'Piumi', N'Ranasinghe', N'priya@demo.example', N'Sri Lanka', N'Active'),
        (N'C06', N'Client', N'Isuru', N'Abeysekera', N'ethan@demo.example', N'Sri Lanka', N'Active'),
        (N'C07', N'Client', N'Dinithi', N'Liyanage', N'lina@demo.example', N'Sri Lanka', N'Active'),
        (N'C08', N'Client', N'Kavindi', N'Jayasinghe', N'kavindi@demo.example', N'Sri Lanka', N'Active'),
        (N'C09', N'Client', N'Chathuri', N'Alwis', N'hannah@demo.example', N'Sri Lanka', N'Active'),
        (N'C10', N'Client', N'Thilina', N'Samaraweera', N'ravi@demo.example', N'Sri Lanka', N'Active'),
        (N'A01', N'Administrator', N'Nuwan', N'Rodrigo', N'admin@demo.example', N'Sri Lanka', N'Active'),
        (N'A02', N'Administrator', N'Hasini', N'Fonseka', N'admin2@demo.example', N'Sri Lanka', N'Inactive'),
        (N'M01', N'Manager', N'Pradeep', N'Weerasinghe', N'manager@demo.example', N'Sri Lanka', N'Active'),
        (N'M02', N'Manager', N'Janith', N'Pathirana', N'manager2@demo.example', N'Sri Lanka', N'Suspended');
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
    SELECT @AdministratorID = UserID FROM @Users WHERE PersonKey = 'A01';

    DECLARE @FreelancerProfiles TABLE (
        PersonKey VARCHAR(4) PRIMARY KEY, ProfessionalTitle NVARCHAR(150),
        Biography NVARCHAR(MAX), Experience SMALLINT, Available BIT
    );
    INSERT @FreelancerProfiles VALUES
        (N'F01', N'Machine learning engineer', N'Builds forecasting and classification models for small businesses.', 5, 1),
        (N'F02', N'NLP engineer', N'Develops multilingual document and text processing systems.', 4, 1),
        (N'F03', N'Computer vision engineer', N'Creates image inspection and object detection tools.', 6, 1),
        (N'F04', N'Data scientist', N'Specializes in clean datasets and actionable visual reports.', 5, 1),
        (N'F05', N'Conversational AI developer', N'Builds grounded support assistants and knowledge search.', 4, 1),
        (N'F06', N'Generative AI engineer', N'Designs practical content generation and evaluation pipelines.', 6, 1),
        (N'F07', N'Automation developer', N'Automates repetitive business operations and approvals.', 3, 1),
        (N'F08', N'MLOps engineer', N'Deploys models and monitors their operational health.', 7, 1),
        (N'F09', N'Responsible AI specialist', N'Evaluates models for fairness, reliability and privacy.', 5, 0),
        (N'F10', N'AI integration developer', N'Connects AI APIs to existing business applications.', 4, 1);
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
        (N'C01', N'Organization', N'Northstar Retail', N'Retail', N'Needs demand planning and reporting tools.'),
        (N'C02', N'Organization', N'Lotus Learning', N'Education', N'Develops accessible digital learning products.'),
        (N'C03', N'Organization', N'Harbor Logistics', N'Logistics', N'Improves warehouse operations with data tools.'),
        (N'C04', N'Individual', NULL, N'Research', N'Works on community survey analysis.'),
        (N'C05', N'Organization', N'Greenfield Support', N'Customer service', N'Improves customer support response times.'),
        (N'C06', N'Individual', NULL, N'Creative services', N'Builds tools for independent content production.'),
        (N'C07', N'Organization', N'Cedar Finance Lab', N'Finance', N'Explores internal workflow automation.'),
        (N'C08', N'Organization', N'Brightline Labs', N'Technology', N'Maintains small machine learning applications.'),
        (N'C09', N'Individual', NULL, N'Consulting', N'Evaluates model quality and accessibility.'),
        (N'C10', N'Organization', N'Orchard Systems', N'Software', N'Integrates business systems with AI tools.');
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
        (1, N'Machine Learning', N'Predictive modelling and classification'),
        (2, N'Natural Language Processing', N'Text understanding and document processing'),
        (3, N'Computer Vision', N'Image processing and visual recognition'),
        (4, N'Data Analytics', N'Data preparation and business insights'),
        (5, N'Conversational AI', N'Chatbots and knowledge assistants'),
        (6, N'Generative AI', N'Content generation and output evaluation'),
        (7, N'Intelligent Automation', N'Workflow and process automation'),
        (8, N'MLOps', N'Model deployment and monitoring'),
        (9, N'Responsible AI', N'Model risk and fairness assessment'),
        (10, N'AI Integration', N'Application and API integration');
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
        (1, 1, N'Scikit-learn'),
        (1, 2, N'Time Series Forecasting'),
        (2, 1, N'Text Classification'),
        (2, 2, N'Named Entity Recognition'),
        (3, 1, N'OpenCV'),
        (3, 2, N'Object Detection'),
        (4, 1, N'Pandas'),
        (4, 2, N'Data Visualization'),
        (5, 1, N'Retrieval Augmented Generation'),
        (5, 2, N'Prompt Engineering'),
        (6, 1, N'LLM Evaluation'),
        (6, 2, N'Text Generation'),
        (7, 1, N'Python Automation'),
        (7, 2, N'Workflow Orchestration'),
        (8, 1, N'Docker'),
        (8, 2, N'Model Monitoring'),
        (9, 1, N'Bias Evaluation'),
        (9, 2, N'Explainable AI'),
        (10, 1, N'REST APIs'),
        (10, 2, N'Flask');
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
        CASE WHEN s.CategoryNo = f.SeedNo THEN 'Expert' ELSE 'Advanced' END,
        CASE WHEN s.CategoryNo = f.SeedNo THEN 3 ELSE 2 END, @Now
    FROM @Freelancers AS f
    INNER JOIN @Skills AS s ON s.CategoryNo IN (f.SeedNo, f.SeedNo % 10 + 1);

    DECLARE @ServiceSeed TABLE (
        SeedNo INT PRIMARY KEY, FreelancerNo INT, Title NVARCHAR(200),
        Description NVARCHAR(MAX), Price DECIMAL(12, 2), Days SMALLINT, Status VARCHAR(20)
    );
    INSERT @ServiceSeed VALUES
        (1, 1, N'Demand forecast starter', N'Train a baseline forecast and supply a notebook with validation metrics.', 350, 9, N'Active'),
        (2, 2, N'Document classification setup', N'Build a text classifier and provide a labelled example dataset.', 425, 11, N'Active'),
        (3, 3, N'Image inspection prototype', N'Create an image inspection demo with annotated test images.', 500, 13, N'Active'),
        (4, 4, N'Business insights dashboard', N'Prepare a clean dataset and an interactive reporting prototype.', 575, 15, N'Active'),
        (5, 5, N'Knowledge base chatbot', N'Build a retrieval-based assistant using approved reference documents.', 650, 7, N'Active'),
        (6, 6, N'Content generation pilot', N'Create a controlled text generation pipeline with review checkpoints.', 725, 9, N'Active'),
        (7, 7, N'Invoice workflow automation', N'Automate invoice extraction and routing to a review queue.', 800, 11, N'Active'),
        (8, 8, N'Model deployment starter', N'Package a trained model for repeatable local deployment.', 875, 13, N'Active'),
        (9, 9, N'Model fairness assessment', N'Evaluate performance across relevant groups and document limitations.', 950, 15, N'Active'),
        (10, 10, N'AI API integration', N'Connect an AI endpoint to a small web application.', 1025, 7, N'Active'),
        (11, 1, N'Classification model tuning', N'Compare model settings and report validation performance.', 450, 9, N'Active'),
        (12, 2, N'Entity extraction toolkit', N'Extract named entities from a supplied document collection.', 525, 11, N'Active'),
        (13, 3, N'Object detection evaluation', N'Measure detection accuracy and inspect representative errors.', 600, 13, N'Active'),
        (14, 4, N'Data quality audit', N'Find missing values, duplicates and inconsistent data formats.', 675, 15, N'Active'),
        (15, 5, N'Customer assistant evaluation', N'Test response grounding and build a small evaluation set.', 750, 7, N'Active'),
        (16, 6, N'Prompt evaluation pack', N'Compare text generation outputs against agreed scoring criteria.', 825, 9, N'Active'),
        (17, 7, N'Report generation workflow', N'Automate a recurring report from approved input files.', 900, 11, N'Active'),
        (18, 8, N'Model monitoring setup', N'Build simple health checks and monitoring metrics.', 975, 13, N'Active'),
        (19, 9, N'Explainability report', N'Summarize feature contributions and model limitations.', 1050, 15, N'Active'),
        (20, 10, N'Flask integration consultation', N'Review an existing Flask application and recommend integration steps.', 1125, 7, N'Inactive');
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
        (1, 1, 1, N'Retail demand forecasting', N'Predict weekly unit demand for a small product range.', 900, N'Compare against a seasonal baseline.', N'Deliver a notebook and forecast CSV.'),
        (2, 2, 2, N'Learning resource classification', N'Classify educational resources into topic groups.', 1000, N'Evaluate against labelled examples.', N'Provide a reusable classification script.'),
        (3, 3, 3, N'Warehouse parcel detection', N'Identify parcels in warehouse sample images.', 1100, N'Evaluate precision and recall.', N'Supply annotated prediction examples.'),
        (4, 4, 4, N'Community survey dashboard', N'Summarize anonymized community survey results.', 1200, N'Validate missing-value handling.', N'Deliver charts and an interpretation guide.'),
        (5, 5, 5, N'Support ticket knowledge assistant', N'Answer common customer questions from internal FAQs.', 1300, N'Cite approved reference documents.', N'Include fallback for unknown answers.'),
        (6, 6, 6, N'Product copy evaluation', N'Generate and evaluate sample product descriptions.', 1400, N'Check generated claims against source facts.', N'Provide an output evaluation checklist.'),
        (7, 7, 7, N'Expense approval automation', N'Automate routing of internal expense requests.', 1500, N'Preserve manual approval checkpoints.', N'Provide workflow configuration and documentation.'),
        (8, 8, 8, N'Model API deployment', N'Deploy a trained model behind a small API.', 1600, N'Package dependencies reproducibly.', N'Include health checks and usage examples.'),
        (9, 9, 9, N'Model bias review', N'Evaluate a classification model on approved evaluation groups.', 1700, N'Report group-level performance differences.', N'Document limitations and mitigation ideas.'),
        (10, 10, 10, N'Inventory system AI connector', N'Connect a stock system to an AI classification endpoint.', 1800, N'Validate input and output schemas.', N'Provide retry and error handling examples.'),
        (11, 1, 1, N'Seasonal sales prediction', N'Forecast sales for a seasonal product collection.', 1100, N'Use chronological validation.', N'Provide uncertainty notes and forecast export.'),
        (12, 2, 2, N'Multilingual feedback analysis', N'Classify feedback written in English and Sinhala.', 1200, N'Measure accuracy separately by language.', N'Document low-confidence examples.'),
        (13, 3, 3, N'Shelf image analysis', N'Detect products in sample shelf photographs.', 1300, N'Use labelled test photographs.', N'Provide visual examples of missed detections.'),
        (14, 4, 4, N'Workshop attendance insights', N'Analyze attendance and participation data.', 1400, N'Remove duplicate attendance records.', N'Provide a summary dashboard.'),
        (15, 5, 5, N'Student help assistant', N'Create a grounded assistant for course information.', 1500, N'Use approved course documents only.', N'Return helpful responses to unsupported questions.'),
        (16, 6, 6, N'Creative brief generation', N'Generate draft creative briefs from structured inputs.', 1600, N'Keep supplied factual details unchanged.', N'Provide a human review checklist.'),
        (17, 7, 7, N'Document routing workflow', N'Route internal documents according to their type.', 1700, N'Support manual override.', N'Log routing decisions for review.'),
        (18, 8, 8, N'Model performance monitoring', N'Monitor prediction quality on an evaluation dataset.', 1800, N'Define performance alert thresholds.', N'Provide deployment instructions.'),
        (19, 9, 9, N'Explainable scoring prototype', N'Explore explanations for a model scoring workflow.', 1900, N'Include representative explanation examples.', N'Document model assumptions.'),
        (20, 10, 10, N'Application integration pilot', N'Prototype an AI endpoint integration for a web tool.', 2000, N'Use parameterized API calls.', N'Document error recovery behaviour.');
    INSERT dbo.Project (ClientID, CategoryID, Title, Description, Budget, Deadline,
        ProjectType, Status, CreatedAt, UpdatedAt)
    SELECT c.ClientID, k.CategoryID, p.Title, p.Description, p.Budget,
        DATEADD(DAY, 30, @Now), 'Posted', 'Open', @Now, @Now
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
        (N'Core acceptance criteria', s.RequirementOne, 1),
        (N'Delivery documentation', s.RequirementTwo, 1)
    ) AS r (Title, Description, IsMandatory);

    INSERT dbo.ProjectSkill (ProjectID, SkillID, MinimumProficiency, IsMandatory)
    SELECT p.ProjectID, k.SkillID,
        CASE WHEN k.SkillNo = 1 THEN 'Advanced' ELSE 'Intermediate' END,
        CASE WHEN k.SkillNo = 1 THEN 1 ELSE 0 END
    FROM @Projects AS p INNER JOIN @ProjectSeed AS s ON s.SeedNo = p.SeedNo
    INNER JOIN @Skills AS k ON k.CategoryNo = s.CategoryNo;

    -- One proposal for each posted project, plus ten competing offers.
    INSERT dbo.Proposal (ProjectID, FreelancerID, CoverLetter, ProposedAmount,
        EstimatedDeliveryDays, Status, SubmittedAt, UpdatedAt, DecisionAt)
    SELECT p.ProjectID, f.FreelancerID,
        CONCAT(N'I can deliver ', LOWER(s.Title), N' with documented validation and a handover guide.'),
        s.Budget - 100, 14, CASE WHEN s.SeedNo = 18 THEN 'Withdrawn' ELSE 'Pending' END,
        @Now, @Now, CASE WHEN s.SeedNo = 18 THEN @Now ELSE NULL END
    FROM @Projects AS p INNER JOIN @ProjectSeed AS s ON s.SeedNo = p.SeedNo
    INNER JOIN @Freelancers AS f ON f.SeedNo = s.CategoryNo;

    INSERT dbo.Proposal (ProjectID, FreelancerID, CoverLetter, ProposedAmount,
        EstimatedDeliveryDays, SubmittedAt, UpdatedAt)
    SELECT p.ProjectID, f.FreelancerID,
        CONCAT(N'For ', LOWER(s.Title), N', I propose a prototype with a review before final delivery.'),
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
        (1, 1, 1, N'Forecast weekly orders using supplied sales samples.', N'Pending'),
        (2, 2, 2, N'Classify a set of anonymized course descriptions.', N'Pending'),
        (3, 3, 3, N'Inspect sample photos of warehouse labels.', N'Pending'),
        (4, 4, 4, N'Summarize survey results and share a chart export.', N'Pending'),
        (5, 5, 5, N'Create an assistant for the internal help centre.', N'Pending'),
        (6, 6, 6, N'Evaluate generated marketing drafts for factual accuracy.', N'Pending'),
        (7, 7, 7, N'Route sample invoices to a manual review queue.', N'Pending'),
        (8, 8, 8, N'Package a model for a staging environment.', N'Pending'),
        (9, 9, 9, N'Compare group-level performance on synthetic data.', N'Pending'),
        (10, 10, 10, N'Connect an AI service to a small inventory prototype.', N'Pending'),
        (11, 1, 11, N'Tune a classification baseline with held-out data.', N'Rejected'),
        (12, 2, 12, N'Extract organization and location names from sample text.', N'Rejected'),
        (13, 3, 13, N'Review object detection errors on the supplied images.', N'Rejected'),
        (14, 4, 14, N'Check data quality in a spreadsheet extract.', N'Cancelled'),
        (15, 5, 15, N'Evaluate example chatbot responses against an FAQ.', N'Cancelled');
    DECLARE @Requests TABLE (SeedNo INT PRIMARY KEY, RequestID INT);
    INSERT dbo.ServiceRequest (ClientID, ServiceID, Requirements, RequestedAmount,
        RequestedDeliveryDays, Status, RequestedAt, UpdatedAt, DecisionAt)
    SELECT c.ClientID, a.ServiceID, r.Requirements, a.Price, a.DeliveryDays,
        r.Status, @Now, @Now, CASE WHEN r.Status = 'Pending' THEN NULL ELSE @Now END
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
        INSERT @StatusResult EXEC dbo.usp_UpdateProjectStatus @ProjectID, @ClientUserID, 'Cancelled';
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
        CASE WHEN p.SeedNo <= 7 THEN 'Completed' WHEN p.SeedNo = 8 THEN 'Assigned'
            WHEN p.SeedNo = 9 THEN 'InProgress' ELSE 'Cancelled' END
    FROM @Projects AS p INNER JOIN dbo.Assignment AS a ON a.ProjectID = p.ProjectID
    INNER JOIN dbo.Project AS pr ON pr.ProjectID = a.ProjectID
    INNER JOIN dbo.Client AS c ON c.ClientID = pr.ClientID
    INNER JOIN dbo.Freelancer AS f ON f.FreelancerID = a.FreelancerID;
    INSERT @Contracts
    SELECT r.SeedNo + 10, a.AssignmentID, a.ProjectID, c.UserID, f.UserID, a.AgreedAmount,
        CASE WHEN r.SeedNo <= 3 THEN 'Completed' WHEN r.SeedNo = 4 THEN 'Submitted'
            ELSE 'Cancelled' END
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
        SET @Method = CASE @Sequence % 3 WHEN 0 THEN 'BankTransfer'
            WHEN 1 THEN 'Card' ELSE 'DigitalWallet' END;
        SET @Reference = CONCAT(N'DEMO-', @Sequence, N'-01');

        IF @FinalStatus = 'Completed'
        BEGIN
            -- Eight contracts use two instalments; two use one full payment.
            SET @FirstAmount = CASE WHEN @Sequence IN (12, 13) THEN @Amount
                ELSE ROUND(@Amount * 0.40, 2) END;
            INSERT @PaymentResult EXEC dbo.usp_RecordPayment
                @AssignmentID, @ClientUserID, @FirstAmount, @Method, @Reference;
            IF @FirstAmount < @Amount
            BEGIN
                SET @FirstAmount = @Amount - @FirstAmount;
                SET @Reference = CONCAT(N'DEMO-', @Sequence, N'-02');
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
            SET @Reference = CONCAT(N'DEMO-', @Sequence, N'-PENDING');
            SET @FirstAmount = ROUND(@Amount * 0.20, 2);
            SET @Now = SYSUTCDATETIME();
            INSERT dbo.Payment (AssignmentID, TransactionReference, Amount, PaymentMethod,
                Status, CreatedAt, UpdatedAt)
            VALUES (@AssignmentID, @Reference, @FirstAmount, @Method, 'Pending', @Now, @Now);
            IF @Sequence = 9
                UPDATE dbo.Payment SET Status = 'Failed', UpdatedAt = SYSUTCDATETIME()
                WHERE TransactionReference = @Reference;
        END;

        IF @FinalStatus IN ('InProgress', 'Submitted', 'Completed')
            INSERT @StatusResult EXEC dbo.usp_UpdateProjectStatus @ProjectID, @FreelancerUserID, 'InProgress';
        IF @FinalStatus IN ('Submitted', 'Completed')
            INSERT @StatusResult EXEC dbo.usp_UpdateProjectStatus @ProjectID, @FreelancerUserID, 'Submitted';
        IF @FinalStatus IN ('Completed', 'Cancelled')
            INSERT @StatusResult EXEC dbo.usp_UpdateProjectStatus @ProjectID, @ClientUserID, @FinalStatus;
        SET @Sequence += 1;
    END;

    -- Reviews are written only by the two participants after completion.
    DECLARE @ReviewSeed TABLE (
        SeedNo INT PRIMARY KEY, ClientRating TINYINT, ClientComment NVARCHAR(2000),
        FreelancerRating TINYINT, FreelancerComment NVARCHAR(2000)
    );
    INSERT @ReviewSeed VALUES
        (1, 5, N'The forecast and validation notebook were clear and useful.', 5, N'Clean sales data and quick feedback.'),
        (2, 4, N'Resource classification met the agreed categories.', 5, N'The client provided helpful labelled examples.'),
        (3, 5, N'Inspection prototype included useful error examples.', 4, N'Image samples were organized well.'),
        (4, 4, N'The dashboard made survey findings easy to interpret.', 5, N'Requirements were clear and realistic.'),
        (5, 5, N'The assistant used the approved FAQ references reliably.', 5, N'Feedback on the knowledge base was prompt.'),
        (6, 4, N'The evaluation checklist made draft review easier.', 4, N'The scoring criteria were helpful.'),
        (7, 5, N'Approval routing retained all manual checks.', 5, N'The client clarified the workflow early.'),
        (11, 5, N'Starter forecast was straightforward to reproduce.', 4, N'The supplied sales sample was sufficient.'),
        (12, 4, N'The classifier was delivered with useful examples.', 5, N'The client was responsive during validation.'),
        (13, 5, N'The image demo matched the supplied test cases.', 5, N'Clear scope and timely acceptance.');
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
        (1, N'Client', N'Forecast export clarification', N'The client requested clarification on the CSV format.', N'Resolved', N'Freelancer supplied the agreed export format.'),
        (2, N'Freelancer', N'Dataset scope clarification', N'Additional labels were requested outside the agreed scope.', N'Resolved', N'Both parties agreed to keep the original scope.'),
        (3, N'Client', N'Image annotation concern', N'A sample annotation was questioned during review.', N'Rejected', N'The supplied evidence matched the agreed criteria.'),
        (4, N'Client', N'Chart definition question', N'A chart metric required clarification before sign-off.', N'Resolved', N'Metric definitions were included in the handover.'),
        (8, N'Freelancer', N'Missing input documents', N'The contract is funded but the required documents have not arrived.', N'Open', NULL),
        (9, N'Client', N'Progress communication', N'The client requested an update on the current evaluation.', N'UnderReview', NULL),
        (10, N'Client', N'Integration scope cancelled', N'The planned integration was no longer required.', N'Resolved', N'Completed payment refunded before contract cancellation.'),
        (12, N'Freelancer', N'Delivery format complaint', N'The expected output format was discussed after delivery.', N'Rejected', N'The delivery met the documented requirements.'),
        (14, N'Client', N'Submitted dashboard revision', N'The client requested clarification of the submitted metrics.', N'Open', NULL),
        (15, N'Client', N'Service request cancellation', N'The client cancelled the support assistant service before work began.', N'Resolved', N'Pending payment cancelled without a completed charge.');
    INSERT dbo.Dispute (AssignmentID, RaisedByUserID, HandledByUserID, Subject,
        Description, Status, ResolutionNotes, CreatedAt, UpdatedAt, ResolvedAt)
    SELECT c.AssignmentID,
        CASE WHEN d.RaisedBy = 'Client' THEN c.ClientUserID ELSE c.FreelancerUserID END,
        CASE WHEN d.Status = 'Open' THEN NULL ELSE @AdministratorID END,
        d.Subject, d.Description, d.Status, d.Resolution, @Now, @Now,
        CASE WHEN d.Status IN ('Resolved', 'Rejected') THEN @Now ELSE NULL END
    FROM @DisputeSeed AS d INNER JOIN @Contracts AS c ON c.SeedNo = d.ContractNo;

    -- Check the planned distribution before committing the load.
    DECLARE @Counts TABLE (TableName SYSNAME, ExpectedRows BIGINT, ActualRows BIGINT);
    INSERT @Counts
    SELECT N'Role', 4, COUNT_BIG(*) FROM dbo.Role
    UNION ALL
    SELECT N'UserAccount', 24, COUNT_BIG(*) FROM dbo.UserAccount
    UNION ALL
    SELECT N'Freelancer', 10, COUNT_BIG(*) FROM dbo.Freelancer
    UNION ALL
    SELECT N'Client', 10, COUNT_BIG(*) FROM dbo.Client
    UNION ALL
    SELECT N'AICategory', 10, COUNT_BIG(*) FROM dbo.AICategory
    UNION ALL
    SELECT N'AISkill', 20, COUNT_BIG(*) FROM dbo.AISkill
    UNION ALL
    SELECT N'FreelancerSkill', 40, COUNT_BIG(*) FROM dbo.FreelancerSkill
    UNION ALL
    SELECT N'AIService', 20, COUNT_BIG(*) FROM dbo.AIService
    UNION ALL
    SELECT N'Project', 25, COUNT_BIG(*) FROM dbo.Project
    UNION ALL
    SELECT N'ProjectRequirement', 40, COUNT_BIG(*) FROM dbo.ProjectRequirement
    UNION ALL
    SELECT N'ProjectSkill', 40, COUNT_BIG(*) FROM dbo.ProjectSkill
    UNION ALL
    SELECT N'ProjectStatusHistory', 72, COUNT_BIG(*) FROM dbo.ProjectStatusHistory
    UNION ALL
    SELECT N'Proposal', 30, COUNT_BIG(*) FROM dbo.Proposal
    UNION ALL
    SELECT N'ServiceRequest', 15, COUNT_BIG(*) FROM dbo.ServiceRequest
    UNION ALL
    SELECT N'Assignment', 15, COUNT_BIG(*) FROM dbo.Assignment
    UNION ALL
    SELECT N'Payment', 25, COUNT_BIG(*) FROM dbo.Payment
    UNION ALL
    SELECT N'Review', 20, COUNT_BIG(*) FROM dbo.Review
    UNION ALL
    SELECT N'Dispute', 10, COUNT_BIG(*) FROM dbo.Dispute;
    IF EXISTS (SELECT 1 FROM @Counts WHERE ExpectedRows <> ActualRows)
        THROW 51933, 'Sample data row counts differ from the planned distribution.', 1;

    IF (SELECT COUNT(*) FROM dbo.Project WHERE Status = 'Open') <> 8
        OR (SELECT COUNT(*) FROM dbo.Project WHERE Status = 'Assigned') <> 1
        OR (SELECT COUNT(*) FROM dbo.Project WHERE Status = 'InProgress') <> 1
        OR (SELECT COUNT(*) FROM dbo.Project WHERE Status = 'Submitted') <> 1
        OR (SELECT COUNT(*) FROM dbo.Project WHERE Status = 'Completed') <> 10
        OR (SELECT COUNT(*) FROM dbo.Project WHERE Status = 'Cancelled') <> 4
        OR (SELECT COUNT(*) FROM dbo.Assignment WHERE Status = 'Active') <> 3
        OR (SELECT COUNT(*) FROM dbo.Assignment WHERE Status = 'Completed') <> 10
        OR (SELECT COUNT(*) FROM dbo.Assignment WHERE Status = 'Cancelled') <> 2
        OR (SELECT COUNT(DISTINCT Status) FROM dbo.Payment) <> 5
        OR (SELECT COUNT(DISTINCT Status) FROM dbo.Proposal) <> 4
        OR (SELECT COUNT(DISTINCT Status) FROM dbo.ServiceRequest) <> 4
        OR (SELECT COUNT(DISTINCT Status) FROM dbo.Dispute) <> 4
        THROW 51934, 'Sample data status distribution is incomplete.', 1;

    IF @@TRANCOUNT <> 1 OR XACT_STATE() <> 1 OR SESSION_CONTEXT(N'UserID') IS NOT NULL
        THROW 51935, 'Unexpected transaction or session context before commit.', 1;

    COMMIT TRANSACTION;

    SELECT TableName, ExpectedRows, ActualRows,
        CASE WHEN ExpectedRows = ActualRows THEN 'PASS' ELSE 'FAIL' END AS Result
    FROM @Counts ORDER BY TableName;
    SELECT SUM(ActualRows) AS TotalApplicationRows,
        SUM(CASE WHEN TableName <> N'ProjectStatusHistory' THEN ActualRows ELSE 0 END) AS RowsExcludingHistory,
        SUM(CASE WHEN TableName = N'ProjectStatusHistory' THEN ActualRows ELSE 0 END) AS HistoryRows
    FROM @Counts;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    EXEC sys.sp_set_session_context @key = N'UserID', @value = NULL;
    THROW;
END CATCH;

SELECT DB_NAME() AS DatabaseName, @@TRANCOUNT AS ActiveTransactions,
    SESSION_CONTEXT(N'UserID') AS SessionUserID;
