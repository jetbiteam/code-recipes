/**
 * Batch class for processing code files through automated code review.
 * Processes metadata files in batches, sends code blocks to the review service,
 * and updates the review history record upon completion. Supports callouts for
 * external code review API integration.
 */
public with sharing class CodeReviewBatch implements Database.Batchable<String>, Database.Stateful, Database.AllowsCallouts {
    
    private Map<String, Map<String, String>> metadataContent;
    private String reviewHistoryId;
    private Integer totalFiles;
    public Integer batchSize;
    
    public CodeReviewBatch(Map<String, Map<String, String>> metadataContent, String reviewHistoryId) {
        this.metadataContent = metadataContent;
        this.reviewHistoryId = reviewHistoryId;
        this.totalFiles = 0;
        
        for (String metadataType : metadataContent.keySet()) {
            this.totalFiles += metadataContent.get(metadataType).size();
        }
        this.batchSize = 1;
    }
    
    public Iterable<String> start(Database.BatchableContext bc) {
        try {
            List<String> fileIdentifiers = new List<String>();
            for (String metadataType : metadataContent.keySet()) {
                Map<String, String> filesMap = metadataContent.get(metadataType);
                for (String fileName : filesMap.keySet()) {
                    fileIdentifiers.add(metadataType + ':' + fileName);
                }
            }
            
            return fileIdentifiers;
        } catch (Exception batchException) {
            LogUtils.logException('CodeReviewBatch.start', batchException);
            throw batchException;
        }
    }
    
    public void execute(Database.BatchableContext bc, List<String> fileIdentifiersList) {
        try {
            List<String> codeBlocks = new List<String>();
            Map<String, String> batchFiles = new Map<String, String>(); 
            for (String fileIdentifier : fileIdentifiersList) {
                List<String> parts = fileIdentifier.split(':');
                String metadataType = parts[0];
                String fileName = parts[1];
                
                if (metadataContent.containsKey(metadataType) && 
                    metadataContent.get(metadataType).containsKey(fileName)) {
                    String codeContent = metadataContent.get(metadataType).get(fileName);
                    codeBlocks.add(fileName + ' (' + metadataType + '):\n' + codeContent);
                    batchFiles.put(fileIdentifier, fileName);
                }
            }
            
            if (!codeBlocks.isEmpty()) {
                String reviewResult = CodeReviewService.sendCodeForReview(codeBlocks);
                CodeReviewService.processReviewResult(reviewResult, this.reviewHistoryId, batchFiles);
            }
        } catch (Exception batchException) {
            LogUtils.logException('CodeReviewBatch.execute', batchException);
            throw batchException;
        }
    }
    
    public void finish(Database.BatchableContext bc) {
        try {
            Code_Review_History__c history = [
                SELECT Id, Review_Status__c, Completed_At__c, Total_Batches_Processed__c 
                FROM Code_Review_History__c 
                WHERE Id = :reviewHistoryId 
                WITH USER_MODE
                LIMIT 1
            ];
            
            history.Review_Status__c = 'Completed';
            history.Review_Summary__c = 'Code review completed';
            history.Completed_At__c = Datetime.now();
            history.Total_Batches_Processed__c = Math.ceil((Decimal)totalFiles / batchSize);
            
            update as user history;
            
        } catch (Exception batchException) {
            LogUtils.logException('CodeReviewBatch.finish', batchException);
        }
    }
}