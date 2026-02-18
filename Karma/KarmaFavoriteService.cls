/**
 * Service class for managing contact favorites.
 * Provides functionality to retrieve, add, and delete favorite contacts for a given contact.
 * Supports both standard and mobile API methods with JSON input/output.
 * Maintains a maximum of 7 favorites per contact stored in the Favorites__c field.
 */
public with sharing class ApproverTriggerHandler {

	public List<String> getFavoritesMobile(String contactJson, String userId) {
		KarmaFavoritesJson karmaFavoritesJson = (KarmaFavoritesJson)JSON.deserialize(contactJson, KarmaFavoritesJson.class);
		if(userId == karmaFavoritesJson.contactId){
			return getFavorites(karmaFavoritesJson.contactId);
		}
		return new List<String>();
	}
 
	public List<String> addFavoritesMobile(String contactJson, String userId) {
		KarmaFavoritesJson karmaFavoritesJson = (KarmaFavoritesJson)JSON.deserialize(contactJson, KarmaFavoritesJson.class);
		if(userId == karmaFavoritesJson.contactId){
			return addFavorites(karmaFavoritesJson.contactId, karmaFavoritesJson.favoriteId);
		}
		return new List<String>();
	}

	public List<String> deleteFavoritesMobile(String contactJson, String userId) {
		KarmaFavoritesJson karmaFavoritesJson = (KarmaFavoritesJson)JSON.deserialize(contactJson, KarmaFavoritesJson.class);
		if(userId == karmaFavoritesJson.contactId){
			return deleteFavorites(karmaFavoritesJson.contactId, karmaFavoritesJson.favoriteId);
		}
		return new List<String>();
	}
		
	public List<String> getFavorites(String contactId) {
		try{
			List<Contact> favoritesContactList = new List<Contact>();
			favoritesContactList.add(new KarmaContactService().getSingleContact(contactId));
			List<String> favoritesId = new List<String>();
			if(!favoritesContactList.isEmpty()){
				if(favoritesContactList[0].Favorites__c!=null){
					favoritesId = favoritesContactList[0].Favorites__c.split(',');
					clearListFromValue(favoritesId, 'null'); 
				}
			}
			return favoritesId;
		}catch(Exception e){
			new KarmaLogger(String.valueOf(e), this).makeLogs();                               
			throw new KarmaCustomException(String.valueOf(e));
		}
	} 
	
	public List<String> addFavorites(String contactId, String favoriteId) {
		try{
			List<String> result = new List<String>();
			if(contactId.equals(favoriteId)){
				result = getFavorites(contactId);
			} else {
				List<String> existingFavoritesList = getFavorites(contactId);		
				if(!existingFavoritesList.contains(favoriteId) && !existingFavoritesList.isEmpty() && existingFavoritesList.size() < 7){
					for(String existedFavorites : existingFavoritesList){			
						favoriteId = favoriteId + ',' + existedFavorites;
					}
					Contact contactWithFavorites = new Contact (
						Id = contactId,
						Favorites__c = favoriteId
					);
					Database.update(contactWithFavorites, true, AccessLevel.USER_MODE);
					result = getFavorites(contactId);
				} else if(existingFavoritesList.isEmpty()){
					Contact contactWithoutFavorites = new Contact (
						Id = contactId,
						Favorites__c = favoriteId
					);
					Database.update(contactWithoutFavorites, true, AccessLevel.USER_MODE);
					result = getFavorites(contactId);
				} else {
					result = getFavorites(contactId);
				}
			}
			return result;
		}catch(Exception e){
			new KarmaLogger(String.valueOf(e), this).makeLogs();                               
			throw new KarmaCustomException(String.valueOf(e));
		}
	}

	public List<String> deleteFavorites(String contactId, String favoriteId) {
		try{
			List<String> result = new List<String>();
			List<String> existingFavoritesList = getFavorites(contactId);
			if(existingFavoritesList.contains(favoriteId)){				
				Integer index = existingFavoritesList.indexOf(favoriteId);				
				existingFavoritesList.remove(index);				
				if(!existingFavoritesList.isEmpty()){
					String favoriteIds = String.join(existingFavoritesList, ',');				
					Contact contactWithFavorites = new Contact (
						Id = contactId,
						Favorites__c = favoriteIds
					);	
					Database.update(contactWithFavorites, true, AccessLevel.USER_MODE);
					result = getFavorites(contactId);
				} else {
					Contact contactWithoutFavorites = new Contact (
						Id = contactId,
						Favorites__c = ''
					);
					Database.update(contactWithoutFavorites, true, AccessLevel.USER_MODE);
					result = getFavorites(contactId);				   
				}
			} else {
				result = getFavorites(contactId);
			}
			return result;
		}catch(Exception e){
			new KarmaLogger(String.valueOf(e), this).makeLogs();                               
			throw new KarmaCustomException(String.valueOf(e));
		}
	}

	private List<String> clearListFromValue (List<String> valueList, String value){		
			while (valueList.contains(value)){
				Integer index = valueList.indexOf(value);
				if (index >= 0) {
					valueList.remove(index);
				}
			}
		return valueList;		
	}

	public class KarmaFavoritesJson {
		public String contactId {get;set;}
		public String favoriteId {get;set;}
	}
}