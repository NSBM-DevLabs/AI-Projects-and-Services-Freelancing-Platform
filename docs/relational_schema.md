# Relational schema mapping — Specification v1.1

**Logical EER Revision 4 | SQL Server 2025 Express**

Sources: `AIFreelance_EERD.drawio`, `generate_logical.py`, `data_dictionary.xlsx`, `database/ddl_create_tables.sql`, `database/triggers_functions.sql` and `database/views_procedures.sql`. The logical model is retained as Specification v1.1. This mapping describes the implemented database and identifies rules that depend on application-level validation.

## 1. Map strong and regular entities

Create one relation for each regular entity; retain its identifier as primary key and its simple attributes as columns. Role, UserAccount, AICategory, AISkill, AIService, Project, ProjectRequirement, ProjectStatusHistory, Proposal, ServiceRequest, Assignment, Payment, Review and Dispute are mapped this way. Dependent entities retain their own identifiers; existence dependencies are represented by foreign keys rather than inventing weak-entity composite identifiers. Freelancer and Client are mapped in step 2; the two associative relations in step 5.

## 2. Map specialization

UserAccount is the supertype. Freelancer and Client are partial, disjoint subtypes: each has its own PK and a mandatory unique UserID FK. Administrator and Manager accounts have neither subtype. Role determines subtype. The database enforces each profile’s unique UserID and account FK; registration, disjointness and role changes require application-level validation. No role/profile validation trigger is implemented.

## 3. Map one-to-one relationships

Freelancer.UserID and Client.UserID are NOT NULL UNIQUE FKs; each account has at most one of each profile, subject to disjointness. Assignment.ProjectID is a NOT NULL UNIQUE FK: each assignment has exactly one project; each project has zero or one assignment. Optional origin one-to-one relationships are mapped in step 6.

## 4. Map one-to-many relationships

Place the parent PK in the child as FK. Mandatory parent participation from the child requires NOT NULL; optional parent references permit NULL. Parent-side minimum child counts are not generally enforced by FK alone. The complete register below includes all relationships, including those mapped in other steps.

| ID | Parent (endpoint) | Relationship | Child (endpoint) | Child FK |
|---|---|---|---|---|
| 01 | Role (1..1) | classifies | UserAccount (0..N) | RoleID |
| 02 | UserAccount (1..1) | freelancer profile | Freelancer (0..1) | UserID |
| 03 | UserAccount (1..1) | client profile | Client (0..1) | UserID |
| 04 | AICategory (1..1) | classifies | AISkill (0..N) | CategoryID |
| 05 | Freelancer (1..1) | has | FreelancerSkill (0..N) | FreelancerID |
| 06 | AISkill (1..1) | listed in | FreelancerSkill (0..N) | SkillID |
| 07 | Freelancer (1..1) | offers | AIService (0..N) | FreelancerID |
| 08 | AICategory (1..1) | classifies | AIService (0..N) | CategoryID |
| 09 | Client (1..1) | owns | Project (0..N) | ClientID |
| 10 | AICategory (1..1) | classifies | Project (0..N) | CategoryID |
| 11 | Project (1..1) | specifies | ProjectRequirement (0..N) | ProjectID |
| 12 | Project (1..1) | requires | ProjectSkill (0..N) | ProjectID |
| 13 | AISkill (1..1) | requested in | ProjectSkill (0..N) | SkillID |
| 14 | Project (1..1) | records | ProjectStatusHistory (1..N) | ProjectID |
| 15 | UserAccount (0..1) | changes | ProjectStatusHistory (0..N) | ChangedByUserID |
| 16 | Project (1..1) | receives | Proposal (0..N) | ProjectID |
| 17 | Freelancer (1..1) | submits | Proposal (0..N) | FreelancerID |
| 18 | Client (1..1) | requests | ServiceRequest (0..N) | ClientID |
| 19 | AIService (1..1) | receives | ServiceRequest (0..N) | ServiceID |
| 20 | Project (1..1) | contract | Assignment (0..1) | ProjectID |
| 21 | Freelancer (1..1) | undertakes | Assignment (0..N) | FreelancerID |
| 22 | Proposal (0..1) | proposal origin | Assignment (0..1) | ProposalID, ProjectID, FreelancerID |
| 23 | ServiceRequest (0..1) | request origin | Assignment (0..1) | RequestID |
| 24 | Assignment (1..1) | paid through | Payment (0..N) | AssignmentID |
| 25 | Assignment (1..1) | reviewed in | Review (0..2) | AssignmentID |
| 26 | UserAccount (1..1) | writes | Review (0..N) | ReviewerUserID |
| 27 | Assignment (1..1) | disputed in | Dispute (0..N) | AssignmentID |
| 28 | UserAccount (1..1) | raises | Dispute (0..N) | RaisedByUserID |
| 29 | UserAccount (0..1) | handles | Dispute (0..N) | HandledByUserID |

Endpoint multiplicity means the number of instances at that endpoint per instance at the opposite endpoint. Relationship 14 is maintained on project inserts and status changes by `TR_Project_StatusHistory`. Relationship 25 is limited to two by `TR_Review_ValidateEligibility` and the unique reviewer/assignment pair, assuming participant references remain consistent. Relationship 15 is UserAccount → ProjectStatusHistory, not a duplicate of 14.

## 5. Map many-to-many relationships

Freelancer ↔ AISkill becomes FreelancerSkill with PK (FreelancerID, SkillID), both mandatory FKs, plus proficiency, experience and AddedAt. Project ↔ AISkill becomes ProjectSkill with PK (ProjectID, SkillID), both mandatory FKs, plus minimum proficiency and mandatory flag. No additional direct M:N foreign keys.

## 6. Map exclusive Assignment origin

Assignment has nullable ProposalID and RequestID; exactly one must be present. The proposal route uses the composite FK described in step 8; the request route uses RequestID. SQL Server composite FK checking is bypassed when ProposalID is NULL, so the XOR and request-path transactional checks are essential. Both origins have optional-one at both endpoints individually; collectively each assignment has exactly one accepted origin. `TR_Assignment_UpdateProjectStatus` checks accepted origin, project type and service-request participants on assignment inserts and updates. The composite proposal FK matches project and freelancer. The trigger protects assignment project, freelancer, origins and agreed amount from changes. Later edits to the referenced proposal, request, project owner or service owner still require protected application writes.

## 7. Document keys and integrity enforcement

PKs and mandatory FKs are NOT NULL. All other attributes are NOT NULL unless marked ?. All 29 foreign keys use NO ACTION; no cascading deletes are defined. Single-column identifiers use INT IDENTITY except HistoryID BIGINT IDENTITY; junction PKs are composite. UQ denotes uniqueness, not necessarily a minimal candidate key. Nullable unique origins use filtered unique indexes, not ordinary SQL Server UNIQUE constraints.

CHECK constraints enforce row-local domains, positive amounts and durations, ratings, timestamp comparisons and XOR. Unique constraints and filtered indexes enforce uniqueness. Set-based triggers and stored procedures implement cross-row and cross-table rules for assignment, project history, payment and review workflows. UTC DATETIME2(0) timestamps use SYSUTCDATETIME() for the applicable defaults. UpdatedAt is maintained explicitly. Conditional date checks use IS NULL and IS NOT NULL to avoid accepting UNKNOWN.

Project lifecycle: Open → Assigned → InProgress → Submitted → Completed; Submitted may return to InProgress. Service-origin projects start Assigned. The assigned freelancer starts and submits work; the project owner requests revisions, completes or cancels the project through `usp_UpdateProjectStatus`. Open-project cancellation rejects pending proposals. Completion requires full payment; cancellation of an assignment requires no remaining completed payments. Pending payments are cancelled on closure through the procedure and assignment trigger. Status CHECKs alone do not enforce transitions. Payment writes are protected by assignment-level locking and `TR_Payment_ValidateAmount`. Outstanding balance, rating and commission are derived rather than stored.

## 8. Complete relational schema (authoritative attribute register)

Notation: PK = primary key; FK = foreign key; UQ = unique; ? = nullable. All unmarked attributes are required. Composite constraints appear beneath each relation. The attribute order and spelling below match Revision 4 exactly. The relationship register in step 4 supplies every FK target.

### 01. Role (3 attributes)

`Role(PK RoleID, UQ RoleName, Description ?)`

**Constraints:** RoleName unique; domain Freelancer, Client, Administrator, Manager. Four reference rows are sufficient.

### 02. UserAccount (13 attributes)

`UserAccount(PK UserID, FK RoleID, FirstName, LastName, UQ Email, PasswordHash, PhoneNumber ?, Country ?, ProfileImageURL ?, Status, CreatedAt, UpdatedAt, LastLoginAt ?)`

**Constraints:** Email unique and nonblank; the application must normalize and validate email. Names nonblank; store password hash only. Status: Active, Suspended, Inactive. Default Active. Role must exist. Account deactivation rather than deletion is an application policy. PasswordHash: Nonblank after trimming; store encoded hash only. UpdatedAt: UpdatedAt >= CreatedAt; explicitly maintain on writes. LastLoginAt: NULL until first successful login; otherwise >= CreatedAt.

### 03. Freelancer (9 attributes)

`Freelancer(PK FreelancerID, FK UQ UserID, ProfessionalTitle ?, Biography ?, YearsOfExperience, PortfolioURL ?, IsAvailable, CreatedAt, UpdatedAt)`

**Constraints:** UserID unique; Freelancer role and profile disjointness are application registration rules. Workflow procedures check the applicable role and account status. YearsOfExperience 0–80 (default 0); IsAvailable defaults true. UpdatedAt: UpdatedAt >= CreatedAt; explicitly maintain on writes.

### 04. Client (9 attributes)

`Client(PK ClientID, FK UQ UserID, ClientType, OrganizationName ?, Industry ?, WebsiteURL ?, Description ?, CreatedAt, UpdatedAt)`

**Constraints:** UserID unique; Client role and profile disjointness are application registration rules. Workflow procedures check the applicable role and account status. ClientType Individual or Organization (default Individual); OrganizationName required and nonblank for Organization, optional for Individual. UpdatedAt: UpdatedAt >= CreatedAt; explicitly maintain on writes.

### 05. AICategory (6 attributes)

`AICategory(PK CategoryID, UQ CategoryName, Description ?, IsActive, CreatedAt, UpdatedAt)`

**Constraints:** CategoryName unique; IsActive defaults true. CategoryName: Nonblank after trimming; unique value. UpdatedAt: UpdatedAt >= CreatedAt; explicitly maintain on writes.

### 06. AISkill (6 attributes)

`AISkill(PK SkillID, FK CategoryID, UQ SkillName, Description ?, IsActive, CreatedAt)`

**Constraints:** SkillName unique; one primary category; IsActive defaults true. SkillName: Nonblank after trimming; unique value.

### 07. FreelancerSkill (5 attributes)

`FreelancerSkill(PK FK FreelancerID, PK FK SkillID, ProficiencyLevel, YearsOfExperience, AddedAt)`

**Constraints:** Composite PK prevents duplicate skill membership. ProficiencyLevel: Beginner, Intermediate, Advanced, Expert (default Beginner); experience 0–80, default 0.

### 08. AIService (11 attributes)

`AIService(PK ServiceID, FK FreelancerID, FK CategoryID, Title, Description, Price, DeliveryDays, ImageURL ?, Status, CreatedAt, UpdatedAt)`

**Constraints:** Title and Description nonblank; Price > 0; DeliveryDays > 0; Status Active or Inactive (default Active). One listing has one owner and price; historical request terms are snapshots. UpdatedAt: UpdatedAt >= CreatedAt; explicitly maintain on writes.

### 09. Project (11 attributes)

`Project(PK ProjectID, FK ClientID, FK CategoryID, Title, Description, ProjectType, Budget, Deadline, Status, CreatedAt, UpdatedAt)`

**Constraints:** Title and Description nonblank; Budget > 0; Deadline > CreatedAt. ProjectType Posted or Service (default Posted). Status Open, Assigned, InProgress, Submitted, Completed, Cancelled (default Open); service-origin projects start Assigned. UpdatedAt: UpdatedAt >= CreatedAt; explicitly maintain on writes.

### 10. ProjectRequirement (7 attributes)

`ProjectRequirement(PK RequirementID, FK ProjectID, RequirementTitle, Description, IsMandatory, CreatedAt, UpdatedAt)`

**Constraints:** RequirementTitle and Description nonblank; IsMandatory defaults true. UpdatedAt: UpdatedAt >= CreatedAt; explicitly maintain on writes.

### 11. ProjectSkill (4 attributes)

`ProjectSkill(PK FK ProjectID, PK FK SkillID, MinimumProficiency, IsMandatory)`

**Constraints:** Composite PK prevents duplicate required skills. MinimumProficiency uses same domain as FreelancerSkill (default Beginner); IsMandatory defaults true.

### 12. ProjectStatusHistory (6 attributes)

`ProjectStatusHistory(PK HistoryID, FK ProjectID, PreviousStatus ?, NewStatus, FK ChangedByUserID ?, ChangedAt)`

**Constraints:** Both status fields use the Project domain; a non-null PreviousStatus must differ from NewStatus. `TR_Project_StatusHistory` records initial events with NULL PreviousStatus and genuine status changes. ChangedByUserID is obtained from SESSION_CONTEXT(N'UserID') and may be NULL for unattributed changes. Protect direct history writes in the application and database permissions; the history trigger does not prevent them.

### 13. Proposal (10 attributes)

`Proposal(PK ProposalID, FK ProjectID, FK FreelancerID, CoverLetter, ProposedAmount, EstimatedDeliveryDays, Status, SubmittedAt, UpdatedAt, DecisionAt ?)`

**Constraints:** UQ (ProjectID, FreelancerID); UQ (ProposalID, ProjectID, FreelancerID) as composite FK target (redundant superkey, not a minimal candidate key). Filtered unique index on ProjectID where Status = Accepted. CoverLetter nonblank; ProposedAmount and EstimatedDeliveryDays > 0. Status Pending, Accepted, Rejected, Withdrawn (default Pending). Proposal submission, rejection and withdrawal require application validation. `usp_AcceptProposal` accepts a Pending proposal for an Open posted project on behalf of its active client owner, checks the active freelancer account, rejects competing pending proposals and creates the assignment atomically. AgreedAmount uses ProposedAmount and DueAt uses the acceptance timestamp plus EstimatedDeliveryDays. DecisionAt: NULL iff Pending; NOT NULL for Accepted, Rejected, Withdrawn; DecisionAt >= SubmittedAt and DecisionAt <= UpdatedAt. UpdatedAt: UpdatedAt >= SubmittedAt; explicitly maintain on writes.

### 14. ServiceRequest (10 attributes)

`ServiceRequest(PK RequestID, FK ClientID, FK ServiceID, Requirements, RequestedAmount, RequestedDeliveryDays, Status, RequestedAt, UpdatedAt, DecisionAt ?)`

**Constraints:** Requirements nonblank; RequestedAmount and RequestedDeliveryDays > 0; snapshot terms. Status Pending, Accepted, Rejected, Cancelled (default Pending). `usp_AcceptServiceRequest` requires a Pending request, an Active listing and active client/freelancer accounts; only the listing owner may accept. Rejection and cancellation require application validation. Acceptance creates project and assignment atomically. The new Project uses request ClientID, RequestedAmount as Budget, Requirements as Description, listing CategoryID and Title, ProjectType Service and Status Assigned. Capture one UTC creation timestamp and set Deadline to that timestamp plus RequestedDeliveryDays. Assignment uses the listing owner and agreed request terms; acceptance, project and assignment writes commit or roll back together. DecisionAt: NULL iff Pending; NOT NULL for Accepted, Rejected, Cancelled; DecisionAt >= RequestedAt and DecisionAt <= UpdatedAt. UpdatedAt: UpdatedAt >= RequestedAt; explicitly maintain on writes.

### 15. Assignment (11 attributes)

`Assignment(PK AssignmentID, FK UQ ProjectID, FK FreelancerID, FK ProposalID ?, FK RequestID ?, AgreedAmount, AssignedAt, DueAt, CompletedAt ?, Status, UpdatedAt)`

**Constraints:** ProjectID unique. Filtered unique indexes on ProposalID and RequestID individually where non-null. Exactly one origin non-null (XOR CHECK). Composite FK (ProposalID, ProjectID, FreelancerID) → Proposal (ProposalID, ProjectID, FreelancerID). AgreedAmount > 0; DueAt > AssignedAt. Status Active, Completed, Cancelled (default Active). CompletedAt required on completion. `TR_Assignment_UpdateProjectStatus` validates origin and participant consistency, prevents changes to assignment ownership, origin and AgreedAmount, and synchronizes project status. The acceptance procedures initialize the agreed terms; later direct writes to origin terms must be protected by the application. CompletedAt: NOT NULL iff Completed; NULL for Active or Cancelled; CompletedAt >= AssignedAt and CompletedAt <= UpdatedAt. UpdatedAt: UpdatedAt >= AssignedAt; explicitly maintain on writes.

### 16. Payment (10 attributes)

`Payment(PK PaymentID, FK AssignmentID, UQ TransactionReference, Amount, PaymentMethod, Status, CreatedAt, PaidAt ?, RefundedAt ?, UpdatedAt)`

**Constraints:** TransactionReference unique; Amount > 0. Status Pending, Completed, Failed, Cancelled, Refunded (default Pending). Approved PaymentMethod domain Card, BankTransfer, DigitalWallet. PaidAt required for completed/refunded; RefundedAt required for refunded; refund not before payment. Full refunds only: `usp_RefundPayment` requires an active Administrator, a Completed payment and an Active assignment. `TR_Payment_ValidateAmount` prevents overpayment, deletion and edits to original payment details; it also restricts payment status transitions and blocks refunds after assignment closure. Administrator authorization is checked by the procedure, not by the trigger. `usp_RecordPayment` records completed simulated payments for the active client owner and supports retries using the same transaction reference and matching payment details. Exclude refunded payments from retained paid totals. USD simulated payments; no card secrets. Commission is derived in the reporting views as ROUND(Amount * 0.10, 2) per Completed payment, then summed. Freelancer net earnings equal retained paid amount less commission. Refunded rows are excluded from both; do not deduct them twice. Historical revenue trends are not implemented by the current views. No fee column is stored. PaidAt: NOT NULL for Completed or Refunded; NULL for Pending, Failed, Cancelled; PaidAt >= CreatedAt and PaidAt <= UpdatedAt. RefundedAt: NOT NULL iff Refunded; NULL for Pending, Completed, Failed, Cancelled; RefundedAt >= PaidAt and RefundedAt <= UpdatedAt. TransactionReference: Nonblank after trimming; unique value. UpdatedAt: UpdatedAt >= CreatedAt; explicitly maintain on writes.

### 17. Review (7 attributes)

`Review(PK ReviewID, FK AssignmentID, FK ReviewerUserID, Rating, Comment ?, CreatedAt, UpdatedAt)`

**Constraints:** UQ (AssignmentID, ReviewerUserID); Rating 1–5. `TR_Review_ValidateEligibility` checks completed assignment status and participant eligibility on insert and update. Together with the unique reviewer/assignment pair, this permits at most two reviews when participants remain consistent. The application must verify the authenticated reviewer and prevent backdated reviews. Reviewee derived as other participant, not stored. UpdatedAt: UpdatedAt >= CreatedAt; explicitly maintain on writes.

### 18. Dispute (11 attributes)

`Dispute(PK DisputeID, FK AssignmentID, FK RaisedByUserID, FK HandledByUserID ?, Subject, Description, Status, ResolutionNotes ?, CreatedAt, UpdatedAt, ResolvedAt ?)`

**Constraints:** Subject and Description nonblank. Status Open, UnderReview, Resolved, Rejected (default Open). RaisedByUserID must be an assignment participant and any handler must be an administrator. These are application validation rules; the FK constraints establish account existence only. Terminal status requires resolution notes and ResolvedAt. ResolvedAt: NOT NULL for Resolved or Rejected; NULL for Open or UnderReview; ResolvedAt >= CreatedAt and ResolvedAt <= UpdatedAt. ResolutionNotes: Nonblank and NOT NULL for Resolved or Rejected; optional otherwise. UpdatedAt: UpdatedAt >= CreatedAt; explicitly maintain on writes.

## 9. Validation against the implemented database

| Check | Result |
|---|---|
| Entity names and count | PASS — 18 |
| Attribute names, order, key and nullable tags | PASS — 149, exact match to diagram and generator |
| Relationship endpoints and crow’s-foot markers | PASS — 29, exact match |
| FK register child columns | PASS — all listed columns exist and carry FK tags |
| RevieweeUserID | Absent as approved |
| Composite and filtered uniqueness | Implemented in DDL |
| SQL structure | 18 PKs, 11 UNIQUE constraints, 29 FKs, 71 CHECK constraints, 48 DEFAULT constraints, 3 filtered unique indexes and 17 supporting indexes |
| Normalization | 3NF under the documented functional dependencies; see `normalization.md` |
| Installation verification | 44/44 audit checks passed in the clean installation test; 430 application records including 72 history events |

| Relation | Attributes |
|---|---:|
| Role | 3 |
| UserAccount | 13 |
| Freelancer | 9 |
| Client | 9 |
| AICategory | 6 |
| AISkill | 6 |
| FreelancerSkill | 5 |
| AIService | 11 |
| Project | 11 |
| ProjectRequirement | 7 |
| ProjectSkill | 4 |
| ProjectStatusHistory | 6 |
| Proposal | 10 |
| ServiceRequest | 10 |
| Assignment | 11 |
| Payment | 10 |
| Review | 7 |
| Dispute | 11 |
| **Total** | **149** |

### Implemented database objects

| Object | Purpose |
|---|---|
| `TR_Project_StatusHistory` | Record initial project status and subsequent changes. |
| `TR_Assignment_UpdateProjectStatus` | Validate assignments and synchronize project status. |
| `TR_Payment_ValidateAmount` | Protect payment records, validate transitions and prevent overpayment. |
| `TR_Review_ValidateEligibility` | Restrict reviews to completed assignments and their participants. |
| `fn_CalculateTotalPaid` | Sum Completed payments; return NULL for an unknown assignment. |
| `fn_CalculateOutstandingBalance` | Return agreed amount less retained paid amount for Active assignments, zero for Completed or Cancelled assignments and NULL for an unknown assignment. |
| `fn_CalculateFreelancerRating` | Average client ratings of completed assignments; return NULL if unrated. |
| `vw_ProjectPaymentSummary` | Project financial totals, commission, net earnings and progress. |
| `vw_PlatformAnalytics` | Platform-wide counts and current financial totals. |
| `vw_FreelancerProjectSummary` | Freelancer activity, project outcomes, earnings and ratings. |
| `vw_ClientProjectSummary` | Client project activity, service requests, spending and progress. |
| `usp_AcceptProposal` | Accept a proposal and create its assignment in one transaction. |
| `usp_AcceptServiceRequest` | Accept a request and create its project and assignment in one transaction. |
| `usp_RecordPayment` | Record simulated payments with transaction-reference retry protection. |
| `usp_UpdateProjectStatus` | Apply authorized lifecycle transitions and coordinate closure. |
| `usp_FindMatchingFreelancers` | Rank available, active freelancers who meet mandatory skill proficiency for an Open posted project. |
| `usp_RefundPayment` | Record a full simulated refund by an active administrator while the assignment is Active. |

### Repository files

- `docs/AIFreelance_EERD.drawio` — logical EER diagram and relationship register.
- `docs/normalization.md` — normalization analysis and functional dependencies.
- `docs/data_dictionary.xlsx` — physical column types, defaults, constraints and descriptions.
- `database/ddl_create_tables.sql` — table definitions and indexes.
- `database/triggers_functions.sql` — triggers and user-defined functions.
- `database/views_procedures.sql` — views and stored procedures.
- `database/dml_sample_data.sql` — permanent demonstration records.
- `database/full_database_script.sql` — consolidated installation and verification.
- `database/reset_database.sql` — guarded reset of the disposable `AIFreelanceDB_Test` database only.

### Application integration boundaries

The SQL implementation supports both client-posted projects and single-price service requests. Flask integration must use authenticated account IDs for procedure calls, validate registration, proposal submission and dispute operations, and restrict direct writes that could bypass workflow or history protection. Procedure role checks do not authenticate the caller independently. The current reporting views provide snapshot totals; historical project and revenue trend reporting remains a separate application/reporting task. The demonstration uses simulated USD payments and does not transfer real money.
