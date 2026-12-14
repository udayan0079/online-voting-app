class AppConstants {
  static const String appName = 'SmartVote';
  static const String appTagline = 'Live Company & Campus Elections';

  // Legacy backend API support keys
  static String get defaultBaseUrl => 'http://127.0.0.1:5000/api';
  static const String keyToken = 'auth_token';
  static const String keyUserData = 'user_data';
  static const String keyOrgData = 'org_data';
  static const String keyLastOrgCode = 'last_org_code';
  static const String keyCustomBaseUrl = 'custom_base_url';
  static const String keyRecentElectionCodes = 'recent_election_codes';

  // Election Types
  static const List<String> electionTypes = [
    'Company Election',
    'Class / CR Election',
    'Club & Society',
    'General Poll',
  ];

  // Popular Election Categories
  static const List<String> popularCategories = [
    'Class Representative (CR)',
    'HR Representative',
    'Team Lead',
    'President',
    'General Secretary',
    'Department Head',
    'Board Director',
    'Student Council',
    'Club Captain',
    'Union Leader',
  ];

  // Candidate Preset Corporate/Campus Symbols
  static const List<String> presetSymbols = [
    'Star',
    'Shield',
    'Eagle',
    'Rocket',
    'Crown',
    'Diamond',
    'Torch',
    'Book',
    'Trophy',
    'Globe',
  ];
}
