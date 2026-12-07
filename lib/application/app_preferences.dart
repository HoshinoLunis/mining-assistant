/// Persisted key/value application preferences.
///
/// The repository stays independent of Flutter UI types so it can be stubbed
/// by lightweight widget tests without a real database.
abstract interface class AppPreferencesRepository {
  Future<String?> readPreference(String preferenceKey);
  Future<void> writePreference(String preferenceKey, String preferenceValue);
}

/// Preference key for the persisted [ThemeMode] name.
const themeModePreferenceKey = 'themeMode';

const autoCheckUpdatesPreferenceKey = 'auto_check_updates';
const lastUpdateCheckPreferenceKey = 'last_update_check_ms';
const ignoredUpdateVersionPreferenceKey = 'ignored_update_version';
