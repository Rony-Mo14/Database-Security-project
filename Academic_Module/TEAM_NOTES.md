# Academic Module (Member 3) - Notes for the team

**Status:** Academic Module is done and tested on my machine: **136 / 136 tests pass** (`academic_04_tests.sql`).
Branch: `Feature-Academic`, folder `Academic_Module/`.

## How to run it (everyone)
Run Member 1 and Member 2 files first (`tables`, `INSERT`, `create_login_LOCAL`, `setup`, `procedures`, `roles_permissions`), then mine:

1. `academic_01_setup.sql`
2. `academic_02_procedures.sql`
3. `academic_03_permissions.sql`
4. `academic_04_tests.sql` (result must be `Failed = 0`)

Rules:
- File 1 needs a **database master key**. If you do not have one, type a password in `@MasterPwd` on your own machine, run it, then **empty the line again**. Never commit a password.
- The key and certificate live on each SQL Server, not in the repo. **Every teammate runs file 1 on their own machine.**
- Every procedure takes `@SessionToken` first (from `usp_Login`).

---

## Member 1 - Database Design

**Bug in `INSERT.sql`:** it inserts 20 rows into `ENROLLMENT`, and a few lines later runs `DELETE FROM ENROLLMENT;`. After a normal install the table is empty, so nothing can be tested (students cannot see courses, attendance and grades fail).

**Please:** remove the `DELETE FROM ENROLLMENT;` line (about line 170).

My `academic_01_setup.sql` re-inserts the 20 enrollments only if the table is empty, so it is safe either way.

---

## Member 2 - Authentication and RBAC

Your work runs fine here. Notes about how mine connects to it:

1. **New permission codes.** `academic_01_setup.sql` adds these to `ROLE_PERMISSION`:
   `MANAGE_COURSES`, `VIEW_COURSE_DETAILS`, `MANAGE_STUDENTS`, `MANAGE_INSTRUCTORS`, `VIEW_INSTRUCTORS`, `MANAGE_ENROLLMENT`, `MANAGE_ASSIGNMENTS`, `PUBLISH_GRADES`.
   I also gave `VIEW_ASSIGNED_STUDENTS` to Admin and Instructor (TA already had it).
2. **GRANT / DENY.** My GRANT and DENY EXECUTE are in `academic_03_permissions.sql`, so your `roles_permissions.sql` is untouched. Same pattern as yours.
3. **Please fix in `usp_Admin_CreateUser`:** it does not link the role to the profile.
   - A `Student` user created without a valid `StudentID` makes my student procedures fail with error 50023 ("no student profile linked").
   - Same for an `Instructor` without `InstructorID`.
   - Suggestion: when Role = Student, require an existing `StudentID`; when Role = Instructor, require an existing `InstructorID`.
4. **Role requests:** approving Student -> Instructor changes the role, but there is no `INSTRUCTOR` row linked to the user. Decide how the Admin links one (my `usp_Instructor_Create` creates the row; `usp_Admin_CreateUser` links it).
5. My error numbers are **50020-50026** (yours are 50001-50010), so they do not clash.
6. Small things: the README calls the login file `00_create_srms_app_login.sql` but the file is `create_login_LOCAL.sql`. All sample accounts use `Pass123!`, including `admin` - change it before the demo.

---

## Member 4 - Security Module

My procedures **store** the classification, but they **do not filter by clearance**. That part is yours.

What I do:
- New grades and attendance rows get `ClassificationLevel` from `DATA_CLASSIFICATION` (GRADES = 3, ATTENDANCE = 3).
- Access control today is RBAC + course scope (an instructor or TA only sees courses they are assigned to; a student only sees their own data). Everything is logged to `AUDIT_LOG`.
- Phone and clearance level are shown to Admin only.

**Decision needed:** with the sample data, a strict "no read up" rule breaks normal use. Students and TAs have clearance 2, but grades and attendance are classified 3, so a student could not see their own published grades and a TA could not see attendance. You need to decide the rule (for example an exception for "own data", or different classification levels) and then apply it.

Where to hook in (all reads go through these):
- `usp_Grade_ListByCourse`, `usp_Grade_ListMine`
- `usp_Attendance_ListByCourse`, `usp_Attendance_Summary`, `usp_Attendance_ListMine`
- `usp_Student_Search`, `usp_Student_Get`

Suggestion: wrap them or filter in security views, so we do not rewrite my procedures.

Inference control ideas: `usp_Attendance_Summary` and `usp_Student_Search` return counts and percentages per course, which could leak information to a low-clearance user.

You can use `academic_04_tests.sql` as a base for your own security tests.

---

## Member 5 - GUI and Encryption

**Use `ACADEMIC_GUI_CONTRACT.md`.** It lists every procedure, its parameters, the columns it returns, which roles may call it, and the error numbers.

How to call:
- Connect only as `srms_app` (SQL authentication). Do not run direct `SELECT` / `INSERT` on tables, they are denied.
- `CommandType.StoredProcedure` with typed parameters (`SqlParameter`). Never build SQL strings.
- Get the token from `usp_Login`, keep it, and pass it as the first parameter to every call.
- Catch `SqlException` and read `.Number`. `50003` = session expired, go back to the login form. `50004` = not allowed for this role. Other numbers are in the contract.
- Hide buttons for roles that cannot use them, but the database enforces it anyway.

**Encryption (already done in the database):**
- I created the AES-256 key `SRMS_AES_Key` and certificate `SRMS_Cert`.
- Grades (`GradeValue_Enc`), phone (`Phone_Enc`) and `StudentID_Enc` are encrypted and decrypted **inside the procedures**. The GUI never sees the key or the ciphertext and does not need to call `EncryptByKey` / `DecryptByKey`.
- If you already created a different key or certificate name, tell me. We either use these names or I rename them in files 01 and 02 (find and replace).
- Every machine must run `academic_01_setup.sql` once, otherwise grade and phone procedures fail with error 50026.

Values:
- Grade: a number 0-100 (decimals allowed) or one letter `A B C D F P`.
- Attendance status: `1` = present, `0` = absent. Dates are `DATE`, no future dates.
- Grades are hidden from students until the instructor publishes them (`usp_Grade_Publish`).

Screens to procedures:

| Dashboard | Procedures |
|---|---|
| Guest | `usp_Course_ListPublic` |
| Student | `usp_Student_GetMyProfile`, `usp_Course_ListMine`, `usp_Course_GetDetails`, `usp_Attendance_ListMine`, `usp_Grade_ListMine`, `usp_Instructor_List` |
| TA | `usp_Course_ListMine`, `usp_Student_Search`, `usp_Enrollment_ListByCourse`, `usp_Attendance_Record`, `usp_Attendance_Update`, `usp_Attendance_ListByCourse`, `usp_Attendance_Summary` |
| Instructor | TA procedures + `usp_Student_Get`, `usp_Grade_Enter`, `usp_Grade_Update`, `usp_Grade_Delete`, `usp_Grade_Publish`, `usp_Grade_ListByCourse`, `usp_Attendance_Delete`, `usp_Instructor_GetMyProfile`, `usp_Instructor_UpdateMyProfile` |
| Admin | Everything, including the `Create` / `Update` / `Delete` procedures, `usp_Enrollment_Add`, `usp_Enrollment_Remove`, `usp_Teaching_Assign`, `usp_Teaching_Unassign` |

Sample accounts (password `Pass123!`): `admin`, `dr_mohamed`, `ta_ali`, `student1`, `guest1`.
