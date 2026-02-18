
/**
 * Trigger handler for Shelf_Notification__c records that processes and sends email notifications.
 * Handles email distribution by converting external email addresses to Salesforce users when possible,
 * renders email templates, and sends notifications to both internal users and external email addresses.
 * Retrieves email configuration from associated Automation__c records.
 */
 public with sharing class ShelfNotificationTriggerHandler {
    private static final Smart_Shelf_General__c settings = Smart_Shelf_General__c.getOrgDefaults();

    public static void onAfterInsert(List<Shelf_Notification__c> newNotifications, Map<Id, Shelf_Notification__c> newNotificationMap) {
        List<NotificationWrapper> wrapper = createNotificationWrapper(newNotifications);
        setEmailListForWrapper(wrapper);
        sendNotificationEmail(wrapper);
    }

    public static List<NotificationWrapper> createNotificationWrapper(List<Shelf_Notification__c> newNotifications) {
        List<NotificationWrapper> notificationWrapperList = new List<NotificationWrapper>();
        for (Shelf_Notification__c notification : newNotifications) {
            NotificationWrapper notificationWrapper = new NotificationWrapper();
            notificationWrapper.notification = notification;
            notificationWrapper.emailsToNotify = new Set<String>();
            notificationWrapper.automation = notification.Automation__r;
            notificationWrapper.usersToNotify = new Set<Id>();
            notificationWrapperList.add(notificationWrapper);
        }
        return notificationWrapperList;
    }

    public static void sendNotificationEmail(List<NotificationWrapper> wrapList) {
        EmailTemplate emailTemplate = getEmailTemplate(settings.Email_Template_Name__c);
        List<Messaging.SingleEmailMessage> emails = new List<Messaging.SingleEmailMessage>();
        Set<String> emailSet = new Set<String>();

        for (NotificationWrapper notificationWrapper : wrapList) {
            for (String email : notificationWrapper.emailList) {
                if (email == notificationWrapper.ownerEmail()) {
                    notificationWrapper.usersToNotify.add(notificationWrapper.notification.Shelf__r.OwnerId);
                } else {
                    notificationWrapper.emailsToNotify.add(email);
                    emailSet.add(email);
                }
            }
        }

        if (!emailSet.isEmpty()) {
            for (User user : [SELECT Id, Email FROM User WHERE Email IN : emailSet WITH USER_MODE LIMIT 5000]) {
                for (NotificationWrapper notificationWrapper : wrapList) {
                    if (notificationWrapper.emailsToNotify.contains(user.Email)) {
                        notificationWrapper.usersToNotify.add(user.Id);
                        notificationWrapper.emailsToNotify.remove(user.Email);
                    }
                }
            }
        }

        emails.addAll(createEmailMessages(wrapList, emailTemplate));

        SmartShelfHandler.sendEmail(emails);
    }

    private static void setEmailListForWrapper(List<NotificationWrapper> wrapList) {
        Set<Id> automationSet = new Set<Id>();
        Map<Id, NotificationWrapper> automationWrap = new Map<Id, NotificationWrapper>();
        for (NotificationWrapper wrapper : wrapList) {
            automationWrap.put(wrapper.notification.Automation__c, wrapper);
            automationSet.add(wrapper.notification.Automation__c);
        }
        for (Automation__c automation : [SELECT Id, Email_Addresses__c, Email_Subject__c FROM Automation__c WHERE Id IN : automationSet WITH USER_MODE LIMIT 10000]) {
            automationWrap.get(automation.Id).subject = automation.Email_Subject__c;
            automationWrap.get(automation.Id).setEmailList(automation.Email_Addresses__c);
        }
    }

    private static List<Messaging.SingleEmailMessage> createEmailMessages(List<NotificationWrapper> wrapList, EmailTemplate emailTemplate) {
        List<Messaging.SingleEmailMessage> emails = new List<Messaging.SingleEmailMessage>();
        
        for (NotificationWrapper notificationWrapper : wrapList) {
            for (Id userId : notificationWrapper.usersToNotify) {
                Messaging.SingleEmailMessage email = Messaging.renderStoredEmailTemplate(emailTemplate.Id, userId, notificationWrapper.getId());
                email.setSaveAsActivity(false);
                emails.add(email);
            }

            if (!notificationWrapper.emailsToNotify.isEmpty()) {
                List<Messaging.SingleEmailMessage> messageList = new List<Messaging.SingleEmailMessage>();
                Messaging.SingleEmailMessage message = Messaging.renderStoredEmailTemplate(emailTemplate.Id, UserInfo.getUserId(), notificationWrapper.getId());
                message.setSaveAsActivity(false);

                messageList.add(message);
                Savepoint sp = Database.setSavepoint();
                Messaging.sendEmail(messageList);
                Database.rollback(sp);
                for (Messaging.SingleEmailMessage email : messageList) {
                    Messaging.SingleEmailMessage emailToSend = new Messaging.SingleEmailMessage();
                    emailToSend.setToAddresses(new List<String>(notificationWrapper.emailsToNotify));
                    emailToSend.setHTMLBody(email.getHTMLBody());
                    emailToSend.setSubject(email.getSubject());
                    emails.add(emailToSend);
                }
            }
        }
        
        return emails;
    }

    private static EmailTemplate getEmailTemplate(String name) {
        return [
            SELECT Id, HtmlValue, subject 
            FROM EmailTemplate 
            WHERE Name = :name 
            WITH USER_MODE
            LIMIT 1
        ];
    }

    public class NotificationWrapper {
        public Shelf_Notification__c notification {get;set;}
        public Automation__c automation {get;set;}
        public String subject {get;set;}

        public Id getId() {
            return notification.Id;
        }

        public String ownerEmail() {
            return notification.Shelf__r.Owner.Email;
        }

        public Set<Id> usersToNotify {get;set;}
        public Set<String> emailsToNotify {get;set;}
        public List<String> emailList {get;set;}
        public void setEmailList(String emails) {
            emailList = emails.replaceAll('\\s+', '').split(',');
        }
    }
}