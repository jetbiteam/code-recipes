/**
 * Service class that sends code blocks to Claude AI API for code review.
 * Uses custom settings (Claude_AI_API__c) for API configuration and handles
 * exceptions with logging.
 */
public with sharing class CodeReviewService {
    private static final Claude_AI_API__c  claudeApiSettings = Claude_AI_API__c.getOrgDefaults();
    private static final Integer MAX_TOKENS = Integer.valueOf(claudeApiSettings.Max_Tokens__c);
    private static final String MODEL_NAME = claudeApiSettings.Model_Name__c;
    private static final Integer API_TIMEOUT = Integer.valueOf(claudeApiSettings.API_Timeout__c);
    private static final String ROLE_NAME = claudeApiSettings.Role_Name__c;

    public static String sendCodeForReview(List<String> codeBlocks) {
        try {
            String prompt = constructReviewPrompt(codeBlocks);
            return makeClaudeAPICall(prompt);
        } catch (Exception ex) {
            LogUtils.logException('CodeReviewService.sendCodeForReview', ex);
            return 'Error: ' + ex.getMessage();
        }
    }

    private static String constructReviewPrompt(List<String> codeBlocks) {
        StaticResource staticResource = [
            SELECT Id, Body 
            FROM StaticResource 
            WHERE Name = 'prompt' 
            LIMIT 1
        ];
        List<String> promptParts = new List<String>{ staticResource.Body.toString(), '' };
        
        for(String code : codeBlocks) {
            promptParts.add('\n```\n' + code + '\n```\n');
        }
        
        return String.join(promptParts, '\n');
    }

    private static String makeClaudeAPICall(String prompt) {
        String result = 'Error: No content in response';
        
        try {
            Map<String, Object> requestBody = new Map<String, Object>{
                'model' => MODEL_NAME,
                'max_tokens' => MAX_TOKENS,
                'messages' => new List<Object>{
                    new Map<String, Object>{
                        'role' => ROLE_NAME,
                        'content' => prompt
                    }
                }
            };
            
            Map<String, String> headers = new Map<String, String>{
                'Content-Type' => 'application/json'
            };
            
            Map<String, Object> response = HttpUtils.sendJsonRequest(
                'callout:Claude_API', 
                'POST', 
                headers, 
                JSON.serialize(requestBody), 
                API_TIMEOUT
            );
            
            List<Object> contents = (List<Object>)response.get('content');
            if(!contents.isEmpty()) {
                Map<String, Object> content = (Map<String, Object>)contents[0];
                result = (String)content.get('text');
            }
        } catch(Exception ex) {
            LogUtils.logException('CodeReviewService.makeClaudeAPICall', ex);
            result = 'Error: ' + ex.getMessage();
        }
        
        return result;
    }

}