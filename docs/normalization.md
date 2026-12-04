# Normalization analysis — Specification v1.1

**Reviewable technical draft | Logical EER Revision 4 | Companion to relational_schema.md**

## 1. Scope and method

The coursework requires normalization up to 3NF with relevant steps. This analysis uses the actual Revision 4 compressed Draw.io model, its generator and the updated relational mapping. The full standalone v1.1 specification is not available; domains and lifecycle assumptions are taken from the mapping and agreed clarifications. Functional dependencies (FDs) describe business rules for all legal states, not coincidences in sample data. No SQL has been created or executed.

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

A proposal already identifies its project and freelancer. A request identifies its client and service; ServiceID identifies the listing owner. RequestID does not directly identify a ProjectID in ServiceRequest; the project is created on acceptance and linked via Assignment. Keep the uniform Assignment structure for both pathways and stable contract references. Removing the columns would complicate uniform joins and project uniqueness; adding origin-specific tables would change the approved scope. Enforce the proposal composite FK, XOR, unique ProjectID, filtered unique origin indexes and accepted status/participant matching in protected transactional writes. Prevent changes to accepted origin participants, project owner and listing owner that invalidate the contract. This is a design trade-off, not a performance claim backed by benchmarks.

## 8. Historical snapshots and derived facts

| Fact | Meaning | Dependency / handling |
|---|---|---|
| AIService.Price, DeliveryDays | Current offer | ServiceID determines current terms |
| ServiceRequest.RequestedAmount, RequestedDeliveryDays | Terms requested at a particular time | RequestID determines snapshot; current ServiceID price does not |
| Proposal.ProposedAmount, EstimatedDeliveryDays | Freelancer's offered terms | ProposalID or project/freelancer pair determines offer |
| Project.Budget, Deadline | Project plan | ProjectID determines plan; service path initializes from request |
| Assignment.AgreedAmount, DueAt | Accepted contract terms | AssignmentID or ProjectID determines contract; initialize from accepted origin |
| Payment.Amount | Individual payment | PaymentID or TransactionReference determines amount |

Snapshot equality at acceptance is a business rule, not necessarily an enduring FD from the current listing. Protect accepted terms from silent edits; no amendment workflow is assumed. Service-origin project creation uses one UTC timestamp, request amount and delivery days, request requirements and listing title/category, with project and assignment creation atomic. Current Project.Status and status history are intentional state/event redundancy: initial and change events must be recorded transactionally, and current state must match latest event. History ordering should use HistoryID to break timestamp ties.

Do not store reviewee, rating averages, outstanding balance, payment totals or commission. Payment methods are Card, BankTransfer and DigitalWallet; USD simulated payments only. Current retained paid amount is SUM(Amount) for Completed rows, excluding Refunded; Commission is calculated per payment as ROUND(Amount * 0.10, 2), using exact decimal arithmetic; sum the rounded fees for Completed rows. Historical revenue recognizes the same rounded fee at PaidAt for Completed and Refunded rows and reverses it at RefundedAt. Do not subtract refunded rows twice. Aggregate using a widened decimal type. Outstanding balance is agreed amount minus retained paid amount; concurrency-safe validation prevents overpayment.

## 9. Validation and final assessment

| Check | Result |
|---|---|
| Relations / attributes | 18 / 149; exact ordered attribute and key/nullability tag match between mapping, generator and decoded diagram |
| Relationships | 29; endpoints and connector markers matched generator; mapping register endpoints and labels checked |
| Candidate keys | All 18 analyzed; conditional unique indexes distinguished from global candidate keys |
| 1NF / 2NF | All 18 satisfy under stated atomic domains and FDs |
| 3NF | 18/18 relations satisfy 3NF under stated FDs; Assignment safeguards in section 7 |
| Architecture | No tables, attributes or relationships added or removed |
| SQL validation | Not performed; no database or DDL created |

The decomposition examples demonstrate relevant normalization steps and local dependency preservation. They are not a formal universal-relation decomposition or proof of every business rule. Cross-table constraints, lifecycle transitions, history and participant consistency require later implementation tests. The single-price service decision remains the approved design; teammate UI confirmation remains pending. The full standalone specification was unavailable, so remaining domains/defaults require dictionary review. Review this draft, explain the FDs in your own words and declare AI assistance according to the assessment guidance before submission.

Next: final data dictionary, then SQL implementation only after review. Keep this file in docs/normalization.md.

## 10. Concise report summary (review and rewrite)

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

Dictionary review note: Role.Description is nullable in Revision 4 and the mapping. This does not change its functional dependencies.
