/**
 * Apex controller for managing Meeting_Agenda_Item_Comment__c records.
 * Provides  methods for creating, updating, and deleting agenda item comments,
 * changing comment reporters, and checking user permissions based on meeting settings and participant status.
 */
public without sharing class MeetingAgendaItemCommentsController {
    private static final String APEX_CLASS_NAME = MeetingAgendaItemCommentsController.class.getName();

    @AuraEnabled
    public static Meeting_Agenda_Item_Comment__c changeReporter(String recordId, String reporterId) {
        try {
            Meeting_Agenda_Item_Comment__c meetingAgendaItemComment = [
                    SELECT Id,Reporter__c
                    FROM Meeting_Agenda_Item_Comment__c
                    WHERE Id = :recordId
                    WITH USER_MODE
                    LIMIT 1
            ];

            meetingAgendaItemComment.Reporter__c = reporterId;
            update as user meetingAgendaItemComment;
            return meetingAgendaItemComment;
        } catch (Exception ex) {
            throw new AuraHandledException(ex.getMessage());
        }
    }

    @AuraEnabled
    public static Meeting_Agenda_Item_Comment__c changeComment(String recordId, String description) {
        try {
            Meeting_Agenda_Item_Comment__c meetingAgendaItemComment = [
                    SELECT Id, Description__c
                    FROM Meeting_Agenda_Item_Comment__c
                    WHERE Id = :recordId
                    WITH USER_MODE
                    LIMIT 1
            ];
            meetingAgendaItemComment.Description__c = description;
            update as user meetingAgendaItemComment;
            return meetingAgendaItemComment;
        } catch (Exception ex) {
            throw new AuraHandledException(ex.getMessage());
        }
    }

    @AuraEnabled
    public static void deleteComment(String recordId) {
        try {
            delete as user [
                    SELECT Id
                    FROM Meeting_Agenda_Item_Comment__c
                    WHERE Id = :recordId
                    WITH USER_MODE
                    LIMIT 1
            ];
        } catch (Exception ex) {
            throw new AuraHandledException(ex.getMessage());
        }

    }

    @AuraEnabled
    public static Boolean checkPermission(String userEmail, String agendaId, String organizerEmail) {
        Boolean result = false;
        Meeting_Agenda_Item__c meetingItem = [
            SELECT Id, agendarunner__Meeting__r.agendarunner__Is_Public_Agenda_Creation_Allowed__c, agendarunner__Meeting__c 
            FROM Meeting_Agenda_Item__c 
            WHERE Id =:agendaId 
            WITH USER_MODE
            LIMIT 1
        ];
        Set<String> emails = new Set<String>();
        for (agendarunner__Meeting_Participant__c meetingParticipant : [
            SELECT Id, agendarunner__Contact__r.Email
            FROM agendarunner__Meeting_Participant__c
            WHERE agendarunner__Meeting__c = :meetingItem.agendarunner__Meeting__c
            AND agendarunner__Is_Primary__c = TRUE
            WITH USER_MODE
            LIMIT 1000
        ]) {
            emails.add(meetingParticipant.agendarunner__Contact__r.Email);
        }
        emails.add(organizerEmail);
        if (meetingItem.agendarunner__Meeting__r.agendarunner__Is_Public_Agenda_Creation_Allowed__c || emails.contains(userEmail)) {
            result = true;
        }
        return result;
    }


    @AuraEnabled
    public static Meeting_Agenda_Item_Comment__c createComment(String userId, String agendaId, String comment) {
        try {
            Meeting_Agenda_Item_Comment__c meetingAgendaItemComment = new Meeting_Agenda_Item_Comment__c(
                    Reporter__c = userId,
                    Meeting_Agenda_Item__c = agendaId,
                    Description__c = comment.escapeHtml4()
            );

            insert as user meetingAgendaItemComment;

            return [
                    SELECT Id,
                        Description__c,
                        Name,
                        Parent__c,
                        Priority__c,
                        Reporter__c,
                        Reporter__r.Id,
                        Reporter__r.Name,
                        Meeting_Agenda_Item__c,
                        Type__c,
                        CreatedDate
                    FROM Meeting_Agenda_Item_Comment__c
                    WHERE Id = :meetingAgendaItemComment.Id
                    WITH USER_MODE
                    LIMIT 1
            ];
        } catch (Exception ex) {
            throw new AuraHandledException(ex.getMessage());
        }
    }
}