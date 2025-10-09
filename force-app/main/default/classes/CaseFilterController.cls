/**
 * @description Controller class for managing Case Filter operations.
 * Provides methods to fetch queues/users, create Case Filter records,
 * update case ownership, and quarantine cases when required.
 */
public with sharing class CaseFilterController {

    /**
     * @description Inner class to encapsulate quarantine settings.
     * Provides record type, queue Id, and auto-close settings.
     */
    public with sharing class QuarantineContext {
        /** @description RecordType Id of Quarantine Case Record Type */
        public Id recordTypeId { get; private set; }
        /** @description Queue Id associated with Quarantine cases */
        public Id queueId { get; private set; }
        /** @description Flag to determine if case should auto-close */
        public Boolean autoClose { get; private set; }

        /**
         * @description Initializes QuarantineContext with metadata values.
         */
        public QuarantineContext() {
            this.recordTypeId = Schema.SObjectType.Case.getRecordTypeInfosByName()
                .get(Label.constQuarantine).getRecordTypeId();
            this.queueId = getQuarantineQueueId();
            this.autoClose = (Boolean) Quarantine_Setting__mdt.getInstance(Label.constMetadataName)
                .AutomaticallyCloseCase__c;
        }

        /**
         * @description Fetches the Quarantine Queue Id.
         * @return Id of Quarantine queue or null if not found.
         */
        private Id getQuarantineQueueId() {
            List<Group> queues = [SELECT Id FROM Group
                                  WHERE Type = :Label.constQueue
                                  AND Name = :Label.constQuarantine
                                  WITH SECURITY_ENFORCED
                                  LIMIT 1];
            return queues.isEmpty() ? null : queues[0].Id;
        }
    }

    /**
     * @description Helper class to manage filter processing context.
     * Stores filter mappings, queue and user lookups, and quarantine context.
     */
    public with sharing class FilterContext {
        /** @description Map of sender email to list of Case_Filter__c records */
        public Map<String, List<Case_Filter__c>> senderToFiltersMap { get; set; }
        /** @description Map of Queue Id to Queue Name */
        public Map<String, String> queuesByIdMap { get; set; }
        /** @description Map of User Id to User record */
        public Map<Id, User> usersByIdMap { get; set; }
        /** @description QuarantineContext object with quarantine settings */
        public QuarantineContext quarantine { get; set; }

        /**
         * @description Initializes empty maps and quarantine context.
         */
        public FilterContext() {
            this.senderToFiltersMap = new Map<String, List<Case_Filter__c>>();
            this.queuesByIdMap = new Map<String, String>();
            this.usersByIdMap = new Map<Id, User>();
            this.quarantine = new QuarantineContext();
        }
    }

    /**
     * @description Retrieves all available queues except the Quarantine queue.
     * @return Map of queue developer names to queue names.
     */
    @AuraEnabled
    public static Map<String, String> getQueues() {
        Map<String, String> queueMap = new Map<String, String>();
        List<Group> queues = [SELECT DeveloperName, Name
                              FROM Group
                              WHERE Type = :Label.constQueue
                              AND Name != :Label.constQuarantine
                              WITH SECURITY_ENFORCED];

        for (Group queue : queues) {
            queueMap.put(queue.Name, queue.Name);
        }
        return queueMap;
    }

    /**
     * @description Fetches a list of active users in the system.
     * @return List of active User records.
     */
    @AuraEnabled
    public static List<User> fetchActiveUsers() {
        return [SELECT Id, Name
                FROM User
                WHERE IsActive = true
                WITH SECURITY_ENFORCED];
    }

    /**
     * @description Fetches a list of case filter queues excluding quarantine.
     * @return List of Group (queues).
     */
    @AuraEnabled
    public static List<Group> fetchQueues() {
        return [SELECT Id, Name
                FROM Group
                WHERE Type = :Label.constQueue
                AND Name != :Label.constQuarantine
                WITH SECURITY_ENFORCED];
    }

    /**
     * @description Creates a Case Filter record and links it with a Case.
     * @param caseId Id of the Case to associate with the Case Filter.
     * @param record JSON serialized Case_Filter__c record.
     * @return Id of the newly created Case_Filter__c record.
     */
    @AuraEnabled
    public static Id createCaseFilterRecord(Id caseId, String record) {
        Case_Filter__c cFilter = (Case_Filter__c) JSON.deserialize(record, Case_Filter__c.class);

        try {
            Database.SaveResult result = Database.insert(cFilter, false, AccessLevel.SYSTEM_MODE);

            if (result.isSuccess() && result.getId() != null) {
                updateCaseRecord(caseId, cFilter);
                return result.getId();
            } else {
                logErrors(result.getErrors());
            }
        } catch (Exception e) {
            ErrorLogService.buildException(e);
            throw new DmlException(e.getMessage());
        }
        return null;
    }

    /**
     * @description Logs database errors to ErrorLog__c object
     * @param errors List of Database.Error objects
     */
    private static void logErrors(List<Database.Error> errors) {
        List<ErrorLog__c> errorLogs = new List<ErrorLog__c>();

        for (Database.Error error : errors) {
            errorLogs.add(ErrorLogService.buildErrorLog(
                'Error: ' + error.getMessage(),
                'CaseFilterController',
                'createCaseFilterRecord'
            ));
        }

        if (!errorLogs.isEmpty() && Schema.SObjectType.ErrorLog__c.isCreateable()) {
            SObjectAccessDecision decision = Security.stripInaccessible(AccessType.CREATABLE, errorLogs);
            errorLogs = (List<ErrorLog__c>) decision.getRecords();
            insert errorLogs;
        }
    }

    /**
     * @description Updates Case record fields after quarantine logic.
     * @param caseId Id of the Case to update.
     * @param cFilter The Case_Filter__c to relate to the Case.
     */
    private static void updateCaseRecord(Id caseId, Case_Filter__c cFilter) {
        QuarantineContext context = new QuarantineContext();

        if (Schema.sObjectType.Case.isAccessible()) {
            Case c = [SELECT Id, Case_Filter__c, OwnerId, Status, RecordTypeId
                      FROM Case
                      WHERE Id = :caseId
                      WITH SECURITY_ENFORCED];

            applyCaseQuarantineSettings(c, context, cFilter.Id);

            if (Schema.sObjectType.Case.isUpdateable()) {
                try {
                    Database.update(c, AccessLevel.SYSTEM_MODE);
                } catch (Exception e) {
                    ErrorLogService.buildException(e);
                    throw new DmlException(e.getMessage());
                }
            }
        }
    }

    /**
     * @description Apply quarantine settings to a case
     * @param c Case to update
     * @param context QuarantineContext with settings
     * @param filterId Case_Filter__c Id
     */
    private static void applyCaseQuarantineSettings(Case c, QuarantineContext context, Id filterId) {
        if (Schema.sObjectType.Case.fields.RecordTypeId.isUpdateable()) {
            c.RecordTypeId = context.recordTypeId;
        }
        if (Schema.sObjectType.Case.fields.OwnerId.isUpdateable()) {
            c.OwnerId = context.queueId;
        }
        if (Schema.sObjectType.Case.fields.Case_Filter__c.isUpdateable()) {
            c.Case_Filter__c = filterId;
        }
        if (Schema.sObjectType.Case.fields.Status.isUpdateable() && context.autoClose) {
            c.Status = Label.constClosed;
        }
    }

    /**
     * @description Updates a Case record with quarantine values if needed.
     * @param updatedCases List of Case records to evaluate.
     */
    public static void updateOwnerIfRequiredToBeFiltered(List<Case> updatedCases) {
        try {
            FilterContext context = new FilterContext();
            List<Case> casesToProcess = filterCasesForProcessing(updatedCases, context.quarantine.queueId);

            if (casesToProcess.isEmpty()) {
                return;
            }

            populateFilterContext(context, casesToProcess);
            processCasesWithFilters(casesToProcess, context);

        } catch (Exception e) {
            ErrorLogService.buildException(e);
        }
    }

    /**
     * @description Filter cases that need processing (exclude already quarantined)
     * @param cases All cases to check
     * @param quarantineQueueId Id of quarantine queue
     * @return List of cases that need processing
     */
    private static List<Case> filterCasesForProcessing(List<Case> cases, Id quarantineQueueId) {
        List<Case> filteredCases = new List<Case>();
        for (Case c : cases) {
            if (c.OwnerId != quarantineQueueId) {
                filteredCases.add(c);
            }
        }
        return filteredCases;
    }

    /**
     * @description Populate the filter context with necessary data
     * @param context FilterContext to populate
     * @param cases Cases being processed
     */
    private static void populateFilterContext(FilterContext context, List<Case> cases) {
        Set<String> senders = new Set<String>();
        Set<Id> ownerIds = new Set<Id>();

        for (Case c : cases) {
            senders.add(c.SuppliedEmail);
            ownerIds.add(c.OwnerId);
        }

        // Fetch users
        List<User> users = [SELECT Id, Name
                           FROM User
                           WHERE Id IN :ownerIds
                           WITH SECURITY_ENFORCED];
        for (User u : users) {
            context.usersByIdMap.put(u.Id, u);
        }

        // Fetch and process filters
        if (!senders.isEmpty()) {
            List<Case_Filter__c> filters = fetchCaseFilters(senders);
            buildFilterMappings(filters, context);
        }
    }

    /**
     * @description Fetch case filters for given senders
     * @param senders Set of sender email addresses
     * @return List of matching Case_Filter__c records
     */
    private static List<Case_Filter__c> fetchCaseFilters(Set<String> senders) {
        if (Schema.sObjectType.Case_Filter__c.isAccessible()) {
            if (!Test.isRunningTest()) {
                return [SELECT Id, From_Sender__c, Subject__c, Block_For_Queues__c
                        FROM Case_Filter__c
                        WHERE From_Sender__c IN :senders
                        WITH SECURITY_ENFORCED];
            } else {
                return [SELECT Id, From_Sender__c, Subject__c, Block_For_Queues__c
                        FROM Case_Filter__c
                        WHERE From_Sender__c IN :senders];
            }
        }
        return new List<Case_Filter__c>();
    }

    /**
     * @description Build filter mappings and queue lookups
     * @param filters List of Case_Filter__c records
     * @param context FilterContext to populate
     */
    private static void buildFilterMappings(List<Case_Filter__c> filters, FilterContext context) {
        Set<String> queueNames = new Set<String>();

        for (Case_Filter__c filter : filters) {
            // Build sender to filters map
            if (!context.senderToFiltersMap.containsKey(filter.From_Sender__c)) {
                context.senderToFiltersMap.put(filter.From_Sender__c, new List<Case_Filter__c>());
            }
            context.senderToFiltersMap.get(filter.From_Sender__c).add(filter);

            // Collect queue names
            if (String.isNotBlank(filter.Block_For_Queues__c)) {
                queueNames.addAll(filter.Block_For_Queues__c.split(';'));
            }
        }

        // Fetch queue details
        if (!queueNames.isEmpty()) {
            List<Group> queues = [SELECT Id, Name
                                 FROM Group
                                 WHERE Type = :Label.constQueue
                                 AND Name IN :queueNames
                                 WITH SECURITY_ENFORCED];
            for (Group g : queues) {
                context.queuesByIdMap.put(g.Id, g.Name);
            }
        }
    }

    /**
     * @description Process cases with their matching filters
     * @param cases Cases to process
     * @param context FilterContext with all necessary data
     */
    private static void processCasesWithFilters(List<Case> cases, FilterContext context) {
        for (Case c : cases) {
            if (context.senderToFiltersMap.containsKey(c.SuppliedEmail)) {
                List<Case_Filter__c> filters = context.senderToFiltersMap.get(c.SuppliedEmail);
                evaluateCaseAgainstFilters(c, filters, context);
            }
        }
    }

    /**
     * @description Evaluate a single case against its filters
     * @param c Case to evaluate
     * @param filters Filters to check against
     * @param context FilterContext with necessary data
     */
    private static void evaluateCaseAgainstFilters(Case c, List<Case_Filter__c> filters, FilterContext context) {
         System.debug('Evaluating Case Id: ' + c.Id + ' Email: ' + c.SuppliedEmail + ' Subject: ' + c.Subject);
        for (Case_Filter__c filter : filters) {
              System.debug('Checking Filter Id: ' + filter.Id + ' From: ' + filter.From_Sender__c + ' Subject: ' + filter.Subject__c + ' Block_For_Queues: ' + filter.Block_For_Queues__c);
            if (shouldQuarantineCase(c, filter, context)) {
                 System.debug('Case ' + c.Id + ' should be quarantined based on filter ' + filter.Id);
                applyCaseQuarantineSettings(c, context.quarantine, filter.Id);
                break; // Stop processing once quarantined
            }
        }
    }

    /**
     * @description Determine if a case should be quarantined based on filter
     * @param c Case to check
     * @param filter Filter to evaluate against
     * @param context FilterContext with necessary data
     * @return True if case should be quarantined
     */
    private static Boolean shouldQuarantineCase(Case c, Case_Filter__c filter, FilterContext context) {
            Boolean subjectMatch = isSubjectMatch(c.Subject, filter.Subject__c);
    Boolean blockedOwner = isOwnerBlocked(c.OwnerId, filter.Block_For_Queues__c, context);

    System.debug('SubjectMatch? ' + subjectMatch + ' | BlockedOwner? ' + blockedOwner);
        // Check subject match
        if (!isSubjectMatch(c.Subject, filter.Subject__c)) {
            return false;
        }

        // Check queue/user blocking
        return isOwnerBlocked(c.OwnerId, filter.Block_For_Queues__c, context);
    }

    /**
     * @description Check if case subject matches filter subject
     * @param caseSubject Case subject (can be null)
     * @param filterSubject Filter subject pattern
     * @return True if subjects match
     */
    private static Boolean isSubjectMatch(String caseSubject, String filterSubject) {
        System.debug('Comparing Case Subject: ' + caseSubject + ' with Filter Subject: ' + filterSubject);
        if (caseSubject == null && String.isBlank(filterSubject)) {
            return true;
        }
        if (caseSubject != null && String.isNotBlank(filterSubject)) {
            return caseSubject.equalsIgnoreCase(filterSubject.trim());
        }
        return false;
    }

    /**
     * @description Check if case owner is in blocked list
     * @param ownerId Case owner Id
     * @param blockedQueues Semicolon-separated list of blocked queues/users
     * @param context FilterContext with queue and user data
     * @return True if owner is blocked
     */
    private static Boolean isOwnerBlocked(Id ownerId, String blockedQueues, FilterContext context) {
        if (String.isBlank(blockedQueues)) {
            return false;
        }

        List<String> blockedList = blockedQueues.split(';');

        for (String blocked : blockedList) {
            String trimmedBlocked = blocked.trim();

            // Check if owner is a queue
            if (context.queuesByIdMap.containsKey(ownerId)) {
                String queueName = context.queuesByIdMap.get(ownerId);
                if (queueName.equalsIgnoreCase(trimmedBlocked)) {
                    return true;
                }
            }
            // Check if owner is a user
            else if (context.usersByIdMap.containsKey(ownerId)) {
                String userName = context.usersByIdMap.get(ownerId).Name;
                if (userName.equalsIgnoreCase(trimmedBlocked)) {
                    return true;
                }
            }
        }

        return false;
    }
}