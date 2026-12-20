# Secure Student Records Management System (SRMS)

![SQL Server](https://img.shields.io/badge/Database-Microsoft%20SQL%20Server-1B4F8A?style=flat-square&logo=microsoftsqlserver)
![WPF](https://img.shields.io/badge/GUI-C%23%20%2F%20WPF%20(.NET)-2B6CB0?style=flat-square&logo=dotnet)
![Encryption](https://img.shields.io/badge/Encryption-AES--256%20%2B%20SHA2--512-1B4F8A?style=flat-square)
![Security Tests](https://img.shields.io/badge/SQL%20Security%20Tests-83%2F83%20Passed-2E7D32?style=flat-square)

**Helwan National University — Faculty of Computer Science & Information Technology**  
**Course:** Database Security — Term Project (Phase 2, Fall 2026)

> **Demo Video & Project Deliverables (Google Drive):**  
> [Open SRMS Demo Video & Full Project Folder on Google Drive](https://drive.google.com/drive/folders/1XLisdO9TY96Fk2lO1N7CDZMqkl2-_hZz?usp=sharing)

---

## Overview

The **Secure Student Records Management System (SRMS)** is a desktop application built with **C# / WPF (.NET)** and **Microsoft SQL Server (T-SQL)** that manages student profiles, courses, grades, attendance records, user accounts, and privilege-escalation requests under strict database security controls.

All GUI operations communicate with SQL Server through a dedicated low-privilege application login (`srms_app`, stored locally using Windows DPAPI) with direct table access explicitly denied (`DENY`), routing every operation through **dbo-owned Stored Procedures**.

### Implemented Security Models & Features

- **Access Control (RBAC):** 5 SQL Server roles (`srms_Admin`, `srms_Instructor`, `srms_TA`, `srms_Student`, `srms_Guest`), `GRANT`/`REVOKE`/`DENY`, stored-procedure authorization (`usp_CheckAccess`), and role-based GUI visibility.
- **Inference Control:** Query Set Size Control (`COUNT(DISTINCT StudentID) >= 3`), 0% and 100% aggregate suppression (`Error 50036`), and session-scoped restricted views (`vTA_Student`, `vStudent_Course`).
- **Multilevel Security (MLS — Bell–LaPadula):** 4 clearance tiers (Unclassified → Top Secret), 16 classification views, **No Read Up** (`Error 50030`), and **No Write Down (Bonus)** (`Error 50031`).
- **Flow Control:** Dynamic session `FlowLevel` tracking + 5 database downgrade-prevention triggers, plus **GUI Flow Restrictions (Bonus)** disabling copy, cut, paste, drag-and-drop, right-click menus, saving, printing, and exporting on classified panels.
- **Encryption at Rest (AES-256):** `EncryptByKey()` / `DecryptByKey()` protecting `StudentID_Enc`, `Phone_Enc`, `GradeValue_Enc`, `Username_Enc`, and salted SHA2-512 password hashes (`PasswordHash`).
- **Part B — Role Upgrade Request Workflow:** Controlled privilege escalation (`Student → TA`, `TA → Instructor`) saved as `Pending` in `ROLE_REQUESTS` until an Admin clicks **Approve** or **Deny**.

---

## Database Schema (ERD)

![SRMS Database Schema ERD](docs/screenshots/erd.png)

| Table | Classification | Purpose & Security Controls |
| :--- | :--- | :--- |
| `STUDENT` | Confidential (Level 2) | Student records; AES-256 encrypted `StudentID_Enc` and `Phone_Enc`; MLS `ClearanceLevel`. |
| `INSTRUCTOR` | Confidential (Level 2) | Instructor profiles and MLS `ClearanceLevel`. |
| `COURSE` | Unclassified (Level 1) | Course catalog; `PublicInfo` visible to Guests and all roles. |
| `GRADES` | Secret (Level 3) | AES-256 encrypted `StudentID_Enc` and `GradeValue_Enc`; `IsPublished` controls Student visibility. |
| `ATTENDANCE` | Secret (Level 3) | Course attendance records; unique per student/course/date. |
| `USERS` | Top Secret (Level 4) | AES-256 encrypted `Username_Enc` and salted SHA2-512 `PasswordHash`; lockout tracking. |
| `ENROLLMENT` & `TEACHING_ASSIGNMENT` | Confidential (Level 2) | Scopes students, instructors, and TAs to their courses. |
| `ROLE_REQUESTS` | Confidential (Level 2) | Part B role upgrade workflow (`Pending` / `Approved` / `Denied`) with transition `CHECK` constraint. |
| `ROLE_PERMISSION` & `SESSIONS` | System / Security | RBAC permission mapping, session tokens, timeouts, and dynamic `FlowLevel`. |
| `DATA_CLASSIFICATION` & `AUDIT_LOG` | Metadata / Secret (3) | Object security levels (1–4) and full audit trail of allowed and denied operations. |

---

## Role-Based Access Matrix

| Function / Data | Admin (Lvl 4) | Instructor (Lvl 3) | TA (Lvl 3) | Student (Lvl 2) | Guest (Lvl 1) |
| :--- | :---: | :---: | :---: | :---: | :---: |
| View own profile | Yes | Yes | Yes | Yes | No |
| Edit own profile | Yes | Yes | Yes | No | No |
| View grades | Yes | Yes | No | Published Only | No |
| Edit grades | Yes | Yes | No | No | No |
| View attendance | Yes | Yes | Yes | Own Only | No |
| Edit attendance | Yes | Yes | Yes | No | No |
| Manage users | Yes | No | No | No | No |
| View public course info | Yes | Yes | Yes | Yes | Yes |
| Request role upgrade (Part B) | No | No | Yes (→ Instructor) | Yes (→ TA) | No |
| Approve / Deny requests (Part B) | Yes | No | No | No | No |

---

## GUI Application Screenshots

### Admin Dashboard (Top Secret — Level 4)
![Admin Overview](docs/screenshots/admin_overview.png)
![Admin Attendance with Flow Control Banner](docs/screenshots/admin_attendance.png)

### Instructor Dashboard (Secret — Level 3)
*Includes the amber Flow Control protection banner disabling clipboard copy/paste, export, saving, and printing.*
![Instructor Grades](docs/screenshots/instructor_grades.png)
![Instructor Assigned Students](docs/screenshots/instructor_students.png)

### Teaching Assistant (TA) Dashboard (Secret — Level 3)
*Scoped to assigned courses only; Grades navigation tab is hidden per RBAC.*
![TA Attendance](docs/screenshots/ta_attendance.png)

### Student Dashboard (Confidential — Level 2)
![Student Overview](docs/screenshots/student_overview.png)
![Student Published Grades](docs/screenshots/student_grades.png)

### Guest Interface (Unclassified — Level 1)
*Restricted exclusively to public course information.*
![Guest Course Catalog](docs/screenshots/guest_courses.png)

---

## Part B — Role Upgrade Request Workflow

Students and TAs submit upgrade requests (`Pending`) without being able to self-promote. Admins review and click **Approve** (updating `USERS.Role` and `ClearanceLevel`) or **Deny** (leaving the role unchanged).

| Step | Screenshot |
| :--- | :--- |
| **1. Student submits Role Upgrade Request (`Student → TA` only)** | ![Student Role Upgrade Request](docs/screenshots/student_role_upgrade.png) |
| **2. Admin reviews Pending Role Requests (`Approve` / `Deny`)** | ![Admin Pending Role Requests](docs/screenshots/admin_role_requests.png) |
| **3. Post-approval verification (`student1` promoted to `TA`, Secret Level 3, Edit Profile unlocked)** | ![Student Upgraded to TA](docs/screenshots/student_upgraded_ta.png) |

---

## Database Security Verification (SSMS)

### AES-256 Encryption at Rest (`GRADES` & `USERS`)
![AES-256 Encryption Verification](docs/screenshots/ssms_encryption.png)

### Automated Security Test Suites (83 / 83 Passed — 0 Failed)
- **Multilevel Security (`security_02_tests.sql`) — 23 / 23 Passed:**
  ![MLS Tests Passed](docs/screenshots/ssms_mls_tests.png)
- **Inference Control (`security_05_tests.sql`) — 28 / 28 Passed:**
  ![Inference Control Tests Passed](docs/screenshots/ssms_inference_tests.png)
- **Flow Control (`security_07_flow_tests.sql`) — 32 / 32 Passed:**
  ![Flow Control Tests Passed](docs/screenshots/ssms_flow_tests.png)

---

## Installation & Setup

### 1. Database Setup (Microsoft SQL Server / SSMS)
1. Enable **SQL Server and Windows Authentication mode** (Mixed Mode) in SSMS Server Properties and restart SQL Server.
2. Execute the 13 canonical scripts in order as `sysadmin`:
   1. `Database/tables.sql`
   2. `Database/00_encryption_keys.sql` *(replace `@DmkPassword` placeholder with a local secret first)*
   3. `Database/INSERT.sql`
   4. `Auth_RBAC/setup.sql`
   5. `Auth_RBAC/procedures.sql`
   6. `Academic_Module/academic_01_setup.sql`
   7. `Academic_Module/academic_02_procedures.sql`
   8. `Auth_RBAC/create_login_LOCAL.sql` *(set a local password in `@pwd` for `srms_app`)*
   9. `Auth_RBAC/roles_permissions.sql`
   10. `Academic_Module/academic_03_permissions.sql`
   11. `Security_Module/security_01_mls.sql`
   12. `Security_Module/security_04_inference.sql`
   13. `Security_Module/security_06_flow_control.sql`

> **Restoring `.bak` on a different SQL Server instance:** Re-encrypt the Database Master Key with the new server's Service Master Key:
> ```sql
> USE SRMS_DB;
> OPEN MASTER KEY DECRYPTION BY PASSWORD = N'<DMK_Password>';
> ALTER MASTER KEY ADD ENCRYPTION BY SERVICE MASTER KEY;
> CLOSE MASTER KEY;
> ```

### 2. Running the Desktop GUI
1. Open `GUI/SRMS.sln` in **Visual Studio 2022** (with `.NET desktop development` workload).
2. Set `SRMS` as the Startup Project and press **F5**.
3. On first launch, configure the SQL Server instance name, database (`SRMS_DB`), login (`srms_app`), and your local `srms_app` password (stored encrypted via Windows DPAPI).

### Demo Accounts

| Role | Username | Password | Clearance Level |
| :--- | :--- | :---: | :--- |
| Admin | `admin` | `Pass123!` | Top Secret (Level 4) |
| Instructor | `dr_mohamed` | `Pass123!` | Secret (Level 3) |
| TA | `ta_ali` | `Pass123!` | Secret (Level 3) |
| Student | `student1` | `Pass123!` | Confidential (Level 2) |
| Guest | `guest1` | `Pass123!` | Unclassified (Level 1) |

---

## Team Members

| # | Name | Student ID |
| :-: | :--- | :---: |
| 1 | Rawan Mohamed Abdel Fattah | `931240135` |
| 2 | Basmala Samy Zaky | `931240082` |
| 3 | Moatasem Mohamed Osman | `931260091` |
| 4 | Esraa Safwat Mohamed | `931240031` |
| 5 | Jowiria Hassan Abdelrahman | `931240102` |


