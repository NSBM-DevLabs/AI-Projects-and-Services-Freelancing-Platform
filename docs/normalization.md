# Normalization analysis — Specification v1.1

**Implemented database design | Logical EER Revision 4 | Companion to relational_schema.md**

## 1. Scope and method

The coursework requires normalization up to 3NF with relevant steps. This analysis uses the Revision 4 Draw.io model, its generator, the relational mapping and the implemented SQL Server schema. Functional dependencies (FDs) describe business rules for all legal states, not coincidences in sample data. The analysis is based on the documented domains and business assumptions; SQL constraints and workflow tests provide separate evidence of implementation integrity.

Notation: X → Y means equal X values imply equal Y values. A candidate key is a minimal superkey. A prime attribute belongs to at least one candidate key. 1NF requires single-valued attributes and no repeating groups; 2NF additionally excludes partial dependencies of nonprime attributes on candidate keys; 3NF requires each nontrivial FD X → A to have a superkey determinant or a prime dependent. BCNF is stricter: every nontrivial determinant must be a superkey. SQL NULL is not an ordinary relational value; conditional keys and dependencies are analyzed on the relevant non-null subsets, not asserted globally.

## 2. UNF — illustrative starting record

The following is a constructed teaching example, not a claim that the original Flask application stored this exact relation. A marketplace dossier may contain account details, lists of skills and listings, client projects, nested requirements and required skills, proposals, service requests, contracts, payments, reviews, disputes and status events. For example:

```text
MarketplaceDossier(
  Account, Role, FreelancerProfile, ClientProfile,
  {Skill, Proficiency, Experience}, {Service, Category, Price, DeliveryDays},
  {Project, Budget, Deadline, {Requirement}, {RequiredSkill}, {StatusEvent},
    {Proposal, Freelancer, ProposedAmount},
    {Assignment, AgreedAmount, {Payment}, {Review}, {Dispute}}},
  {ServiceRequest, RequestedAmount, RequestedDeliveryDays})
```

Braces denote repeating groups. A client with two requirements and three payments would produce six combinations if those independent groups were flattened together. Updating a repeated email or category description could create conflicting values; deleting the last payment could erase unrelated project information; inserting a new skill might require a project. These are update, deletion and insertion anomalies.

## 3. First normal form (1NF)

Separate independent repeating groups rather than forming a Cartesian product. Store one row per account, listing, project, requirement, skill membership, required skill, proposal, request, assignment, payment, review, dispute and history event. Each cell holds one value of its domain; a description may be long text but is not a list of foreign keys. A nullable optional value is not a repeating group. Illustrative intermediate relations below are projections for explaining decomposition, not extra implementation tables:

- SkillMembership_1(FreelancerID, SkillID, ProfessionalTitle, SkillName, CategoryID, ProficiencyLevel, YearsOfExperience, AddedAt), key (FreelancerID, SkillID).
- ProjectSkill_1(ProjectID, SkillID, ProjectTitle, SkillName, MinimumProficiency, IsMandatory), key (ProjectID, SkillID).
- Account_1(UserID, Email, RoleID, RoleName, RoleDescription, ...), keys UserID and Email.
- Skill_1(SkillID, SkillName, CategoryID, CategoryName, CategoryDescription, ...), keys SkillID and SkillName.

Other independent groups are separated by their event/entity identifiers as in the final register. No comma-separated skills, package arrays or payment lists are retained.

## 4. Second normal form (2NF)

In SkillMembership_1, FreelancerID → ProfessionalTitle and SkillID → SkillName, CategoryID are partial dependencies. Move profile facts to Freelancer and skill facts to AISkill; retain FreelancerSkill(FreelancerID, SkillID, ProficiencyLevel, YearsOfExperience, AddedAt). In ProjectSkill_1, ProjectID → ProjectTitle and SkillID → SkillName are partial dependencies. Move these to Project and AISkill; retain ProjectSkill(ProjectID, SkillID, MinimumProficiency, IsMandatory). Each remaining nonprime junction attribute depends on the whole pair. Proposal and Review also have composite alternate keys: neither component alone determines their nonprime attributes. A surrogate PK does not excuse checking alternate keys.

Each illustrated binary split is lossless under its FD: the shared determinant is a key of the extracted relation. The original membership facts can be recovered by joining on the identifiers; no independent groups need to be multiplied. This is a local lossless-join argument, not a proof that an unspecified universal relation can be reconstructed by joining all 18 tables.

## 5. Third normal form (3NF)

Account_1 has UserID → RoleID → RoleName, RoleDescription. Extract Role and keep RoleID in UserAccount. Skill_1 has SkillID → CategoryID → CategoryName, CategoryDescription. Extract AICategory and retain CategoryID in AISkill. Both splits are lossless because the common identifier determines the extracted relation; the displayed FDs can be enforced within the resulting relations. The same reference pattern avoids copying account details into profiles, client details into projects, and assignment details into payments. Reviewee is derived from assignment participants, so no redundant stored reviewee is needed. Its removal is a consistency improvement, not proof that the old column necessarily violated 3NF (it depended on the review candidate key).

The following register tests all candidate keys and remaining dependencies. For each key K, K → every attribute outside K is the assumed key FD; the explicit right-hand sides below make that test reproducible. No additional unconditional non-key determinants are assumed unless noted. Status-dependent requirements are constraints, not automatically FDs.


## 5a. Worked example — consistent illustrative records

These are fictional values and selected columns, not inserted database records.

**UNF:** Project 101, client 10 (ABC Solutions), Chatbot, skills {(1, Python, Advanced), (2, NLP, Intermediate)}; project 102, same client, Search, skills {(1, Python, Intermediate), (3, SQL, Advanced)}.

**1NF:** key (ProjectID, SkillID); each skill occupies one row.

| ProjectID | ClientID | OrganizationName | Title | SkillID | SkillName | MinimumProficiency |
|---|---|---|---|---|---|---|
| 101 | 10 | ABC Solutions | Chatbot | 1 | Python | Advanced |
| 101 | 10 | ABC Solutions | Chatbot | 2 | NLP | Intermediate |
| 102 | 10 | ABC Solutions | Search | 1 | Python | Intermediate |
| 102 | 10 | ABC Solutions | Search | 3 | SQL | Advanced |

**2NF:** ProjectID determines client and title; SkillID determines SkillName. Remove these partial dependencies. The pair determines MinimumProficiency.

| ProjectID | ClientID | OrganizationName | Title |
|---|---|---|---|
| 101 | 10 | ABC Solutions | Chatbot |
| 102 | 10 | ABC Solutions | Search |

| SkillID | SkillName |
|---|---|
| 1 | Python |
| 2 | NLP |
| 3 | SQL |

| ProjectID | SkillID | MinimumProficiency |
|---|---|---|
| 101 | 1 | Advanced |
| 101 | 2 | Intermediate |
| 102 | 1 | Intermediate |
| 102 | 3 | Advanced |

**3NF:** ClientID determines OrganizationName, a transitive dependency in the intermediate Project. Extract Client; retain the FK in Project. AISkill and ProjectSkill remain as above.

| ClientID | OrganizationName |
|---|---|
| 10 | ABC Solutions |

| ProjectID | ClientID | Title |
|---|---|---|
| 101 | 10 | Chatbot |
| 102 | 10 | Search |

Joining these four projections reconstructs exactly the four 1NF rows. Each split shares a determinant that is a key of the extracted relation, so the illustrated splits are lossless. Full implementation columns remain in the authoritative register.

## 6. Relation-by-relation FD register

### 01. Role

`Role(PK RoleID, UQ RoleName, Description ?)`

Candidate keys: (RoleID); (RoleName).

- (RoleID) → RoleName, Description.
- (RoleName) → RoleID, Description.

RoleName identifies the role independently of its surrogate ID. No permissions or account facts are stored here.

**Assessment:** 1NF, 2NF and 3NF under the stated FDs; no additional non-key determinant identified.

### 02. UserAccount

`UserAccount(PK UserID, FK RoleID, FirstName, LastName, UQ Email, PasswordHash, PhoneNumber ?, Country ?, ProfileImageURL ?, Status, CreatedAt, UpdatedAt, LastLoginAt ?)`

Candidate keys: (UserID); (Email).

- (UserID) → RoleID, FirstName, LastName, Email, PasswordHash, PhoneNumber, Country, ProfileImageURL, Status, CreatedAt, UpdatedAt, LastLoginAt.
- (Email) → UserID, RoleID, FirstName, LastName, PasswordHash, PhoneNumber, Country, ProfileImageURL, Status, CreatedAt, UpdatedAt, LastLoginAt.

Email is a required alternate key. Role descriptions are in Role, not repeated here. Names and country do not identify accounts.

**Assessment:** 1NF, 2NF and 3NF under the stated FDs; no additional non-key determinant identified.

### 03. Freelancer

`Freelancer(PK FreelancerID, FK UQ UserID, ProfessionalTitle ?, Biography ?, YearsOfExperience, PortfolioURL ?, IsAvailable, CreatedAt, UpdatedAt)`

Candidate keys: (FreelancerID); (UserID).

- (FreelancerID) → UserID, ProfessionalTitle, Biography, YearsOfExperience, PortfolioURL, IsAvailable, CreatedAt, UpdatedAt.
- (UserID) → FreelancerID, ProfessionalTitle, Biography, YearsOfExperience, PortfolioURL, IsAvailable, CreatedAt, UpdatedAt.

UserID is a required alternate key. Account contact data remains in UserAccount; experience describes the profile, not a skill membership.

**Assessment:** 1NF, 2NF and 3NF under the stated FDs; no additional non-key determinant identified.

### 04. Client

`Client(PK ClientID, FK UQ UserID, ClientType, OrganizationName ?, Industry ?, WebsiteURL ?, Description ?, CreatedAt, UpdatedAt)`

Candidate keys: (ClientID); (UserID).

- (ClientID) → UserID, ClientType, OrganizationName, Industry, WebsiteURL, Description, CreatedAt, UpdatedAt.
- (UserID) → ClientID, ClientType, OrganizationName, Industry, WebsiteURL, Description, CreatedAt, UpdatedAt.

UserID is a required alternate key. OrganizationName is conditional, not unique; no assumption that organization name determines industry or website across clients.

**Assessment:** 1NF, 2NF and 3NF under the stated FDs; no additional non-key determinant identified.

### 05. AICategory

`AICategory(PK CategoryID, UQ CategoryName, Description ?, IsActive, CreatedAt, UpdatedAt)`

Candidate keys: (CategoryID); (CategoryName).

- (CategoryID) → CategoryName, Description, IsActive, CreatedAt, UpdatedAt.
- (CategoryName) → CategoryID, Description, IsActive, CreatedAt, UpdatedAt.

CategoryName is a required alternate key. Category description is stored once.

**Assessment:** 1NF, 2NF and 3NF under the stated FDs; no additional non-key determinant identified.

### 06. AISkill

`AISkill(PK SkillID, FK CategoryID, UQ SkillName, Description ?, IsActive, CreatedAt)`

Candidate keys: (SkillID); (SkillName).

- (SkillID) → CategoryID, SkillName, Description, IsActive, CreatedAt.
- (SkillName) → SkillID, CategoryID, Description, IsActive, CreatedAt.

SkillName is a required alternate key. CategoryID references category facts without copying them.

**Assessment:** 1NF, 2NF and 3NF under the stated FDs; no additional non-key determinant identified.

### 07. FreelancerSkill

`FreelancerSkill(PK FK FreelancerID, PK FK SkillID, ProficiencyLevel, YearsOfExperience, AddedAt)`

Candidate keys: (FreelancerID, SkillID).

- (FreelancerID, SkillID) → ProficiencyLevel, YearsOfExperience, AddedAt.

Proficiency, skill-specific experience and AddedAt describe the pair. Neither component alone determines these facts. Profile experience is a different fact.

**Assessment:** 1NF, 2NF and 3NF under the stated FDs; no additional non-key determinant identified.

### 08. AIService

`AIService(PK ServiceID, FK FreelancerID, FK CategoryID, Title, Description, Price, DeliveryDays, ImageURL ?, Status, CreatedAt, UpdatedAt)`

Candidate keys: (ServiceID).

- (ServiceID) → FreelancerID, CategoryID, Title, Description, Price, DeliveryDays, ImageURL, Status, CreatedAt, UpdatedAt.

Price and DeliveryDays describe the current listing. Owner and category facts are referenced, not copied. No uniqueness assumed for Title.

**Assessment:** 1NF, 2NF and 3NF under the stated FDs; no additional non-key determinant identified.

### 09. Project

`Project(PK ProjectID, FK ClientID, FK CategoryID, Title, Description, ProjectType, Budget, Deadline, Status, CreatedAt, UpdatedAt)`

Candidate keys: (ProjectID).

- (ProjectID) → ClientID, CategoryID, Title, Description, ProjectType, Budget, Deadline, Status, CreatedAt, UpdatedAt.

Budget is a project planning fact, not the contract amount. Service-origin initialization copies request/listing values once; no permanent equality to current listing title or price is assumed. Status is current state, with event history maintained separately.

**Assessment:** 1NF, 2NF and 3NF under the stated FDs; no additional non-key determinant identified.

### 10. ProjectRequirement

`ProjectRequirement(PK RequirementID, FK ProjectID, RequirementTitle, Description, IsMandatory, CreatedAt, UpdatedAt)`

Candidate keys: (RequirementID).

- (RequirementID) → ProjectID, RequirementTitle, Description, IsMandatory, CreatedAt, UpdatedAt.

Multiple requirements per project are allowed. Neither ProjectID nor title alone identifies a requirement.

**Assessment:** 1NF, 2NF and 3NF under the stated FDs; no additional non-key determinant identified.

### 11. ProjectSkill

`ProjectSkill(PK FK ProjectID, PK FK SkillID, MinimumProficiency, IsMandatory)`

Candidate keys: (ProjectID, SkillID).

- (ProjectID, SkillID) → MinimumProficiency, IsMandatory.

MinimumProficiency and IsMandatory describe the project–skill pair, not either component alone.

**Assessment:** 1NF, 2NF and 3NF under the stated FDs; no additional non-key determinant identified.

### 12. ProjectStatusHistory

`ProjectStatusHistory(PK HistoryID, FK ProjectID, PreviousStatus ?, NewStatus, FK ChangedByUserID ?, ChangedAt)`

Candidate keys: (HistoryID).

- (HistoryID) → ProjectID, PreviousStatus, NewStatus, ChangedByUserID, ChangedAt.

Each event has its own identifier. ProjectID or timestamp alone cannot identify an event. Current status and history must be synchronized; previous status is an event fact.

**Assessment:** 1NF, 2NF and 3NF under the stated FDs; no additional non-key determinant identified.

### 13. Proposal

`Proposal(PK ProposalID, FK ProjectID, FK FreelancerID, CoverLetter, ProposedAmount, EstimatedDeliveryDays, Status, SubmittedAt, UpdatedAt, DecisionAt ?)`

Candidate keys: (ProposalID); (ProjectID, FreelancerID).

- (ProposalID) → ProjectID, FreelancerID, CoverLetter, ProposedAmount, EstimatedDeliveryDays, Status, SubmittedAt, UpdatedAt, DecisionAt.
- (ProjectID, FreelancerID) → ProposalID, CoverLetter, ProposedAmount, EstimatedDeliveryDays, Status, SubmittedAt, UpdatedAt, DecisionAt.

ProjectID and FreelancerID together are a required alternate key. Neither alone determines proposal terms. The triple including ProposalID is a nonminimal superkey; accepted-only uniqueness is conditional.

**Assessment:** 1NF, 2NF and 3NF under the stated FDs; no additional non-key determinant identified.

### 14. ServiceRequest

`ServiceRequest(PK RequestID, FK ClientID, FK ServiceID, Requirements, RequestedAmount, RequestedDeliveryDays, Status, RequestedAt, UpdatedAt, DecisionAt ?)`

Candidate keys: (RequestID).

- (RequestID) → ClientID, ServiceID, Requirements, RequestedAmount, RequestedDeliveryDays, Status, RequestedAt, UpdatedAt, DecisionAt.

ClientID and ServiceID are not unique together; repeated requests are allowed. Listing owner is derived through AIService, not stored. Requested terms are snapshots, not determined by ServiceID.

**Assessment:** 1NF, 2NF and 3NF under the stated FDs; no additional non-key determinant identified.

### 15. Assignment

`Assignment(PK AssignmentID, FK UQ ProjectID, FK FreelancerID, FK ProposalID ?, FK RequestID ?, AgreedAmount, AssignedAt, DueAt, CompletedAt ?, Status, UpdatedAt)`

Candidate keys: (AssignmentID); (ProjectID).

- (AssignmentID) → ProjectID, FreelancerID, ProposalID, RequestID, AgreedAmount, AssignedAt, DueAt, CompletedAt, Status, UpdatedAt.
- (ProjectID) → AssignmentID, FreelancerID, ProposalID, RequestID, AgreedAmount, AssignedAt, DueAt, CompletedAt, Status, UpdatedAt.

AssignmentID and ProjectID are required candidate keys. ProposalID and RequestID are conditional identifiers only. Proposal-path project and freelancer are repeated for uniform contract access; request-path participant consistency is cross-table. See detailed qualification below.

**Assessment:** 1NF, 2NF and 3NF under the documented unconditional FDs (see section 7).

### 16. Payment

`Payment(PK PaymentID, FK AssignmentID, UQ TransactionReference, Amount, PaymentMethod, Status, CreatedAt, PaidAt ?, RefundedAt ?, UpdatedAt)`

Candidate keys: (PaymentID); (TransactionReference).

- (PaymentID) → AssignmentID, TransactionReference, Amount, PaymentMethod, Status, CreatedAt, PaidAt, RefundedAt, UpdatedAt.
- (TransactionReference) → PaymentID, AssignmentID, Amount, PaymentMethod, Status, CreatedAt, PaidAt, RefundedAt, UpdatedAt.

TransactionReference is a required alternate key. Multiple payments per assignment; no assignment-level totals or commission stored. Status and dates are constrained, not independent identifiers.

**Assessment:** 1NF, 2NF and 3NF under the stated FDs; no additional non-key determinant identified.

### 17. Review

`Review(PK ReviewID, FK AssignmentID, FK ReviewerUserID, Rating, Comment ?, CreatedAt, UpdatedAt)`

Candidate keys: (ReviewID); (AssignmentID, ReviewerUserID).

- (ReviewID) → AssignmentID, ReviewerUserID, Rating, Comment, CreatedAt, UpdatedAt.
- (AssignmentID, ReviewerUserID) → ReviewID, Rating, Comment, CreatedAt, UpdatedAt.

AssignmentID and ReviewerUserID form a required alternate key. Reviewee is derived and absent. Neither component alone determines rating or comment.

**Assessment:** 1NF, 2NF and 3NF under the stated FDs; no additional non-key determinant identified.

### 18. Dispute

`Dispute(PK DisputeID, FK AssignmentID, FK RaisedByUserID, FK HandledByUserID ?, Subject, Description, Status, ResolutionNotes ?, CreatedAt, UpdatedAt, ResolvedAt ?)`

Candidate keys: (DisputeID).

- (DisputeID) → AssignmentID, RaisedByUserID, HandledByUserID, Subject, Description, Status, ResolutionNotes, CreatedAt, UpdatedAt, ResolvedAt.

Multiple disputes per assignment and raiser are allowed. Handler and resolution are event-specific; no administrator details copied.

**Assessment:** 1NF, 2NF and 3NF under the stated FDs; no additional non-key determinant identified.

## 7. Assignment: conditional dependencies and controlled redundancy

For the proposal-origin subset (ProposalID present), ProposalID → ProjectID, FreelancerID follows from the proposal composite FK. The filtered unique index also makes ProposalID a key of that subset; consequently this FD is not by itself a 3NF violation there. ProjectID is already a global alternate key of Assignment. For request-origin rows, ProposalID is NULL, so it is not a global candidate key and no global FD with ProposalID as determinant should be inferred. RequestID is a key of its non-null subset. Across the two paths, the repeated project/freelancer references are controlled cross-relation redundancy, not evidence of an unconditional transitive dependency within Assignment. Under the documented unconditional FDs Assignment meets classical 3NF. Nullable conditional identifiers and cross-table equalities still require integrity safeguards; this conclusion does not assert unmodeled dependencies.

A proposal already identifies its project and freelancer. A request identifies its client and service; ServiceID identifies the listing owner. RequestID does not directly identify a ProjectID in ServiceRequest; the project is created on acceptance and linked via Assignment. Keep the uniform Assignment structure for both pathways and stable contract references. Removing the columns would complicate uniform joins and project uniqueness; adding origin-specific tables would change the approved scope. The DDL implements the proposal composite FK, XOR CHECK, unique ProjectID and filtered unique origin indexes. `TR_Assignment_UpdateProjectStatus` validates accepted origins and prevents changes to assignment ownership, origin and agreed amount. The two acceptance procedures create assignments transactionally. Flask must restrict subsequent changes to accepted origin participants, project owner and listing owner that could invalidate an existing contract; the assignment trigger alone does not protect all parent-table updates. This is a design trade-off, not a performance claim backed by benchmarks.

## 8. Historical snapshots and derived facts

| Fact | Meaning | Dependency / handling |
|---|---|---|
| AIService.Price, DeliveryDays | Current offer | ServiceID determines current terms |
| ServiceRequest.RequestedAmount, RequestedDeliveryDays | Terms requested at a particular time | RequestID determines snapshot; current ServiceID price does not |
| Proposal.ProposedAmount, EstimatedDeliveryDays | Freelancer's offered terms | ProposalID or project/freelancer pair determines offer |
| Project.Budget, Deadline | Project plan | ProjectID determines plan; service path initializes from request |
| Assignment.AgreedAmount, DueAt | Accepted contract terms | AssignmentID or ProjectID determines contract; initialize from accepted origin |
| Payment.Amount | Individual payment | PaymentID or TransactionReference determines amount |

Snapshot equality at acceptance is a business rule, not necessarily an enduring FD from the current listing. The assignment trigger protects the agreed amount against direct changes; other accepted terms require protected application writes. No amendment workflow is implemented. `usp_AcceptServiceRequest` creates the project and assignment atomically using one UTC timestamp, request amount and delivery days, request requirements and listing title/category. Current Project.Status and status history are intentional state/event redundancy: `TR_Project_StatusHistory` records initial and genuine status changes in the same transaction. History ordering should use HistoryID to break timestamp ties; direct history edits must be restricted.

Reviewee, rating averages, outstanding balance, payment totals and commission are derived rather than stored. `TR_Review_ValidateEligibility` restricts review inserts and updates to completed assignments and their participants. `fn_CalculateFreelancerRating` averages client reviews of completed assignments and returns NULL when no qualifying review exists.

Payment methods are Card, BankTransfer and DigitalWallet; USD simulated payments only. `fn_CalculateTotalPaid` sums Amount for Completed rows, excluding Refunded rows. `fn_CalculateOutstandingBalance` returns agreed amount minus retained paid amount for Active assignments and zero for Completed or Cancelled assignments. Both functions return NULL for an unknown assignment. `TR_Payment_ValidateAmount` validates payment transitions and uses locking to prevent overpayment. `usp_RefundPayment` records a full refund of a Completed payment by an active administrator while the assignment is Active; the refund is excluded from retained paid totals.

The reporting views calculate commission per Completed payment as ROUND(Amount * 0.10, 2), using exact decimal arithmetic, and sum the rounded fees. Freelancer net earnings are retained paid amount minus commission. Refunded amounts are reported separately and are not subtracted twice. The implemented reporting views provide current totals; historical period revenue and refund reversals by PaidAt and RefundedAt would require separate reporting logic.

## 9. Validation and final assessment

| Check | Result |
|---|---|
| Relations / attributes | 18 / 149; exact ordered attribute and key/nullability tag match between mapping, generator and decoded diagram |
| Relationships | 29; endpoints and connector markers matched generator; mapping register endpoints and labels checked |
| Candidate keys | All 18 analyzed; conditional unique indexes distinguished from global candidate keys |
| 1NF / 2NF | All 18 satisfy under stated atomic domains and FDs |
| 3NF | 18/18 relations satisfy 3NF under stated FDs; Assignment safeguards in section 7 |
| Architecture | No tables, attributes or relationships added or removed |
| SQL validation | 18 tables, 149 columns, 29 foreign keys and 71 CHECK constraints implemented; clean installation audit passed 44/44 checks with 430 application records |

The decomposition examples demonstrate relevant normalization steps and local dependency preservation. They are not a formal universal-relation decomposition or proof of every business rule. SQL constraints, four triggers and six stored procedures implement key integrity and workflow rules; the installation and targeted database tests provide evidence for the tested cases. Role/profile consistency, dispute participant and handler validation, and protection against unauthorized direct writes remain application integration requirements. The implemented schema supports single-price services and client-posted projects; the current Flask MVP has not yet been integrated with SQL Server. AI assistance must be declared according to the assessment guidance.

## 10. Concise report summary

| Table | Candidate keys | Key dependency | 3NF |
|---|---|---|---|
| Role | (RoleID); (RoleName). | Each candidate key determines all non-key facts | Yes |
| UserAccount | (UserID); (Email). | Each candidate key determines all non-key facts | Yes |
| Freelancer | (FreelancerID); (UserID). | Each candidate key determines all non-key facts | Yes |
| Client | (ClientID); (UserID). | Each candidate key determines all non-key facts | Yes |
| AICategory | (CategoryID); (CategoryName). | Each candidate key determines all non-key facts | Yes |
| AISkill | (SkillID); (SkillName). | Each candidate key determines all non-key facts | Yes |
| FreelancerSkill | (FreelancerID, SkillID). | Each candidate key determines all non-key facts | Yes |
| AIService | (ServiceID). | Each candidate key determines all non-key facts | Yes |
| Project | (ProjectID). | Each candidate key determines all non-key facts | Yes |
| ProjectRequirement | (RequirementID). | Each candidate key determines all non-key facts | Yes |
| ProjectSkill | (ProjectID, SkillID). | Each candidate key determines all non-key facts | Yes |
| ProjectStatusHistory | (HistoryID). | Each candidate key determines all non-key facts | Yes |
| Proposal | (ProposalID); (ProjectID, FreelancerID). | Each candidate key determines all non-key facts | Yes |
| ServiceRequest | (RequestID). | Each candidate key determines all non-key facts | Yes |
| Assignment | (AssignmentID); (ProjectID). | Each candidate key determines all non-key facts | Yes |
| Payment | (PaymentID); (TransactionReference). | Each candidate key determines all non-key facts | Yes |
| Review | (ReviewID); (AssignmentID, ReviewerUserID). | Each candidate key determines all non-key facts | Yes |
| Dispute | (DisputeID). | Each candidate key determines all non-key facts | Yes |

The worked example shows atomic values, removal of partial dependencies, then removal of transitive client facts. Assignment retains consistent origin references across tables; historical snapshots preserve terms at the time of agreement. All 18 relations satisfy 3NF under the stated FDs; implementation integrity is a separate test.

Role.Description is nullable in Revision 4, the relational mapping and the implemented DDL. This does not change its functional dependencies.
