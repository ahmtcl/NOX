'use strict';
// The one line a member writes for strangers. Lines carrying a way to reach
// them outside NOX are dropped. Same patterns as member_sentence.dart.
const hasContact=text=>/@|https?:|www\.|\.(com|net|org|me|io|app|tr)\b|(\d[\s().-]*){7,}/i.test(text);
// Who someone wants to meet counts both ways. Age is a filter, not a preference.
function wants(preferences,person) {
  const gender=preferences?.preferredGender;
  return !['woman','man'].includes(gender) || person.gender===gender;
}

// Strangers see a photo only of members who said so, whatever else is open.
// It also has to be approved; see photo-check.js.
function showsPhoto(preferences,profile) {
  return preferences?.photoInDiscovery===true && typeof profile?.photoUrls?.[0]==='string';
}
module.exports={hasContact,showsPhoto,wants};
