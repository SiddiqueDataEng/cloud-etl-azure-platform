-- Synapse Analytics Data Warehouse Schema
-- This script creates the dimensional model for the cloud ETL solution

-- Create schemas
IF NOT EXISTS (SELECT * FROM sys.schemas WHERE name = 'dim')
    EXEC('CREATE SCHEMA dim')
GO

IF NOT EXISTS (SELECT * FROM sys.schemas WHERE name = 'fact')
    EXEC('CREATE SCHEMA fact')
GO

IF NOT EXISTS (SELECT * FROM sys.schemas WHERE name = 'staging')
    EXEC('CREATE SCHEMA staging')
GO

IF NOT EXISTS (SELECT * FROM sys.schemas WHERE name = 'audit')
    EXEC('CREATE SCHEMA audit')
GO

-- Customer Dimension (SCD Type 2)
CREATE TABLE dim.Customer (
    CustomerKey BIGINT IDENTITY(1,1) NOT NULL,
    CustomerID NVARCHAR(50) NOT NULL,
    CustomerName NVARCHAR(100) NOT NULL,
    Email NVARCHAR(100),
    Phone NVARCHAR(20),
    Address NVARCHAR(200),
    City NVARCHAR(50),
    State NVARCHAR(50),
    ZipCode NVARCHAR(10),
    Country NVARCHAR(50),
    RegistrationDate DATE,
    
    -- SCD Type 2 columns
    EffectiveDate DATE NOT NULL,
    ExpiryDate DATE,
    IsCurrent BIT NOT NULL DEFAULT 1,
    
    -- Audit columns
    CreatedDate DATETIME2 DEFAULT GETUTCDATE(),
    ModifiedDate DATETIME2 DEFAULT GETUTCDATE(),
    CreatedBy NVARCHAR(100) DEFAULT SYSTEM_USER,
    ModifiedBy NVARCHAR(100) DEFAULT SYSTEM_USER,
    
    CONSTRAINT PK_Customer PRIMARY KEY NONCLUSTERED (CustomerKey)
)
WITH (
    DISTRIBUTION = HASH(CustomerKey),
    CLUSTERED COLUMNSTORE INDEX
);

-- Product Dimension
CREATE TABLE dim.Product (
    ProductKey BIGINT IDENTITY(1,1) NOT NULL,
    ProductID NVARCHAR(50) NOT NULL,
    ProductName NVARCHAR(100) NOT NULL,
    Category NVARCHAR(50),
    SubCategory NVARCHAR(50),
    Brand NVARCHAR(50),
    UnitPrice DECIMAL(10,2),
    Cost DECIMAL(10,2),
    
    -- SCD Type 2 columns
    EffectiveDate DATE NOT NULL,
    ExpiryDate DATE,
    IsCurrent BIT NOT NULL DEFAULT 1,
    
    -- Audit columns
    CreatedDate DATETIME2 DEFAULT GETUTCDATE(),
    ModifiedDate DATETIME2 DEFAULT GETUTCDATE(),
    CreatedBy NVARCHAR(100) DEFAULT SYSTEM_USER,
    ModifiedBy NVARCHAR(100) DEFAULT SYSTEM_USER,
    
    CONSTRAINT PK_Product PRIMARY KEY NONCLUSTERED (ProductKey)
)
WITH (
    DISTRIBUTION = HASH(ProductKey),
    CLUSTERED COLUMNSTORE INDEX
);

-- Date Dimension
CREATE TABLE dim.Date (
    DateKey INT NOT NULL,
    Date DATE NOT NULL,
    Year INT NOT NULL,
    Quarter INT NOT NULL,
    Month INT NOT NULL,
    Day INT NOT NULL,
    DayOfWeek INT NOT NULL,
    DayOfYear INT NOT NULL,
    WeekOfYear INT NOT NULL,
    MonthName NVARCHAR(20) NOT NULL,
    DayName NVARCHAR(20) NOT NULL,
    IsWeekend BIT NOT NULL,
    IsHoliday BIT NOT NULL DEFAULT 0,
    FiscalYear INT NOT NULL,
    FiscalQuarter INT NOT NULL,
    FiscalMonth INT NOT NULL,
    
    CONSTRAINT PK_Date PRIMARY KEY NONCLUSTERED (DateKey)
)
WITH (
    DISTRIBUTION = REPLICATE,
    CLUSTERED COLUMNSTORE INDEX
);

-- Sales Fact Table
CREATE TABLE fact.Sales (
    SalesKey BIGINT IDENTITY(1,1) NOT NULL,
    OrderID NVARCHAR(50) NOT NULL,
    OrderLineID INT NOT NULL,
    
    -- Foreign Keys
    CustomerKey BIGINT NOT NULL,
    ProductKey BIGINT NOT NULL,
    OrderDateKey INT NOT NULL,
    ShipDateKey INT,
    
    -- Measures
    Quantity INT NOT NULL,
    UnitPrice DECIMAL(10,2) NOT NULL,
    Discount DECIMAL(5,4) DEFAULT 0,
    LineTotal AS (Quantity * UnitPrice * (1 - Discount)),
    Cost DECIMAL(10,2),
    Profit AS (Quantity * UnitPrice * (1 - Discount) - Cost),
    
    -- Audit columns
    CreatedDate DATETIME2 DEFAULT GETUTCDATE(),
    ModifiedDate DATETIME2 DEFAULT GETUTCDATE(),
    CreatedBy NVARCHAR(100) DEFAULT SYSTEM_USER,
    ETLBatchID NVARCHAR(100),
    
    CONSTRAINT PK_Sales PRIMARY KEY NONCLUSTERED (SalesKey)
)
WITH (
    DISTRIBUTION = HASH(CustomerKey),
    CLUSTERED COLUMNSTORE INDEX
);

-- Staging Tables
CREATE TABLE staging.Customer (
    CustomerID NVARCHAR(50),
    CustomerName NVARCHAR(100),
    Email NVARCHAR(100),
    Phone NVARCHAR(20),
    Address NVARCHAR(200),
    City NVARCHAR(50),
    State NVARCHAR(50),
    ZipCode NVARCHAR(10),
    Country NVARCHAR(50),
    RegistrationDate DATE,
    LastModified DATETIME2,
    IsActive BIT,
    
    -- ETL columns
    ETLBatchID NVARCHAR(100),
    ETLLoadDate DATETIME2 DEFAULT GETUTCDATE()
)
WITH (
    DISTRIBUTION = ROUND_ROBIN,
    HEAP
);

CREATE TABLE staging.Product (
    ProductID NVARCHAR(50),
    ProductName NVARCHAR(100),
    Category NVARCHAR(50),
    SubCategory NVARCHAR(50),
    Brand NVARCHAR(50),
    UnitPrice DECIMAL(10,2),
    Cost DECIMAL(10,2),
    LastModified DATETIME2,
    IsActive BIT,
    
    -- ETL columns
    ETLBatchID NVARCHAR(100),
    ETLLoadDate DATETIME2 DEFAULT GETUTCDATE()
)
WITH (
    DISTRIBUTION = ROUND_ROBIN,
    HEAP
);

CREATE TABLE staging.Sales (
    OrderID NVARCHAR(50),
    OrderLineID INT,
    CustomerID NVARCHAR(50),
    ProductID NVARCHAR(50),
    OrderDate DATE,
    ShipDate DATE,
    Quantity INT,
    UnitPrice DECIMAL(10,2),
    Discount DECIMAL(5,4),
    Cost DECIMAL(10,2),
    
    -- ETL columns
    ETLBatchID NVARCHAR(100),
    ETLLoadDate DATETIME2 DEFAULT GETUTCDATE()
)
WITH (
    DISTRIBUTION = ROUND_ROBIN,
    HEAP
);

-- Audit and Control Tables
CREATE TABLE audit.ETLExecution (
    ExecutionID BIGINT IDENTITY(1,1) NOT NULL,
    PipelineName NVARCHAR(100) NOT NULL,
    RunID NVARCHAR(100) NOT NULL,
    StartTime DATETIME2 NOT NULL,
    EndTime DATETIME2,
    Status NVARCHAR(20) NOT NULL,
    RowsProcessed BIGINT,
    ErrorMessage NVARCHAR(MAX),
    
    CONSTRAINT PK_ETLExecution PRIMARY KEY NONCLUSTERED (ExecutionID)
)
WITH (
    DISTRIBUTION = REPLICATE,
    CLUSTERED COLUMNSTORE INDEX
);

CREATE TABLE audit.DataQuality (
    QualityCheckID BIGINT IDENTITY(1,1) NOT NULL,
    TableName NVARCHAR(100) NOT NULL,
    CheckName NVARCHAR(100) NOT NULL,
    CheckType NVARCHAR(50) NOT NULL,
    ExpectedValue NVARCHAR(100),
    ActualValue NVARCHAR(100),
    Status NVARCHAR(20) NOT NULL,
    CheckDate DATETIME2 DEFAULT GETUTCDATE(),
    ETLBatchID NVARCHAR(100),
    
    CONSTRAINT PK_DataQuality PRIMARY KEY NONCLUSTERED (QualityCheckID)
)
WITH (
    DISTRIBUTION = REPLICATE,
    CLUSTERED COLUMNSTORE INDEX
);

-- Watermark table for incremental loads
CREATE TABLE audit.Watermark (
    TableName NVARCHAR(100) NOT NULL,
    WatermarkValue DATETIME2 NOT NULL,
    LastUpdated DATETIME2 DEFAULT GETUTCDATE(),
    
    CONSTRAINT PK_Watermark PRIMARY KEY NONCLUSTERED (TableName)
)
WITH (
    DISTRIBUTION = REPLICATE,
    CLUSTERED INDEX (TableName)
);

-- Insert initial watermark values
INSERT INTO audit.Watermark (TableName, WatermarkValue)
VALUES 
    ('Customers', '1900-01-01'),
    ('Products', '1900-01-01'),
    ('Sales', '1900-01-01');

-- Populate Date Dimension
DECLARE @StartDate DATE = '2020-01-01';
DECLARE @EndDate DATE = '2030-12-31';

WITH DateSeries AS (
    SELECT @StartDate AS Date
    UNION ALL
    SELECT DATEADD(DAY, 1, Date)
    FROM DateSeries
    WHERE Date < @EndDate
)
INSERT INTO dim.Date (
    DateKey, Date, Year, Quarter, Month, Day, DayOfWeek, DayOfYear, WeekOfYear,
    MonthName, DayName, IsWeekend, FiscalYear, FiscalQuarter, FiscalMonth
)
SELECT 
    CAST(FORMAT(Date, 'yyyyMMdd') AS INT) AS DateKey,
    Date,
    YEAR(Date) AS Year,
    DATEPART(QUARTER, Date) AS Quarter,
    MONTH(Date) AS Month,
    DAY(Date) AS Day,
    DATEPART(WEEKDAY, Date) AS DayOfWeek,
    DATEPART(DAYOFYEAR, Date) AS DayOfYear,
    DATEPART(WEEK, Date) AS WeekOfYear,
    DATENAME(MONTH, Date) AS MonthName,
    DATENAME(WEEKDAY, Date) AS DayName,
    CASE WHEN DATEPART(WEEKDAY, Date) IN (1, 7) THEN 1 ELSE 0 END AS IsWeekend,
    CASE 
        WHEN MONTH(Date) >= 7 THEN YEAR(Date) + 1 
        ELSE YEAR(Date) 
    END AS FiscalYear,
    CASE 
        WHEN MONTH(Date) IN (7, 8, 9) THEN 1
        WHEN MONTH(Date) IN (10, 11, 12) THEN 2
        WHEN MONTH(Date) IN (1, 2, 3) THEN 3
        ELSE 4
    END AS FiscalQuarter,
    CASE 
        WHEN MONTH(Date) >= 7 THEN MONTH(Date) - 6
        ELSE MONTH(Date) + 6
    END AS FiscalMonth
FROM DateSeries
OPTION (MAXRECURSION 0);

-- Create views for reporting
CREATE VIEW dim.vw_CurrentCustomers AS
SELECT 
    CustomerKey,
    CustomerID,
    CustomerName,
    Email,
    Phone,
    Address,
    City,
    State,
    ZipCode,
    Country,
    RegistrationDate,
    EffectiveDate,
    CreatedDate,
    ModifiedDate
FROM dim.Customer
WHERE IsCurrent = 1;

CREATE VIEW dim.vw_CurrentProducts AS
SELECT 
    ProductKey,
    ProductID,
    ProductName,
    Category,
    SubCategory,
    Brand,
    UnitPrice,
    Cost,
    EffectiveDate,
    CreatedDate,
    ModifiedDate
FROM dim.Product
WHERE IsCurrent = 1;

-- Create statistics for better query performance
CREATE STATISTICS stat_Customer_CustomerID ON dim.Customer (CustomerID);
CREATE STATISTICS stat_Product_ProductID ON dim.Product (ProductID);
CREATE STATISTICS stat_Sales_CustomerKey ON fact.Sales (CustomerKey);
CREATE STATISTICS stat_Sales_ProductKey ON fact.Sales (ProductKey);
CREATE STATISTICS stat_Sales_OrderDateKey ON fact.Sales (OrderDateKey);