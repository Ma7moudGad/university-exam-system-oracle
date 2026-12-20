-- ============================================================
-- Module 05: Grade Calculation (Feature 3) + GPA (Feature 10A)
-- Run this file as the authorized user (the one allowed by the
-- Feature 10B trigger), connected to the same schema as the tables.
-- ============================================================
CONNECT exam_manager/manager123@localhost:1521/XEPDB1;
SET SERVEROUTPUT ON;

-- ------------------------------------------------------------
-- Feature 3: calc_grade
-- Takes an ExamResults.id, validates the score, computes the
-- letter grade and Pass/Fail status, updates the row and
-- returns the letter grade.
-- ------------------------------------------------------------
CREATE OR REPLACE FUNCTION calc_grade (
    p_result_id IN ExamResults.id%TYPE
) RETURN VARCHAR2
IS
    v_score  ExamResults.exam_score%TYPE;
    v_grade  VARCHAR2(1);
    v_status VARCHAR2(4);
BEGIN
    -- read the score (NO_DATA_FOUND is handled below if the id does not exist)
    SELECT exam_score
      INTO v_score
      FROM ExamResults
     WHERE id = p_result_id;

    -- the score must exist and be between 0 and 100
    IF v_score IS NULL OR v_score < 0 OR v_score > 100 THEN
        RAISE_APPLICATION_ERROR(-20001,
            'Invalid exam_score (' || NVL(TO_CHAR(v_score), 'NULL') ||
            '). It must be between 0 and 100.');
    END IF;

    -- score -> letter grade (lower bounds are inclusive: 90 is A, 60 is D)
    IF    v_score >= 90 THEN v_grade := 'A';
    ELSIF v_score >= 80 THEN v_grade := 'B';
    ELSIF v_score >= 70 THEN v_grade := 'C';
    ELSIF v_score >= 60 THEN v_grade := 'D';
    ELSE                     v_grade := 'F';
    END IF;

    -- letter grade -> status (A to D pass, F fails)
    IF v_grade = 'F' THEN
        v_status := 'Fail';
    ELSE
        v_status := 'Pass';
    END IF;

    -- this UPDATE fires the F10B trigger, so the caller must be authorized
    UPDATE ExamResults
       SET grade  = v_grade,
           status = v_status
     WHERE id = p_result_id;

    RETURN v_grade;

EXCEPTION
    WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20002,
            'No ExamResults row found with id = ' || p_result_id);
END calc_grade;
/

-- ------------------------------------------------------------
-- Feature 10A: calc_gpa
-- Credit-hour-weighted GPA:
--   SUM(grade_points * credit_hours) / SUM(credit_hours)
-- Returns NULL if the student has no recorded results,
-- which avoids ORA-01476 (divide by zero).
-- ------------------------------------------------------------
CREATE OR REPLACE FUNCTION calc_gpa (
    p_student_id IN Students.id%TYPE
) RETURN NUMBER
IS
    v_total_points  NUMBER;
    v_total_credits NUMBER;
BEGIN
    -- ExamResults -> Register (student) -> Courses (credit hours)
    -- An aggregate query without GROUP BY always returns one row,
    -- so with no results both sums are NULL (no NO_DATA_FOUND).
    SELECT SUM(CASE er.grade
                   WHEN 'A' THEN 4.0
                   WHEN 'B' THEN 3.0
                   WHEN 'C' THEN 2.0
                   WHEN 'D' THEN 1.0
                   ELSE 0.0
               END * c.credit_hours),
           SUM(c.credit_hours)
      INTO v_total_points, v_total_credits
      FROM ExamResults er
      JOIN Register r ON r.id = er.registration_id
      JOIN Courses  c ON c.id = r.course_id
     WHERE r.student_id = p_student_id
       AND er.grade IS NOT NULL;

    -- guard against dividing by zero
    IF v_total_credits IS NULL OR v_total_credits = 0 THEN
        RETURN NULL;
    END IF;

    RETURN ROUND(v_total_points / v_total_credits, 2);
END calc_gpa;
/

-- ============================================================
-- TESTS
-- Each block picks an existing ExamResults row by itself, so no ids
-- need to be edited. Every block ends with ROLLBACK so the data stays
-- unchanged. Run them as the authorized user.
-- ============================================================

-- Test 1 (positive): score 85 -> B / Pass
DECLARE
    v_id    ExamResults.id%TYPE;
    v_grade VARCHAR2(1);
    v_stat  ExamResults.status%TYPE;
BEGIN
    SELECT MIN(id) INTO v_id FROM ExamResults;
    IF v_id IS NULL THEN
        DBMS_OUTPUT.PUT_LINE('No rows in ExamResults - load the seed data first');
        RETURN;
    END IF;

    UPDATE ExamResults SET exam_score = 85 WHERE id = v_id;
    v_grade := calc_grade(v_id);
    SELECT status INTO v_stat FROM ExamResults WHERE id = v_id;
    DBMS_OUTPUT.PUT_LINE('Test 1 | Score 85 -> grade=' || v_grade || ', status=' || v_stat);
    ROLLBACK;
END;
/

-- Test 2 (boundaries): 90 -> A, 60 -> D/Pass, 59 -> F/Fail
DECLARE
    v_id    ExamResults.id%TYPE;
    v_grade VARCHAR2(1);
    v_stat  ExamResults.status%TYPE;
BEGIN
    SELECT MIN(id) INTO v_id FROM ExamResults;
    IF v_id IS NULL THEN
        DBMS_OUTPUT.PUT_LINE('No rows in ExamResults - load the seed data first');
        RETURN;
    END IF;

    FOR v_test_score IN (SELECT 90 AS s FROM dual UNION ALL
                         SELECT 60 FROM dual UNION ALL
                         SELECT 59 FROM dual) LOOP
        UPDATE ExamResults SET exam_score = v_test_score.s WHERE id = v_id;
        v_grade := calc_grade(v_id);
        SELECT status INTO v_stat FROM ExamResults WHERE id = v_id;
        DBMS_OUTPUT.PUT_LINE('Test 2 | Score ' || v_test_score.s ||
                             ' -> grade=' || v_grade || ', status=' || v_stat);
    END LOOP;
    ROLLBACK;
END;
/

-- Test 3 (negative): score 105 -> error, no update
-- (if the table has a CHECK constraint on exam_score, the error may come
--  from the constraint itself, which is also fine)
DECLARE
    v_id    ExamResults.id%TYPE;
    v_grade VARCHAR2(1);
BEGIN
    SELECT MIN(id) INTO v_id FROM ExamResults;
    IF v_id IS NULL THEN
        DBMS_OUTPUT.PUT_LINE('No rows in ExamResults - load the seed data first');
        RETURN;
    END IF;

    UPDATE ExamResults SET exam_score = 105 WHERE id = v_id;
    v_grade := calc_grade(v_id);
    DBMS_OUTPUT.PUT_LINE('Test 3 | ERROR: this line should not be reached');
    ROLLBACK;
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('Test 3 | Expected error: ' || SQLERRM);
        ROLLBACK;
END;
/

-- Test 4 (negative): id that does not exist
DECLARE
    v_grade VARCHAR2(1);
BEGIN
    v_grade := calc_grade(-1);
    DBMS_OUTPUT.PUT_LINE('Test 4 | ERROR: this line should not be reached');
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('Test 4 | Expected error: ' || SQLERRM);
END;
/

-- Test 5: GPA for a student that has graded results
-- Hand check example: A (3 credits) + B (4 credits) + F (2 credits)
-- -> (4*3 + 3*4 + 0*2) / 9 = 2.67
-- Compare the printed value with your own manual calculation.
DECLARE
    v_sid Students.id%TYPE;
BEGIN
    SELECT MIN(r.student_id)
      INTO v_sid
      FROM ExamResults er
      JOIN Register r ON r.id = er.registration_id
     WHERE er.grade IS NOT NULL;

    IF v_sid IS NULL THEN
        DBMS_OUTPUT.PUT_LINE('Test 5 | No graded results yet - run calc_grade on some rows first');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Test 5 | Student ' || v_sid ||
                             ' GPA = ' || calc_gpa(v_sid));
    END IF;
END;
/

-- Test 6: GPA for student 1005 (exists with 0 results) and missing student -1 -> NULL, no divide by zero
SELECT calc_gpa(1005) AS gpa_no_results,
       calc_gpa(-1)   AS gpa_missing_student
FROM dual;

-- Test 7: authorization check (F3 works as exam_manager, blocked for unauthorized user1)
GRANT EXECUTE ON calc_grade TO user1;

CONNECT user1/user123@localhost:1521/XEPDB1;
SET SERVEROUTPUT ON;
DECLARE
    v_g VARCHAR2(1);
BEGIN
    v_g := exam_manager.calc_grade(9);
    DBMS_OUTPUT.PUT_LINE('Unexpected success: ' || v_g);
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('Test 7 | Expected auth block for user1: ' || SQLERRM);
END;
/

CONNECT exam_manager/manager123@localhost:1521/XEPDB1;
REVOKE EXECUTE ON calc_grade FROM user1;