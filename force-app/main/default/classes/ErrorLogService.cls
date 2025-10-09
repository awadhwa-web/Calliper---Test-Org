/**
 * @description Service class for handling application error logging into ErrorLog__c object.
 */
public with sharing class ErrorLogService {
/**
     * @description Builds an ErrorLog__c record without saving it to the database.
     * @param errorMessage The exception message or custom error description.
     * @param className The name of the class where the error occurred.
     * @param methodName The name of the method where the error occurred.
     * @return An instance of ErrorLog__c with provided details populated.
     */
    public static ErrorLog__c buildErrorLog(String errorMessage, String className, String methodName) {
        ErrorLog__c log = new ErrorLog__c();
        log.ExceptionMessage__c = errorMessage;
        log.ClassName__c = className;
        log.MethodName__c = methodName;
        return log;
    }

    /**
     * @description Saves a list of ErrorLog__c records to the database, respecting field-level security.
     * @param logs A list of ErrorLog__c records to insert.
     */
    public static void saveErrorLogs(List<ErrorLog__c> logs) {
        if (!logs.isEmpty() && Schema.SObjectType.ErrorLog__c.isCreateable()) {
            SObjectAccessDecision decision = Security.stripInaccessible(AccessType.CREATABLE, logs);
            logs = (List<ErrorLog__c>) decision.getRecords();
             if (!logs.isEmpty()) {
                Database.insert(logs, AccessLevel.USER_MODE);
            }
        }
    }

   /**
     * @description Creates and saves a single ErrorLog__c record.
     * @param errorMessage The exception message or custom error description.
     * @param className The name of the class where the error occurred.
     * @param methodName The name of the method where the error occurred.
     */
    public static void logError(String errorMessage, String className, String methodName) {
        saveErrorLogs(new List<ErrorLog__c>{ buildErrorLog(errorMessage, className, methodName) });
    }

     /**
     * @description Builds an ErrorLog__c record from an Exception and persists it.
     *              Captures governor limits, stack trace, and DML exception details (if any).
     * @param ex The Exception to log.
     */
    public static void buildException(Exception ex) {
        try {
            String stackTrace = ex.getStackTraceString().substringBefore('\n');
            String className = stackTrace.substringAfter('.').substringBefore('.');
            String methodName = stackTrace.substringBefore(':').substringAfter(className).substringAfter('.');

            String queryLimit = '1. SOQL Queries used / SOQL Queries allowed: ' + Limits.getQueries() + '/' + Limits.getLimitQueries();
            String dmlLimit = '2. Number of records queried so far / Number allowed: ' + Limits.getDmlRows() + '/' + Limits.getLimitDmlRows();
            String dmlStat = '3. Number of DML statements used so far / Number allowed: ' + Limits.getDmlStatements() + '/' + Limits.getLimitDmlStatements();
            String cpuT = '4. Amount of CPU time (in ms) used so far / CPU usage time (in ms) allowed: ' + Limits.getCpuTime() + '/' + Limits.getLimitCpuTime();
            String apiCallout = '5. Number of Callouts made so far / Number of Callouts allowed: ' + Limits.getCallouts() + '/' + Limits.getLimitCallouts();

            ErrorLog__c log = new ErrorLog__c();
            log.MethodName__c = methodName;
            log.ClassName__c = className;
            log.ExceptionMessage__c = ex.getMessage();
            log.ExceptionType__c = ex.getTypeName();
            log.LineNumber__c = ex.getLineNumber();
            log.StackTrace__c = ex.getStackTraceString();
            log.Govt_Limit_in_Executing_Code__c = String.format(
                '{0}\n{1}\n{2}\n{3}\n{4}',
                new List<String>{ queryLimit, dmlLimit, dmlStat, cpuT, apiCallout }
            );

            // Check if the exception is a DML exception and set the DML-related fields if it is
            if (ex instanceof DMLException) {
                DMLException dmlEx = (DMLException) ex;
                if (dmlEx.getNumDml() > 0) {
                    log.DMLFieldNames__c = String.join(dmlEx.getDmlFieldNames(0), ',');
                    log.DMLFields__c = String.join(dmlEx.getDmlFields(0), ',');
                    log.DML_Id__c = dmlEx.getDmlId(0);
                    log.DML_Index__c = dmlEx.getDmlIndex(0);
                    log.DML_Message__c = dmlEx.getDmlMessage(0);
                    log.DML_Type__c = dmlEx.getDmlType(0).name();
                    log.Num_DML__c = dmlEx.getNumDml();
                }
            }
            saveErrorLogs(new List<ErrorLog__c>{ log });
        } catch (Exception loggingEx) {
             throw new DmlException(loggingEx.getMessage());
        }
    }
}