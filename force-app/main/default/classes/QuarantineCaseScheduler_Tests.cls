@isTest
public with sharing class QuarantineCaseScheduler_Tests {

    @isTest
    static void testExecute() {
        // Create a test user to use in System.runAs
        Profile p = [SELECT Id FROM Profile WHERE Name = 'System Administrator' LIMIT 1];
        User u = new User(
            Alias = 'tuser',
            Email = 'testuser@example.com',
            EmailEncodingKey = 'UTF-8',
            LastName = 'Test',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            ProfileId = p.Id,
            TimeZoneSidKey = 'America/Los_Angeles',
            UserName = 'testuser' + System.currentTimeMillis() + '@example.com'
        );

        insert u;
        Test.startTest();
         System.runAs(u) {
        System.schedule('Test Job', '0 0 1 * * ?', new QuarantineCaseScheduler());
         }
        Test.stopTest();

        List<Case> cases = [SELECT Id FROM Case WHERE Owner.Name = 'Quarantine'];
        System.assertEquals(0, cases.size());
    }
}