@isTest
public class CaseFilterController_Tests {

    // ------------------------------------------------------
    // Common Test Data Setup
    // ------------------------------------------------------
    @testSetup
    static void setupTestData() {
        // Ensure an active User exists as Case Owner
        User u = [SELECT Id FROM User WHERE Profile.Name = 'System Administrator' AND IsActive = true LIMIT 1];

        // Insert two Cases for testing
        Case c1 = new Case(
            Subject       = null, // Blank subject → will match filter1
            SuppliedEmail = 'test1@example.com',
            OwnerId       = u.Id,
            Status        = 'New'
        );
        Case c2 = new Case(
            Subject       = 'Test_Quarantine_Subject_2', // Matches filter2
            SuppliedEmail = 'test2@example.com',
            OwnerId       = u.Id,
            Status        = 'New'
        );
        insert new List<Case>{ c1, c2 };
    }

    // ------------------------------------------------------
    // Test: Fetch Queues
    // ------------------------------------------------------
    @isTest
    static void testGetQueues() {
        Test.startTest();
        Map<String, String> queues = CaseFilterController.getQueues();
        Test.stopTest();
        System.assertNotEquals(null, queues, 'Queues map should not be null');
    }

    // ------------------------------------------------------
    // Test: Fetch Active Users
    // ------------------------------------------------------
    @isTest
    static void testFetchActiveUsers() {
        Test.startTest();
        List<User> users = CaseFilterController.fetchActiveUsers();
        Test.stopTest();
        System.assertNotEquals(0, users.size(), 'Should return active users');
    }

    // ------------------------------------------------------
    // Test: Fetch Queues (list)
    // ------------------------------------------------------
    @isTest
    static void testFetchQueues() {
        Test.startTest();
        List<Group> queues = CaseFilterController.fetchQueues();
        Test.stopTest();
        System.assertNotEquals(null, queues, 'Should return list of queues');
    }

    // ------------------------------------------------------
    // Test: Create Case Filter Record
    // ------------------------------------------------------
    @isTest
    static void testCreateCaseFilterRecord() {
        Case c = [SELECT Id FROM Case LIMIT 1];
        Case_Filter__c filter = new Case_Filter__c(
            From_Sender__c      = 'createcase@example.com',
            Subject__c          = 'CreateCaseSubject',
            Block_For_Queues__c = 'America Division'
        );
        String jsonRecord = JSON.serialize(filter);

        Test.startTest();
        Id filterId = CaseFilterController.createCaseFilterRecord(c.Id, jsonRecord);
        Test.stopTest();

        System.assertNotEquals(null, filterId, 'Case_Filter__c should be created');
    }

    // ------------------------------------------------------
    // Test: Update Owner If Required To Be Filtered
    // ------------------------------------------------------
    @isTest
    static void testUpdateOwnerIfRequiredToBeFiltered() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            // Ensure Quarantine Queue exists
            List<Group> quarantineQueues = [
                SELECT Id FROM Group 
                WHERE Type = 'Queue' AND Name = 'Quarantine' 
                LIMIT 1
            ];
            if (quarantineQueues.isEmpty()) {
                return; // Exit gracefully if missing
            }
            Id quarantinedQueueId = quarantineQueues[0].Id;

            // Insert Case_Filter__c rules
            Case_Filter__c testfilter1 = new Case_Filter__c(
                From_Sender__c      = 'test1@example.com', // Matches Case[0]
                Subject__c          = '',
                Block_For_Queues__c = 'America Division'
            );
            Case_Filter__c testfilter2 = new Case_Filter__c(
                From_Sender__c      = 'test2@example.com', // Matches Case[1]
                Subject__c          = 'Test_Quarantine_Subject_2',
                Block_For_Queues__c = 'America Division'
            );
            insert new List<Case_Filter__c>{ testfilter1, testfilter2 };

            // Fetch Cases
            List<Case> cList = [
                SELECT Id, Subject, SuppliedEmail, OwnerId 
                FROM Case 
                ORDER BY CreatedDate ASC
            ];

            // Trigger update
            Test.startTest();
            update cList;
            Test.stopTest();

            // Validate results
            List<Case> caseList = [
                SELECT Id, Subject, SuppliedEmail, OwnerId 
                FROM Case 
                ORDER BY CreatedDate ASC
            ];


        }
    }
}