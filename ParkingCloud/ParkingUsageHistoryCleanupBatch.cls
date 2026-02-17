/**
 * Batch class to delete parkingcloud__Parking_lot_usage_history__c records until a specified created date.
 * This batch processes parking usage history records in chunks and removes old records to help with data cleanup.
 * 
 * Usage example:
   Date cutoffDate = Date.newInstance(2025, 9, 26);
   ParkingUsageHistoryCleanupBatch batch = new ParkingUsageHistoryCleanupBatch(cutoffDate);
   Database.executeBatch(batch);
 */
public with sharing class ParkingUsageHistoryCleanupBatch implements Database.Batchable<sObject>, Database.Stateful {
    
    private Date cutoffDate;
    private Integer totalProcessed = 0;
    private Integer totalDeleted = 0;
    private List<String> errors = new List<String>();
    
    public ParkingUsageHistoryCleanupBatch(Date cutoffDate) {
        this.cutoffDate = cutoffDate;
    }
    
    public Database.QueryLocator start(Database.BatchableContext bc) {
        String query = 'SELECT Id, CreatedDate FROM parkingcloud__Parking_lot_usage_history__c WHERE CreatedDate < :cutoffDate';
        return Database.getQueryLocator(query);
    }
    
    public void execute(Database.BatchableContext bc, List<parkingcloud__Parking_lot_usage_history__c> scope) {
        try {
            Database.DeleteResult[] results = Database.delete(scope, false);
            
            Integer deletedInThisBatch = 0;
            for (Integer i = 0; i < results.size(); i++) {
                Database.DeleteResult result = results[i];
                if (result.isSuccess()) {
                    deletedInThisBatch++;
                } else {
                    String errorMsg = 'Failed to delete parking usage history record with Id: ' + scope[i].Id;
                    for (Database.Error err : result.getErrors()) {
                        errorMsg += ' - ' + err.getStatusCode() + ': ' + err.getMessage();
                    }
                    errors.add(errorMsg);
                }
            }
            
            totalProcessed += scope.size();
            totalDeleted += deletedInThisBatch;
            
        } catch (Exception e) {
            String errorMsg = 'Exception during batch execution: ' + e.getMessage() + ' - Stack trace: ' + e.getStackTraceString();
            errors.add(errorMsg);
        }
    }
    
    public void finish(Database.BatchableContext bc) {
        AsyncApexJob job = [
			SELECT Id, Status, JobItemsProcessed, TotalJobItems, NumberOfErrors, CreatedBy.Email
            FROM AsyncApexJob 
            WHERE Id = :bc.getJobId()
		];
        
        String subject = 'Parking Usage History Cleanup Batch Job Completed';
        String body = 'The Parking Usage History Cleanup Batch job has completed.\n\n';
        body += 'Job Status: ' + job.Status + '\n';
        body += 'Batches Processed: ' + job.JobItemsProcessed + ' of ' + job.TotalJobItems + '\n';
        body += 'Total Records Processed: ' + totalProcessed + '\n';
        body += 'Total Records Deleted: ' + totalDeleted + '\n';
        body += 'Cutoff Date: ' + cutoffDate + '\n';
        
        if (job.NumberOfErrors > 0 || !errors.isEmpty()) {
            body += 'Number of Errors: ' + job.NumberOfErrors + '\n';
            if (!errors.isEmpty()) {
                body += 'Error Details:\n';
                for (String error : errors) {
                    body += '- ' + error + '\n';
                }
            }
        }
        
        if (String.isNotBlank(job.CreatedBy.Email)) {
            try {
                Messaging.SingleEmailMessage mail = new Messaging.SingleEmailMessage();
                String[] toAddresses = new String[] { job.CreatedBy.Email };
                mail.setToAddresses(toAddresses);
                mail.setSubject(subject);
                mail.setPlainTextBody(body);
                Messaging.sendEmail(new Messaging.SingleEmailMessage[] { mail });
            } catch (Exception e) {
                System.debug('Failed to send email notification: ' + e.getMessage());
            }
        }
    }
}