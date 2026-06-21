-- OLAP QUERIES - Employee Management System


-- 1. Средний рейтинг по отделам и годам
SELECT 
    d.DepartmentName,
    t.Year,
    ROUND(AVG(f.Rating), 2) AS AvgRating,
    COUNT(*) AS ReviewCount
FROM Fact_Employee_Performance f
JOIN Dim_Employee e ON f.EmployeeKey = e.EmployeeKey
JOIN Dim_Department d ON e.DepartmentKey = d.DepartmentKey
JOIN Dim_Time t ON f.DateKey = t.DateKey
GROUP BY d.DepartmentName, t.Year
ORDER BY t.Year DESC, AvgRating DESC;

-- 2. Загрузка по проектам (с EstimatedCost)
SELECT 
    fa.ProjectName,
    d.DepartmentName,
    SUM(fa.HoursAllocated) AS TotalHours,
    ROUND(SUM(fa.EstimatedCost), 2) AS TotalEstimatedCost,
    COUNT(DISTINCT fa.EmployeeKey) AS EmployeesCount
FROM Fact_Project_Assignment fa
JOIN Dim_Department d ON fa.DepartmentKey = d.DepartmentKey
GROUP BY fa.ProjectName, d.DepartmentName
ORDER BY TotalEstimatedCost DESC;

-- 3. Сотрудники с продвинутыми навыками (через Bridge)
SELECT 
    e.FullName,
    e.Salary,
    d.DepartmentName,
    STRING_AGG(s.SkillName || ' (' || b.ProficiencyLevel || ')', ', ') AS Skills
FROM Bridge_Employee_Skill b
JOIN Dim_Employee e ON b.EmployeeKey = e.EmployeeKey
JOIN Dim_Skill s ON b.SkillKey = s.SkillKey
JOIN Dim_Department d ON e.DepartmentKey = d.DepartmentKey
WHERE b.ProficiencyLevel IN ('Advanced', 'Expert')
GROUP BY e.FullName, e.Salary, d.DepartmentName
ORDER BY e.Salary DESC;

-- 4. Ключевые метрики по отделам (агрегация)
SELECT 
    d.DepartmentName,
    m.TotalEmployees,
    ROUND(m.TotalSalaryCost, 2) AS TotalSalaryCost,
    ROUND(m.AvgRating, 2) AS AvgRating,
    ROUND(m.TotalHoursWorked, 2) AS TotalHoursWorked,
    ROUND(m.TotalProjectCost, 2) AS TotalProjectCost,
    m.ActiveProjects
FROM Fact_Department_Metrics m
JOIN Dim_Department d ON m.DepartmentKey = d.DepartmentKey
ORDER BY m.TotalProjectCost DESC;

-- 5. Динамика затрат и производительности по месяцам
SELECT 
    d.DepartmentName,
    t.Year,
    t.Month,
    ROUND(SUM(m.TotalProjectCost), 2) AS MonthlyProjectCost,
    ROUND(AVG(m.AvgRating), 2) AS AvgRating,
    SUM(m.TotalHoursWorked) AS TotalHours
FROM Fact_Department_Metrics m
JOIN Dim_Department d ON m.DepartmentKey = d.DepartmentKey
JOIN Dim_Time t ON m.DateKey = t.DateKey
GROUP BY d.DepartmentName, t.Year, t.Month
ORDER BY t.Year DESC, t.Month DESC;

-- 6. Сравнение затрат и рейтинга
SELECT 
    d.DepartmentName,
    ROUND(AVG(m.AvgRating), 2) AS AvgRating,
    ROUND(SUM(m.TotalProjectCost), 2) AS TotalProjectCost,
    ROUND(SUM(m.TotalSalaryCost), 2) AS TotalSalaryCost,
    ROUND(SUM(m.TotalProjectCost) / NULLIF(SUM(m.TotalSalaryCost), 0) * 100, 2) AS CostToSalaryRatio
FROM Fact_Department_Metrics m
JOIN Dim_Department d ON m.DepartmentKey = d.DepartmentKey
GROUP BY d.DepartmentName
ORDER BY TotalProjectCost DESC;