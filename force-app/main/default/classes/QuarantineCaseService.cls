/**
 * @description Service class to handle deletion of quarantined Case records.
 *              It determines quarantine age, finds eligible Cases in the quarantine queue,
 *              and deletes them while logging exceptions.
 */
public with sharing class QuarantineCaseService {
    /**
     * @description Deletes Cases that have been quarantined longer than the allowed age.
     *              Uses dynamic SOQL for flexibility and respects FLS/CRUD.
     */
    public static void deleteQuarantinedCases() {
        Integer quarantineAge = getQuarantineAge();
        Id qurantinedQueueId;

        if (!Test.isRunningTest()) {
            qurantinedQueueId = [SELECT Id, Name FROM Group WHERE (Type = :Label.constQueue AND Name = :Label.constQuarantine) WITH SECURITY_ENFORCED LIMIT 1].Id;
        }

        Datetime quarantineTime = Datetime.now().addDays(-quarantineAge);
        String query = 'SELECT Id FROM Case WHERE OwnerId = :qurantinedQueueId';
        query += ' AND CreatedDate < :quarantineTime';
        query += ' LIMIT 10000';
        List<Case> cases = Database.query(query);

        try {
            if (!cases.isEmpty() && Schema.SObjectType.Case.isDeletable()) {
                Database.delete(cases, false);
            }
        } catch (Exception ex) {
            ErrorLogService.buildException(ex);
        }
    }

    /**
     * @description Fetches quarantine age (in days) from custom metadata.
     * @return Number of days after which cases are eligible for deletion.
     */
    private static Integer getQuarantineAge() {
        Quarantine_Setting__mdt setting = Quarantine_Setting__mdt.getInstance(Label.constMetadataName);
        return (setting != null) ? (Integer) setting.Age__c : 90;
    }
}