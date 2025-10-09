/**
 * @description Trigger handler for Case object.
 *              Encapsulates trigger context and routes execution to appropriate methods.
 */
public with sharing class CaseTriggerHandler {
    /**
     * @description Main entry point for Case trigger handler.
     */
    public static void handle() {
        if (Trigger.isBefore) {
            if (Trigger.isInsert) {
                onBeforeInsert(Trigger.new);
            } else if (Trigger.isUpdate) {
                onBeforeUpdate(Trigger.new);
            }
        }
    }
 /**
     * @description Logic for before-insert Case trigger.
     * @param triggerContext List of Case records from Trigger.new.
     */
    public static void onBeforeInsert(List<Case> triggerContext) {
        CaseFilterController.updateOwnerIfRequiredToBeFiltered(triggerContext);
    }

/**
     * @description Logic for before-update Case trigger.
     * @param triggerContext List of Case records from Trigger.new.
     */
    public static void onBeforeUpdate(List<Case> triggerContext) {
        CaseFilterController.updateOwnerIfRequiredToBeFiltered(triggerContext);
    }
}