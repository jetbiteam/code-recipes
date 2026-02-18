/**
 * Queueable class that creates custom fields on Salesforce objects using the Metadata API.
 * Processes attribute data from the segmentation wizard and creates fields of type TEXT, NUMBER, 
 * CHECKBOX, or PICKLIST. Handles field name sanitization, API name generation, and picklist value 
 * configuration. Uses Metadata API to upsert custom fields asynchronously.
 */
public with sharing class CreateAttributesQueueable implements Queueable, Database.AllowsCallouts{

    public class CreateAttributesException extends Exception{}

    private final String SUCCESS_STATE_IN_PROGRESS = 'In Progress';
    private final String FROM_WHICH_CODE = 'Queueable';
    public CreateSegmentationController.UIDataWrapper allDataFromWizard;

    public static MetadataService.MetadataPort createService() {
        MetadataService.MetadataPort service = new MetadataService.MetadataPort();
        service.timeout_x = 120000;
        service.SessionHeader = new MetadataService.SessionHeader_element();
        service.SessionHeader.sessionId = UserInfo.getSessionId();
        return service;
    }
    
    public CreateAttributesQueueable( CreateSegmentationController.UIDataWrapper allDataFromWizard) {
        this.allDataFromWizard = allDataFromWizard;
    }

    public void execute(QueueableContext qc){
        QueueableFinalizer finalizer = new QueueableFinalizer(SUCCESS_STATE_IN_PROGRESS, FROM_WHICH_CODE);
        System.attachFinalizer(finalizer);
        List<AttributeWrapper> attrList = (List<AttributeWrapper>)JSON.deserialize(allDataFromWizard.jsonFieldsData,List<AttributeWrapper>.class);
        MetadataService.MetadataPort metadataService = createService();
        List<MetadataService.Metadata> fieldsToCreate = new List<MetadataService.Metadata>();
        List<MetadataService.UpsertResult> results;
    
        for(AttributeWrapper listAttribute : attrList){
            MetadataService.CustomField customField = createCustomField(listAttribute, allDataFromWizard.objType);
            Boolean isExistingField = listAttribute.isFieldExist;
            if(!isExistingField){
                String fieldType = listAttribute.type.toUpperCase();
                if(fieldType == 'TEXT'){
                    customField.length = 255;
                    fieldsToCreate.add(customField);
                } else if (fieldType == 'NUMBER') {
                    customField.precision = 18;
                    customField.scale = 2;
                    fieldsToCreate.add(customField);
                } else if (fieldType == 'CHECKBOX') {
                    customField.defaultValue = 'false'; 
                    fieldsToCreate.add(customField);
                } else if (fieldType == 'PICKLIST'){
                    MetadataService.ValueSet picklistValueSet = new MetadataService.ValueSet();
                    MetadataService.ValueSetValuesDefinition valueDefinition = new MetadataService.ValueSetValuesDefinition();
                    Set<String> valuesForPicklist = new Set<String>();
                    List<MetadataService.CustomValue> values = new List<MetadataService.CustomValue>();
                    for(Values picklistValue: listAttribute.Values){
                        valuesForPicklist.add(picklistValue.Value);
                    }
                    for(String picklistValue : valuesForPicklist){
                        values.add(createCustomValue(picklistValue));
                    }
                    valueDefinition.value = values;
                    valueDefinition.sorted = false;
                    picklistValueSet.valueSetDefinition = valueDefinition;
                    customField.valueSet = picklistValueSet;
                    fieldsToCreate.add(customField);
                }
            }

        }
        if(fieldsToCreate.size() > 0){
            results = metadataService.upsertMetadata(fieldsToCreate);
            for (MetadataService.UpsertResult result : results) {
                handleSaveResults(result);
            }
        }
    }

    private static MetadataService.CustomField createCustomField(AttributeWrapper attribute, String objectType) {
        MetadataService.CustomField customField = new MetadataService.CustomField();
        String fieldNotExist = attribute.attrName.replaceAll('[^a-zA-Z0-9\\s+]', '').replaceAll('\\s', '_') + '__c';
        fieldNotExist = fieldNotExist.length() > 40 ? fieldNotExist.substring(0, 37) + '__c' : fieldNotExist;
        String fieldApiName = attribute.apiName == '' ? fieldNotExist : attribute.apiName;
        customField.fullName = objectType + '.' + fieldApiName;
        customField.label = attribute.attrName.length() > 40 ? attribute.attrName.substring(0,40) : attribute.attrName;
        customField.type_x = attribute.type.toLowerCase().capitalize();
        customField.required = false;
        customField.unique = false;
        return customField;
    }

    private static MetadataService.CustomValue createCustomValue(String picklistValueName) {
        MetadataService.CustomValue customValue = new MetadataService.CustomValue();
        customValue.fullName = picklistValueName; 
        customValue.default_x = false;
        customValue.description = '';
        customValue.isActive = true;
        customValue.label = picklistValueName;
        return customValue;
    }

    private static void handleSaveResults(MetadataService.UpsertResult saveResult){
        List<String> messages;
        if(saveResult.errors != null){
            messages = new List<String>();
            messages.add((saveResult.errors.size()==1 ? 'Error ' : 'Errors ') + 'occured processing component ' + saveResult.fullName + '.');
            for(MetadataService.Error error : saveResult.errors){
                messages.add(error.message + ' (' + error.statusCode + ').' + (error.fields!=null && error.fields.size()>0 ? ' Fields ' + String.join(error.fields, ',') + '.' : '' ) );
            }
            throw new CreateAttributesException(String.join(messages, ' '));
        }
    }

    private class AttributeWrapper{
        String attrName;
        List<Values> Values;
        String apiName;
        String type;
        Boolean isFieldExist;
        Boolean Usage;
    }
    
    private class Values{
        String Value;
        Decimal Score;
    }
}