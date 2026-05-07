-- =============================================
-- Azure SQL Database - Index Fragmentation Analysis
-- Purpose: Identify fragmented indexes that need rebuilding
-- Usage: Run in SSMS or Azure Data Studio
-- =============================================

-- Check fragmentation for all indexes in current database
SELECT 
    OBJECT_SCHEMA_NAME(ips.object_id) AS SchemaName,
    OBJECT_NAME(ips.object_id) AS TableName,
    i.name AS IndexName,
    i.type_desc AS IndexType,
    ips.index_id,
    ips.avg_fragmentation_in_percent,
    ips.page_count,
    CASE 
        WHEN ips.avg_fragmentation_in_percent < 10 THEN 'No action needed'
        WHEN ips.avg_fragmentation_in_percent BETWEEN 10 AND 30 THEN 'REORGANIZE'
        WHEN ips.avg_fragmentation_in_percent > 30 THEN 'REBUILD'
    END AS RecommendedAction,
    -- Generate maintenance statement
    CASE 
        WHEN ips.avg_fragmentation_in_percent BETWEEN 10 AND 30 
            THEN 'ALTER INDEX ' + QUOTENAME(i.name) + ' ON ' + QUOTENAME(OBJECT_SCHEMA_NAME(ips.object_id)) + '.' + QUOTENAME(OBJECT_NAME(ips.object_id)) + ' REORGANIZE;'
        WHEN ips.avg_fragmentation_in_percent > 30 
            THEN 'ALTER INDEX ' + QUOTENAME(i.name) + ' ON ' + QUOTENAME(OBJECT_SCHEMA_NAME(ips.object_id)) + '.' + QUOTENAME(OBJECT_NAME(ips.object_id)) + ' REBUILD WITH (ONLINE = ON);'
        ELSE NULL
    END AS MaintenanceStatement
FROM sys.dm_db_index_physical_stats(DB_ID(), NULL, NULL, NULL, 'DETAILED') ips
INNER JOIN sys.indexes i 
    ON ips.object_id = i.object_id 
    AND ips.index_id = i.index_id
WHERE ips.avg_fragmentation_in_percent > 10  -- Only show fragmented indexes
    AND ips.page_count > 1000  -- Ignore small indexes
    AND i.name IS NOT NULL  -- Exclude heaps
ORDER BY ips.avg_fragmentation_in_percent DESC;

-- =============================================
-- Summary: Total fragmentation impact
-- =============================================
SELECT 
    COUNT(*) AS TotalFragmentedIndexes,
    SUM(CASE WHEN avg_fragmentation_in_percent BETWEEN 10 AND 30 THEN 1 ELSE 0 END) AS NeedReorganize,
    SUM(CASE WHEN avg_fragmentation_in_percent > 30 THEN 1 ELSE 0 END) AS NeedRebuild,
    AVG(avg_fragmentation_in_percent) AS AvgFragmentation,
    SUM(page_count) * 8.0 / 1024 AS TotalFragmentedSizeMB
FROM sys.dm_db_index_physical_stats(DB_ID(), NULL, NULL, NULL, 'DETAILED')
WHERE avg_fragmentation_in_percent > 10
    AND page_count > 1000;

-- =============================================
-- Usage Instructions:
-- 1. Run this script in Query Editor
-- 2. Review results and fragmentation percentages
-- 3. Copy MaintenanceStatement for indexes that need action
-- 4. Execute maintenance during low-traffic period
-- 5. Re-run script to verify fragmentation reduced
-- =============================================
