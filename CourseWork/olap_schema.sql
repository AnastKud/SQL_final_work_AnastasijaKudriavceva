-- OLAP Schema - Employee Management System
-- Multidimensional Snowflake DWH 

-- 1. Dimensions
CREATE TABLE IF NOT EXISTS Dim_Department (
    DepartmentKey SERIAL PRIMARY KEY,
    DepartmentName VARCHAR(100) NOT NULL,
    Location VARCHAR(100)
);

CREATE TABLE IF NOT EXISTS Dim_Position (
    PositionKey SERIAL PRIMARY KEY,
    PositionTitle VARCHAR(100) NOT NULL,
    SalaryRange VARCHAR(50)
);

CREATE TABLE IF NOT EXISTS Dim_Skill (
    SkillKey SERIAL PRIMARY KEY,
    SkillName VARCHAR(100) NOT NULL,
    Category VARCHAR(50)
);

-- SCD Type 2
CREATE TABLE IF NOT EXISTS Dim_Employee (
    EmployeeKey SERIAL PRIMARY KEY,
    EmployeeID INT NOT NULL,
    FullName VARCHAR(150) NOT NULL,
    Email VARCHAR(100),
    DepartmentKey INT REFERENCES Dim_Department(DepartmentKey),
    PositionKey INT REFERENCES Dim_Position(PositionKey),
    Salary DECIMAL(12,2),
    StartDate DATE NOT NULL,
    EndDate DATE DEFAULT '9999-12-31',
    IsCurrent BOOLEAN DEFAULT TRUE
);

CREATE TABLE IF NOT EXISTS Dim_Time (
    DateKey SERIAL PRIMARY KEY,
    FullDate DATE UNIQUE NOT NULL,
    Year INT,
    Quarter INT,
    Month INT,
    Day INT,
    IsWeekend BOOLEAN
);

-- 2. Fact Tables
CREATE TABLE IF NOT EXISTS Fact_Employee_Performance (
    PerformanceKey SERIAL PRIMARY KEY,
    EmployeeKey INT REFERENCES Dim_Employee(EmployeeKey),
    DateKey INT REFERENCES Dim_Time(DateKey),
    Rating DECIMAL(3,1),
    ReviewComments TEXT,
    TotalReviews INT DEFAULT 1
);

CREATE TABLE IF NOT EXISTS Fact_Project_Assignment (
    AssignmentKey SERIAL PRIMARY KEY,
    EmployeeKey INT REFERENCES Dim_Employee(EmployeeKey),
    ProjectName VARCHAR(150),
    DepartmentKey INT REFERENCES Dim_Department(DepartmentKey),
    AssignmentDateKey INT REFERENCES Dim_Time(DateKey),
    HoursAllocated DECIMAL(8,2),
    BudgetAllocated DECIMAL(15,2),
    EstimatedCost DECIMAL(15,2)     
);

-- Bridge Table
CREATE TABLE IF NOT EXISTS Bridge_Employee_Skill (
    EmployeeKey INT REFERENCES Dim_Employee(EmployeeKey),
    SkillKey INT REFERENCES Dim_Skill(SkillKey),
    ProficiencyLevel VARCHAR(20),
    PRIMARY KEY (EmployeeKey, SkillKey)
);

-- 3. Aggregated Fact
CREATE TABLE IF NOT EXISTS Fact_Department_Metrics (
    DepartmentMetricKey SERIAL PRIMARY KEY,
    DepartmentKey INT REFERENCES Dim_Department(DepartmentKey),
    DateKey INT REFERENCES Dim_Time(DateKey),
    TotalEmployees INT,
    TotalSalaryCost DECIMAL(15,2),
    AvgRating DECIMAL(3,2),
    TotalHoursWorked DECIMAL(12,2),
    TotalProjectCost DECIMAL(15,2),
    ActiveProjects INT
);

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM information_schema.columns 
        WHERE table_name = 'fact_project_assignment' 
          AND column_name = 'estimatedcost'
    ) THEN
        ALTER TABLE Fact_Project_Assignment 
        ADD COLUMN EstimatedCost DECIMAL(15,2);
        
        RAISE NOTICE 'Column EstimatedCost was added successfully';
    ELSE
        RAISE NOTICE 'Column EstimatedCost already exists';
    END IF;
END $$;

UPDATE Fact_Project_Assignment pa
SET EstimatedCost = ROUND(pa.HoursAllocated * (de.Salary / 160.0), 2)
FROM Dim_Employee de
WHERE pa.EmployeeKey = de.EmployeeKey 
  AND (pa.EstimatedCost IS NULL OR pa.EstimatedCost = 0);

DROP VIEW IF EXISTS Agg_Employee_By_Department;

CREATE OR REPLACE VIEW Agg_Employee_By_Department AS
SELECT
    d.DepartmentName,
    COUNT(DISTINCT e.EmployeeKey) AS EmployeeCount,
    ROUND(AVG(f.Rating), 2) AS AvgRating,
    ROUND(SUM(pa.HoursAllocated), 2) AS TotalHours,
    ROUND(SUM(COALESCE(pa.EstimatedCost, 0)), 2) AS TotalEstimatedCost,
    ROUND(SUM(COALESCE(pa.EstimatedCost, 0)) / NULLIF(SUM(pa.HoursAllocated), 0), 2) AS AvgCostPerHour
FROM Dim_Employee e
LEFT JOIN Fact_Employee_Performance f ON f.EmployeeKey = e.EmployeeKey
LEFT JOIN Fact_Project_Assignment pa ON pa.EmployeeKey = e.EmployeeKey
JOIN Dim_Department d ON e.DepartmentKey = d.DepartmentKey
WHERE e.IsCurrent = TRUE
GROUP BY d.DepartmentName;

DO $$
BEGIN
    RAISE NOTICE '=== OLAP Schema successfully updated! ===';
    RAISE NOTICE 'Fact_Project_Assignment has EstimatedCost column';
    RAISE NOTICE 'View Agg_Employee_By_Department is ready';
END $$;