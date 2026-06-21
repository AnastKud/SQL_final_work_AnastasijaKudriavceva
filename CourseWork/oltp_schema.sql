-- OLTP Schema for Employee Management System
-- 8 tables in 3NF, natural keys preferred where possible

CREATE TABLE IF NOT EXISTS Departments (
    DepartmentID SERIAL PRIMARY KEY,
    DepartmentName VARCHAR(100) UNIQUE NOT NULL,
    ManagerID INT,
    Location VARCHAR(100)
);

CREATE TABLE IF NOT EXISTS Positions (
    PositionID SERIAL PRIMARY KEY,
    PositionTitle VARCHAR(100) UNIQUE NOT NULL,
    SalaryRange VARCHAR(50)
);

CREATE TABLE IF NOT EXISTS Employees (
    EmployeeID SERIAL PRIMARY KEY,
    FullName VARCHAR(150) NOT NULL,
    Email VARCHAR(100) UNIQUE NOT NULL,
    Phone VARCHAR(20),
    HireDate DATE NOT NULL,
    DepartmentID INT REFERENCES Departments(DepartmentID),
    PositionID INT REFERENCES Positions(PositionID),
    Salary DECIMAL(12,2),
    BirthDate DATE,
    CONSTRAINT unique_employee_email UNIQUE (Email)
);

CREATE TABLE IF NOT EXISTS Projects (
    ProjectID SERIAL PRIMARY KEY,
    ProjectName VARCHAR(150) UNIQUE NOT NULL,
    StartDate DATE,
    EndDate DATE,
    Budget DECIMAL(15,2),
    DepartmentID INT REFERENCES Departments(DepartmentID)
);

CREATE TABLE IF NOT EXISTS Employee_Projects (
    EmployeeID INT REFERENCES Employees(EmployeeID),
    ProjectID INT REFERENCES Projects(ProjectID),
    AssignmentDate DATE NOT NULL,
    HoursAllocated DECIMAL(8,2),
    RoleInProject VARCHAR(100),
    PRIMARY KEY (EmployeeID, ProjectID)
);

CREATE TABLE IF NOT EXISTS Skills (
    SkillID SERIAL PRIMARY KEY,
    SkillName VARCHAR(100) UNIQUE NOT NULL,
    Category VARCHAR(50)
);

CREATE TABLE IF NOT EXISTS Employee_Skills (
    EmployeeID INT REFERENCES Employees(EmployeeID),
    SkillID INT REFERENCES Skills(SkillID),
    ProficiencyLevel VARCHAR(20) CHECK (ProficiencyLevel IN ('Beginner', 'Intermediate', 'Advanced', 'Expert')),
    PRIMARY KEY (EmployeeID, SkillID)
);

CREATE TABLE IF NOT EXISTS Performance_Reviews (
    ReviewID SERIAL PRIMARY KEY,
    EmployeeID INT REFERENCES Employees(EmployeeID),
    ReviewDate DATE NOT NULL,
    Rating DECIMAL(3,1) CHECK (Rating BETWEEN 1.0 AND 5.0),
    Comments TEXT,
    ReviewerID INT REFERENCES Employees(EmployeeID)
);

-- Indexes
CREATE INDEX IF NOT EXISTS idx_employees_dept ON Employees(DepartmentID);
CREATE INDEX IF NOT EXISTS idx_employee_projects ON Employee_Projects(ProjectID);
CREATE INDEX IF NOT EXISTS idx_reviews_employee ON Performance_Reviews(EmployeeID);

-- Final check
DO $$
BEGIN
    RAISE NOTICE 'OLTP Schema created. Tables: %', 
    (SELECT COUNT(*) FROM information_schema.tables WHERE table_schema = 'public');
END $$;