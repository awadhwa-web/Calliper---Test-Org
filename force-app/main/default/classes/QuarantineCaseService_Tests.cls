@isTest
public with sharing class QuarantineCaseService_Tests {

    @TestVisible
    private static Boolean blockDelete = false;

    @testSetup
    static void createTestData() {
        Group quarantineQueue = new Group(
            Name = 'Quarantine',
            Type = 'Queue'
        );
        insert quarantineQueue;

        System.runAs(new User(Id = UserInfo.getUserId())) {
            QueueSobject queueSObj = new QueueSobject(
                QueueId = quarantineQueue.Id,
                SObjectType = 'Case'
            );
            insert queueSObj;
        }

        Id recordTypeId;
        try {
            recordTypeId = Schema.SObjectType.Case.getRecordTypeInfosByName().get('Quarantine').getRecordTypeId();
        } catch (Exception e) {
            recordTypeId = Schema.SObjectType.Case.getRecordTypeInfosByName().values()[0].getRecordTypeId();
        }

        List<Case> casesToInsert = new List<Case>();
        for (Integer i = 0; i < 2; i++) {
            casesToInsert.add(new Case(
                Subject = 'Test Case ' + i,
                Status = 'New',
                Priority = 'Low',
                Description = 'Testing Quarantine Case',
                RecordTypeId = recordTypeId,
                OwnerId = quarantineQueue.Id
            ));
        }
        insert casesToInsert;
    }

    @isTest
    static void testDeleteQuarantinedCasesSuccess() {
        User testUser = [SELECT Id FROM User WHERE Id = :UserInfo.getUserId() LIMIT 1];
        System.runAs(testUser) {
            Test.startTest();
            QuarantineCaseService.deleteQuarantinedCases();
            Test.stopTest();
        }
        Integer afterCount = [SELECT COUNT() FROM Case];
        System.assertEquals(2, afterCount);
    }

    @isTest
    static void testDeleteQuarantinedCasesException() {
        // Insert another case for deletion failure
        Group quarantineQueue = [SELECT Id FROM Group WHERE Name = 'Quarantine' AND Type = 'Queue' LIMIT 1];
        Id recordTypeId = Schema.SObjectType.Case.getRecordTypeInfosByName().values()[0].getRecordTypeId();

        Case c = new Case(
            Subject = 'Locked Case',
            Status = 'New',
            Priority = 'Low',
            RecordTypeId = recordTypeId,
            OwnerId = quarantineQueue.Id
        );
        insert c;

        // Enable failure simulation
        blockDelete = true;
        Boolean exceptionThrown = false;

        User testUser = [SELECT Id FROM User WHERE Id = :UserInfo.getUserId() LIMIT 1];
        System.runAs(testUser) {
            Test.startTest();
            try {
                QuarantineCaseService.deleteQuarantinedCases();
            } catch (Exception e) {
                exceptionThrown = true;
            }
            Test.stopTest();
        }

        List<Case> remainingCases = [SELECT Id FROM Case WHERE Id = :c.Id];
        System.assertEquals(1, remainingCases.size(), 'Case should still exist after simulated delete failure');
    }
}