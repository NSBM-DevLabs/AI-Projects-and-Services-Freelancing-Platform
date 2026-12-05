# Relational schema mapping — Specification v1.1

**Audited implementation draft for group approval | Logical EER Revision 4 | SQL Server target**

Sources: `AIFreelance_EERD.drawio` (both pages), `generate_logical.py`, approved design discussion, repository ZIP README. The diagram and generator were compared directly. No SQL has been created or executed. The standalone full v1.1 specification is not present as a separate file; non-diagram domains/defaults below are carried forward from the design discussion and require confirmation during dictionary review.

## 1. Map strong and regular entities

Create one relation for each regular entity; retain its identifier as primary key and its simple attributes as columns. Role, UserAccount, AICategory, AISkill, AIService, Project, ProjectRequirement, ProjectStatusHistory, Proposal, ServiceRequest, Assignment, Payment, Review and Dispute are mapped this way. Dependent entities retain their own identifiers; existence dependencies are represented by foreign keys rather than inventing weak-entity composite identifiers. Freelancer and Client are mapped in step 2; the two associative relations in step 5.

## 2. Map specialization

UserAccount is the supertype. Freelancer and Client are partial, disjoint subtypes: each has its own PK and a mandatory unique UserID FK. Administrator and Manager accounts have neither subtype. Role determines subtype; enforce role/profile consistency on registration and protected writes, including role changes. No new subtype tables.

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

Endpoint multiplicity means the number of instances at that endpoint per instance at the opposite endpoint. Relationship 14 requires initial history via trigger; relationship 25 is limited to two by participant validation and uniqueness, not by the crow’s-foot symbol alone. Relationship 15 is UserAccount → ProjectStatusHistory, not a duplicate of 14.

## 5. Map many-to-many relationships

Freelancer ↔ AISkill becomes FreelancerSkill with PK (FreelancerID, SkillID), both mandatory FKs, plus proficiency, experience and AddedAt. Project ↔ AISkill becomes ProjectSkill with PK (ProjectID, SkillID), both mandatory FKs, plus minimum proficiency and mandatory flag. No additional direct M:N foreign keys.

## 6. Map exclusive Assignment origin

Assignment has nullable ProposalID and RequestID; exactly one must be present. The proposal route uses the composite FK described in step 8; the request route uses RequestID. SQL Server composite FK checking is bypassed when ProposalID is NULL, so the XOR and request-path transactional checks are essential. Both origins have optional-one at both endpoints individually; collectively each assignment has exactly one accepted origin. Ensure the request client equals the project client and listing owner equals assigned freelancer. Proposal route must match project and freelancer. Protect accepted origins and assignment participants from inconsistent subsequent changes.

## 7. Document keys and integrity enforcement

PKs and mandatory FKs are NOT NULL. All other attributes are NOT NULL unless marked ?. Use NO ACTION referential deletion by default; preserve history. Single-column identifiers use INT IDENTITY except HistoryID BIGINT IDENTITY; junction PKs are composite. UQ denotes uniqueness, not necessarily a minimal candidate key. Nullable unique origins use filtered unique indexes, not ordinary SQL Server UNIQUE constraints.

Use CHECK for row-local domains, positive amounts/durations, rating, date comparisons and XOR; use unique constraints/indexes for uniqueness; use transactions, protected procedures and appropriate set-based triggers for cross-row/table conditions. UTC DATETIME2 timestamps default to SYSUTCDATETIME() where creation/update timestamps are initialized; UpdatedAt must be explicitly maintained. Decision/completion/refund timestamps remain nullable until relevant events.

Project lifecycle: Open → Assigned → InProgress → Submitted → Completed; Submitted may return to InProgress. Open may be cancelled; cancellation after assignment requires coordinated checks. Service-origin projects start Assigned. Synchronize project and assignment states and timestamps. Status CHECKs alone do not enforce transitions. Payment validation must serialize competing writes for the same assignment and cover updates as well as inserts. Outstanding balance, rating and commission are derived rather than stored.

## 8. Complete relational schema (authoritative attribute register)

Notation: PK = primary key; FK = foreign key; UQ = unique; ? = nullable. All unmarked attributes are required. Composite constraints appear beneath each relation. The attribute order and spelling below match Revision 4 exactly. The relationship register in step 4 supplies every FK target.

### 01. Role (3 attributes)

`Role(PK RoleID, UQ RoleName, Description ?)`

**Constraints:** RoleName unique; domain Freelancer, Client, Administrator, Manager. Four reference rows are sufficient.

### 02. UserAccount (13 attributes)

`UserAccount(PK UserID, FK RoleID, FirstName, LastName, UQ Email, PasswordHash, PhoneNumber ?, Country ?, ProfileImageURL ?, Status, CreatedAt, UpdatedAt, LastLoginAt ?)`

**Constraints:** Email unique and normalized; names nonblank; store password hash only. Status: Active, Suspended, Inactive. Default Active. Role must exist. Deactivate rather than delete. Email: Nonblank after trimming; normalize email; application validates format. PasswordHash: Nonblank after trimming; store encoded hash only. UpdatedAt: UpdatedAt >= CreatedAt; explicitly maintain on writes. LastLoginAt: NULL until first successful login; otherwise >= CreatedAt.

### 03. Freelancer (9 attributes)

`Freelancer(PK FreelancerID, FK UQ UserID, ProfessionalTitle ?, Biography ?, YearsOfExperience, PortfolioURL ?, IsAvailable, CreatedAt, UpdatedAt)`

**Constraints:** UserID unique; account must have Freelancer role. YearsOfExperience 0–80 (default 0); IsAvailable defaults true. UpdatedAt: UpdatedAt >= CreatedAt; explicitly maintain on writes.

### 04. Client (9 attributes)

`Client(PK ClientID, FK UQ UserID, ClientType, OrganizationName ?, Industry ?, WebsiteURL ?, Description ?, CreatedAt, UpdatedAt)`

**Constraints:** UserID unique; account must have Client role. ClientType Individual or Organization (default Individual); OrganizationName required and nonblank for Organization. OrganizationName: Nonblank and NOT NULL for Organization; optional for Individual. UpdatedAt: UpdatedAt >= CreatedAt; explicitly maintain on writes.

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

**Constraints:** PreviousStatus nullable only for initial history; both status fields use Project domain; previous and new differ for changes. Insert/update trigger records creation and actual changes; ordinary users cannot edit history. ChangedByUserID may be null for system/unattributed changes.

### 13. Proposal (10 attributes)

`Proposal(PK ProposalID, FK ProjectID, FK FreelancerID, CoverLetter, ProposedAmount, EstimatedDeliveryDays, Status, SubmittedAt, UpdatedAt, DecisionAt ?)`

**Constraints:** UQ (ProjectID, FreelancerID); UQ (ProposalID, ProjectID, FreelancerID) as composite FK target (redundant superkey, not a minimal candidate key). Filtered unique index on ProjectID where Status = Accepted. CoverLetter nonblank; ProposedAmount and EstimatedDeliveryDays > 0. Status Pending, Accepted, Rejected, Withdrawn (default Pending). Only open posted projects receive proposals; owner decides; acceptance rejects competing pending proposals atomically. DecisionAt: NULL iff Pending; NOT NULL for Accepted, Rejected, Withdrawn; DecisionAt >= SubmittedAt and DecisionAt <= UpdatedAt. UpdatedAt: UpdatedAt >= SubmittedAt; explicitly maintain on writes.

### 14. ServiceRequest (10 attributes)

`ServiceRequest(PK RequestID, FK ClientID, FK ServiceID, Requirements, RequestedAmount, RequestedDeliveryDays, Status, RequestedAt, UpdatedAt, DecisionAt ?)`

**Constraints:** Requirements nonblank; RequestedAmount and RequestedDeliveryDays > 0; snapshot terms. Status Pending, Accepted, Rejected, Cancelled (default Pending). Listing owner decides; acceptance creates project and assignment atomically. The new Project uses request ClientID, RequestedAmount as Budget, Requirements as Description, listing CategoryID and Title, ProjectType Service and Status Assigned. Capture one UTC creation timestamp and set Deadline to that timestamp plus RequestedDeliveryDays. Assignment uses the listing owner and agreed request terms; acceptance, project and assignment writes commit or roll back together. DecisionAt: NULL iff Pending; NOT NULL for Accepted, Rejected, Cancelled; DecisionAt >= RequestedAt and DecisionAt <= UpdatedAt. UpdatedAt: UpdatedAt >= RequestedAt; explicitly maintain on writes.

### 15. Assignment (11 attributes)

`Assignment(PK AssignmentID, FK UQ ProjectID, FK FreelancerID, FK ProposalID ?, FK RequestID ?, AgreedAmount, AssignedAt, DueAt, CompletedAt ?, Status, UpdatedAt)`

**Constraints:** ProjectID unique. Filtered unique indexes on ProposalID and RequestID individually where non-null. Exactly one origin non-null (XOR CHECK). Composite FK (ProposalID, ProjectID, FreelancerID) → Proposal (ProposalID, ProjectID, FreelancerID). AgreedAmount > 0; DueAt > AssignedAt. Status Active, Completed, Cancelled (default Active). CompletedAt required on completion. Origin accepted, participants and project type consistent; enforce transactionally. CompletedAt: NOT NULL iff Completed; NULL for Active or Cancelled; CompletedAt >= AssignedAt and CompletedAt <= UpdatedAt. UpdatedAt: UpdatedAt >= AssignedAt; explicitly maintain on writes.

### 16. Payment (10 attributes)

`Payment(PK PaymentID, FK AssignmentID, UQ TransactionReference, Amount, PaymentMethod, Status, CreatedAt, PaidAt ?, RefundedAt ?, UpdatedAt)`

**Constraints:** TransactionReference unique; Amount > 0. Status Pending, Completed, Failed, Cancelled, Refunded (default Pending). Approved PaymentMethod domain Card, BankTransfer, DigitalWallet. PaidAt required for completed/refunded; RefundedAt required for refunded; refund not before payment. Full refunds only. Sum of completed payments ≤ AgreedAmount, enforced with concurrency-safe transaction; exclude refunded from net paid. USD simulated payments; no card secrets. Derived commission (A11): Commission is calculated per payment as ROUND(Amount * 0.10, 2), using exact decimal arithmetic; sum the rounded fees for Completed rows. Historical revenue recognizes the same rounded fee at PaidAt for Completed and Refunded rows and reverses it at RefundedAt. Do not subtract refunded rows twice. Aggregate using a widened decimal type. No fee column is stored. PaidAt: NOT NULL for Completed or Refunded; NULL for Pending, Failed, Cancelled; PaidAt >= CreatedAt and PaidAt <= UpdatedAt. RefundedAt: NOT NULL iff Refunded; NULL for Pending, Completed, Failed, Cancelled; RefundedAt >= PaidAt and RefundedAt <= UpdatedAt. TransactionReference: Nonblank after trimming; unique value. UpdatedAt: UpdatedAt >= CreatedAt; explicitly maintain on writes.

### 17. Review (7 attributes)

`Review(PK ReviewID, FK AssignmentID, FK ReviewerUserID, Rating, Comment ?, CreatedAt, UpdatedAt)`

**Constraints:** UQ (AssignmentID, ReviewerUserID); Rating 1–5. Completed assignment only; reviewer must be one of its two participants, giving maximum two reviews. Reviewee derived as other participant, not stored. UpdatedAt: UpdatedAt >= CreatedAt; explicitly maintain on writes.

### 18. Dispute (11 attributes)

`Dispute(PK DisputeID, FK AssignmentID, FK RaisedByUserID, FK HandledByUserID ?, Subject, Description, Status, ResolutionNotes ?, CreatedAt, UpdatedAt, ResolvedAt ?)`

**Constraints:** Subject and Description nonblank. Status Open, UnderReview, Resolved, Rejected (default Open). RaisedByUserID must be assignment participant; optional handler must be administrator. Terminal status requires resolution notes and ResolvedAt. ResolvedAt: NOT NULL for Resolved or Rejected; NULL for Open or UnderReview; ResolvedAt >= CreatedAt and ResolvedAt <= UpdatedAt. ResolutionNotes: Nonblank and NOT NULL for Resolved or Rejected; optional otherwise. UpdatedAt: UpdatedAt >= CreatedAt; explicitly maintain on writes.

## 9. Validation against Revision 4

| Check | Result |
|---|---|
| Entity names and count | PASS — 18 |
| Attribute names, order, key and nullable tags | PASS — 149, exact match to diagram and generator |
| Relationship endpoints and crow’s-foot markers | PASS — 29, exact match |
| FK register child columns | PASS — all listed columns exist and carry FK tags |
| RevieweeUserID | Absent as approved |
| Composite and filtered uniqueness | Documented from Revision 4 |
| SQL enforcement / 3NF | Not yet tested or proven |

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

### Review gates before implementation

- Payment methods and per-payment commission rounding confirmed; see data_dictionary.xlsx for proposed implementation details.
- See normalization.md for candidate keys, conditional dependencies and the controlled redundancy assessment. Architecture retained; SQL enforcement remains untested.
- Timestamp conditions are synchronized with the dictionary; lifecycle, role changes and history attribution require SQL implementation and testing.
- Repository snapshot README does not list SQL filenames; use agreed names below and reconcile with current local README. The snapshot also describes multi-package gigs, while Revision 4 specifies single-price services; Flask integration must reconcile this.
- Review academic AI-use rules and declare assistance as required.

### Planned repository files

Save this draft as `docs/relational_schema.md`. Companion: `docs/normalization.md`. Next: `docs/data_dictionary.xlsx`. After approval only: `database/ddl_create_tables.sql`, `database/dml_sample_data.sql`, `database/triggers_functions.sql`, `database/views_procedures.sql`, `database/full_database_script.sql`.

**No database architecture changes or SQL implementation performed.**

### Dictionary review note
Revision 4 and the mapping mark Role.Description nullable, consistent with the preliminary attribute discussion. Data types and lengths are carried forward from the design discussion, not encoded in the EER.

### Final audit clarification

All conditional timestamp checks must explicitly test IS NULL / IS NOT NULL; SQL Server CHECK permits UNKNOWN. Use the same UTC timestamp for related writes. The dictionary is authoritative for physical types and defaults; these are not specified by the logical diagram. No SQL has been executed. Protect payment and origin terms against inconsistent later edits.
