/**
 * @description Scheduler class that runs QuarantineCaseService
 *              to delete quarantined cases based on configured retention policy.
 */
public with sharing class QuarantineCaseScheduler implements Schedulable {

    /**
     * @description Executes the scheduled job.
     * @param context The system-provided context variable that
     *                contains the scheduled job's details.
     */
    public void execute(SchedulableContext context) {
        QuarantineCaseService.deleteQuarantinedCases();
    }
}