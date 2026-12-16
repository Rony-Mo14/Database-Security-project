## Security Module (Member 4)

### Execution Order

Run after `academic_03_permissions.sql`:

1. `security_01_mls.sql`
2. `security_04_inference.sql`
3. `academic_04_tests.sql`
4. `security_02_tests.sql`
5. `security_03_rbac_matrix_tests.sql`
6. `security_05_tests.sql`

Expected test counts:
- `academic_04_tests.sql`: Failed = 0
- `security_02_tests.sql`: Total = 20
- `security_03_rbac_matrix_tests.sql`: Total = 66
- `security_05_tests.sql`: Total = 23

These are expected results, not a confirmation that every test has passed.

Without `security_01_mls.sql`, the academic procedures cannot find `usp_MLS_AssertRead` and `usp_MLS_AssertWrite`.

### For the Team

**Member 3**
- Use the updated `academic_02_procedures.sql`.
- Keep the MLS checks immediately after `usp_CheckAccess`.

**Member 1**
- `INSERT.sql` currently creates `ta_ali` with Clearance 2.
- Coordinate the TA clearance policy and update the initial value to 3 if the team confirms TA = 3.

**Member 2**
- `fn_RoleMinClearance` currently returns 2 for TA.
- This should be aligned with the agreed TA clearance policy.

**Member 5**
- Handle the GUI messages for MLS and Inference errors.
- MLS errors:
  - 50030: No Read Up
  - 50031: No Write Down
  - 50032: Invalid MLS input validation
  - 50033: Missing or invalid object classification
  - 50034: Invalid write validation input
  - 50035: Missing or invalid write object classification

### Security Decisions

- MLS levels: 1 = U, 2 = C, 3 = S, 4 = TS.
- User clearance is retrieved from `USERS.ClearanceLevel`.
- Object classification is retrieved from `DATA_CLASSIFICATION`.
- Missing or invalid object classifications are rejected.
- Student own-grade and own-attendance access must follow the agreed exception policy and be consistent with the project Security Matrix.
- TA clearance is intended to be 3, subject to alignment with Member 2's role-clearance configuration.
- Admin is treated as a trusted subject for writes in the current MLS implementation. This exception should be documented in the security policy.
- Inference Control requires a minimum group size of 3.
- TA course scope must be enforced when accessing assigned-course student data.

### Known Limitations / Follow-up

- `fn_RoleMinClearance` currently returns 2 for TA. New TAs may therefore be unable to read Secret attendance until the clearance policy is aligned.
- The current `security_01_mls.sql` does not automatically update `ta_ali` to Clearance 3.
- The current MLS procedures reject missing classifications; they do not automatically assign unknown objects to level 4.

### Testing Notes

- Avoid `INSERT ... EXEC` when testing denied operations if the test expects an audit record; transaction behavior may roll back the audit entry.
- `security_02_tests.sql` temporarily changes the clearance of `dr_mohamed` and `ta_ali`. If execution is interrupted, verify and restore their original values.
- `security_05_tests.sql` uses temporary course 9901 and temporary users; verify cleanup after execution.