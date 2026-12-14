# Academic Module (Member 3)

Student, Instructor, Course, Enrollment, Attendance and Grades as T-SQL stored procedures
(35 public `usp_*` procedures + 1 internal helper). Built on Member 2's `usp_CheckAccess` / session model.

## Run order (SSMS, sysadmin, database SRMS_DB) - AFTER Member 2's files 1-6
| # | File | Expected |
|---|------|----------|
| 1 | `academic_01_setup.sql` | permission codes added, AES key + certificate created, `LegacyGradesLeft_ShouldBe0` = 0, Enrollments = 20 |
| 2 | `academic_02_procedures.sql` | 2 helper functions, 1 helper procedure and 35 public procedures created, no red errors |
| 3 | `academic_03_permissions.sql` | GRANT/DENY done, result grid lists the rights |
| 4 | `academic_04_tests.sql` | last grid: `Failed = 0` |
| 5 | `Procedures_Verification.sql` (Member 2) | 0 dynamic-SQL matches |

Step 1 needs a database master key. If none exists, type a password in `@MasterPwd` locally,
run, then put the line back to empty before committing (same rule as `srms_app`).

## Design in 6 lines
- Every procedure: `usp_CheckAccess` first, no dynamic SQL, errors 50020-50026 (see contract).
- Scope: Instructor/TA act only on courses in `TEACHING_ASSIGNMENT`; Student only on own enrollments/own published grades; Admin everything.
- Grades and phone numbers are AES-256 (`SRMS_AES_Key` / `SRMS_Cert`); procedures that decrypt use `WITH EXECUTE AS OWNER`.
- Grades are unpublished until `usp_Grade_Publish`; a student only ever sees own published grades.
- New rows get `ClassificationLevel` from `DATA_CLASSIFICATION` (GRADES=3, ATTENDANCE=3).
- Every create/update/delete and every scope denial is written to `AUDIT_LOG`.

## Open items for the team
1. **Member 1:** `INSERT.sql` runs `DELETE FROM ENROLLMENT` right after inserting 20 rows, so enrollment ends up empty. Step 1 re-seeds it; please remove that line.
2. **Member 4:** the procedures store `ClassificationLevel` but do not filter by clearance. With the sample data a strict no-read-up rule would hide everything from TAs (clearance 2 vs attendance 3) and from students (2 vs grades 3). Decide the rule, then filter in views or wrap these procedures.
3. **Member 5:** use `ACADEMIC_GUI_CONTRACT.md`. If you already created a key/certificate with other names, tell me or rename `SRMS_AES_Key` / `SRMS_Cert` in files 1-2.
4. **Member 2:** new permission codes (MANAGE_COURSES, VIEW_COURSE_DETAILS, MANAGE_STUDENTS, MANAGE_INSTRUCTORS, VIEW_INSTRUCTORS, MANAGE_ENROLLMENT, MANAGE_ASSIGNMENTS, PUBLISH_GRADES) are inserted by file 1; VIEW_ASSIGNED_STUDENTS was extended to Admin and Instructor. File 3 holds my GRANT/DENY so `roles_permissions.sql` stays untouched.
