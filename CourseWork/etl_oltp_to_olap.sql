-- ETL from OLTP to OLAP (Idempotent)
-- Employee Management System

CREATE EXTENSION IF NOT EXISTS dblink;

DO $$
BEGIN
    PERFORM dblink_disconnect('oltp_conn');
EXCEPTION WHEN OTHERS THEN
END $$;

SELECT dblink_connect('oltp_conn', 'dbname=employee_oltp user=postgres password=postgres host=localhost');

CREATE OR REPLACE FUNCTION show_olap_count(p_table TEXT) RETURNS VOID AS $$
DECLARE cnt INTEGER;
BEGIN
    EXECUTE format('SELECT COUNT(*) FROM %I', p_table) INTO cnt;
    RAISE NOTICE 'OLAP Table %: % rows', p_table, cnt;
EXCEPTION WHEN undefined_table THEN
    RAISE NOTICE 'OLAP Table %: does not exist yet', p_table;
END;
$$ LANGUAGE plpgsql;

-- 1. Simple Dimensions 
INSERT INTO Dim_Department (DepartmentName, Location)
SELECT DISTINCT DepartmentName, Location
FROM dblink('oltp_conn', 'SELECT DepartmentName, Location FROM Departments') 
AS t(DepartmentName text, Location text)
WHERE NOT EXISTS (SELECT 1 FROM Dim_Department WHERE DepartmentName = t.DepartmentName);

INSERT INTO Dim_Position (PositionTitle, SalaryRange)
SELECT DISTINCT PositionTitle, SalaryRange
FROM dblink('oltp_conn', 'SELECT PositionTitle, SalaryRange FROM Positions') 
AS t(PositionTitle text, SalaryRange text)
WHERE NOT EXISTS (SELECT 1 FROM Dim_Position WHERE PositionTitle = t.PositionTitle);

INSERT INTO Dim_Skill (SkillName, Category)
SELECT DISTINCT SkillName, Category
FROM dblink('oltp_conn', 'SELECT SkillName, Category FROM Skills') 
AS t(SkillName text, Category text)
WHERE NOT EXISTS (SELECT 1 FROM Dim_Skill WHERE SkillName = t.SkillName);

-- 2. SCD Type 2 - Dim_Employee 
WITH CurrentEmp AS (
    SELECT t.EmployeeID, t.FullName, t.Email, t.Salary, t.DepartmentName, t.PositionTitle, CURRENT_DATE AS StartDate
    FROM dblink('oltp_conn', '
        SELECT e.EmployeeID, e.FullName, e.Email, e.Salary, dep.DepartmentName, pos.PositionTitle
        FROM Employees e
        JOIN Departments dep ON dep.DepartmentID = e.DepartmentID
        JOIN Positions pos ON pos.PositionID = e.PositionID
    ') AS t(EmployeeID int, FullName text, Email text, Salary numeric, DepartmentName text, PositionTitle text)
),
Updated AS (
    UPDATE Dim_Employee de
    SET EndDate = CURRENT_DATE - INTERVAL '1 day', IsCurrent = FALSE
    FROM CurrentEmp ce
    WHERE de.EmployeeID = ce.EmployeeID 
      AND de.IsCurrent = TRUE
      AND (de.FullName != ce.FullName OR de.Email != ce.Email OR de.Salary != ce.Salary 
           OR de.DepartmentKey != (SELECT DepartmentKey FROM Dim_Department WHERE DepartmentName = ce.DepartmentName)
           OR de.PositionKey != (SELECT PositionKey FROM Dim_Position WHERE PositionTitle = ce.PositionTitle))
    RETURNING de.EmployeeID
)
INSERT INTO Dim_Employee (EmployeeID, FullName, Email, DepartmentKey, PositionKey, Salary, StartDate, EndDate, IsCurrent)
SELECT ce.EmployeeID, ce.FullName, ce.Email, dd.DepartmentKey, dp.PositionKey, ce.Salary,
       ce.StartDate, '9999-12-31'::date, TRUE
FROM CurrentEmp ce
JOIN Dim_Department dd ON dd.DepartmentName = ce.DepartmentName
JOIN Dim_Position dp ON dp.PositionTitle = ce.PositionTitle
WHERE NOT EXISTS (SELECT 1 FROM Dim_Employee de WHERE de.EmployeeID = ce.EmployeeID AND de.IsCurrent = TRUE);

-- 3. Dim_Time 
INSERT INTO Dim_Time (FullDate, Year, Quarter, Month, Day, IsWeekend)
SELECT DISTINCT d, EXTRACT(YEAR FROM d)::int, EXTRACT(QUARTER FROM d)::int,
       EXTRACT(MONTH FROM d)::int, EXTRACT(DAY FROM d)::int,
       EXTRACT(DOW FROM d) IN (0,6)
FROM generate_series('2020-01-01'::date, '2026-12-31'::date, '1 day'::interval) d
WHERE NOT EXISTS (SELECT 1 FROM Dim_Time WHERE FullDate = d);

-- 4. Fact Tables
-- Fact 1: Performance
INSERT INTO Fact_Employee_Performance (EmployeeKey, DateKey, Rating, ReviewComments)
SELECT de.EmployeeKey, dt.DateKey, pr.Rating, pr.Comments
FROM dblink('oltp_conn', 'SELECT pr.EmployeeID, pr.ReviewDate, pr.Rating, pr.Comments FROM Performance_Reviews pr') 
AS pr(EmployeeID int, ReviewDate date, Rating numeric, Comments text)
JOIN Dim_Employee de ON de.EmployeeID = pr.EmployeeID AND de.IsCurrent = TRUE
JOIN Dim_Time dt ON dt.FullDate = pr.ReviewDate
WHERE NOT EXISTS (SELECT 1 FROM Fact_Employee_Performance f WHERE f.EmployeeKey = de.EmployeeKey AND f.DateKey = dt.DateKey);

-- Fact 2: Project Assignment + EstimatedCost
INSERT INTO Fact_Project_Assignment 
    (EmployeeKey, ProjectName, DepartmentKey, AssignmentDateKey, HoursAllocated, BudgetAllocated, EstimatedCost)
SELECT
    de.EmployeeKey, ep.ProjectName, de.DepartmentKey, dt.DateKey, 
    ep.HoursAllocated, ep.Budget,
    ROUND(ep.HoursAllocated * (de.Salary / 160.0), 2) AS EstimatedCost
FROM dblink('oltp_conn', '
    SELECT ep.EmployeeID, p.ProjectName, ep.AssignmentDate, ep.HoursAllocated, p.Budget
    FROM Employee_Projects ep JOIN Projects p ON p.ProjectID = ep.ProjectID
') AS ep(EmployeeID int, ProjectName text, AssignmentDate date, HoursAllocated numeric, Budget numeric)
JOIN Dim_Employee de ON de.EmployeeID = ep.EmployeeID AND de.IsCurrent = TRUE
JOIN Dim_Time dt ON dt.FullDate = ep.AssignmentDate
WHERE NOT EXISTS (
    SELECT 1 FROM Fact_Project_Assignment f
    WHERE f.EmployeeKey = de.EmployeeKey AND f.ProjectName = ep.ProjectName
);


INSERT INTO Fact_Department_Metrics 
    (DepartmentKey, DateKey, TotalEmployees, TotalSalaryCost, AvgRating, 
     TotalHoursWorked, TotalProjectCost, ActiveProjects)
SELECT
    d.DepartmentKey,
    dt.DateKey,                                      
    COUNT(DISTINCT e.EmployeeKey) AS TotalEmployees,
    SUM(e.Salary) AS TotalSalaryCost,
    ROUND(AVG(f.Rating), 2) AS AvgRating,
    COALESCE(SUM(pa.HoursAllocated), 0) AS TotalHoursWorked,
    COALESCE(SUM(pa.EstimatedCost), 0) AS TotalProjectCost,
    COUNT(DISTINCT pa.ProjectName) AS ActiveProjects
FROM Dim_Employee e
JOIN Dim_Department d ON e.DepartmentKey = d.DepartmentKey
LEFT JOIN Fact_Employee_Performance f ON f.EmployeeKey = e.EmployeeKey
LEFT JOIN Fact_Project_Assignment pa ON pa.EmployeeKey = e.EmployeeKey
JOIN Dim_Time dt ON dt.FullDate = CURRENT_DATE        
WHERE e.IsCurrent = TRUE
GROUP BY d.DepartmentKey, dt.DateKey
ON CONFLICT DO NOTHING;

-- 5. Bridge Table 
INSERT INTO Bridge_Employee_Skill (EmployeeKey, SkillKey, ProficiencyLevel)
SELECT DISTINCT de.EmployeeKey, ds.SkillKey, es.ProficiencyLevel
FROM dblink('oltp_conn', '
    SELECT es.EmployeeID, s.SkillName, es.ProficiencyLevel
    FROM Employee_Skills es JOIN Skills s ON s.SkillID = es.SkillID
') AS es(EmployeeID int, SkillName text, ProficiencyLevel text)
JOIN Dim_Employee de ON de.EmployeeID = es.EmployeeID AND de.IsCurrent = TRUE
JOIN Dim_Skill ds ON ds.SkillName = es.SkillName
WHERE NOT EXISTS (
    SELECT 1 FROM Bridge_Employee_Skill b
    WHERE b.EmployeeKey = de.EmployeeKey AND b.SkillKey = ds.SkillKey
);

SELECT show_olap_count('Dim_Department');
SELECT show_olap_count('Dim_Position');
SELECT show_olap_count('Dim_Skill');
SELECT show_olap_count('Dim_Employee');
SELECT show_olap_count('Fact_Employee_Performance');
SELECT show_olap_count('Fact_Project_Assignment');
SELECT show_olap_count('Fact_Department_Metrics');
SELECT show_olap_count('Bridge_Employee_Skill');

DO $$
BEGIN
    RAISE NOTICE '=== ETL COMPLETED SUCCESSFULLY ===';
    RAISE NOTICE 'All aggregations (including EstimatedCost and Department Metrics) loaded!';
END $$;