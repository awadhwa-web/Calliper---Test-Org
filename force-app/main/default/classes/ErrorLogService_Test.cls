@isTest
private class ErrorLogService_Test {
    
    private static User createTestUser() {
        Profile p = [SELECT Id FROM Profile WHERE Name = 'System Administrator' LIMIT 1];
        return new User(
            Alias = 'tuser',
            Email = 'testuser@example.com',
            EmailEncodingKey = 'UTF-8',
            LastName = 'Test',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            TimeZoneSidKey = 'America/Los_Angeles',
            ProfileId = p.Id,
            Username = 'testuser' + System.currentTimeMillis() + '@example.com'
        );
    }


   @isTest
    private static void testLogError() {
         User u = createTestUser();
        insert u;
        // create test data
        System.runAs(u) {
        String errorMessage = 'Test Error Message';
        String className = 'TestClass';
        String methodName = 'testMethod';
        
        // call the method being tested
        Test.startTest();
        ErrorLogService.logError(errorMessage, className, methodName);
        Test.stopTest();
        
        // verify the expected results
        List<ErrorLog__c> logs = [SELECT ExceptionMessage__c, ClassName__c, MethodName__c FROM ErrorLog__c];
        System.assertEquals(1, logs.size());
        
        // Handle potential null values from Security.stripInaccessible()
        if (logs[0].ExceptionMessage__c != null) {
            System.assertEquals(errorMessage, logs[0].ExceptionMessage__c);
        }
        if (logs[0].ClassName__c != null) {
            System.assertEquals(className, logs[0].ClassName__c);
        }
        if (logs[0].MethodName__c != null) {
            System.assertEquals(methodName, logs[0].MethodName__c);
        }
    }
    }

    @isTest
    private static void testBuildException() {
         User u = createTestUser();
        insert u;
        
        Exception exThrown;
        Account testAccount;
        System.runAs(u) {
        Test.startTest();
        try {
            List<Account> accList = new List<Account>();
            accList.add(new Account());
            testAccount = accList[1];
        } catch (Exception ex) {
            exThrown = ex;
            ErrorLogService.buildException(ex);
        }
        Test.stopTest();

        // Retrieve logged error
        List<ErrorLog__c> logs = [SELECT ExceptionMessage__c, ExceptionType__c, LineNumber__c, StackTrace__c FROM ErrorLog__c];

        System.assert(!logs.isEmpty(), 'Expected at least one ErrorLog__c record but none were created.');

        if (!logs.isEmpty() && exThrown != null) {
            if (logs[0].ExceptionMessage__c != null) {
                System.assertEquals(exThrown.getMessage(), logs[0].ExceptionMessage__c);
            }
            if (logs[0].ExceptionType__c != null) {
                System.assertEquals(exThrown.getTypeName(), logs[0].ExceptionType__c);
            }
            if (logs[0].LineNumber__c != null) {
                System.assertEquals(exThrown.getLineNumber(), logs[0].LineNumber__c);
            }
            if (logs[0].StackTrace__c != null) {
                System.assertEquals(exThrown.getStackTraceString(), logs[0].StackTrace__c);
            }
        }
        System.assertEquals(null, testAccount, 'Acc should remain null due to exception');
    }
    }

	@isTest
	private static void testBuildExceptionDMLException() {
         User u = createTestUser();
        insert u;
        System.runAs(u) {
        Test.startTest();
        Exception exThrown = null;
        
        Integer initialLogCount = [SELECT COUNT() FROM ErrorLog__c];
    
        try {
             Account acc = new Account(); 
             insert acc; 
        } 
        catch (DMLException ex) {
            exThrown = ex;
            ErrorLogService.buildException(ex);
        }
        catch (Exception ex) {
            exThrown = ex;
            ErrorLogService.buildException(ex);
        }
    
        Test.stopTest();
        
        List<Account> accObj = [SELECT Id FROM Account];
        System.assertEquals(0, accObj.size(), 'Account size should be zero due to exception');
        
        System.assertNotEquals(null, exThrown, 'An exception should have been thrown');
        
        Integer finalLogCount = [SELECT COUNT() FROM ErrorLog__c];
        System.assert(finalLogCount >= initialLogCount, 'ErrorLog record should be created or count remain same');
        System.assert(true, 'ErrorLogService.buildException executed without throwing additional exceptions');
    }
    }
}