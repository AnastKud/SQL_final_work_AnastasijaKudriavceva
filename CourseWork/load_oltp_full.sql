DROP FUNCTION IF EXISTS show_table_count(TEXT);

CREATE OR REPLACE FUNCTION show_table_count(p_table TEXT) RETURNS VOID AS $$
DECLARE
    cnt INTEGER;
BEGIN
    EXECUTE format('SELECT COUNT(*) FROM %I', p_table) INTO cnt;
    RAISE NOTICE 'Table %: % rows', p_table, cnt;
EXCEPTION
    WHEN undefined_table THEN
        RAISE NOTICE 'Table %: does not exist yet', p_table;
END;
$$ LANGUAGE plpgsql;

DO $$
DECLARE 
    base_path TEXT := 'C:\CourseWork\data\'; 
BEGIN
    RAISE NOTICE '=== OLTP Data Loading Started ===';
    RAISE NOTICE 'Data path: %', base_path;

    -- 1. Departments
    RAISE NOTICE '=== Loading Departments ===';
    CREATE TEMP TABLE IF NOT EXISTS temp_depts (DepartmentName VARCHAR(100), ManagerID INT, Location VARCHAR(100));
    EXECUTE format('COPY temp_depts FROM ''%sdepartments.csv'' DELIMITER '','' CSV HEADER', base_path);
    INSERT INTO Departments (DepartmentName, ManagerID, Location)
    SELECT DepartmentName, ManagerID, Location FROM temp_depts
    WHERE NOT EXISTS (SELECT 1 FROM Departments d WHERE d.DepartmentName = temp_depts.DepartmentName);
    DROP TABLE IF EXISTS temp_depts;
    PERFORM show_table_count('Departments');

    -- 2. Positions
    RAISE NOTICE '=== Loading Positions ===';
    CREATE TEMP TABLE IF NOT EXISTS temp_pos (PositionTitle VARCHAR(100), SalaryRange VARCHAR(50));
    EXECUTE format('COPY temp_pos FROM ''%spositions.csv'' DELIMITER '','' CSV HEADER', base_path);
    INSERT INTO Positions (PositionTitle, SalaryRange)
    SELECT PositionTitle, SalaryRange FROM temp_pos
    WHERE NOT EXISTS (SELECT 1 FROM Positions p WHERE p.PositionTitle = temp_pos.PositionTitle);
    DROP TABLE IF EXISTS temp_pos;
    PERFORM show_table_count('Positions');

    -- 3. Employees
    RAISE NOTICE '=== Loading Employees ===';
    CREATE TEMP TABLE IF NOT EXISTS temp_emp (
        FullName VARCHAR(150), Email VARCHAR(100), Phone VARCHAR(20), HireDate DATE,
        DepartmentName VARCHAR(100), PositionTitle VARCHAR(100), Salary DECIMAL(12,2), BirthDate DATE
    );
    EXECUTE format('COPY temp_emp FROM ''%semployees.csv'' DELIMITER '','' CSV HEADER', base_path);
    INSERT INTO Employees (FullName, Email, Phone, HireDate, DepartmentID, PositionID, Salary, BirthDate)
    SELECT t.FullName, t.Email, t.Phone, t.HireDate,
           d.DepartmentID, p.PositionID, t.Salary, t.BirthDate
    FROM temp_emp t
    LEFT JOIN Departments d ON d.DepartmentName = t.DepartmentName
    LEFT JOIN Positions p ON p.PositionTitle = t.PositionTitle
    WHERE NOT EXISTS (SELECT 1 FROM Employees e WHERE e.Email = t.Email);
    DROP TABLE IF EXISTS temp_emp;
    PERFORM show_table_count('Employees');

    -- 4. Projects
    RAISE NOTICE '=== Loading Projects ===';
    CREATE TEMP TABLE IF NOT EXISTS temp_proj (
        ProjectName VARCHAR(150), StartDate DATE, EndDate DATE, Budget DECIMAL(15,2), DepartmentName VARCHAR(100)
    );
    EXECUTE format('COPY temp_proj FROM ''%sprojects.csv'' DELIMITER '','' CSV HEADER', base_path);
    INSERT INTO Projects (ProjectName, StartDate, EndDate, Budget, DepartmentID)
    SELECT t.ProjectName, t.StartDate, t.EndDate, t.Budget, d.DepartmentID
    FROM temp_proj t 
    JOIN Departments d ON d.DepartmentName = t.DepartmentName
    WHERE NOT EXISTS (SELECT 1 FROM Projects p WHERE p.ProjectName = t.ProjectName);
    DROP TABLE IF EXISTS temp_proj;
    PERFORM show_table_count('Projects');

    -- 5. Skills
    RAISE NOTICE '=== Loading Skills ===';
    CREATE TEMP TABLE IF NOT EXISTS temp_skills (SkillName VARCHAR(100), Category VARCHAR(50));
    EXECUTE format('COPY temp_skills FROM ''%sskills.csv'' DELIMITER '','' CSV HEADER', base_path);
    INSERT INTO Skills (SkillName, Category)
    SELECT SkillName, Category FROM temp_skills
    WHERE NOT EXISTS (SELECT 1 FROM Skills s WHERE s.SkillName = temp_skills.SkillName);
    DROP TABLE IF EXISTS temp_skills;
    PERFORM show_table_count('Skills');

    -- 6. Employee_Skills
    RAISE NOTICE '=== Loading Employee_Skills ===';
    CREATE TEMP TABLE IF NOT EXISTS temp_es (FullName VARCHAR(150), SkillName VARCHAR(100), ProficiencyLevel VARCHAR(20));
    EXECUTE format('COPY temp_es FROM ''%semployee_skills.csv'' DELIMITER '','' CSV HEADER', base_path);
    INSERT INTO Employee_Skills (EmployeeID, SkillID, ProficiencyLevel)
    SELECT e.EmployeeID, s.SkillID, t.ProficiencyLevel
    FROM temp_es t
    JOIN Employees e ON e.FullName = t.FullName
    JOIN Skills s ON s.SkillName = t.SkillName
    WHERE NOT EXISTS (SELECT 1 FROM Employee_Skills es WHERE es.EmployeeID = e.EmployeeID AND es.SkillID = s.SkillID);
    DROP TABLE IF EXISTS temp_es;
    PERFORM show_table_count('Employee_Skills');

    -- 7. Performance_Reviews
    RAISE NOTICE '=== Loading Performance_Reviews ===';
    CREATE TEMP TABLE IF NOT EXISTS temp_reviews (
        FullName VARCHAR(150), ReviewDate DATE, Rating DECIMAL(3,1), Comments TEXT, ReviewerName VARCHAR(150)
    );
    EXECUTE format('COPY temp_reviews FROM ''%sperformance_reviews.csv'' DELIMITER '','' CSV HEADER', base_path);
    INSERT INTO Performance_Reviews (EmployeeID, ReviewDate, Rating, Comments, ReviewerID)
    SELECT e.EmployeeID, t.ReviewDate, t.Rating, t.Comments, r.EmployeeID
    FROM temp_reviews t
    JOIN Employees e ON e.FullName = t.FullName
    LEFT JOIN Employees r ON r.FullName = t.ReviewerName
    WHERE NOT EXISTS (SELECT 1 FROM Performance_Reviews pr
                      WHERE pr.EmployeeID = e.EmployeeID AND pr.ReviewDate = t.ReviewDate);
    DROP TABLE IF EXISTS temp_reviews;
    PERFORM show_table_count('Performance_Reviews');

    -- 8. Employee_Projects
    RAISE NOTICE '=== Loading Employee_Projects ===';
    CREATE TEMP TABLE IF NOT EXISTS temp_ep (
        FullName VARCHAR(150), ProjectName VARCHAR(150), AssignmentDate DATE,
        HoursAllocated DECIMAL(8,2), RoleInProject VARCHAR(100)
    );
    EXECUTE format('COPY temp_ep FROM ''%semployee_projects.csv'' DELIMITER '','' CSV HEADER', base_path);
    INSERT INTO Employee_Projects (EmployeeID, ProjectID, AssignmentDate, HoursAllocated, RoleInProject)
    SELECT e.EmployeeID, p.ProjectID, t.AssignmentDate, t.HoursAllocated, t.RoleInProject
    FROM temp_ep t
    JOIN Employees e ON e.FullName = t.FullName
    JOIN Projects p ON p.ProjectName = t.ProjectName
    WHERE NOT EXISTS (SELECT 1 FROM Employee_Projects ep
                      WHERE ep.EmployeeID = e.EmployeeID AND ep.ProjectID = p.ProjectID);
    DROP TABLE IF EXISTS temp_ep;
    PERFORM show_table_count('Employee_Projects');

    RAISE NOTICE '=== ALL DATA LOADED SUCCESSFULLY ===';
    RAISE NOTICE 'Проверь все NOTICE выше — количество строк в таблицах!';

END $$;

SELECT 'Загрузка OLTP завершена успешно!' AS status;