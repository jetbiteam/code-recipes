/**
 * Apex controller for managing advanced settings operations including token encryption/decryption,
 * settings export/import, and email notifications. Provides secure token handling using AES256 encryption
 * and supports bulk settings management through JSON serialization.
 */
public with sharing class AdvancedSettingsComponentController {
    private static final String AES256_ALGORITHM = 'AES256';
    private static final String SUCCESS_MESSAGE = 'Completed';
    private static final String JSON_FILE_EXTENSION = '.json';

    private static Blob getTotalKey() {
        String totalKey = komunikadoint__Sync_settings__c.getValues(KomunikadoConstants.SYNC_SETTINGS_NAME).komunikadoint__Encryption_Key__c;
        return EncodingUtil.base64Decode(totalKey);
    }

    @AuraEnabled
    public static String encryptToken(String token) {
        try {
            Blob tokenBlob = Blob.valueOf(token);
            Blob encrypted = Crypto.encryptWithManagedIV(AES256_ALGORITHM, getTotalKey(), tokenBlob);
            return EncodingUtil.base64Encode(encrypted);
        } catch (Exception exception) {
            throw new AuraHandledException('Encryption failed: ' + exception.getMessage());
        }
    }

    @AuraEnabled
    public static String decryptToken(String encryptedToken) {
        try {
            Blob encryptedTokenBlob = EncodingUtil.base64Decode(encryptedToken);
            Blob decrypted = Crypto.decryptWithManagedIV(AES256_ALGORITHM, getTotalKey(), encryptedTokenBlob);
            return decrypted.toString();
        } catch (Exception exception) {
            throw new AuraHandledException('Decryption failed: ' + exception.getMessage());
        }
    }

    @AuraEnabled
    public static String exportSettings() {
        try {
            return AllSettingsWrapper.readAllSettings();
        } catch (Exception exception) {
            throw new AuraHandledException('Export failed: ' + exception.getMessage());
        }
    }

    @AuraEnabled
    public static String applySettings(Boolean removeExisting, String email, String jsonString, String messageToSend) {
        try {
            AllSettingsWrapper allSettings = deserializeSettings(jsonString);
            AllSettingsWrapper.applyAllSettings(removeExisting, allSettings);
            
            if (String.isNotBlank(email)) {
                sendSettingsEmail(email, jsonString, messageToSend);
            }
            
            return SUCCESS_MESSAGE;
        } catch (Exception exception) {
            throw new AuraHandledException('Apply settings failed: ' + exception.getMessage());
        }
    }

    private static AllSettingsWrapper deserializeSettings(String jsonString) {
        return (AllSettingsWrapper) JSON.deserialize(jsonString, AllSettingsWrapper.class);
    }

    private static void sendSettingsEmail(String email, String attachmentBody, String messageBody) {
        Messaging.SingleEmailMessage message = createEmailMessage(email, attachmentBody, messageBody);
        List<Messaging.SendEmailResult> results = Messaging.sendEmail(new Messaging.Email[] { message });
        
        if (!results.isEmpty() && !results[0].isSuccess()) {
            String errorMessage = extractEmailError(results[0]);
            throw new AuraHandledException('Email sending failed: ' + errorMessage);
        }
    }

    private static String extractEmailError(Messaging.SendEmailResult result) {
        if (result.getErrors() != null && !result.getErrors().isEmpty()) {
            return result.getErrors()[0].getMessage();
        }
        return 'Unknown error';
    }

    private static Messaging.SingleEmailMessage createEmailMessage(String email, String attachmentBody, String messageBody) {
        Messaging.SingleEmailMessage message = new Messaging.SingleEmailMessage();
        Messaging.EmailFileAttachment attachment = new Messaging.EmailFileAttachment();
        attachment.setBody(Blob.valueOf(attachmentBody));
        attachment.setFileName(System.Label.Backup_File_Name + JSON_FILE_EXTENSION);
        
        String subject = System.Label.Settings_Removal_Notification_Email_Title + ' ' + 
                        UserInfo.getFirstName() + ' ' + UserInfo.getLastName();
        
        message.setSubject(subject);
        message.setPlainTextBody(messageBody);
        message.setFileAttachments(new List<Messaging.EmailFileAttachment> { attachment });
        message.setToAddresses(new String[] { email });
        
        return message;
    }
}