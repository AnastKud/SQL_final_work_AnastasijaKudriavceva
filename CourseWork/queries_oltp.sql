-- ==================== OLTP QUERIES ====================

-- 1. Количество сотрудников по отделам
SELECT d.DepartmentName, COUNT(e.EmployeeID) as EmployeeCount
FROM Employees e 
JOIN Departments d ON e.DepartmentID = d.DepartmentID
GROUP BY d.DepartmentName
ORDER BY EmployeeCount DESC;

-- 2. Активные проекты и затраченные часы
SELECT p.ProjectName, COUNT(ep.EmployeeID) as AssignedEmployees, 
       SUM(ep.HoursAllocated) as TotalHours, p.Budget
FROM Projects p 
LEFT JOIN Employee_Projects ep ON p.ProjectID = ep.ProjectID
GROUP BY p.ProjectName, p.Budget
ORDER BY TotalHours DESC;

-- 3. Средняя зарплата и рейтинг по должностям
SELECT pos.PositionTitle, COUNT(e.EmployeeID) as Employees,
       ROUND(AVG(e.Salary), 2) as AvgSalary,
       ROUND(AVG(pr.Rating), 2) as AvgRating
FROM Positions pos
JOIN Employees e ON e.PositionID = pos.PositionID
LEFT JOIN Performance_Reviews pr ON pr.EmployeeID = e.EmployeeID
GROUP BY pos.PositionTitle;

-- 4. Сотрудники с продвинутыми навыками
SELECT e.FullName, d.DepartmentName, s.SkillName, es.ProficiencyLevel
FROM Employees e
JOIN Departments d ON e.DepartmentID = d.DepartmentID
JOIN Employee_Skills es ON e.EmployeeID = es.EmployeeID
JOIN Skills s ON es.SkillID = s.SkillID
WHERE es.ProficiencyLevel IN ('Advanced', 'Expert');