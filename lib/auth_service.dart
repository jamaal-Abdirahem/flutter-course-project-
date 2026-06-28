import 'package:shared_preferences/shared_preferences.dart';
import 'firebase_service.dart';

class AuthService {
  static const String _kCurrentUserEmailKey = 'current_user_email';
  static const String _kRegisteredUsersListKey = 'registered_users_list';
  
  // Helper to get preferences instance
  static Future<SharedPreferences> _getPrefs() async {
    return await SharedPreferences.getInstance();
  }

  // Check if any user is currently logged in
  static Future<bool> isLoggedIn() async {
    final prefs = await _getPrefs();
    final email = prefs.getString(_kCurrentUserEmailKey);
    return email != null && email.isNotEmpty;
  }

  // Get currently logged-in user email
  static Future<String?> getCurrentUserEmail() async {
    final prefs = await _getPrefs();
    return prefs.getString(_kCurrentUserEmailKey);
  }

  // Get currently logged-in user's name
  static Future<String?> getCurrentUserName() async {
    final prefs = await _getPrefs();
    final email = prefs.getString(_kCurrentUserEmailKey);
    if (email == null) return null;

    if (FirebaseService.isConnected) {
      final name = await FirebaseService.getCurrentUserName(email);
      if (name != null) {
        return name;
      }
    }
    
    return prefs.getString('user_${email}_name');
  }

  // Sign up a new user. Returns null on success, or an error message on failure.
  static Future<String?> signUp(String email, String password, String name) async {
    final prefs = await _getPrefs();
    final normalizedEmail = email.trim().toLowerCase();
    
    // 1. If Firebase is configured, register user in Firebase Auth and Firestore
    if (FirebaseService.isConnected) {
      final firebaseError = await FirebaseService.signUp(normalizedEmail, password, name);
      if (firebaseError != null) {
        return firebaseError; // Return actual Firebase error
      }
    } else {
      // Offline safety check in local database
      final users = prefs.getStringList(_kRegisteredUsersListKey) ?? [];
      if (users.contains(normalizedEmail)) {
        return 'This email is already registered locally.';
      }
    }

    // 2. Cache user credentials locally for offline fallback
    final users = prefs.getStringList(_kRegisteredUsersListKey) ?? [];
    if (!users.contains(normalizedEmail)) {
      users.add(normalizedEmail);
      await prefs.setStringList(_kRegisteredUsersListKey, users);
    }
    await prefs.setString('user_${normalizedEmail}_password', password);
    await prefs.setString('user_${normalizedEmail}_name', name.trim());
    
    // Log the user in automatically
    await prefs.setString(_kCurrentUserEmailKey, normalizedEmail);
    return null; // Success
  }

  // Log in an existing user. Returns null on success, or an error message on failure.
  static Future<String?> login(String email, String password) async {
    final prefs = await _getPrefs();
    final normalizedEmail = email.trim().toLowerCase();
    
    // 1. Authenticate with Firebase if online
    if (FirebaseService.isConnected) {
      final firebaseError = await FirebaseService.login(normalizedEmail, password);
      if (firebaseError == null) {
        // Cache in local preferences for offline support
        final users = prefs.getStringList(_kRegisteredUsersListKey) ?? [];
        if (!users.contains(normalizedEmail)) {
          users.add(normalizedEmail);
          await prefs.setStringList(_kRegisteredUsersListKey, users);
        }
        await prefs.setString('user_${normalizedEmail}_password', password);
        
        final name = await FirebaseService.getCurrentUserName(normalizedEmail);
        if (name != null) {
          await prefs.setString('user_${normalizedEmail}_name', name);
        }
        
        await prefs.setString(_kCurrentUserEmailKey, normalizedEmail);
        return null; // Success
      }
      return firebaseError; // Return actual Firebase error
    }

    // 2. Offline fallback login
    final users = prefs.getStringList(_kRegisteredUsersListKey) ?? [];
    if (!users.contains(normalizedEmail)) {
      return 'User does not exist locally.';
    }

    // Verify password
    final storedPassword = prefs.getString('user_${normalizedEmail}_password');
    if (storedPassword == password) {
      await prefs.setString(_kCurrentUserEmailKey, normalizedEmail);
      return null; // Success
    }

    return 'Invalid email or password.';
  }

  // Log out the current user
  static Future<void> logout() async {
    final prefs = await _getPrefs();
    await prefs.remove(_kCurrentUserEmailKey);
    await FirebaseService.logout();
  }
}
