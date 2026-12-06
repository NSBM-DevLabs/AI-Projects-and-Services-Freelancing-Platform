-- AI Projects and Services Freelancing Platform
-- PUSL2019 - Information Management & Retrieval
-- Reset the disposable test database

USE master;
GO

-- Never use this script to reset AIFreelanceDB.
DECLARE @ConfirmReset BIT = 0;

-- Leave confirmation off unless intentionally discarding the test database.
IF ISNULL(@ConfirmReset, 0) <> 1
BEGIN
    PRINT 'Reset cancelled. Set @ConfirmReset to 1 to continue.';
    RETURN;
END;

-- Disconnect test sessions before removing the database.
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
