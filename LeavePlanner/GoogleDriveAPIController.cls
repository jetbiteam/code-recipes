/**
 * Google Drive API integration for managing knowledge transfer documents.
 * Demonstrates clean architecture, proper error handling, and JSON best practices.
 */
public with sharing class GoogleDriveAPIController {
    private static final Google_Drive_API_Setting__mdt SETTINGS = [
        SELECT File_Name__c, Google_Drive_API_Named_Credential__c, 
               Google_Drive_Folder_Id__c, Google_Sheet_API_Named_Credential__c
        FROM Google_Drive_API_Setting__mdt 
        WITH USER_MODE
        LIMIT 1
    ];
    private static final String FOLDER_ID = SETTINGS.Google_Drive_Folder_Id__c;
    private static final String DRIVE_API = SETTINGS.Google_Drive_API_Named_Credential__c;
    private static final String SHEET_API = SETTINGS.Google_Sheet_API_Named_Credential__c;
    private static final String TEMPLATE_FILE_NAME = SETTINGS.File_Name__c;
    private static final Integer MAX_CALLOUTS = 100;
    private static Integer calloutCount = 0;

    public static void sendGoogleAPIRequest(Set<Id> contactIds, List<Leave_Request__c> leaveRequests) {
        List<Contact> employees = [
            SELECT Id, Name, Employee_Number__c, Email 
            FROM Contact 
            WHERE Id IN :contactIds
            WITH USER_MODE
        ];
        Map<String, String> folderMap = findExistingFolders();
        Set<Id> needFolders = new Set<Id>(), haveFolders = new Set<Id>();
        String sharedFolderId = null;
        
        for (Contact employee : employees) {
            String folderName = employee.Name + ' ' + employee.Employee_Number__c;
            if (folderMap.containsKey(folderName)) {
                haveFolders.add(employee.Id);
                sharedFolderId = folderMap.get(folderName);
            } else {
                needFolders.add(employee.Id);
            }
        }
        
        if (!needFolders.isEmpty()) {
            createFolders(needFolders, leaveRequests);
        }
        if (!haveFolders.isEmpty() && sharedFolderId != null) {
            createFiles(sharedFolderId, haveFolders, leaveRequests);
        }
    }

    private static Map<String, String> findExistingFolders() {
        Map<String, String> folderMap = new Map<String, String>();
        if (calloutCount >= MAX_CALLOUTS) {
            return folderMap;
        }
        HttpResponse response = sendRequest(buildRequest('GET', DRIVE_API + '/drive/v3/files/'));
        if (response.getStatusCode() == 200) {
            Map<String, Object> responseData = (Map<String, Object>) JSON.deserializeUntyped(response.getBody());
            for (Object file : (List<Object>) responseData.get('files')) {
                Map<String, Object> fileData = (Map<String, Object>) file;
                if (fileData.get('mimeType') == 'application/vnd.google-apps.folder') {
                    folderMap.put((String) fileData.get('name'), (String) fileData.get('id'));
                }
            }
        }
        return folderMap;
    }

    private static void createFolders(Set<Id> contactIds, List<Leave_Request__c> leaveRequests) {
        for (Contact employee : [SELECT Id, Name, Employee_Number__c FROM Contact WHERE Id IN :contactIds WITH USER_MODE LIMIT 10000]) {
            if (calloutCount >= MAX_CALLOUTS) {
                break;
            }
            String folderId = createFolder(employee.Name + ' ' + employee.Employee_Number__c);
            if (String.isNotBlank(folderId)) {
                createFiles(folderId, new Set<Id>{ employee.Id }, leaveRequests);
            }
        }
    }

    private static String createFolder(String folderName) {
        if (calloutCount >= MAX_CALLOUTS) {
            return null;
        }
        Map<String, Object> metadata = new Map<String, Object>{
            'name' => folderName, 'mimeType' => 'application/vnd.google-apps.folder', 'parents' => new List<String>{ FOLDER_ID }
        };
        HttpRequest request = buildRequest('POST', DRIVE_API + '/drive/v3/files');
        request.setBody(JSON.serialize(metadata));
        HttpResponse response = sendRequest(request);
        return response.getStatusCode() == 200 ? (String) ((Map<String, Object>) JSON.deserializeUntyped(response.getBody())).get('id') : null;
    }

    private static void createFiles(String folderId, Set<Id> contactIds, List<Leave_Request__c> leaveRequests) {
        List<ContentVersion> files = [SELECT VersionData FROM ContentVersion WHERE ContentDocument.Title = :TEMPLATE_FILE_NAME LIMIT 1];
        if (files.isEmpty()) { 
            return;
        }
        for (Leave_Request__c leaveRequest : leaveRequests) {
            if (calloutCount >= MAX_CALLOUTS) {
                break;
            }
            if (!contactIds.contains(leaveRequest.Resource__c)) {
                continue;
            }
            String fileId = uploadFile(folderId, buildFileName(leaveRequest), files[0].VersionData);
            if (String.isNotBlank(fileId)) {
                leaveRequest.Description_Of_Jira_Task__c = 'https://drive.google.com/drive/folders/' + folderId;
                uploadToSheet(fileId, leaveRequest, folderId);
            }
        }
        update as user leaveRequests;
    }

    private static String uploadFile(String folderId, String fileName, Blob fileData) {
        if (calloutCount >= MAX_CALLOUTS) {
            return null;
        }
        String boundary = SHEET_API, delimiter = '\r\n--' + boundary + '\r\n', closeDelim = '\r\n--' + boundary + '--';
        Map<String, Object> metadata = new Map<String, Object>{
            'name' => fileName, 'parents' => new List<String>{ folderId }, 'mimeType' => 'application/vnd.google-apps.spreadsheet'
        };
        String body = delimiter + 'Content-Type: application/json\r\n\r\n' + JSON.serialize(metadata) + delimiter +
            'Content-Type: application/vnd.openxmlformats-officedocument.spreadsheetml.sheet\r\n' +
            'Content-Transfer-Encoding: base64\r\n\r\n' + EncodingUtil.base64Encode(fileData) + closeDelim;
        HttpRequest request = buildRequest('POST', DRIVE_API + '/upload/drive/v3/files?uploadType=multipart');
        request.setHeader('Content-Type', 'multipart/related; boundary=' + boundary);
        request.setHeader('Content-Length', String.valueOf(body.length()));
        request.setBody(body);
        HttpResponse response = sendRequest(request);
        return response.getStatusCode() == 200 ? (String) ((Map<String, Object>) JSON.deserializeUntyped(response.getBody())).get('id') : null;
    }

    private static void uploadToSheet(String sheetId, Leave_Request__c leaveRequest, String folderId) {
        if (calloutCount >= MAX_CALLOUTS) {
            return;
        }
        List<List<String>> values = new List<List<String>>{
            new List<String>{ leaveRequest.Resource__r.Name },
            new List<String>{ leaveRequest.Resource__r.Candidate_Level__c + ' ' + leaveRequest.Resource__r.Candidate_Profession__c },
            new List<String>{ leaveRequest.Resource__r.Curator__r.Name },
            new List<String>{ ' ' },
            new List<String>{ 'HR' },
            new List<String>{ String.valueOf(leaveRequest.From__c) + ' - ' + String.valueOf(leaveRequest.To__c) },
            new List<String>{ String.valueOf(leaveRequest.Due_Date_Of_Jira_Task__c) },
            new List<String>{ ' ' }
        };
        HttpRequest request = buildRequest('PUT', SHEET_API + '/' + sheetId + '/values/C3:C10?valueInputOption=USER_ENTERED');
        request.setBody(JSON.serialize(new Map<String, Object>{ 'majorDimension' => 'ROWS', 'values' => values }));
        if (sendRequest(request).getStatusCode() == 200) {
            grantAccess(folderId, leaveRequest.Resource__r.Email);
        }
    }

    private static void grantAccess(String fileId, String email) {
        if (calloutCount >= MAX_CALLOUTS) {
            return;
        }
        HttpRequest request = buildRequest('POST', DRIVE_API + '/drive/v3/files/' + fileId + '/permissions?transferOwnership=true');
        request.setBody(JSON.serialize(new Map<String, Object>{ 'role' => 'owner', 'type' => 'user', 'emailAddress' => email }));
        sendRequest(request);
    }

    private static HttpRequest buildRequest(String method, String endpoint) {
        HttpRequest request = new HttpRequest();
        request.setMethod(method);
        request.setEndpoint('callout:' + endpoint);
        request.setHeader('Content-Type', 'application/json');
        request.setHeader('Accept', 'application/json');
        request.setTimeout(60000);
        return request;
    }

    private static HttpResponse sendRequest(HttpRequest request) {
        if (calloutCount >= MAX_CALLOUTS) {
            throw new CalloutLimitException('Maximum callout limit of ' + MAX_CALLOUTS + ' reached');
        }
        calloutCount++;
        return new Http().send(request);
    }

    public class CalloutLimitException extends Exception {}

    private static String buildFileName(Leave_Request__c leaveRequest) {
        return leaveRequest.Resource__r.Name + ' - Knowledge Transfer (' + leaveRequest.Leave_Request_Type__c + ') - ' +
               String.valueOf(leaveRequest.From__c) + ' - ' + String.valueOf(leaveRequest.To__c);
    }
}
