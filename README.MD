# AI Projects and Services Freelancing Platform

A centralized database and web application designed to connect clients and organizations with freelancers specializing in Artificial Intelligence domains—including Machine Learning, Deep Learning, Natural Language Processing, Computer Vision, Generative AI, and Data Analytics.

---

## Academic Context

* **Institution:** NSBM Green University — Faculty of Computing
* **Batch:** 26.1
* **Module:** PUSL2019 — Information Management & Retrieval (IMR)
* **Assessment:** Coursework 1 (C1) — Group Project
* **Group Number:** Group 74

---

## Project Overview

The **AI Projects and Services Freelancing Platform** streamlines the lifecycle of AI-related freelance engagements. Clients can publish projects and service requirements, evaluate proposals, assign freelancers, process payments, and submit reviews. Freelancers can showcase verified AI skills, offer specialized services, bid on open projects, and manage ongoing deliverables.

### Key User Roles
* **Freelancers:** Build profiles, register AI skills/services, submit proposals, manage active assignments, track payments, and review clients.
* **Clients / Organizations:** Post AI projects, define technical requirements, review bids, hire freelancers, execute payments, and rate freelancers.
* **Administrative Staff:** Moderate user accounts, maintain AI skill/service taxonomies, oversee platform activity, and resolve disputes.
* **Managers / Decision Makers:** Monitor platform metrics and generate analytical reports on projects, services, and revenue trends.

---

## Core System Features & Database Architecture

* **Entity Management:** Full CRUD support for Freelancers, Clients/Organizations, AI Skills, AI Services, Projects, Proposals, Assignments, Payments, and Reviews.
* **Normalized Schema:** Relational database modeled via ER/EER diagrams and normalized up to **Third Normal Form (3NF)**.
* **Advanced Database Objects:**
  * **Triggers:** Automated project status transitions upon freelancer assignment and automatic balance/status updates upon payment recording.
  * **User-Defined Functions (UDFs):** Dynamic fee calculations and aggregated freelancer rating computations.
  * **Views:** Pre-aggregated summaries for freelancer projects, client engagements, payment histories, and AI service analytics.
  * **Stored Procedures:** Encapsulated workflows for project registration, skill-based freelancer matching, and revenue reporting.

---

## Repository Structure

```text
AI-Projects-and-Services-Freelancing-Platform/
├── database/
│   ├── ddl_create_tables.sql       # Schema definitions, PK/FK constraints
│   ├── dml_sample_data.sql         # Meaningful sample records (10+ per table)
│   ├── triggers_functions.sql      # Triggers and User-Defined Functions (UDFs)
│   ├── views_procedures.sql        # Views and Stored Procedures
│   └── full_database_script.sql    # Complete consolidated SQL script
├── src/                            # Web application source code
├── docs/                           # ER/EER diagrams, Relational Mapping, Data Dictionary
└── README.md
