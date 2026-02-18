/**
 * REST endpoint for processing Eternity webhook events.
 * Handles authentication, validates webhook actions, creates staging records,
 * and returns appropriate HTTP responses for success and error scenarios.
 */
@RestResource(urlMapping='/eternityWebhook/*')
global with sharing class WebhookProcessorREST {

    private static final Map<String, String> RECORD_TYPE_MAPPING = new Map<String, String> {
         'conversationStarted' => 'Conversation_Started',
         'leadCreated' => 'Lead_Created',
         'caseCreated' => 'Case_Created',
         'subscriptionCreated' => 'User_Subscribed'
    };
    private static final Integer HTTP_STATUS_OK = 200;
    private static final Integer HTTP_STATUS_ERROR = 500;
    private static final String WEBHOOK_PATH_PREFIX = 'eternityWebhook/';
    private static final Integer ERROR_MESSAGE_MAX_LENGTH = 250;

    @HttpPost
    global static void webhookListener() {
        RestResponse response = RestContext.response;
        RestRequest request = RestContext.request;

        if (!AuthenticationRest.verifyRequest(request)) {
            response.responseBody = Blob.valueOf(System.Label.Invalid_API_Key_Mess);
            response.statusCode = 401;
            return;
        }

        try {
            String methodName = extractMethodName(request.requestURI);
            if (!RECORD_TYPE_MAPPING.containsKey(methodName)) {
                throw new System.CalloutException('Incorrect action: ' + methodName);
            }
            
            Map<String, Object> webhookData = (Map<String, Object>) JSON.deserializeUntyped(request.requestBody.toString());
            Map<String, String> webhookHeaders = request.headers;
            
            Id stagingRecordId = createStagingRecord(webhookData, webhookHeaders, methodName, null);
            response.responseBody = Blob.valueOf('OK. Id: ' + stagingRecordId);
            response.statusCode = HTTP_STATUS_OK;
        } catch (Exception exception) {
            handleWebhookError(response, request, exception);
        }
    }

    private static String extractMethodName(String requestURI) {
        String uriWithoutQuery = requestURI.substringBeforeLast('?');
        return uriWithoutQuery.substringAfterLast(WEBHOOK_PATH_PREFIX);
    }

    private static void handleWebhookError(RestResponse response, RestRequest request, Exception exception) {
        try {
            String methodName = extractMethodName(request.requestURI);
            Map<String, Object> webhookData = (Map<String, Object>) JSON.deserializeUntyped(request.requestBody.toString());
            Map<String, String> webhookHeaders = request.headers;
            
            Id stagingRecordId = createStagingRecord(webhookData, webhookHeaders, methodName, exception);
            String errorMessage = 'Error: ' + exception.getMessage() + ' (Staging Id: ' + stagingRecordId + ')';
            response.responseBody = Blob.valueOf(errorMessage);
            response.statusCode = HTTP_STATUS_ERROR;
        } catch (Exception errorException) {
            response.responseBody = Blob.valueOf('Error: ' + errorException.getMessage());
            response.statusCode = HTTP_STATUS_ERROR;
        }
        LogUtil.logException(exception);
    }

    private static Id createStagingRecord(Map<String, Object> webhookData, Map<String, String> webhookHeaders, String method, Exception exception) {
        Staging__c stagingRecord = new Staging__c();
        String recordTypeName = RECORD_TYPE_MAPPING.get(method);
        stagingRecord.RecordTypeId = Schema.SObjectType.Staging__c
            .getRecordTypeInfosByDeveloperName()
            .get(recordTypeName)
            .getRecordTypeId();
        stagingRecord.Eternity_ID__c = (String) webhookData.get('conversationID');
        stagingRecord.JSON_Data__c = JSON.serialize(webhookData);
        stagingRecord.HTTP_Headers_JSON__c = JSON.serialize(webhookHeaders);
        
        if (exception != null) {
            String errorMessage = exception.getMessage();
            stagingRecord.Error_Message__c = errorMessage;
            stagingRecord.Error_Message_Short__c = errorMessage.abbreviate(ERROR_MESSAGE_MAX_LENGTH) + '...';
        }
        
        StagingHelper.insertStagingRecord(stagingRecord);
        return stagingRecord.Id;
    }
}