-- AI Projects and Services Freelancing Platform
-- Reset the temporary test database only
-- PUSL2019 - Information Management & Retrieval

USE master;
GO

DECLARE @ConfirmReset BIT = 0;

-- Require explicit confirmation
IF ISNULL(@ConfirmReset, 0) <> 1
BEGIN
    PRINT 'Reset cancelled. Set @ConfirmReset to 1 to continue.';
    RETURN;
END;

-- Remove the temporary database if it exists
IF DB_ID(N'AIFreelanceDB_Test') IS NOT NULL
BEGIN
    ALTER DATABASE AIFreelanceDB_Test
        SET SINGLE_USER WITH ROLLBACK IMMEDIATE;

    DROP DATABASE AIFreelanceDB_Test;

    PRINT 'Test database removed successfully.';
END
ELSE
BEGIN
    PRINT 'Test database does not exist. No reset required.';
END;
GO