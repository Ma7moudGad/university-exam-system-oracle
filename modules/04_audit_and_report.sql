CONNECT exam_manager/manager123@localhost:1521/XEPDB1;

-- Feature 5: audit triggers on Register


CREATE OR REPLACE TRIGGER trg_register_audit_ins
BEFORE INSERT ON Register
FOR EACH ROW
BEGIN
    INSERT INTO AuditTrail (table_name, operation, old_data, new_data)
    VALUES ('Register', 'INSERT', NULL,
            'id=' || :NEW.id || ', student_id=' || :NEW.student_id ||
            ', course_id=' || :NEW.course_id);
END;
/

CREATE OR REPLACE TRIGGER trg_register_audit_del
BEFORE DELETE ON Register
FOR EACH ROW
BEGIN
    INSERT INTO AuditTrail (table_name, operation, old_data, new_data)
    VALUES ('Register', 'DELETE',
            'id=' || :OLD.id || ', student_id=' || :OLD.student_id ||
            ', course_id=' || :OLD.course_id,
            NULL);
END;
/

-- Feature 6: course performance report


CREATE OR REPLACE PROCEDURE course_performance_report (p_course_id IN NUMBER) IS
    CURSOR c_students IS
        SELECT r.student_id, er.grade, er.status
        FROM   Register r
        LEFT JOIN ExamResults er ON er.registration_id = r.id
        WHERE  r.course_id = p_course_id
        ORDER BY r.student_id;

    v_total   NUMBER := 0;
    v_pass    NUMBER := 0;
    v_fail    NUMBER := 0;
    v_pending NUMBER := 0;
BEGIN
    DBMS_OUTPUT.PUT_LINE('Report for course ' || p_course_id);

    FOR rec IN c_students LOOP
        v_total := v_total + 1;

        IF rec.grade IS NULL THEN
            v_pending := v_pending + 1;
            DBMS_OUTPUT.PUT_LINE('Student ' || rec.student_id || ' - Pending');
        ELSE
            IF rec.status = 'Pass' THEN
                v_pass := v_pass + 1;
            ELSE
                v_fail := v_fail + 1;
            END IF;
            DBMS_OUTPUT.PUT_LINE('Student ' || rec.student_id || ' - Grade: ' || rec.grade);
        END IF;
    END LOOP;

    IF v_total = 0 THEN
        DBMS_OUTPUT.PUT_LINE('No students are registered in this course.');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Passed: ' || v_pass);
        DBMS_OUTPUT.PUT_LINE('Failed: ' || v_fail);
        DBMS_OUTPUT.PUT_LINE('Pending (not graded): ' || v_pending);
    END IF;
END;
/

