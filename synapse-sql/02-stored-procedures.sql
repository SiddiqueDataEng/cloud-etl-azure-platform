-- Stored Procedures for Cloud ETL Solution
-- These procedures handle SCD Type 2 processing and data quality checks

-- Procedure to merge Customer dimension with SCD Type 2 logic
CREATE OR ALTER PROCEDURE dim.sp_MergeCustomerDimension
    @LoadDate DATETIME2 = NULL,
    @ProcessedBy NVARCHAR(100) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    
    IF @LoadDate IS NULL
        SET @LoadDate = GETUTCDATE();
    
    IF @ProcessedBy IS NULL
        SET @ProcessedBy = SYSTEM_USER;
    
    DECLARE @RowsInserted INT = 0;
    DECLARE @RowsUpdated INT = 0;
    
    BEGIN TRY
        BEGIN TRANSACTION;
        
        -- Step 1: Handle existing customers with changes (SCD Type 2)
        UPDATE dim.Customer
        SET 
            ExpiryDate = CAST(@LoadDate AS DATE),
            IsCurrent = 0,
            ModifiedDate = @LoadDate,
            ModifiedBy = @ProcessedBy
        FROM dim.Customer dc
        INNER JOIN staging.Customer sc ON dc.CustomerID = sc.CustomerID
        WHERE dc.IsCurrent = 1
        AND (
            dc.CustomerName != sc.CustomerName OR
            ISNULL(dc.Email, '') != ISNULL(sc.Email, '') OR
            ISNULL(dc.Phone, '') != ISNULL(sc.Phone, '') OR
            ISNULL(dc.Address, '') != ISNULL(sc.Address, '') OR
            ISNULL(dc.City, '') != ISNULL(sc.City, '') OR
            ISNULL(dc.State, '') != ISNULL(sc.State, '') OR
            ISNULL(dc.ZipCode, '') != ISNULL(sc.ZipCode, '') OR
            ISNULL(dc.Country, '') != ISNULL(sc.Country, '')
        );
        
        SET @RowsUpdated = @@ROWCOUNT;
        
        -- Step 2: Insert new versions of changed customers and completely new customers
        INSERT INTO dim.Customer (
            CustomerID, CustomerName, Email, Phone, Address, City, State, 
            ZipCode, Country, RegistrationDate, EffectiveDate, ExpiryDate, 
            IsCurrent, CreatedDate, ModifiedDate, CreatedBy, ModifiedBy
        )
        SELECT 
            sc.CustomerID,
            sc.CustomerName,
            sc.Email,
            sc.Phone,
            sc.Address,
            sc.City,
            sc.State,
            sc.ZipCode,
            sc.Country,
            sc.RegistrationDate,
            CAST(@LoadDate AS DATE) AS EffectiveDate,
            NULL AS ExpiryDate,
            1 AS IsCurrent,
            @LoadDate AS CreatedDate,
            @LoadDate AS ModifiedDate,
            @ProcessedBy AS CreatedBy,
            @ProcessedBy AS ModifiedBy
        FROM staging.Customer sc
        WHERE NOT EXISTS (
            SELECT 1 
            FROM dim.Customer dc 
            WHERE dc.CustomerID = sc.CustomerID 
            AND dc.IsCurrent = 1
            AND dc.CustomerName = sc.CustomerName
            AND ISNULL(dc.Email, '') = ISNULL(sc.Email, '')
            AND ISNULL(dc.Phone, '') = ISNULL(sc.Phone, '')
            AND ISNULL(dc.Address, '') = ISNULL(sc.Address, '')
            AND ISNULL(dc.City, '') = ISNULL(sc.City, '')
            AND ISNULL(dc.State, '') = ISNULL(sc.State, '')
            AND ISNULL(dc.ZipCode, '') = ISNULL(sc.ZipCode, '')
            AND ISNULL(dc.Country, '') = ISNULL(sc.Country, '')
        );
        
        SET @RowsInserted = @@ROWCOUNT;
        
        -- Log the execution
        INSERT INTO audit.ETLExecution (
            PipelineName, RunID, StartTime, EndTime, Status, RowsProcessed
        )
        VALUES (
            'CustomerDimensionMerge', 
            NEWID(), 
            @LoadDate, 
            GETUTCDATE(), 
            'Success', 
            @RowsInserted + @RowsUpdated
        );
        
        COMMIT TRANSACTION;
        
        -- Return summary
        SELECT 
            @RowsInserted AS RowsInserted,
            @RowsUpdated AS RowsUpdated,
            (@RowsInserted + @RowsUpdated) AS TotalRowsProcessed;
            
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;
            
        -- Log the error
        INSERT INTO audit.ETLExecution (
            PipelineName, RunID, StartTime, EndTime, Status, ErrorMessage
        )
        VALUES (
            'CustomerDimensionMerge', 
            NEWID(), 
            @LoadDate, 
            GETUTCDATE(), 
            'Failed', 
            ERROR_MESSAGE()
        );
        
        THROW;
    END CATCH
END;
GO

-- Procedure to merge Product dimension with SCD Type 2 logic
CREATE OR ALTER PROCEDURE dim.sp_MergeProductDimension
    @LoadDate DATETIME2 = NULL,
    @ProcessedBy NVARCHAR(100) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    
    IF @LoadDate IS NULL
        SET @LoadDate = GETUTCDATE();
    
    IF @ProcessedBy IS NULL
        SET @ProcessedBy = SYSTEM_USER;
    
    DECLARE @RowsInserted INT = 0;
    DECLARE @RowsUpdated INT = 0;
    
    BEGIN TRY
        BEGIN TRANSACTION;
        
        -- Handle existing products with changes (SCD Type 2)
        UPDATE dim.Product
        SET 
            ExpiryDate = CAST(@LoadDate AS DATE),
            IsCurrent = 0,
            ModifiedDate = @LoadDate,
            ModifiedBy = @ProcessedBy
        FROM dim.Product dp
        INNER JOIN staging.Product sp ON dp.ProductID = sp.ProductID
        WHERE dp.IsCurrent = 1
        AND (
            dp.ProductName != sp.ProductName OR
            ISNULL(dp.Category, '') != ISNULL(sp.Category, '') OR
            ISNULL(dp.SubCategory, '') != ISNULL(sp.SubCategory, '') OR
            ISNULL(dp.Brand, '') != ISNULL(sp.Brand, '') OR
            ISNULL(dp.UnitPrice, 0) != ISNULL(sp.UnitPrice, 0) OR
            ISNULL(dp.Cost, 0) != ISNULL(sp.Cost, 0)
        );
        
        SET @RowsUpdated = @@ROWCOUNT;
        
        -- Insert new versions and new products
        INSERT INTO dim.Product (
            ProductID, ProductName, Category, SubCategory, Brand, UnitPrice, Cost,
            EffectiveDate, ExpiryDate, IsCurrent, CreatedDate, ModifiedDate, 
            CreatedBy, ModifiedBy
        )
        SELECT 
            sp.ProductID,
            sp.ProductName,
            sp.Category,
            sp.SubCategory,
            sp.Brand,
            sp.UnitPrice,
            sp.Cost,
            CAST(@LoadDate AS DATE) AS EffectiveDate,
            NULL AS ExpiryDate,
            1 AS IsCurrent,
            @LoadDate AS CreatedDate,
            @LoadDate AS ModifiedDate,
            @ProcessedBy AS CreatedBy,
            @ProcessedBy AS ModifiedBy
        FROM staging.Product sp
        WHERE NOT EXISTS (
            SELECT 1 
            FROM dim.Product dp 
            WHERE dp.ProductID = sp.ProductID 
            AND dp.IsCurrent = 1
            AND dp.ProductName = sp.ProductName
            AND ISNULL(dp.Category, '') = ISNULL(sp.Category, '')
            AND ISNULL(dp.SubCategory, '') = ISNULL(sp.SubCategory, '')
            AND ISNULL(dp.Brand, '') = ISNULL(sp.Brand, '')
            AND ISNULL(dp.UnitPrice, 0) = ISNULL(sp.UnitPrice, 0)
            AND ISNULL(dp.Cost, 0) = ISNULL(sp.Cost, 0)
        );
        
        SET @RowsInserted = @@ROWCOUNT;
        
        COMMIT TRANSACTION;
        
        SELECT 
            @RowsInserted AS RowsInserted,
            @RowsUpdated AS RowsUpdated,
            (@RowsInserted + @RowsUpdated) AS TotalRowsProcessed;
            
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

-- Procedure to load Sales fact table
CREATE OR ALTER PROCEDURE fact.sp_LoadSalesFact
    @LoadDate DATETIME2 = NULL,
    @ProcessedBy NVARCHAR(100) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    
    IF @LoadDate IS NULL
        SET @LoadDate = GETUTCDATE();
    
    IF @ProcessedBy IS NULL
        SET @ProcessedBy = SYSTEM_USER;
    
    DECLARE @RowsInserted INT = 0;
    DECLARE @ETLBatchID NVARCHAR(100) = CAST(NEWID() AS NVARCHAR(100));
    
    BEGIN TRY
        BEGIN TRANSACTION;
        
        -- Insert new sales records
        INSERT INTO fact.Sales (
            OrderID, OrderLineID, CustomerKey, ProductKey, OrderDateKey, ShipDateKey,
            Quantity, UnitPrice, Discount, Cost, CreatedBy, ETLBatchID
        )
        SELECT 
            ss.OrderID,
            ss.OrderLineID,
            dc.CustomerKey,
            dp.ProductKey,
            CAST(FORMAT(ss.OrderDate, 'yyyyMMdd') AS INT) AS OrderDateKey,
            CASE 
                WHEN ss.ShipDate IS NOT NULL 
                THEN CAST(FORMAT(ss.ShipDate, 'yyyyMMdd') AS INT) 
                ELSE NULL 
            END AS ShipDateKey,
            ss.Quantity,
            ss.UnitPrice,
            ISNULL(ss.Discount, 0),
            ISNULL(ss.Cost, 0),
            @ProcessedBy,
            @ETLBatchID
        FROM staging.Sales ss
        INNER JOIN dim.Customer dc ON ss.CustomerID = dc.CustomerID AND dc.IsCurrent = 1
        INNER JOIN dim.Product dp ON ss.ProductID = dp.ProductID AND dp.IsCurrent = 1
        LEFT JOIN dim.Date dd ON CAST(FORMAT(ss.OrderDate, 'yyyyMMdd') AS INT) = dd.DateKey
        WHERE NOT EXISTS (
            SELECT 1 
            FROM fact.Sales fs 
            WHERE fs.OrderID = ss.OrderID 
            AND fs.OrderLineID = ss.OrderLineID
        );
        
        SET @RowsInserted = @@ROWCOUNT;
        
        COMMIT TRANSACTION;
        
        SELECT @RowsInserted AS RowsInserted;
        
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

-- Data Quality Check Procedures
CREATE OR ALTER PROCEDURE audit.sp_DataQualityCheck
    @TableName NVARCHAR(100),
    @ETLBatchID NVARCHAR(100) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    
    IF @ETLBatchID IS NULL
        SET @ETLBatchID = CAST(NEWID() AS NVARCHAR(100));
    
    DECLARE @SQL NVARCHAR(MAX);
    DECLARE @CheckDate DATETIME2 = GETUTCDATE();
    
    -- Customer dimension quality checks
    IF @TableName = 'dim.Customer'
    BEGIN
        -- Check for duplicate CustomerIDs in current records
        INSERT INTO audit.DataQuality (TableName, CheckName, CheckType, ExpectedValue, ActualValue, Status, ETLBatchID)
        SELECT 
            'dim.Customer',
            'Duplicate CustomerID Check',
            'Uniqueness',
            '0',
            CAST(COUNT(*) AS NVARCHAR(100)),
            CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END,
            @ETLBatchID
        FROM (
            SELECT CustomerID, COUNT(*) as cnt
            FROM dim.Customer 
            WHERE IsCurrent = 1
            GROUP BY CustomerID
            HAVING COUNT(*) > 1
        ) duplicates;
        
        -- Check for null customer names
        INSERT INTO audit.DataQuality (TableName, CheckName, CheckType, ExpectedValue, ActualValue, Status, ETLBatchID)
        SELECT 
            'dim.Customer',
            'Null CustomerName Check',
            'Completeness',
            '0',
            CAST(COUNT(*) AS NVARCHAR(100)),
            CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END,
            @ETLBatchID
        FROM dim.Customer 
        WHERE IsCurrent = 1 AND (CustomerName IS NULL OR CustomerName = '');
        
        -- Check email format
        INSERT INTO audit.DataQuality (TableName, CheckName, CheckType, ExpectedValue, ActualValue, Status, ETLBatchID)
        SELECT 
            'dim.Customer',
            'Email Format Check',
            'Validity',
            '0',
            CAST(COUNT(*) AS NVARCHAR(100)),
            CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'WARN' END,
            @ETLBatchID
        FROM dim.Customer 
        WHERE IsCurrent = 1 
        AND Email IS NOT NULL 
        AND Email NOT LIKE '%@%.%';
    END
    
    -- Product dimension quality checks
    IF @TableName = 'dim.Product'
    BEGIN
        -- Check for duplicate ProductIDs
        INSERT INTO audit.DataQuality (TableName, CheckName, CheckType, ExpectedValue, ActualValue, Status, ETLBatchID)
        SELECT 
            'dim.Product',
            'Duplicate ProductID Check',
            'Uniqueness',
            '0',
            CAST(COUNT(*) AS NVARCHAR(100)),
            CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END,
            @ETLBatchID
        FROM (
            SELECT ProductID, COUNT(*) as cnt
            FROM dim.Product 
            WHERE IsCurrent = 1
            GROUP BY ProductID
            HAVING COUNT(*) > 1
        ) duplicates;
        
        -- Check for negative prices
        INSERT INTO audit.DataQuality (TableName, CheckName, CheckType, ExpectedValue, ActualValue, Status, ETLBatchID)
        SELECT 
            'dim.Product',
            'Negative Price Check',
            'Validity',
            '0',
            CAST(COUNT(*) AS NVARCHAR(100)),
            CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END,
            @ETLBatchID
        FROM dim.Product 
        WHERE IsCurrent = 1 AND UnitPrice < 0;
    END
    
    -- Sales fact quality checks
    IF @TableName = 'fact.Sales'
    BEGIN
        -- Check for orphaned customer keys
        INSERT INTO audit.DataQuality (TableName, CheckName, CheckType, ExpectedValue, ActualValue, Status, ETLBatchID)
        SELECT 
            'fact.Sales',
            'Orphaned Customer Keys',
            'Referential Integrity',
            '0',
            CAST(COUNT(*) AS NVARCHAR(100)),
            CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END,
            @ETLBatchID
        FROM fact.Sales fs
        LEFT JOIN dim.Customer dc ON fs.CustomerKey = dc.CustomerKey
        WHERE dc.CustomerKey IS NULL;
        
        -- Check for negative quantities
        INSERT INTO audit.DataQuality (TableName, CheckName, CheckType, ExpectedValue, ActualValue, Status, ETLBatchID)
        SELECT 
            'fact.Sales',
            'Negative Quantity Check',
            'Validity',
            '0',
            CAST(COUNT(*) AS NVARCHAR(100)),
            CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END,
            @ETLBatchID
        FROM fact.Sales 
        WHERE Quantity <= 0;
    END
END;
GO

-- Procedure to update watermark values
CREATE OR ALTER PROCEDURE audit.sp_UpdateWatermark
    @TableName NVARCHAR(100),
    @WatermarkValue DATETIME2
AS
BEGIN
    SET NOCOUNT ON;
    
    UPDATE audit.Watermark
    SET 
        WatermarkValue = @WatermarkValue,
        LastUpdated = GETUTCDATE()
    WHERE TableName = @TableName;
    
    IF @@ROWCOUNT = 0
    BEGIN
        INSERT INTO audit.Watermark (TableName, WatermarkValue)
        VALUES (@TableName, @WatermarkValue);
    END
END;
GO

-- Procedure to get watermark value
CREATE OR ALTER PROCEDURE audit.sp_GetWatermark
    @TableName NVARCHAR(100)
AS
BEGIN
    SET NOCOUNT ON;
    
    SELECT WatermarkValue
    FROM audit.Watermark
    WHERE TableName = @TableName;
END;
GO

-- Procedure for comprehensive data quality report
CREATE OR ALTER PROCEDURE audit.sp_DataQualityReport
    @Days INT = 7
AS
BEGIN
    SET NOCOUNT ON;
    
    SELECT 
        TableName,
        CheckName,
        CheckType,
        COUNT(*) as TotalChecks,
        SUM(CASE WHEN Status = 'PASS' THEN 1 ELSE 0 END) as PassedChecks,
        SUM(CASE WHEN Status = 'FAIL' THEN 1 ELSE 0 END) as FailedChecks,
        SUM(CASE WHEN Status = 'WARN' THEN 1 ELSE 0 END) as WarningChecks,
        CAST(SUM(CASE WHEN Status = 'PASS' THEN 1 ELSE 0 END) * 100.0 / COUNT(*) AS DECIMAL(5,2)) as PassRate,
        MAX(CheckDate) as LastCheckDate
    FROM audit.DataQuality
    WHERE CheckDate >= DATEADD(DAY, -@Days, GETUTCDATE())
    GROUP BY TableName, CheckName, CheckType
    ORDER BY TableName, CheckName;
END;
GO

-- Procedure to clean up old audit data
CREATE OR ALTER PROCEDURE audit.sp_CleanupAuditData
    @RetentionDays INT = 90
AS
BEGIN
    SET NOCOUNT ON;
    
    DECLARE @CutoffDate DATETIME2 = DATEADD(DAY, -@RetentionDays, GETUTCDATE());
    DECLARE @DeletedRows INT;
    
    -- Clean up ETL execution logs
    DELETE FROM audit.ETLExecution
    WHERE StartTime < @CutoffDate;
    
    SET @DeletedRows = @@ROWCOUNT;
    
    -- Clean up data quality checks
    DELETE FROM audit.DataQuality
    WHERE CheckDate < @CutoffDate;
    
    SET @DeletedRows = @DeletedRows + @@ROWCOUNT;
    
    SELECT @DeletedRows as TotalRowsDeleted;
END;
GO